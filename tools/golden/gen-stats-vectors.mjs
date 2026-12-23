#!/usr/bin/env node
// tools/golden/gen-stats-vectors.mjs — golden test-vector generator.
//
// Executes the REAL prototype (tools/golden/reference/{data.js,stats.js})
// in node:vm and freezes inputs + outputs as JSON fixtures. Five files:
//   snapshot-mock.json      full mock-data snapshot (series with precomputed dow)
//   golden-mock.json        every enumeration against the mock snapshot
//   golden-synthetic.json   named degenerate/gate-boundary cases
//   golden-primitives.json  direct math-primitive vectors
//   golden-domain.json      domain-function vectors (detectTags/dueStatus/normVal/...)
//
// Run:  TZ=UTC node tools/golden/gen-stats-vectors.mjs [--out <dir>]
// Default out dir: TrackerKit/Tests/TrackerStatsTests/Fixtures (canonical path).

import fs from 'node:fs';
import path from 'node:path';
import vm from 'node:vm';
import { fileURLToPath } from 'node:url';

if (process.env.TZ !== 'UTC') {
  console.error('FATAL: run with TZ=UTC (weekday capture must be timezone-pinned)');
  process.exit(1);
}

const HERE = path.dirname(fileURLToPath(import.meta.url));
const REPO = path.resolve(HERE, '../..');
const SRC_DIR = path.join(REPO, 'tools/golden/reference');
const outIdx = process.argv.indexOf('--out');
const OUT = outIdx >= 0 ? process.argv[outIdx + 1] : path.join(REPO, 'TrackerKit/Tests/TrackerStatsTests/Fixtures');

const src = (p) => fs.readFileSync(path.join(SRC_DIR, p), 'utf8');

// avgRaw lives in the prototype (real JSX, can't vm it) — inlined verbatim from
// line 6.
const AVG_RAW_SRC = `function avgRaw(id,d0,d1){const pts=(SERIES[id]||[]).filter(p=>p.v!=null&&p.d>=d0&&p.d<=d1);
  if(!pts.length)return null;return pts.reduce((s,p)=>s+p.v,0)/pts.length;}`;

// ---------------------------------------------------------------- mock context
const ctx = { Math, Date, Set, Object, console };
ctx.window = ctx;
vm.createContext(ctx);
vm.runInContext(src('data.js'), ctx, { filename: 'data.js' });
vm.runInContext(AVG_RAW_SRC, ctx, { filename: 'avgRaw-inline.js' });
vm.runInContext(src('stats.js'), ctx, { filename: 'stats.js' });

// Sanity checksums — fail loudly before writing anything.
const CHECK_R = -0.560789578494126;
if (ctx.TOTAL_DAYS !== 154) {
  console.error(`FATAL: TOTAL_DAYS=${ctx.TOTAL_DAYS}, expected 154 — data.js changed; review before regenerating`);
  process.exit(1);
}
const chk = ctx.pearsonPair('sleep', 'impat');
if (!chk || chk.n !== 133 || Math.abs(chk.r - CHECK_R) > 1e-9 * Math.abs(CHECK_R)) {
  console.error(`FATAL: pearson checksum mismatch: got ${chk && chk.r} (n=${chk && chk.n}), expected ${CHECK_R} (n=133)`);
  process.exit(1);
}

// ---------------------------------------------------------------- serialization
// JSON conventions: NaN/±Infinity as strings; sig labels as text; objects → ids.
const encode = (v) =>
  JSON.stringify(v, (k, val) =>
    typeof val === 'number' && !Number.isFinite(val)
      ? (Number.isNaN(val) ? 'NaN' : val > 0 ? 'Infinity' : '-Infinity')
      : val, 2);

const serImpact = (r) => r === null ? null : {
  ev: r.ev.id, t: r.t.id, delta: r.delta, tStat: r.tStat, d: r.d, p: r.p,
  conf: r.conf, sig: r.sig.t, effect: r.effect, W: r.W, lag: r.lag,
  nB: r.nB, nA: r.nA, rawBefore: r.rawBefore, rawAfter: r.rawAfter,
};
const serPearson = (r) => r === null ? null : { r: r.r, n: r.n, p: r.p, conf: r.conf, sig: r.sig.t };
const serConn = (r) => r === null ? null : { a: r.a.id, b: r.b.id, r: r.r, n: r.n, p: r.p, conf: r.conf, sig: r.sig.t };
const serWeekday = (r) => r === null ? null : {
  t: r.t.id, hi: r.hi, lo: r.lo, spread: r.spread, avgs: r.avgs,
  ...(r.score !== undefined ? { score: r.score } : {}),
};
const serTrend = (r) => r === null ? null : {
  t: r.t.id, delta: r.delta, rawRecent: r.rawRecent, rawPrior: r.rawPrior,
  ...(r.score !== undefined ? { score: r.score } : {}),
};
const serPattern = (r) => ({ sub: r.sub, ...(r.sub === 'weekday' ? serWeekday(r) : serTrend(r)) });
const serTagFactor = (r) => r === null ? null : {
  tag: r.tag, t: r.t.id, delta: r.delta, tStat: r.tStat, d: r.d, p: r.p,
  conf: r.conf, sig: r.sig.t, effect: r.effect, nW: r.nW, nO: r.nO,
  rawWith: r.rawWith, rawWithout: r.rawWithout,
};

