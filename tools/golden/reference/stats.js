// app/stats.jsx — the statistical engine behind Insights (exposed on window)
// Everything works on a tracker's values normalized to 0..1 so different
// scales are comparable. Helpers cover: event before/after impact (Welch's
// t-test + Cohen's d), tracker↔tracker correlation (Pearson r), and
// day-of-week / recent-trend patterns.

// ── basic math ──────────────────────────────────────────────────
function mean(a){ return a.reduce((s,x)=>s+x,0)/a.length; }
function variance(a, m){ if(a.length<2) return 0; m=m??mean(a); return a.reduce((s,x)=>s+(x-m)*(x-m),0)/(a.length-1); }
// error function (Abramowitz & Stegun 7.1.26)
function erf(x){
  const s = x<0?-1:1; x=Math.abs(x);
  const t = 1/(1+0.3275911*x);
  const y = 1 - (((((1.061405429*t-1.453152027)*t)+1.421413741)*t-0.284496736)*t+0.254829592)*t*Math.exp(-x*x);
  return s*y;
}
const normalCdf = (z) => 0.5*(1+erf(z/Math.SQRT2));
// two-tailed p from a t/z statistic (normal approx; fine for n≳30)
const twoTailP = (t) => Math.max(0, Math.min(1, 2*(1-normalCdf(Math.abs(t)))));

const sigLabel = (p) => p<0.01 ? {t:'Strong',  c:'var(--good)'}
                      : p<0.05 ? {t:'Likely',  c:'var(--teal-ink)'}
                      : p<0.10 ? {t:'Possible',c:'var(--warn)'}
                      :          {t:'Weak',    c:'var(--ink-3)'};
const effectLabel = (d) => { d=Math.abs(d); return d>=0.8?'large':d>=0.5?'medium':d>=0.2?'small':'tiny'; };
const conf = (p) => Math.max(0, Math.min(99, Math.round((1-p)*100)));

// normalized value-by-day map for a tracker
function normMap(id){
  const t = trackerById(id), m = {};
  for (const p of (SERIES[id]||[])) if (p.v!=null) m[p.d] = normVal(t,p.v);
  return m;
}

// ── event impact: before vs after, windowed (with optional lag) ─
// lag = days to wait after the event before the "after" window starts
// (an effect that ramps up over time). W = window size each side.
function eventImpact(ev, t, W=42, lag=0){
  const d = dayOffset(ev.date);
  const before=[], after=[];
  for (const p of (SERIES[t.id]||[])){
    if (p.v==null) continue;
    if (p.d>=d-W && p.d<d) before.push(normVal(t,p.v));
    else if (p.d>=d+lag && p.d<=d+lag+W) after.push(normVal(t,p.v));
  }
  if (before.length<5 || after.length<5) return null;
  const mB=mean(before), mA=mean(after), vB=variance(before,mB), vA=variance(after,mA);
  const se = Math.sqrt(vB/before.length + vA/after.length) || 1e-9;
  const tStat = (mA-mB)/se;
  const pooledSd = Math.sqrt((vB+vA)/2) || 1e-9;
  const d_ = (mA-mB)/pooledSd;
  const p = twoTailP(tStat);
  return { kind:'event', ev, t, delta:mA-mB, tStat, d:d_, p,
    conf:conf(p), sig:sigLabel(p), effect:effectLabel(d_), W, lag,
    nB:before.length, nA:after.length,
    rawBefore:avgRaw(t.id, d-W, d-1), rawAfter:avgRaw(t.id, d+lag, d+lag+W) };
}

function computeEventImpacts(events, trackers, {minConf=80, cap=6}={}){
  const out=[];
  for (const ev of events) for (const t of trackers){
    if (t.type==='note') continue;
    const r = eventImpact(ev,t); if (r && r.conf>=minConf) out.push(r);
  }
  return out.sort((a,b)=>Math.abs(b.tStat)-Math.abs(a.tStat)).slice(0,cap);
}

// ── tracker ↔ tracker correlation (Pearson r) ───────────────────
function pearsonPair(a, b){
  const ma=normMap(a), mb=normMap(b), xs=[], ys=[];
  for (const k in ma) if (k in mb){ xs.push(ma[k]); ys.push(mb[k]); }
  const n=xs.length; if (n<20) return null;
  const mx=mean(xs), my=mean(ys);
  let sxy=0,sxx=0,syy=0;
  for (let i=0;i<n;i++){ const dx=xs[i]-mx, dy=ys[i]-my; sxy+=dx*dy; sxx+=dx*dx; syy+=dy*dy; }
  const r = sxy/(Math.sqrt(sxx*syy)||1e-9);
  const tStat = r*Math.sqrt((n-2)/(1-r*r+1e-9));
  const p = twoTailP(tStat);
  return { r, n, p, conf:conf(p), sig:sigLabel(p) };
}

function computeConnections(trackers, {cap=4}={}){
  const elig = trackers.filter(t=>t.type!=='note' && t.cadence!=='weekly');
  const out=[];
  for (let i=0;i<elig.length;i++) for (let j=i+1;j<elig.length;j++){
    const a=elig[i], b=elig[j], r=pearsonPair(a.id,b.id);
    if (r && Math.abs(r.r)>=0.28 && r.p<0.1) out.push({ kind:'conn', a, b, ...r });
  }
  return out.sort((x,y)=>Math.abs(y.r)-Math.abs(x.r)).slice(0,cap);
}

