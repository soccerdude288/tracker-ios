// app/data.jsx — mock domain data + helpers (exposed on window)
// A "Tracker" is a configured thing the user logs. Each has a TYPE that
// determines its input + how its values map onto a 0..1 scale for charting.

// ── seeded RNG so charts are stable across reloads ──────────────
function mulberry32(a){return function(){a|=0;a=a+0x6D2B79F5|0;let t=Math.imul(a^a>>>15,1|a);t=t+Math.imul(t^t>>>7,61|t)^t;return((t^t>>>14)>>>0)/4294967296;};}

const DAY = 86400000;
const TODAY = new Date(2026, 5, 9);                 // Jun 9 2026 (matches project date)
const START = new Date(2026, 0, 6);                 // Jan 6 — ~22 weeks of history
const TOTAL_DAYS = Math.round((TODAY - START) / DAY);

const fmtDate = (d, opt) => d.toLocaleDateString('en-US', opt || { month: 'short', day: 'numeric' });
const dayOffset = (d) => Math.round((d - START) / DAY);
const addDays = (d, n) => new Date(d.getTime() + n * DAY);

// ── Tracker type catalog ────────────────────────────────────────
// type -> how to render input + normalize(value)->0..1 + label(value)
const TYPES = {
  scale:   { label: 'Scale',        hint: 'Rate on a number scale' },
  options: { label: 'Pick one',     hint: 'Choose from labels' },
  yesno:   { label: 'Yes / No',     hint: 'Did it happen?' },
  number:  { label: 'Number',       hint: 'Enter a measured value' },
  note:    { label: 'Note',         hint: 'Short written entry' },
};

// ── The trackers (the "things") ─────────────────────────────────
const TRACKERS = [
  { id:'impat', name:'Impatience', emoji:'😤', color:'var(--teal)', hue:192,
    type:'scale', cadence:'daily', cue:'Every evening', min:0, max:5,
    reminder:{ on:true, time:'21:00' }, desc:'How on-edge did you feel today?' },
  { id:'thirst', name:'Thirst', emoji:'💧', color:'oklch(0.62 0.11 230)', hue:230,
    type:'options', cadence:'afternoon', cue:'Every afternoon',
    options:['None','Light','Heavy'], desc:'Daytime thirst level.' },
  { id:'prod', name:'Productivity', emoji:'⚡️', color:'oklch(0.64 0.12 95)', hue:95,
    type:'options', cadence:'weekly', cue:'Every Sunday',
    reminder:{ on:true, time:'18:00' },
    options:['Not productive','Mixed','Productive'], desc:'Overall for the week.' },
  { id:'sleep', name:'Sleep', emoji:'🌙', color:'oklch(0.55 0.10 285)', hue:285,
    type:'number', cadence:'daily', cue:'Every morning', unit:'h', min:3, max:10,
    health:true, healthMetric:'Sleep Analysis', desc:'Hours slept last night.' },
  { id:'head', name:'Headache', emoji:'🤕', color:'var(--coral)', hue:42,
    type:'yesno', cadence:'daily', cue:'Every evening',
    desc:'Any headache today?' },
  { id:'mood', name:'Mood note', emoji:'📝', color:'oklch(0.60 0.08 330)', hue:330,
    type:'note', cadence:'daily', cue:'Whenever', desc:'A line about your day.' },
];

// ── Events (the overlay you correlate against) ──────────────────
const EVENTS = [
  { id:'ev_soccer', title:'Weekly soccer started', date:addDays(START, 12),  emoji:'⚽️', note:'Sundays 6pm, rec league.' },
  { id:'ev_jog',    title:'Started morning jog',        date:addDays(START, 56),  emoji:'🏃', note:'3 miles, before breakfast.' },
  { id:'ev_proj',   title:'Started project XYZ',    date:addDays(START, 95),  emoji:'🗂️', note:'Big launch, lots of late nights.' },
  { id:'ev_caf',    title:'Cut caffeine',           date:addDays(START, 132), emoji:'☕️', note:'No coffee after noon.' },
];