// ----------------------------------------------------------------
// snapshot-mock.json Series points serialized as {d, dow, v} with dow captured
// HERE (TZ=UTC) so the Swift side never recomputes weekdays. v may be a string
// (note tracker).
const serSeries = (arr) => arr.map((p) => ({ d: p.d, dow: p.date.getDay(), v: p.v }));

const snapshot = {
  totalDays: ctx.TOTAL_DAYS,
  trackers: ctx.TRACKERS.map((t) => ({
    id: t.id, name: t.name, emoji: t.emoji, color: t.color, hue: t.hue,
    type: t.type, cadence: t.cadence, cue: t.cue, desc: t.desc,
    min: t.min ?? null, max: t.max ?? null, unit: t.unit ?? null,
    options: t.options ?? null, reminder: t.reminder ?? null,
    health: !!t.health, healthMetric: t.healthMetric ?? null,
  })),
  events: ctx.EVENTS.map((e) => ({ id: e.id, title: e.title, emoji: e.emoji, note: e.note, day: ctx.dayOffset(e.date) })),
  series: Object.fromEntries(Object.entries(ctx.SERIES).map(([id, arr]) => [id, serSeries(arr)])),
  dayTags: ctx.DAY_TAGS,
  tags: ctx.TAGS,
  profile: ctx.PROFILE,
  healthMetrics: ctx.HEALTH_METRICS,
  templates: ctx.TEMPLATES,
};

// ----------------------------------------------------------------
// golden-mock.json
const goldenMock = {};
const W_LAGS = [[42, 0], [42, 14], [14, 0], [84, 0], [7, 0]];

goldenMock.eventImpact = [];
for (const ev of ctx.EVENTS)
  for (const t of ctx.TRACKERS)
    for (const [W, lag] of W_LAGS)
      goldenMock.eventImpact.push({ ev: ev.id, t: t.id, W, lag, result: serImpact(ctx.eventImpact(ev, t, W, lag)) });

goldenMock.computeEventImpacts = {
  default: ctx.computeEventImpacts(ctx.EVENTS, ctx.TRACKERS).map(serImpact),
  ungated: ctx.computeEventImpacts(ctx.EVENTS, ctx.TRACKERS, { minConf: 0, cap: 100 }).map(serImpact),
};

goldenMock.pearsonPair = [];
const tIds = ctx.TRACKERS.map((t) => t.id);
for (let i = 0; i < tIds.length; i++)
  for (let j = i + 1; j < tIds.length; j++)
    goldenMock.pearsonPair.push({ a: tIds[i], b: tIds[j], result: serPearson(ctx.pearsonPair(tIds[i], tIds[j])) });

goldenMock.connectionFor = [['sleep', 'impat'], ['head', 'thirst']].map(([a, b]) =>
  ({ a, b, result: serConn(ctx.connectionFor(a, b)) }));

goldenMock.computeConnections = {
  default: ctx.computeConnections(ctx.TRACKERS).map(serConn),
  uncapped: ctx.computeConnections(ctx.TRACKERS, { cap: 100 }).map(serConn),
};

goldenMock.weekdayPattern = ctx.TRACKERS.map((t) => ({ t: t.id, result: serWeekday(ctx.weekdayPattern(t)) }));
goldenMock.trendPattern = ctx.TRACKERS.map((t) => ({ t: t.id, result: serTrend(ctx.trendPattern(t)) }));
goldenMock.computePatterns = ctx.computePatterns(ctx.TRACKERS).map(serPattern);

goldenMock.tagFactor = [];
for (const tag of ctx.TAGS)
  for (const t of ctx.TRACKERS.filter((t) => t.type !== 'note'))
    goldenMock.tagFactor.push({ tag: tag.id, t: t.id, result: serTagFactor(ctx.tagFactor(tag.id, t)) });