// build a connection card for a specific pair (manual pin — no threshold)
function connectionFor(aId, bId){
  const a=trackerById(aId), b=trackerById(bId), r=pearsonPair(aId,bId);
  if (!r) return null;
  return { kind:'conn', a, b, ...r };
}

// ── patterns: day-of-week & recent trend ────────────────────────
const DOW = ['Sun','Mon','Tue','Wed','Thu','Fri','Sat'];
const DOW_FULL = ['Sundays','Mondays','Tuesdays','Wednesdays','Thursdays','Fridays','Saturdays'];

function weekdayPattern(t){
  if (t.cadence==='weekly' || t.type==='note') return null;
  const buckets=[[],[],[],[],[],[],[]];
  for (const p of (SERIES[t.id]||[])) if (p.v!=null) buckets[p.date.getDay()].push(normVal(t,p.v));
  const avgs = buckets.map(b=>b.length>=4?mean(b):null);
  const valid = avgs.map((v,i)=>({v,i})).filter(o=>o.v!=null);
  if (valid.length<5) return null;
  const hi = valid.reduce((m,o)=>o.v>m.v?o:m), lo = valid.reduce((m,o)=>o.v<m.v?o:m);
  const spread = hi.v-lo.v;
  if (spread<0.13) return null;
  return { kind:'pattern', sub:'weekday', t, hi:hi.i, lo:lo.i, spread, avgs };
}

function trendPattern(t){
  if (t.cadence==='weekly' || t.type==='note') return null;
  const recent=[], prior=[];
  for (const p of (SERIES[t.id]||[])){
    if (p.v==null) continue;
    if (p.d>TOTAL_DAYS-30) recent.push(normVal(t,p.v));
    else if (p.d>TOTAL_DAYS-60) prior.push(normVal(t,p.v));
  }
  if (recent.length<8 || prior.length<8) return null;
  const delta = mean(recent)-mean(prior);
  if (Math.abs(delta)<0.12) return null;
  return { kind:'pattern', sub:'trend', t, delta,
    rawRecent:avgRaw(t.id, TOTAL_DAYS-29, TOTAL_DAYS), rawPrior:avgRaw(t.id, TOTAL_DAYS-59, TOTAL_DAYS-30) };
}

function computePatterns(trackers, {cap=4}={}){
  const out=[];
  for (const t of trackers){
    const w=weekdayPattern(t); if (w) out.push({...w, score:w.spread});
    const tr=trendPattern(t);  if (tr) out.push({...tr, score:Math.abs(tr.delta)});
  }
  return out.sort((a,b)=>b.score-a.score).slice(0,cap);
}

// ── tag factors: tracker values on tagged vs untagged days ──────
function tagFactor(tagId, t){
  const wN=[], oN=[], wRaw=[], oRaw=[];
  for (const p of (SERIES[t.id]||[])){
    if (p.v==null) continue;
    const tagged = (DAY_TAGS[p.d]||[]).includes(tagId);
    (tagged?wN:oN).push(normVal(t,p.v));
    (tagged?wRaw:oRaw).push(p.v);
  }
  if (wN.length<6 || oN.length<6) return null;
  const mW=mean(wN), mO=mean(oN), vW=variance(wN,mW), vO=variance(oN,mO);
  const se=Math.sqrt(vW/wN.length+vO/oN.length)||1e-9;
  const tStat=(mW-mO)/se;
  const pooled=Math.sqrt((vW+vO)/2)||1e-9, d_=(mW-mO)/pooled;
  const p=twoTailP(tStat);
  return { kind:'tag', tag:tagId, t, delta:mW-mO, tStat, d:d_, p, conf:conf(p), sig:sigLabel(p), effect:effectLabel(d_),
    nW:wN.length, nO:oN.length, rawWith:mean(wRaw), rawWithout:mean(oRaw) };
}
function computeTagFactors(trackers, {minConf=85, cap=6}={}){
  const out=[];
  for (const tag of TAGS){
    if (tagCount(tag.id) < 10) continue;
    for (const t of trackers){ if(t.type==='note') continue; const r=tagFactor(tag.id, t); if(r && r.conf>=minConf) out.push(r); }
  }
  return out.sort((a,b)=>Math.abs(b.tStat)-Math.abs(a.tStat)).slice(0,cap);
}
// factors that involve a specific tracker (for tracker detail)
function tagFactorsForTracker(tId, {minConf=85, cap=4}={}){
  const t=trackerById(tId), out=[];
  for (const tag of TAGS){ if(tagCount(tag.id)<10) continue; const r=tagFactor(tag.id, t); if(r&&r.conf>=minConf) out.push(r); }
  return out.sort((a,b)=>Math.abs(b.tStat)-Math.abs(a.tStat)).slice(0,cap);
}

Object.assign(window, {
  mean, variance, normalCdf, twoTailP, sigLabel, effectLabel, conf, normMap,
  eventImpact, computeEventImpacts, pearsonPair, computeConnections, connectionFor,
  weekdayPattern, trendPattern, computePatterns, DOW, DOW_FULL,
  tagFactor, computeTagFactors, tagFactorsForTracker,
});