// ── Apple Health metrics you can sync in ────────────────────────
const HEALTH_METRICS = [
  { id:'sleep',  name:'Sleep Analysis',  emoji:'🌙', connected:true,  unit:'h' },
  { id:'steps',  name:'Steps',           emoji:'👟', connected:false, unit:'steps' },
  { id:'hr',     name:'Resting Heart Rate', emoji:'❤️', connected:false, unit:'bpm' },
  { id:'energy', name:'Active Energy',    emoji:'🔥', connected:false, unit:'kcal' },
  { id:'mind',   name:'Mindful Minutes',  emoji:'🧘', connected:false, unit:'min' },
  { id:'weight', name:'Weight',           emoji:'⚖️', connected:false, unit:'kg' },
];

// ── the user (profile) ──────────────────────────────────────────
const PROFILE = { name:'Jordan Avery', email:'jordan.avery@example.com', initials:'JA', since:'Jan 2026', appearance:'System' };

// ── starter templates (onboarding) ──────────────────────────────
const TEMPLATES = [
  { name:'Mood',        emoji:'🙂', color:'var(--teal)',              type:'scale',  cadence:'evening',  min:1, max:5, group:'Mental health', desc:'How was your mood today?' },
  { name:'Anxiety',     emoji:'😰', color:'oklch(0.62 0.11 230)',     type:'scale',  cadence:'evening',  min:0, max:5, group:'Mental health', desc:'Anxiety level today.' },
  { name:'Energy',      emoji:'⚡️', color:'oklch(0.64 0.12 95)',      type:'scale',  cadence:'evening',  min:1, max:5, group:'Mental health', desc:'Overall energy.' },
  { name:'Medication',  emoji:'💊', color:'var(--coral)',             type:'yesno',  cadence:'morning',  group:'Health', desc:'Did you take it today?' },
  { name:'Sleep quality', emoji:'🌙', color:'oklch(0.55 0.10 285)',   type:'options',cadence:'morning',  options:['Poor','OK','Great'], group:'Health', desc:'How well did you sleep?' },
  { name:'Headache',    emoji:'🤕', color:'oklch(0.64 0.13 20)',      type:'yesno',  cadence:'evening',  group:'Health', desc:'Any headache today?' },
  { name:'Pain level',  emoji:'🩹', color:'oklch(0.60 0.12 35)',      type:'scale',  cadence:'evening',  min:0, max:10, group:'Health', desc:'Rate your pain 0–10.' },
  { name:'Caffeine',    emoji:'☕️', color:'oklch(0.55 0.08 60)',      type:'number', cadence:'evening',  unit:'cups', min:0, max:8, group:'Habits', desc:'Cups of coffee/tea.' },
  { name:'Exercise',    emoji:'🏃', color:'oklch(0.60 0.10 155)',     type:'yesno',  cadence:'evening',  group:'Habits', desc:'Did you move today?' },
  { name:'Water',       emoji:'💧', color:'oklch(0.62 0.11 230)',     type:'number', cadence:'evening',  unit:'glasses', min:0, max:12, group:'Habits', desc:'Glasses of water.' },
  { name:'Productivity',emoji:'📈', color:'oklch(0.64 0.12 95)',      type:'options',cadence:'weekly',   options:['Not productive','Mixed','Productive'], group:'Work', desc:'Overall for the week.' },
  { name:'Focus',       emoji:'🎯', color:'oklch(0.60 0.10 285)',     type:'scale',  cadence:'evening',  min:1, max:5, group:'Work', desc:'How focused were you?' },
];
function cueFor(cadence){ return cadence==='daily'?'Every day': cadence==='weekly'?'Every Sunday': cadence==='whenever'?'Anytime':'Every '+cadence; }
function materializeTemplate(tpl){
  return { ...tpl, id:'tpl_'+tpl.name.toLowerCase().replace(/\s+/g,'')+'_'+Math.random().toString(36).slice(2,6),
    cue: cueFor(tpl.cadence), hue:192, reminder:{ on:true, time: tpl.cadence==='morning'?'08:00':tpl.cadence==='weekly'?'18:00':'21:00' } };
}