goldenMock.computeTagFactors = {
  default: ctx.computeTagFactors(ctx.TRACKERS).map(serTagFactor),
  ungated: ctx.computeTagFactors(ctx.TRACKERS, { minConf: 0, cap: 100 }).map(serTagFactor),
};
goldenMock.tagFactorsForTracker = ['impat', 'sleep'].map((id) =>
  ({ t: id, result: ctx.tagFactorsForTracker(id).map(serTagFactor) }));

// Smoothing (display-layer; seriesFor transcribed from screen-insights.).
vm.runInContext(`
function __smoothFor(id, days){
  const t = trackerById(id);
  const endD = TOTAL_DAYS, startD = Math.max(0, endD - days);
  const win = Math.max(3, Math.min(21, Math.round(days/22)));
  const raw = (SERIES[id]||[]).filter(p => p.v!=null && p.d>=startD && p.d<=endD).map(p => ({ d:p.d, n:normVal(t,p.v) }));
  const sm = raw.map(p => { let s=0,c=0; for (const q of raw){ if (Math.abs(q.d-p.d)<=win){ s+=q.n; c++; } } return { d:p.d, n:s/c }; });
  return { win, startD, endD, raw, sm };
}`, ctx, { filename: 'smooth-inline.js' });

const WIN_DAYS = [30, 77, 90, 154, 180, 462, 1000];
goldenMock.smoothing = {
  win: Object.fromEntries(WIN_DAYS.map((d) => [d, Math.max(3, Math.min(21, Math.round(d / 22)))])),
  sleepSmoothed90: ctx.__smoothFor('sleep', 90),
};

// ----------------------------------------------------------------
// golden-synthetic.json Each case carries its own snapshot and calls THROUGH THE
// REAL stats.js, evaluated in a fresh context whose globals are plain properties
// (no data.js lexical consts). Helper functions mirror data.js exactly; any drift
// surfaces in the mock fixtures, which use the real data.js.
const HELPER_SRC = `
function trackerById(id){ return TRACKERS.find(t=>t.id===id); }
function dayOffset(d){ return d; }   // synthetic events carry day offsets directly
function normVal(t, v) {
  if (v == null) return null;
  if (t.type === 'scale')  return (v - t.min) / (t.max - t.min);
  if (t.type === 'number') return (v - t.min) / (t.max - t.min);
  if (t.type === 'yesno')  return v;
  if (t.type === 'options')return v / (t.options.length - 1);
  return null;
}
${AVG_RAW_SRC}
function tagCount(id){ let n=0; for(const k in DAY_TAGS) if(DAY_TAGS[k].includes(id)) n++; return n; }
`;

function makeStatsCtx({ trackers = [], series = {}, dayTags = {}, tags = [], totalDays = 100 }) {
  const c = { Math, Date, Set, Object, console };
  c.window = c;
  vm.createContext(c);
  c.TRACKERS = trackers; c.SERIES = series; c.DAY_TAGS = dayTags; c.TAGS = tags; c.TOTAL_DAYS = totalDays;
  vm.runInContext(HELPER_SRC, c, { filename: 'synthetic-helpers.js' });
  vm.runInContext(src('stats.js'), c, { filename: 'stats.js' });
  return c;
}

// Synthetic series points: date anchored at Sun 2026-01-04 so dow == d % 7 under TZ=UTC.
const SYN_BASE = new Date(2026, 0, 4);
const pt = (d, v) => ({ d, date: new Date(SYN_BASE.getTime() + d * 86400000), v });
const constPts = (d0, d1, v) => { const a = []; for (let d = d0; d <= d1; d++) a.push(pt(d, v)); return a; };
const numTracker = (id) => ({ id, name: id, type: 'number', cadence: 'daily', min: 0, max: 1 }); // normVal = v
const serSynSeries = (seriesObj) =>
  Object.fromEntries(Object.entries(seriesObj).map(([id, arr]) => [id, serSeries(arr)]));

const synthetic = [];
function addCase(name, globals, runCalls) {
  const c = makeStatsCtx(globals);
  synthetic.push({
    name,
    snapshot: {
      totalDays: globals.totalDays ?? 100,
      trackers: globals.trackers,
      series: serSynSeries(globals.series),
      dayTags: globals.dayTags ?? {},
      tags: (globals.tags ?? []).map((t) => t.id),
    },
    calls: runCalls(c),
  });
}

// 1. empty-series — every function null on an empty/missing series.
{
  const t1 = numTracker('t1'), t2 = numTracker('t2');
  addCase('empty-series',
    { trackers: [t1, t2], series: { t1: [] }, tags: [{ id: 'g' }], totalDays: 100 },
    (c) => [
      { fn: 'eventImpact', args: { evDay: 50, t: 't1', W: 42, lag: 0 }, expected: serImpact(c.eventImpact({ id: 'e1', date: 50 }, t1, 42, 0)) },
      { fn: 'pearsonPair', args: { a: 't1', b: 't2' }, expected: serPearson(c.pearsonPair('t1', 't2')) },
      { fn: 'weekdayPattern', args: { t: 't1' }, expected: serWeekday(c.weekdayPattern(t1)) },
      { fn: 'trendPattern', args: { t: 't1' }, expected: serTrend(c.trendPattern(t1)) },
      { fn: 'tagFactor', args: { tag: 'g', t: 't1' }, expected: serTagFactor(c.tagFactor('g', t1)) },
    ]);
}

// 2. all-null-values — gates count LOGGED points, not points.
{
  const t1 = numTracker('t1');
  const series = { t1: Array.from({ length: 60 }, (_, d) => pt(d, null)) };
  const dayTags = Object.fromEntries(Array.from({ length: 30 }, (_, d) => [d, ['g']]));
  addCase('all-null-values',
    { trackers: [t1], series, dayTags, tags: [{ id: 'g' }], totalDays: 100 },
    (c) => [
      { fn: 'eventImpact', args: { evDay: 30, t: 't1', W: 42, lag: 0 }, expected: serImpact(c.eventImpact({ id: 'e1', date: 30 }, t1, 42, 0)) },
      { fn: 'weekdayPattern', args: { t: 't1' }, expected: serWeekday(c.weekdayPattern(t1)) },
      { fn: 'trendPattern', args: { t: 't1' }, expected: serTrend(c.trendPattern(t1)) },
      { fn: 'tagFactor', args: { tag: 'g', t: 't1' }, expected: serTagFactor(c.tagFactor('g', t1)) },
    ]);
}

// 3. event-n-gate — <5 per side null, ≥5 non-null (boundary at exactly 4 vs 5).
{
  const t1 = numTracker('t1');
  const before5 = [pt(45, 0.4), pt(46, 0.5), pt(47, 0.6), pt(48, 0.5), pt(49, 0.4)];
  const after5 = [pt(50, 0.6), pt(51, 0.7), pt(52, 0.8), pt(53, 0.7), pt(54, 0.6)];
  const variants = [
    ['event-n-gate-pass', [...before5, ...after5]],
    ['event-n-gate-failBefore', [...before5.slice(1), ...after5]],
    ['event-n-gate-failAfter', [...before5, ...after5.slice(0, 4)]],
  ];
  for (const [name, pts_] of variants)
    addCase(name, { trackers: [t1], series: { t1: pts_ }, totalDays: 100 },
      (c) => [{ fn: 'eventImpact', args: { evDay: 50, t: 't1', W: 42, lag: 0 }, expected: serImpact(c.eventImpact({ id: 'e1', date: 50 }, t1, 42, 0)) }]);
}

// 4./5. zero-variance — the ||1e-9 guard path, with and without a delta.
// Values 0.5/0.75 are exactly representable, so variance is exactly 0 and the
// guard genuinely fires (0.7 would leave ~1e-32 float residue and skip it).
{
  const t1 = numTracker('t1');
  addCase('zero-variance-both',
    { trackers: [t1], series: { t1: [...constPts(40, 49, 0.5), ...constPts(50, 59, 0.75)] }, totalDays: 100 },
    (c) => [{ fn: 'eventImpact', args: { evDay: 50, t: 't1', W: 42, lag: 0 }, expected: serImpact(c.eventImpact({ id: 'e1', date: 50 }, t1, 42, 0)) }]);
  addCase('zero-variance-zero-delta',
    { trackers: [t1], series: { t1: constPts(40, 59, 0.5) }, totalDays: 100 },
    (c) => [{ fn: 'eventImpact', args: { evDay: 50, t: 't1', W: 42, lag: 0 }, expected: serImpact(c.eventImpact({ id: 'e1', date: 50 }, t1, 42, 0)) }]);
}

// 6. after-window-asymmetry — inclusion boundaries: before [d−W, d−1], after [d+lag, d+lag+W].
{
  const t1 = numTracker('t1');
  const series = { t1: [
    pt(39, 0.9),                                               // excluded (d−W−1)
    pt(40, 0.1), pt(41, 0.2), pt(42, 0.3), pt(43, 0.4), pt(44, 0.5), // before, incl. d−W
    pt(50, 0.5), pt(51, 0.6), pt(58, 0.7), pt(59, 0.8), pt(60, 0.9), // after, incl. d and d+W
    pt(61, 0.1),                                               // excluded (d+lag+W+1)
  ] };
  addCase('after-window-asymmetry', { trackers: [t1], series, totalDays: 100 },
    (c) => [{ fn: 'eventImpact', args: { evDay: 50, t: 't1', W: 10, lag: 0 }, expected: serImpact(c.eventImpact({ id: 'e1', date: 50 }, t1, 10, 0)) }]);
}