// ── cadence / overdue helpers ───────────────────────────────────
const WEEKDAY_OF = { weekly:0 };   // weekly trackers default to Sunday
// is a tracker "due" to log today, and is it overdue (past due, unlogged)?
function dueStatus(t, logged){
  if (t.health) return { due:false, overdue:false };
  if (t.cadence==='weekly'){
    // due once a week (Sunday). Today = Tue; if not logged since last Sunday → overdue
    const dow = TODAY.getDay();
    const daysSinceSunday = dow;     // Sun=0
    const overdue = !logged && daysSinceSunday>=1;
    return { due:true, overdue, period:'this week' };
  }
  return { due:!logged, overdue:false };
}

// We bake in real regime shifts tied to events so Insights has something to find.
function buildSeries() {
  const rnd = mulberry32(99);
  const jogDay  = dayOffset(EVENTS[1].date);   // thirst + impatience jump after
  const projDay = dayOffset(EVENTS[2].date);   // sleep drops, impatience up
  const cafDay  = dayOffset(EVENTS[3].date);   // sleep recovers, headaches drop

  const series = {};
  for (const t of TRACKERS) series[t.id] = [];

  for (let d = 0; d <= TOTAL_DAYS; d++) {
    const date = addDays(START, d);
    const dow = date.getDay();
    const wob = Math.sin(d / 9) * 0.5;          // gentle wobble

    // Impatience 0..5 — rises after project starts, slightly tamed by caffeine cut,
    // and runs higher on weekdays than weekends.
    {
      let base = 1.7 + wob * 0.6;
      base += (dow >= 1 && dow <= 5) ? 0.55 : -0.35;   // weekday tension
      if (d >= projDay) base += 1.3;
      if (d >= cafDay)  base -= 0.5;
      let v = Math.round(Math.max(0, Math.min(5, base + (rnd()-0.5)*1.8)));
      if (rnd() > 0.86) v = null;               // some missed days
      series.impat.push({ d, date, v });
    }
    // Thirst None/Light/Heavy (0,1,2) — jumps after the morning jog
    {
      let base = d < jogDay ? 0.35 : 1.45;
      base += wob * 0.3;
      let idx = Math.round(Math.max(0, Math.min(2, base + (rnd()-0.5)*1.2)));
      if (rnd() > 0.9) idx = null;
      series.thirst.push({ d, date, v: idx });
    }
    // Sleep hours — drops during project, recovers after cutting caffeine,
    // and is longer on weekend nights (Fri/Sat).
    {
      let base = 7.2 + Math.sin(d/6)*0.5;
      if (dow === 6 || dow === 0) base += 0.8;          // weekend lie-ins
      if (d >= projDay) base -= 1.4;
      if (d >= cafDay)  base += 1.1;
      let v = +(base + (rnd()-0.5)*1.1).toFixed(1);
      v = Math.max(3.5, Math.min(9.5, v));
      series.sleep.push({ d, date, v });
    }
    // Headache yes/no (1/0) — more frequent off little sleep, fewer after caffeine cut
    {
      let p = 0.16;
      if (d >= projDay) p = 0.42;
      if (d >= cafDay)  p = 0.12;
      let v = rnd() < p ? 1 : 0;
      series.head.push({ d, date, v });
    }
    // Mood note (sparse text)
    {
      const notes = ['Steady day.','Felt foggy.','Good energy.','Snappy with people.','Calm evening.','Wired, couldn\u2019t wind down.'];
      let v = rnd() > 0.7 ? notes[Math.floor(rnd()*notes.length)] : null;
      series.mood.push({ d, date, v });
    }
    // Productivity is weekly — only emit on Sundays
    if (dow === 0) {
      let base = 1.4 + wob*0.5;
      if (d >= projDay) base += 0.4;            // busier = more "productive"
      if (d >= jogDay && d < projDay) base -= 0.3;
      let v = Math.round(Math.max(0, Math.min(2, base + (rnd()-0.5)*1.4)));
      series.prod.push({ d, date, v });
    }
  }
  return series;
}

const SERIES = buildSeries();