// 7. lag-gap — with lag, points in (d, d+lag) belong to NEITHER window.
{
  const t1 = numTracker('t1');
  const series = { t1: Array.from({ length: 51 }, (_, i) => pt(30 + i, ((30 + i) % 10) / 10)) }; // dense 30..80
  addCase('lag-gap', { trackers: [t1], series, totalDays: 100 },
    (c) => [{ fn: 'eventImpact', args: { evDay: 50, t: 't1', W: 10, lag: 14 }, expected: serImpact(c.eventImpact({ id: 'e1', date: 50 }, t1, 10, 14)) }]);
}

// 8. pearson-n-gate — exactly 19 (null) vs 20 (result) overlapping days.
for (const n of [19, 20]) {
  const t1 = numTracker('t1'), t2 = numTracker('t2');
  const series = {
    t1: Array.from({ length: n }, (_, i) => pt(i, i / n)),
    t2: Array.from({ length: n }, (_, i) => pt(i, ((i * 7) % n) / n)),
  };
  addCase(`pearson-n-gate-${n}`, { trackers: [t1, t2], series, totalDays: 100 },
    (c) => [{ fn: 'pearsonPair', args: { a: 't1', b: 't2' }, expected: serPearson(c.pearsonPair('t1', 't2')) }]);
}

// 9. pearson-perfect — r = ±1 through the ||1e-9 and +1e-9 epsilon paths.
{
  const t1 = numTracker('t1'), t2 = numTracker('t2'), t3 = numTracker('t3');
  const series = {
    t1: Array.from({ length: 30 }, (_, i) => pt(i, i / 29)),
    t2: Array.from({ length: 30 }, (_, i) => pt(i, i / 29)),
    t3: Array.from({ length: 30 }, (_, i) => pt(i, 1 - i / 29)),
  };
  addCase('pearson-perfect', { trackers: [t1, t2, t3], series, totalDays: 100 },
    (c) => [
      { fn: 'pearsonPair', args: { a: 't1', b: 't2' }, expected: serPearson(c.pearsonPair('t1', 't2')) },
      { fn: 'pearsonPair', args: { a: 't1', b: 't3' }, expected: serPearson(c.pearsonPair('t1', 't3')) },
    ]);
}

// 10. pearson-constant — one constant series: r = 0, p = 1.
{
  const t1 = numTracker('t1'), t2 = numTracker('t2');
  const series = {
    t1: Array.from({ length: 30 }, (_, i) => pt(i, i / 29)),
    t2: constPts(0, 29, 0.5),
  };
  addCase('pearson-constant', { trackers: [t1, t2], series, totalDays: 100 },
    (c) => [{ fn: 'pearsonPair', args: { a: 't1', b: 't2' }, expected: serPearson(c.pearsonPair('t1', 't2')) }]);
}

// 11. tag-gates — tagCount<10 gate lives in computeTagFactors (NOT tagFactor);
//     per-side gate (≥6) lives in tagFactor.
{
  const t1 = numTracker('t1');
  const series = { t1: Array.from({ length: 30 }, (_, d) => pt(d, (d % 10) / 10)) };
  const tagDays = (n) => Object.fromEntries(Array.from({ length: n }, (_, d) => [d, ['g']]));
  addCase('tag-gates-count9', { trackers: [t1], series, dayTags: tagDays(9), tags: [{ id: 'g' }], totalDays: 100 },
    (c) => [
      { fn: 'computeTagFactors', args: { minConf: 0, cap: 100 }, expected: c.computeTagFactors([t1], { minConf: 0, cap: 100 }).map(serTagFactor) },
      { fn: 'tagFactor', args: { tag: 'g', t: 't1' }, expected: serTagFactor(c.tagFactor('g', t1)) },
    ]);
  addCase('tag-gates-count10', { trackers: [t1], series, dayTags: tagDays(10), tags: [{ id: 'g' }], totalDays: 100 },
    (c) => [
      { fn: 'computeTagFactors', args: { minConf: 0, cap: 100 }, expected: c.computeTagFactors([t1], { minConf: 0, cap: 100 }).map(serTagFactor) },
      { fn: 'computeTagFactors', args: {}, expected: c.computeTagFactors([t1]).map(serTagFactor) },
    ]);
  const series20 = { t1: Array.from({ length: 20 }, (_, d) => pt(d, (d % 10) / 10)) };
  addCase('tag-gates-side5', { trackers: [t1], series: series20, dayTags: tagDays(5), tags: [{ id: 'g' }], totalDays: 100 },
    (c) => [{ fn: 'tagFactor', args: { tag: 'g', t: 't1' }, expected: serTagFactor(c.tagFactor('g', t1)) }]);
  addCase('tag-gates-side6', { trackers: [t1], series: series20, dayTags: tagDays(6), tags: [{ id: 'g' }], totalDays: 100 },
    (c) => [{ fn: 'tagFactor', args: { tag: 'g', t: 't1' }, expected: serTagFactor(c.tagFactor('g', t1)) }]);
}

// 12./13. weekday gates and ties — dow = d % 7 (Sun=0), 4 points per kept weekday.
{
  const t1 = numTracker('t1');
  // weekly points: weekday dow gets points at d = dow + 7k, k = 0..3, constant value v.
  const weekdaySeries = (values /* {dow: v} */, counts = {}) => {
    const arr = [];
    for (let d = 0; d <= 27; d++) {
      const dow = d % 7;
      if (!(dow in values)) continue;
      const cap = counts[dow] ?? 4;
      if (Math.floor(d / 7) < cap) arr.push(pt(d, values[dow]));
    }
    return arr;
  };
  // a) one bucket with exactly 3 samples → that bucket's avg is null, rest proceed.
  addCase('weekday-bucket3',
    { trackers: [t1], series: { t1: weekdaySeries({ 0: 0.5, 1: 0.9, 2: 0.55, 3: 0.6, 4: 0.45, 5: 0.58, 6: 0.62 }, { 1: 3 }) }, totalDays: 100 },
    (c) => [{ fn: 'weekdayPattern', args: { t: 't1' }, expected: serWeekday(c.weekdayPattern(t1)) }]);
  // b) only 4 valid weekdays → null (needs ≥5).
  addCase('weekday-valid4',
    { trackers: [t1], series: { t1: weekdaySeries({ 0: 0.5, 1: 0.9, 2: 0.55, 3: 0.6 }) }, totalDays: 100 },
    (c) => [{ fn: 'weekdayPattern', args: { t: 't1' }, expected: serWeekday(c.weekdayPattern(t1)) }]);
  // c) spread 0.125 (<0.13 → null) vs 0.135 (≥0.13 → result). 0.625−0.5 is exactly 0.125 in binary.
  addCase('weekday-spread-low',
    { trackers: [t1], series: { t1: weekdaySeries({ 0: 0.5, 1: 0.525, 2: 0.55, 3: 0.575, 4: 0.625 }) }, totalDays: 100 },
    (c) => [{ fn: 'weekdayPattern', args: { t: 't1' }, expected: serWeekday(c.weekdayPattern(t1)) }]);
  addCase('weekday-spread-high',
    { trackers: [t1], series: { t1: weekdaySeries({ 0: 0.5, 1: 0.525, 2: 0.55, 3: 0.575, 4: 0.635 }) }, totalDays: 100 },
    (c) => [{ fn: 'weekdayPattern', args: { t: 't1' }, expected: serWeekday(c.weekdayPattern(t1)) }]);
  // d) ties — two weekdays share the exact max (and two the exact min): first index wins.
  addCase('weekday-ties',
    { trackers: [t1], series: { t1: weekdaySeries({ 0: 0.5, 1: 0.9, 2: 0.9, 3: 0.5, 4: 0.7 }) }, totalDays: 100 },
    (c) => [{ fn: 'weekdayPattern', args: { t: 't1' }, expected: serWeekday(c.weekdayPattern(t1)) }]);
}

// 14. trend gates — recent (d > T−30) vs prior (T−60 < d ≤ T−30); ≥8 points each; |Δ| ≥ 0.12.
{
  const t1 = numTracker('t1');
  const T = 100;
  const trendSeries = (recentV, recentN, priorN = 8) => ({
    t1: [
      ...Array.from({ length: priorN }, (_, i) => pt(70 - priorN + 1 + i, 0.5)),   // prior: ends at d=70
      ...Array.from({ length: recentN }, (_, i) => pt(100 - recentN + 1 + i, recentV)), // recent: ends at d=100
    ],
  });
  addCase('trend-pass', { trackers: [t1], series: trendSeries(0.625, 8), totalDays: T },
    (c) => [{ fn: 'trendPattern', args: { t: 't1' }, expected: serTrend(c.trendPattern(t1)) }]);
  addCase('trend-delta-fail', { trackers: [t1], series: trendSeries(0.615, 8), totalDays: T },
    (c) => [{ fn: 'trendPattern', args: { t: 't1' }, expected: serTrend(c.trendPattern(t1)) }]);
  addCase('trend-count-fail', { trackers: [t1], series: trendSeries(0.625, 7), totalDays: T },
    (c) => [{ fn: 'trendPattern', args: { t: 't1' }, expected: serTrend(c.trendPattern(t1)) }]);
}