// ── tags: a global, correlatable vocabulary ─────────────────────
const TAGS = [
  { id:'work', label:'Work', emoji:'💼', group:'Context' },
  { id:'home', label:'Home', emoji:'🏠', group:'Context' },
  { id:'travel', label:'Travel', emoji:'✈️', group:'Context' },
  { id:'social', label:'Social', emoji:'👥', group:'Context' },
  { id:'alone', label:'Alone', emoji:'🧍', group:'Context' },
  { id:'poorsleep', label:'Poor sleep', emoji:'😴', group:'Body' },
  { id:'tired', label:'Tired', emoji:'🥱', group:'Body' },
  { id:'pain', label:'Pain', emoji:'🤕', group:'Body' },
  { id:'sick', label:'Sick', emoji:'🤒', group:'Body' },
  { id:'stressed', label:'Stressed', emoji:'😰', group:'Mind' },
  { id:'calm', label:'Calm', emoji:'😌', group:'Mind' },
  { id:'sad', label:'Sad', emoji:'😢', group:'Mind' },
  { id:'anxious', label:'Anxious', emoji:'😟', group:'Mind' },
  { id:'happy', label:'Happy', emoji:'😄', group:'Mind' },
  { id:'exercise', label:'Exercise', emoji:'🏃', group:'Lifestyle' },
  { id:'caffeine', label:'Caffeine', emoji:'☕️', group:'Lifestyle' },
  { id:'alcohol', label:'Alcohol', emoji:'🍷', group:'Lifestyle' },
  { id:'screen', label:'Screen time', emoji:'📱', group:'Lifestyle' },
  { id:'outdoors', label:'Outdoors', emoji:'🌳', group:'Lifestyle' },
];
const TAG_KEYWORDS = {
  work:['work','deadline','meeting','boss','project','office','job','email'],
  social:['friend','friends','party','dinner','date','family','people','hangout'],
  alone:['alone','solo','quiet'],
  travel:['travel','flight','trip','airport','drive','commute'],
  home:['home','house','chores','cleaning'],
  poorsleep:['no sleep','insomnia','couldn','barely slept','restless','poor sleep','bad sleep'],
  tired:['tired','exhausted','fatigue','drained','sleepy','groggy','foggy'],
  pain:['pain','ache','sore','hurts','headache','cramp'],
  sick:['sick','cold','flu','nausea','fever'],
  stressed:['stress','stressed','overwhelmed','pressure','swamped','frazzled'],
  calm:['calm','relaxed','peaceful','chill','unwound'],
  sad:['sad','down','blue','cry','upset','low','depressed'],
  anxious:['anxious','anxiety','nervous','worried','on edge','panic'],
  happy:['happy','great','good','joy','excited','content','wonderful'],
  exercise:['gym','run','ran','workout','exercise','walk','yoga','soccer','lift'],
  caffeine:['coffee','caffeine','espresso','latte','energy drink'],
  alcohol:['wine','beer','drink','drinks','alcohol','cocktail','hungover'],
  screen:['screen','phone','scroll','tv','netflix','doomscroll'],
  outdoors:['outside','outdoors','park','hike','sun','nature'],
};
function tagMeta(id){
  return TAGS.find(t=>t.id===id) || { id, label: id.charAt(0).toUpperCase()+id.slice(1), emoji:'🏷️', group:'Custom' };
}
function detectTags(text){
  if (!text) return [];
  const s = ' '+text.toLowerCase()+' ';
  const out = [];
  for (const id in TAG_KEYWORDS){ if (TAG_KEYWORDS[id].some(k=>s.includes(k))) out.push(id); }
  return out;
}

// ── tagged history (so Factors has real associations to find) ───
function buildDayTags(){
  const rnd = mulberry32(7);
  const socDay = dayOffset(EVENTS[0].date), projDay = dayOffset(EVENTS[2].date), cafDay = dayOffset(EVENTS[3].date);
  const impat={}, sleep={}; for(const p of SERIES.impat) impat[p.d]=p.v; for(const p of SERIES.sleep) sleep[p.d]=p.v;
  const map = {};
  for (let d=0; d<=TOTAL_DAYS; d++){
    const dow = addDays(START,d).getDay(), weekday = dow>=1&&dow<=5, tags=[];
    const add=(id,prob)=>{ if(rnd()<prob) tags.push(id); };
    if (weekday) add('work', d>=projDay?0.9:0.7);
    if (weekday && d>=projDay) add('stressed',0.6);
    const sl=sleep[d]; if(sl!=null){ if(sl<6.3) tags.push('poorsleep'); else if(sl<6.9) add('tired',0.55); }
    const ir=impat[d]; if(ir!=null && ir>=3){ add('stressed',0.5); add('sad',0.4); }
    if (ir!=null && ir<=1 && sl!=null && sl>=7.5) add('happy',0.55);
    if (!weekday){ add('social',0.5); add('alcohol',0.3); add('outdoors',0.4); }
    if (dow===0 && d>=socDay) tags.push('exercise'); else add('exercise',0.2);
    add('caffeine', d<cafDay?0.7:0.12);
    map[d] = [...new Set(tags)];
  }
  return map;
}
const DAY_TAGS = buildDayTags();
function tagsOn(d){ return DAY_TAGS[d]||[]; }
function tagCount(id){ let n=0; for(const k in DAY_TAGS) if(DAY_TAGS[k].includes(id)) n++; return n; }
// recurring tags worth promoting to a tracker/event (not already a tracker)
function topTags(existingNames, dismissed){
  const names = (existingNames||[]).map(s=>s.toLowerCase());
  const skip = dismissed || [];
  const counts = {};
  for (const k in DAY_TAGS) for (const id of DAY_TAGS[k]) counts[id] = (counts[id]||0)+1;
  return Object.keys(counts)
    .map(id => ({ ...tagMeta(id), count: counts[id] }))
    .filter(t => t.count>=18 && !names.includes(t.label.toLowerCase()) && !skip.includes(t.id))
    .sort((a,b)=>b.count-a.count)
    .slice(0,3);
}

// normalize a raw value to 0..1 for charting, given the tracker
function normVal(t, v) {
  if (v == null) return null;
  if (t.type === 'scale')  return (v - t.min) / (t.max - t.min);
  if (t.type === 'number') return (v - t.min) / (t.max - t.min);
  if (t.type === 'yesno')  return v;            // 0 or 1
  if (t.type === 'options')return v / (t.options.length - 1);
  return null;
}
// human label for a raw value
function valLabel(t, v) {
  if (v == null) return '—';
  if (t.type === 'options') return t.options[v];
  if (t.type === 'yesno')   return v ? 'Yes' : 'No';
  if (t.type === 'number')  return `${v}${t.unit||''}`;
  return String(v);
}
function trackerById(id){ return TRACKERS.find(t=>t.id===id); }
function eventById(id){ return EVENTS.find(e=>e.id===id); }

// set / clear a single entry in the in-memory series (mock-mutation; callers
// bump a render counter so every reader re-reads). value=null clears it.
function setEntry(trackerId, d, value, note, tags){
  const arr = SERIES[trackerId]; if(!arr) return;
  let pt = arr.find(p=>p.d===d);
  if (pt) { pt.v = value; if(note!==undefined) pt.note = note||undefined; if(tags!==undefined) pt.tags = (tags&&tags.length)?tags:undefined; }
  else {
    pt = { d, date: addDays(START, d), v: value };
    if(note) pt.note = note;
    if(tags&&tags.length) pt.tags = tags;
    const idx = arr.findIndex(p=>p.d>d);
    if (idx<0) arr.push(pt); else arr.splice(idx,0,pt);
  }
  if (tags!==undefined){ // keep day-level tag history in sync so Factors reflect new entries
    const merged = new Set([...(DAY_TAGS[d]||[]), ...(tags||[])]);
    DAY_TAGS[d] = [...merged];
  }
}
function entryOn(trackerId, d){
  const arr = SERIES[trackerId]; if(!arr) return null;
  return arr.find(p=>p.d===d) || null;
}

// latest logged entry for a tracker
function latest(id){
  const s = SERIES[id]; if(!s) return null;
  for(let i=s.length-1;i>=0;i--){ if(s[i].v!=null) return s[i]; }
  return null;
}

Object.assign(window, {
  DAY, TODAY, START, TOTAL_DAYS, fmtDate, dayOffset, addDays,
  TYPES, TRACKERS, EVENTS, SERIES, HEALTH_METRICS, PROFILE, TEMPLATES,
  TAGS, TAG_KEYWORDS, DAY_TAGS, detectTags, tagMeta, tagsOn, tagCount, topTags,
  normVal, valLabel, trackerById, eventById, latest, setEntry, entryOn,
  materializeTemplate, cueFor, dueStatus,
});