// 15. ranking-caps — 8 passing impacts with distinct |t|; default cap 6 truncates.
{
  const trackers = [1, 2, 3, 4].map((k) => numTracker(`t${k}`));
  const steps = { t1: [0.08, 0.01], t2: [0.07, 0.02], t3: [0.06, 0.03], t4: [0.05, 0.04] };
  const series = {};
  for (const t of trackers) {
    const [a, b] = steps[t.id];
    series[t.id] = Array.from({ length: 201 }, (_, d) => pt(d, d < 50 ? 0.1 : d < 150 ? 0.1 + a : 0.1 + a + b));
  }
  const events = [{ id: 'e1', date: 50 }, { id: 'e2', date: 150 }];
  addCase('ranking-caps', { trackers, series, totalDays: 200 },
    (c) => [
      { fn: 'computeEventImpacts', args: { events: [{ id: 'e1', day: 50 }, { id: 'e2', day: 150 }] }, expected: c.computeEventImpacts(events, trackers).map(serImpact) },
      { fn: 'computeEventImpacts', args: { events: [{ id: 'e1', day: 50 }, { id: 'e2', day: 150 }], minConf: 0, cap: 100 }, expected: c.computeEventImpacts(events, trackers, { minConf: 0, cap: 100 }).map(serImpact) },
    ]);
}

// 16. conf-floor — one impact at conf ≈79 (excluded by minConf 80), one ≈83 (included).
{
  const mkAlt = (base, d0, d1) => Array.from({ length: d1 - d0 + 1 }, (_, i) => pt(d0 + i, base + (i % 2 === 0 ? 0.1 : -0.1)));
  const t79 = numTracker('t79'), t83 = numTracker('t83');
  const series = {
    t79: [...mkAlt(0.5, 40, 49), ...mkAlt(0.559, 50, 59)],
    t83: [...mkAlt(0.5, 40, 49), ...mkAlt(0.564, 50, 59)],
  };
  const events = [{ id: 'e1', date: 50 }];
  addCase('conf-floor', { trackers: [t79, t83], series, totalDays: 100 },
    (c) => [
      { fn: 'eventImpact', args: { evDay: 50, t: 't79', W: 42, lag: 0 }, expected: serImpact(c.eventImpact(events[0], t79, 42, 0)) },
      { fn: 'eventImpact', args: { evDay: 50, t: 't83', W: 42, lag: 0 }, expected: serImpact(c.eventImpact(events[0], t83, 42, 0)) },
      { fn: 'computeEventImpacts', args: { events: [{ id: 'e1', day: 50 }] }, expected: c.computeEventImpacts(events, [t79, t83]).map(serImpact) },
    ]);
}

// ----------------------------------------------------------------
// golden-primitives.json
const X_LIST = [0, 1e-9, -1e-9, 0.1, -0.1, 0.5, -0.5, 1, -1, 1.644854, -1.644854, 1.96, -1.96, 2.5758, -2.5758, 3, -3, 5, -5, 10, -10];
const P_LIST = [0, 0.004999, 0.005, 0.0051, 0.105, 0.5, 0.995, 1];
const EPS = 1e-12;
const SIG_PS = [0.01 - EPS, 0.01, 0.01 + EPS, 0.05 - EPS, 0.05, 0.05 + EPS, 0.1 - EPS, 0.1, 0.1 + EPS];
const EFF_DS = [0.2 - EPS, 0.2, 0.2 + EPS, 0.5 - EPS, 0.5, 0.5 + EPS, 0.8 - EPS, 0.8, 0.8 + EPS, -0.85];
const MEAN_LISTS = [[], [0.37], [0.37, 0.37], [0.1, 0.2, 0.3, 0.4, 0.5, 0.6, 0.7]];

const callIn = (expr) => vm.runInContext(expr, ctx);
const primitives = {
  erf: X_LIST.map((x) => ({ x, y: callIn(`erf(${x})`) })),
  normalCdf: X_LIST.map((x) => ({ x, y: ctx.normalCdf(x) })),
  twoTailP: X_LIST.map((x) => ({ x, y: ctx.twoTailP(x) })),
  mean: MEAN_LISTS.map((a) => ({ input: a, y: ctx.mean(a) })),
  variance: MEAN_LISTS.map((a) => ({ input: a, y: ctx.variance(a) })),
  conf: P_LIST.map((p) => ({ p, y: ctx.conf(p) })),
  sigLabel: SIG_PS.map((p) => ({ p, y: ctx.sigLabel(p).t })),
  effectLabel: EFF_DS.map((d) => ({ d, y: ctx.effectLabel(d) })),
  smoothingWindow: WIN_DAYS.map((days) => ({ days, y: Math.max(3, Math.min(21, Math.round(days / 22))) })),
};

// ---------------------------------------------------------------- golden-domain.json
const NLP_A02 = [
  'Deadline at the office, totally swamped',
  'barely slept, groggy all day',
  'great run in the park',
  'wine with friends',
  '',
];
const NLP_LEXICON_COVERAGE = [
  'deadline at work today',           // work
  'dinner with friends',              // social
  'quiet solo evening',               // alone
  'long flight this morning',         // travel
  'did chores around the house',      // home
  'insomnia again, restless night',   // poorsleep
  'so exhausted and drained',         // tired
  'shoulder ache and sore back',      // pain
  'caught a cold, slight fever',      // sick
  'overwhelmed by pressure at the office', // stressed (+work)
  'relaxed and peaceful afternoon',   // calm
  'feeling down and blue',            // sad
  'nervous and worried, on edge',     // anxious
  'excited and content',              // happy
  'gym then yoga before lunch',       // exercise
  'two espresso shots',               // caffeine
  'a glass of wine at dinner',        // alcohol (+social via 'dinner')
  'doomscrolled on my phone',         // screen
  'hike in nature, lots of sun',      // outdoors
  "Wired, couldn’t wind down.",       // poorsleep via 'couldn' (mock note)
];
const MOCK_NOTES = ['Steady day.', 'Felt foggy.', 'Good energy.', 'Snappy with people.', 'Calm evening.'];

const domain = {
  eventDays: Object.fromEntries(ctx.EVENTS.map((e) => [e.id, ctx.dayOffset(e.date)])),
  todayDow: ctx.TODAY.getDay(),
  detectTags: [...NLP_A02, ...NLP_LEXICON_COVERAGE, ...MOCK_NOTES].map((text) => ({ text, tags: ctx.detectTags(text) })),
  detectTagsNull: ctx.detectTags(null),
  dueStatus: ctx.TRACKERS.flatMap((t) => [false, true].map((logged) => ({
    t: t.id, logged, result: ctx.dueStatus(t, logged),
  }))),
  cueFor: ['daily', 'weekly', 'whenever', 'morning', 'afternoon', 'evening'].map((c) => ({ cadence: c, cue: ctx.cueFor(c) })),
  normVal: [], // filled below
  valLabel: [],
  tagMeta: ['work', 'soup', 'meditation'].map((id) => ({ id, result: ctx.tagMeta(id) })),
  tagCount: ctx.TAGS.map((t) => ({ tag: t.id, count: ctx.tagCount(t.id) })),
  topTags: [
    { existingNames: [], dismissed: [], result: ctx.topTags([], []) },
    { existingNames: ['Work'], dismissed: [], result: ctx.topTags(['Work'], []) },
    { existingNames: [], dismissed: ['caffeine'], result: ctx.topTags([], ['caffeine']) },
    { existingNames: ctx.TRACKERS.map((t) => t.name), dismissed: [], result: ctx.topTags(ctx.TRACKERS.map((t) => t.name), []) },
  ],
};
const VAL_SAMPLES = {
  impat: [null, 0, 3, 5], thirst: [0, 1, 2], prod: [0, 2],
  sleep: [3, 7.5, 10], head: [0, 1], mood: ['Steady day.'],
};
for (const [id, vals] of Object.entries(VAL_SAMPLES)) {
  const t = ctx.trackerById(id);
  for (const v of vals) {
    domain.normVal.push({ t: id, v, result: ctx.normVal(t, v) });
    domain.valLabel.push({ t: id, v, result: ctx.valLabel(t, v) });
  }
}

// ---------------------------------------------------------------- write
fs.mkdirSync(OUT, { recursive: true });
const files = {
  'snapshot-mock.json': snapshot,
  'golden-mock.json': goldenMock,
  'golden-synthetic.json': { cases: synthetic },
  'golden-primitives.json': primitives,
  'golden-domain.json': domain,
};
for (const [name, obj] of Object.entries(files)) {
  fs.writeFileSync(path.join(OUT, name), encode(obj) + '\n');
}
console.log(`OK: wrote ${Object.keys(files).length} fixture files to ${OUT}`);
console.log(`    TOTAL_DAYS=${ctx.TOTAL_DAYS} pearson(sleep,impat).r=${chk.r} n=${chk.n}`);
console.log(`    synthetic cases: ${synthetic.length}`);
