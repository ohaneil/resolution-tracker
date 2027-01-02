// Goals, quests, XP, ranks and backups. No browser APIs, so the same file runs in the tests.
// The rules and the data shape match ResolveKit exactly: a backup from the Mac app opens here and the other way round.
// Days are 'YYYY-MM-DD' text, which sorts correctly. Moments are seconds since 1970.

// ---------- Days
const ms = d => Date.UTC(+d.slice(0, 4), +d.slice(5, 7) - 1, +d.slice(8, 10));
export const addDays = (d, n) => new Date(ms(d) + n * 864e5).toISOString().slice(0, 10);
export const daysBetween = (a, b) => Math.round((ms(b) - ms(a)) / 864e5);
/** 1 is Sunday, 7 is Saturday. */
export const weekday = d => new Date(ms(d)).getUTCDay() + 1;
export const weekStart = d => addDays(d, -((weekday(d) + 5) % 7));
export const weekOf = d => Array.from({ length: 7 }, (_, i) => addDays(weekStart(d), i));
export const daysInMonth = d => new Date(Date.UTC(+d.slice(0, 4), +d.slice(5, 7), 0)).getUTCDate();
export const isDay = d => typeof d === 'string' && /^\d{4}-\d\d-\d\d$/.test(d) && !Number.isNaN(ms(d)) && new Date(ms(d)).toISOString().slice(0, 10) === d;
export const dayOf = date => `${String(date.getFullYear()).padStart(4, '0')}-${String(date.getMonth() + 1).padStart(2, '0')}-${String(date.getDate()).padStart(2, '0')}`;
export const moment = (d, minute = 0) => new Date(+d.slice(0, 4), +d.slice(5, 7) - 1, +d.slice(8, 10), 0, minute).getTime() / 1000;

// ---------- Repeats: 'daily', 'weekly:2,4', 'monthly:31'
export function parseRepeat(code) {
  if (code === 'daily') return { type: 'daily' };
  let m = /^weekly:([1-7](?:,[1-7])*)$/.exec(code); if (m) return { type: 'weekly', days: [...new Set(m[1].split(',').map(Number))] };
  m = /^monthly:(\d{1,2})$/.exec(code); if (m && +m[1] >= 1 && +m[1] <= 31) return { type: 'monthly', day: +m[1] };
  return null;
}
export const occurs = (r, d) => r.type === 'daily' || (r.type === 'weekly' ? r.days.includes(weekday(d)) : +d.slice(8) === Math.min(r.day, daysInMonth(d)));
function repeatDays(r, from, through) { const out = []; for (let d = from; d <= through; d = addDays(d, 1)) if (occurs(r, d)) out.push(d); return out; }
export const occurrenceID = (quest, day) => `${quest}|${day}`;

// ---------- Ranks
export const TIERS = ['Bronze', 'Silver', 'Gold', 'Platinum', 'Diamond', 'Elite', 'Champion', 'Legend'];
export const TIER_STARTS = [0, 1500, 4500, 9000, 16000, 26000, 40000, 60000];
export const THRESHOLDS = TIER_STARTS.slice(0, -1).flatMap((l, i) => { const s = TIER_STARTS[i + 1] - l; return [l, l + Math.ceil(s / 3), l + Math.ceil(2 * s / 3)]; }).concat(60000);
export const rankName = i => i === 21 ? 'Legend' : `${TIERS[Math.floor(i / 3)]} ${'I'.repeat(i % 3 + 1)}`;
export function standing(raw) {
  const xp = Math.max(0, raw), index = THRESHOLDS.findLastIndex(t => t <= xp), next = THRESHOLDS[index + 1];
  return next === undefined ? { xp, index, next: null, progress: 1 } : { xp, index, next, progress: (xp - THRESHOLDS[index]) / (next - THRESHOLDS[index]) };
}

// ---------- XP ledger. Each subject is a chain: award 0, reversal 0, award 1… so a repeat can never make a second award.
export const XP = { routine: 20, standard: 30, major: 50, dailyPriorities: 50, weeklyTarget: 150, weeklyReflection: 50, milestone: 500, goal: 2000 };
export const REWARD_VERSION = 1;
export const ledgerKey = (subject, cycle, rev) => `${subject}#${rev ? 'reverse' : 'award'}${cycle}`;
const reversedSet = lines => new Set(lines.filter(l => l.isReversal).map(l => ledgerKey(l.subject, l.cycle, false)));
export function balance(lines) { const gone = reversedSet(lines); return lines.reduce((n, l) => l.isReversal || gone.has(l.key) ? n : n + l.delta, 0); }
export const isAwarded = chain => { const gone = reversedSet(chain); return chain.some(l => !l.isReversal && !gone.has(l.key)); };
const before = (a, b) => { for (let i = 0; i < a.length; i++) { if (a[i] < b[i]) return -1; if (a[i] > b[i]) return 1; } return 0; };
export const by = f => (a, b) => before(f(a), f(b));

export class ResolveError extends Error {}
const fail = m => { throw new ResolveError(m); };
const newID = () => crypto.randomUUID().toUpperCase();

export function emptyState(now) {
  return { format: 'resolve-backup', version: 2, exportedAt: now, profile: { ownerID: newID(), restWeekdays: [], quietStart: 1320, quietEnd: 420, onboarded: false, createdAt: now, updatedAt: 0 },
    categories: [], goals: [], milestones: [], quests: [], occurrences: [], ledger: [], ranks: [], restDays: [], targets: [], reflections: [], reminders: [], tombstones: [], metricPoints: [] };
}
/** Brings saved data from an earlier version up to date. Version 2 added the history of each goal's number. */
export const upgrade = s => { s.metricPoints ??= []; s.version = 2; return s; };

/** Every change goes through here, so each rule about XP lives in one place. */
export class Store {
  /** `persist` saves the new state. If it fails, nothing changes. */
  constructor(state, { now = () => Date.now() / 1000, today = null, persist = async () => {} } = {}) { this.s = upgrade(state); this.now = now; this._today = today; this.persist = persist; this.rankUp = null; this.queue = Promise.resolve(); }
  get today() { return this._today ? this._today() : dayOf(new Date(this.now() * 1000)); }
  get standing() { return standing(balance(this.s.ledger)); }

  /** Runs a change as a unit: all of it is saved, or none of it is. Changes run one at a time. */
  change(body) {
    const run = this.queue.then(async () => {
      const old = this.s, up = this.rankUp; this.s = structuredClone(old);
      try { const r = body(); await this.persist(this.s); return r; } catch (e) { this.s = old; this.rankUp = up; throw e; }
    });
    this.queue = run.catch(() => {}); return run;
  }

  #award(subject, kind, title, day) {
    const chain = this.s.ledger.filter(l => l.subject === subject); if (isAwarded(chain)) return;
    const past = chain.filter(l => !l.isReversal).sort((a, b) => a.cycle - b.cycle), first = past[0], cycle = (past.at(-1)?.cycle ?? -1) + 1;
    this.#line({ key: ledgerKey(subject, cycle, false), subject, kind: first?.kind ?? kind, cycle, isReversal: false, delta: first?.delta ?? XP[kind], title, day, createdAt: this.now(), rewardVersion: first?.rewardVersion ?? REWARD_VERSION });
  }
  #revoke(subject) {
    const chain = this.s.ledger.filter(l => l.subject === subject), gone = reversedSet(chain), a = chain.find(l => !l.isReversal && !gone.has(l.key)); if (!a) return;
    this.#line({ ...a, key: ledgerKey(subject, a.cycle, true), isReversal: true, delta: -a.delta, createdAt: this.now() });
  }
  #line(l) { this.s.ledger.push(l); this.#recordRanks(l.key); }
  /** Keeps the first date each rank was reached. An undo marks a record as corrected and never deletes it. */
  #recordRanks(trigger) {
    const current = this.standing.index;
    for (let i = 1; i <= current; i++) { const r = this.s.ranks.find(r => r.index === i); if (r) r.corrected = false; else { this.s.ranks.push({ index: i, reachedAt: this.now(), trigger, corrected: false }); this.rankUp = i; } }
    for (const r of this.s.ranks) if (r.index > current) r.corrected = true;
  }

  #find(list, id) { return this.s[list].find(x => x.id === id) ?? fail('That item no longer exists.'); }
  #title(t) { return t.trim() || fail('Add a title first.'); }
  static daysFor(q, from, through) {
    if (!q.recurrence) return q.start >= from && q.start <= through ? [q.start] : [];
    return repeatDays(parseRepeat(q.recurrence), from > q.start ? from : q.start, q.end && q.end < through ? q.end : through);
  }
  /** Scheduled days that don't exist yet. They carry the quest's creation time, so a real edit on another device always wins. */
  #missing(from, through) {
    const have = new Set(this.s.occurrences.map(o => o.id));
    return this.s.quests.filter(q => !q.archivedAt).flatMap(q => Store.daysFor(q, from, through).filter(d => !have.has(occurrenceID(q.id, d))).map(d => ({ id: occurrenceID(q.id, d), questID: q.id, original: d, scheduled: d, status: 'pending', isPriority: q.isPriority, updatedAt: q.createdAt })));
  }
  async generate(from, through) { if (this.#missing(from, through).length) await this.change(() => { this.s.occurrences.push(...this.#missing(from, through)); }); }

  complete(id) { return this.change(() => {
    const o = this.#find('occurrences', id), q = this.#find('quests', o.questID); if (o.status === 'completed') return;
    if (o.scheduled > this.today) fail('This is planned for a later day. Move it to today to complete it.');
    o.status = 'completed'; o.completedAt = o.updatedAt = this.now(); this.#award(`quest:${o.id}`, q.difficulty, q.title, o.scheduled); this.#settle(o.scheduled);
  }); }
  undo(id) { return this.change(() => {
    const o = this.#find('occurrences', id); if (o.status === 'pending') return;
    o.status = 'pending'; delete o.completedAt; o.updatedAt = this.now(); this.#revoke(`quest:${o.id}`); this.#settle(o.scheduled, true);
  }); }
  skip(id) { return this.change(() => { const o = this.#find('occurrences', id); if (o.status !== 'pending') return; o.status = 'skipped'; o.updatedAt = this.now(); this.#settle(o.scheduled); }); }
  reschedule(id, day) { return this.change(() => {
    const o = this.#find('occurrences', id), old = o.scheduled; if (o.status === 'completed' || old === day) return;
    o.scheduled = day; o.status = 'pending'; o.updatedAt = this.now(); this.#settle(old); this.#settle(day);
  }); }
  setPriority(id, on) { return this.change(() => { const o = this.#find('occurrences', id); if (o.isPriority !== on) { o.isPriority = on; o.updatedAt = this.now(); } }); }

  /** Grants the daily bonus and weekly target. Only an undo takes one back: planning more work never costs a bonus. */
  #settle(day, undoing = false) {
    const plan = this.s.occurrences.filter(o => o.scheduled === day && o.isPriority && o.status !== 'skipped');
    if (plan.length && plan.every(o => o.status === 'completed')) this.#award(`daily:${day}`, 'dailyPriorities', 'All priorities done', day); else if (undoing) this.#revoke(`daily:${day}`);
    this.#settleWeek(day, undoing);
  }
  #settleWeek(day, undoing = false) {
    const t = this.weeklyTarget(day); if (!t) return; const w = weekStart(day);
    if (this.completedCount(day) >= t.quests) this.#award(`week-target:${w}`, 'weeklyTarget', 'Weekly target reached', w); else if (undoing) this.#revoke(`week-target:${w}`);
  }
  completedCount(day) { const lo = weekStart(day), hi = addDays(lo, 6); return this.s.occurrences.filter(o => o.status === 'completed' && o.scheduled >= lo && o.scheduled <= hi).length; }
  weeklyTarget(day) { const w = weekStart(day); return this.s.targets.find(t => t.week === w); }
  setWeeklyTarget(n, day) { return this.change(() => { if (!(n >= 3)) fail('A weekly target needs at least 3 quests.'); const t = this.weeklyTarget(day); if (t) { t.quests = n; t.updatedAt = this.now(); } else this.s.targets.push({ week: weekStart(day), quests: n, updatedAt: this.now() }); this.#settleWeek(day); }); }

  isRest(day) { return this.s.restDays.find(r => r.day === day)?.isRest ?? this.s.profile.restWeekdays.includes(weekday(day)); }
  setRest(day, on) { return this.change(() => { const r = this.s.restDays.find(r => r.day === day); if (r) { r.isRest = on; r.updatedAt = this.now(); } else this.s.restDays.push({ day, isRest: on, updatedAt: this.now() }); }); }
  /** Leaves the settings' edit time alone, so a new device never overrides choices made on another. */
  finishOnboarding() { return this.change(() => { this.s.profile.onboarded = true; }); }
  updateProfile(p) { return this.change(() => { Object.assign(this.s.profile, p, { updatedAt: this.now() }); }); }

  /** d: title notes difficulty start end recurrence startMinute durationMinutes isPriority categoryID goalID milestoneID */
  saveQuest(d, id) { return this.change(() => {
    const title = this.#title(d.title), t = this.now(); if (!isDay(d.start)) fail('Choose a date.'); if (d.recurrence && d.end && d.end < d.start) fail('The end date has to be on or after the start date.');
    const q = id ? this.#find('quests', id) : { id: newID(), createdAt: t }, old = [q.start, q.recurrence, q.end].join();
    if (!id) this.s.quests.push(q);
    Object.assign(q, { title, notes: d.notes ?? '', difficulty: d.difficulty, recurrence: d.recurrence || undefined, start: d.start, end: d.recurrence ? d.end || undefined : undefined, startMinute: d.startMinute ?? undefined,
      durationMinutes: d.startMinute == null ? undefined : d.durationMinutes ?? undefined, isPriority: !!d.isPriority, categoryID: d.categoryID || undefined, goalID: d.goalID || undefined, milestoneID: d.goalID ? d.milestoneID || undefined : undefined, updatedAt: t });
    if (!id) { if (!q.recurrence) this.s.occurrences.push({ id: occurrenceID(q.id, q.start), questID: q.id, original: q.start, scheduled: q.start, status: 'pending', isPriority: q.isPriority, updatedAt: t }); return q.id; }
    const mine = this.s.occurrences.filter(o => o.questID === id);
    if (old !== [q.start, q.recurrence, q.end].join()) {
      // The schedule changed: unfinished plans follow the new one, history stays put.
      const one = !q.recurrence && !old.split(',')[1] && mine.find(o => o.status !== 'completed');
      if (one) { one.scheduled = q.start; one.status = 'pending'; one.updatedAt = t; q.start = one.original; }   // keeps the occurrence's identity
      else { const drop = new Set(mine.filter(o => o.status === 'pending' && o.scheduled >= this.today && !Store.daysFor(q, o.original, o.original).length).map(o => o.id)); this.s.occurrences = this.s.occurrences.filter(o => !drop.has(o.id)); }
    }
    for (const o of this.s.occurrences) if (o.questID === id && o.status === 'pending' && o.scheduled >= this.today) { o.isPriority = q.isPriority; o.updatedAt = t; }
    return id;
  }); }
  /** Stops a quest and clears what was still planned. Completed history and XP stay. */
  archiveQuest(id) { return this.change(() => { const q = this.#find('quests', id); q.archivedAt = q.updatedAt = this.now(); this.s.occurrences = this.s.occurrences.filter(o => o.questID !== id || o.status !== 'pending'); }); }

  /** d: title notes unit categoryID metricStart metricCurrent metricTarget start target isMajor */
  saveGoal(d, id) { return this.change(() => {
    const title = this.#title(d.title), t = this.now(), m = d.metricTarget ?? undefined; if (!isDay(d.start)) fail('Choose a start date.');
    if (d.target && d.target < d.start) fail('The end date has to be on or after the start date.'); if (m !== undefined && m === (d.metricStart ?? 0)) fail('Start and target need to be different numbers.');
    const g = id ? this.#find('goals', id) : { id: newID(), status: 'active', createdAt: t }; if (!id) this.s.goals.push(g);
    Object.assign(g, { title, notes: d.notes ?? '', unit: d.unit ?? '', categoryID: d.categoryID || undefined, metricTarget: m, metricStart: m === undefined ? undefined : d.metricStart ?? 0, metricCurrent: m === undefined ? undefined : d.metricCurrent ?? d.metricStart ?? 0, start: d.start, target: d.target || undefined, isMajor: !!d.isMajor, updatedAt: t });
    if (m !== undefined) this.#logMetric(g);
    return g.id;
  }); }
  /** Keeps one value a day, so a goal can show how its number has moved. */
  #logMetric(g) { const day = this.today, id = `${g.id}|${day}`, p = this.s.metricPoints.find(p => p.id === id); if (p) { p.value = g.metricCurrent; p.updatedAt = this.now(); } else this.s.metricPoints.push({ id, goalID: g.id, day, value: g.metricCurrent, updatedAt: this.now() }); }
  setMetric(id, v) { return this.change(() => { if (!Number.isFinite(v)) fail('Enter a number, like 3.7.'); const g = this.#find('goals', id); if (g.metricTarget !== undefined) { g.metricCurrent = v; g.updatedAt = this.now(); this.#logMetric(g); } }); }
  setGoalCompleted(id, on) { return this.change(() => {
    const g = this.#find('goals', id), t = this.now(); g.status = on ? 'completed' : 'active'; if (on) g.completedAt ??= t; else delete g.completedAt; g.updatedAt = t;
    if (!on) this.#revoke(`goal:${id}`); else if (g.isMajor) this.#award(`goal:${id}`, 'goal', g.title, this.today);
  }); }
  setGoalArchived(id, on) { return this.change(() => { const g = this.#find('goals', id); g.status = on ? 'archived' : g.completedAt ? 'completed' : 'active'; g.updatedAt = this.now(); }); }
  saveMilestone(goalID, d, id) { return this.change(() => {
    const title = this.#title(d.title), t = this.now(); this.#find('goals', goalID);
    const m = id ? this.#find('milestones', id) : { id: newID(), goalID, order: this.s.milestones.filter(m => m.goalID === goalID).length, createdAt: t }; if (!id) this.s.milestones.push(m);
    Object.assign(m, { title, criteria: d.criteria ?? '', target: d.target || undefined, earnsXP: !!d.earnsXP, updatedAt: t }); return m.id;
  }); }
  setMilestoneCompleted(id, on) { return this.change(() => {
    const m = this.#find('milestones', id), t = this.now(); if (on) m.completedAt ??= t; else delete m.completedAt; m.updatedAt = t;
    if (!on) this.#revoke(`milestone:${id}`); else if (m.earnsXP) this.#award(`milestone:${id}`, 'milestone', m.title, this.today);
  }); }
  /** Deleting a finished milestone keeps its XP: the work happened. */
  deleteMilestone(id) { return this.change(() => { this.#find('milestones', id); this.s.milestones = this.s.milestones.filter(m => m.id !== id); this.s.tombstones.push({ id, deletedAt: this.now() }); }); }
  saveCategory(name, color, id) { return this.change(() => {
    name = this.#title(name); const t = this.now(); if (id) { Object.assign(this.#find('categories', id), { name, color, updatedAt: t }); return id; }
    const c = { id: newID(), name, color, order: this.s.categories.length, updatedAt: t }; this.s.categories.push(c); return c.id;
  }); }
  archiveCategory(id) { return this.change(() => { const c = this.#find('categories', id); c.archivedAt = c.updatedAt = this.now(); }); }
  reflection(day, weekly) { const id = reflectionID(day, weekly); return this.s.reflections.find(r => r.id === id); }
  saveReflection(day, weekly, d) { return this.change(() => {
    const t = this.now(); let r = this.reflection(day, weekly); if (!r) { r = { id: reflectionID(day, weekly), isWeekly: weekly, day: weekly ? weekStart(day) : day }; this.s.reflections.push(r); }
    Object.assign(r, { wentWell: d.wentWell, obstacles: d.obstacles, next: d.next, updatedAt: t });
    if (weekly && (d.wentWell + d.obstacles + d.next).trim()) this.#award(`week-reflection:${weekStart(day)}`, 'weeklyReflection', 'Weekly reflection', weekStart(day));
  }); }

  // ---------- Reading
  categories() { return this.s.categories.filter(c => !c.archivedAt).sort(by(c => [c.order, c.name])); }
  items(test) {
    const map = l => new Map(this.s[l].map(x => [x.id, x])), quests = map('quests'), cats = map('categories'), goals = map('goals'), stones = map('milestones');
    return this.s.occurrences.filter(test).flatMap(o => { const q = quests.get(o.questID); if (!q) return []; const g = goals.get(q.goalID), c = cats.get(q.categoryID ?? g?.categoryID);
      return [{ id: o.id, questID: q.id, title: q.title, notes: q.notes, category: c?.name, color: c?.color ?? 'gray', goal: g?.title, milestone: stones.get(q.milestoneID)?.title, difficulty: q.difficulty, xp: XP[q.difficulty], day: o.scheduled, original: o.original,
        minute: q.startMinute, duration: q.durationMinutes, recurrence: q.recurrence, isPriority: o.isPriority, status: o.status, done: o.status === 'completed' }]; })
      .sort(by(q => [q.day, q.minute ?? 1440, q.isPriority ? 0 : 1, q.title, q.id]));
  }
  between(a, b) { return this.items(o => o.scheduled >= a && o.scheduled <= b); }
  item(id) { return this.items(o => o.id === id)[0]; }
  /** Unfinished one-time quests from earlier days. Missed routines are simply past. */
  carriedOver() { return this.items(o => o.scheduled < this.today && o.status === 'pending').filter(q => !q.recurrence); }
  history(questID) { return this.items(o => o.questID === questID && o.status !== 'pending').reverse(); }
  goals() {
    const cats = new Map(this.s.categories.map(c => [c.id, c]));
    return [...this.s.goals].sort(by(g => [g.target ?? '9999', g.createdAt])).map(g => { const stones = this.s.milestones.filter(m => m.goalID === g.id).sort(by(m => [m.order, m.createdAt])), c = cats.get(g.categoryID), done = stones.filter(m => m.completedAt).length;
      const metric = g.metricTarget !== undefined && g.metricStart !== undefined && g.metricTarget !== g.metricStart;
      return { ...g, category: c?.name, color: c?.color ?? 'gray', milestones: stones, metric, done, fraction: metric ? Math.min(1, Math.max(0, ((g.metricCurrent ?? g.metricStart) - g.metricStart) / (g.metricTarget - g.metricStart))) : stones.length ? done / stones.length : null }; });
  }
  /** A goal's number over time: where it started, each day it changed, and where it is today. */
  metricHistory(g) {
    const rows = this.s.metricPoints.filter(p => p.goalID === g.id && p.day > g.start && p.day <= this.today).sort(by(p => [p.day])).map(p => ({ day: p.day, value: p.value }));
    if (g.start < this.today && rows.at(-1)?.day !== this.today) rows.push({ day: this.today, value: g.metricCurrent });
    return [{ day: g.start, value: g.start < this.today ? g.metricStart : g.metricCurrent }, ...rows];
  }
  /** Quests finished for a goal in each of the last n weeks. */
  goalWork(goalID, n) { const ids = new Set(this.s.quests.filter(q => q.goalID === goalID).map(q => q.id)), first = addDays(weekStart(this.today), -7 * (n - 1)), out = Array(n).fill(0); for (const o of this.s.occurrences) if (o.status === 'completed' && o.scheduled >= first && o.scheduled <= this.today && ids.has(o.questID)) out[Math.floor(daysBetween(first, o.scheduled) / 7)]++; return out; }
  #earned() { const gone = reversedSet(this.s.ledger); return this.s.ledger.filter(l => !l.isReversal && !gone.has(l.key)); }
  weeklyXP(n) { const first = addDays(weekStart(this.today), -7 * (n - 1)), out = Array(n).fill(0); for (const l of this.#earned()) if (l.day >= first && l.day <= this.today) out[Math.floor(daysBetween(first, l.day) / 7)] += l.delta; return out; }
  /** Weeks to the next tier at the pace of the last four weeks. Null without two weeks of history or any recent XP. */
  forecast() {
    const s = this.standing, tier = Math.floor(s.index / 3) + 1, lines = this.#earned(); if (tier > 7 || !lines.length) return null;
    const first = lines.reduce((a, l) => l.day < a ? l.day : a, this.today), age = daysBetween(first, this.today) + 1; if (age < 14) return null;
    const span = Math.min(28, age), from = addDays(this.today, 1 - span), xp = lines.reduce((a, l) => l.day >= from && l.day <= this.today ? a + l.delta : a, 0); if (xp <= 0) return null;
    return { tier, weeks: Math.max(1, Math.ceil((TIER_STARTS[tier] - s.xp) / (xp / span * 7))) };
  }
  /** All XP, grouped by the part of life it came from. */
  xpSources() {
    const map = l => new Map(this.s[l].map(x => [x.id, x])), q = map('quests'), g = map('goals'), m = map('milestones'), c = map('categories'), out = new Map();
    for (const l of this.#earned()) { const [kind, id] = l.subject.split(/:(.*)/s), key = id?.split('|')[0], quest = kind === 'quest' ? q.get(key) : null, goal = g.get(kind === 'goal' ? key : kind === 'milestone' ? m.get(key)?.goalID : quest?.goalID), cat = c.get(quest?.categoryID ?? goal?.categoryID);
      const bonus = !['quest', 'goal', 'milestone'].includes(kind), name = bonus ? 'Bonuses' : cat?.name ?? 'No category', x = out.get(name) ?? { name, color: bonus ? 'rank' : cat?.color ?? 'gray', xp: 0 }; x.xp += l.delta; out.set(name, x); }
    return [...out.values()].sort(by(x => [-x.xp, x.name]));
  }
  /** The last seven days of each routine: done, skipped, missed or not planned. */
  routineWeek() {
    const days = Array.from({ length: 7 }, (_, i) => addDays(this.today, i - 6)), rows = new Map();
    for (const q of this.between(days[0], this.today)) if (q.recurrence) { const r = rows.get(q.questID) ?? { title: q.title, days: Array(7).fill('none') }; r.days[days.indexOf(q.day)] = q.status === 'pending' ? (q.day === this.today ? 'open' : 'missed') : q.status === 'completed' ? 'done' : 'skipped'; rows.set(q.questID, r); }
    return { days, rows: [...rows.values()] };
  }
  recentLedger() { return [...this.s.ledger].sort(by(l => [l.createdAt, l.key])).reverse(); }
  rankHistory() { return [...this.s.ranks].sort((a, b) => b.index - a.index); }
  /** Skipped quests, rest days and today's unfinished quests don't count as missed. */
  weekStats(n) {
    const first = addDays(weekStart(this.today), -7 * (n - 1)), rows = this.between(first, this.today);
    return Array.from({ length: n }, (_, i) => { const week = addDays(first, 7 * i), end = addDays(week, 6), mine = rows.filter(q => q.day >= week && q.day <= end), completed = mine.filter(q => q.done).length;
      return { week, completed, eligible: completed + mine.filter(q => q.status === 'pending' && q.day < this.today && !this.isRest(q.day)).length }; });
  }
  categoryStats(from) { const m = new Map(); for (const q of this.between(from, this.today)) if (q.done) { const k = q.category ?? 'No category', x = m.get(k) ?? { name: k, color: q.color, completed: 0 }; x.completed++; m.set(k, x); } return [...m.values()].sort(by(c => [-c.completed, c.name])); }

  // ---------- Backups
  backup() { return encode({ ...this.s, exportedAt: this.now() }); }
  restore(text, mode) { const incoming = decode(text); return this.change(() => { const r = mode === 'merge' ? merge(this.s, incoming) : incoming; validate(r); this.s = r; const last = r.ledger.at(-1); if (last) this.#recordRanks(last.key); this.rankUp = null; }); }
}
export const reflectionID = (day, weekly) => weekly ? `weekly:${weekStart(day)}` : `daily:${day}`;

export const encode = b => JSON.stringify(b, (_, v) => v === null ? undefined : v, 1);
const NOTHING = ' Nothing was changed.';
const str = v => typeof v === 'string', num = v => typeof v === 'number' && Number.isFinite(v), int = v => Number.isInteger(v), bool = v => typeof v === 'boolean', uuid = v => str(v) && /^[0-9A-Fa-f]{8}(-[0-9A-Fa-f]{4}){3}-[0-9A-Fa-f]{12}$/.test(v), one = (...a) => v => a.includes(v), ints = v => Array.isArray(v) && v.every(int), opt = f => v => v === undefined || f(v), minute = v => int(v) && v >= 0 && v < 1440;
const SHAPE = {
  profile: { ownerID: uuid, restWeekdays: ints, quietStart: int, quietEnd: int, onboarded: bool, createdAt: num, updatedAt: num },
  categories: { id: uuid, name: str, color: str, order: int, archivedAt: opt(num), updatedAt: num },
  goals: { id: uuid, categoryID: opt(uuid), title: str, notes: str, unit: str, metricStart: opt(num), metricCurrent: opt(num), metricTarget: opt(num), start: isDay, target: opt(isDay), isMajor: bool, status: one('active', 'completed', 'archived'), completedAt: opt(num), createdAt: num, updatedAt: num },
  milestones: { id: uuid, goalID: uuid, title: str, criteria: str, target: opt(isDay), earnsXP: bool, order: int, completedAt: opt(num), createdAt: num, updatedAt: num },
  quests: { id: uuid, goalID: opt(uuid), milestoneID: opt(uuid), categoryID: opt(uuid), title: str, notes: str, difficulty: one('routine', 'standard', 'major'), recurrence: opt(c => str(c) && !!parseRepeat(c)), start: isDay, end: opt(isDay), startMinute: opt(minute), durationMinutes: opt(int), isPriority: bool, archivedAt: opt(num), createdAt: num, updatedAt: num },
  occurrences: { id: str, questID: uuid, original: isDay, scheduled: isDay, status: one('pending', 'completed', 'skipped'), isPriority: bool, completedAt: opt(num), updatedAt: num },
  ledger: { key: str, subject: str, kind: k => str(k) && Object.hasOwn(XP, k), cycle: v => int(v) && v >= 0, isReversal: bool, delta: int, title: str, day: isDay, createdAt: num, rewardVersion: int },
  ranks: { index: v => int(v) && v >= 0 && v <= 21, reachedAt: num, trigger: str, corrected: bool },
  restDays: { day: isDay, isRest: bool, updatedAt: num }, targets: { week: isDay, quests: int, updatedAt: num },
  reflections: { id: str, isWeekly: bool, day: isDay, wentWell: str, obstacles: str, next: str, updatedAt: num },
  reminders: { id: uuid, title: str, body: str, minute, weekdays: ints, monthDay: opt(int), enabled: bool, updatedAt: num }, tombstones: { id: str, deletedAt: num }, metricPoints: { id: str, goalID: uuid, day: isDay, value: num, updatedAt: num },
};
const KEY = { ledger: 'key', ranks: 'index', restDays: 'day', targets: 'week' };
const LISTS = Object.keys(SHAPE).filter(k => k !== 'profile');

/** Reads and fully checks a file before anything touches saved data. */
export function decode(text) {
  let b; try { b = JSON.parse(text, (_, v) => v === null ? undefined : v); } catch { b = null; }
  if (b?.format !== 'resolve-backup' || !int(b.version)) fail("This file isn't a Resolve backup." + NOTHING);
  if (b.version > 2) fail(`This backup was made by a newer version of Resolve (format ${b.version}). Update the app, then try again.` + NOTHING);
  upgrade(b); validate(b); b.profile ??= emptyState(b.exportedAt).profile; return b;
}
export function validate(b) {
  const bad = why => fail(`This backup is damaged: ${why}.` + NOTHING);
  const check = (row, shape, name) => { if (typeof row !== 'object' || !row || !Object.entries(shape).every(([k, f]) => f(row[k]))) bad(`some ${name} can't be read`); };
  if (!num(b.exportedAt)) bad('the date is missing'); if (b.profile !== undefined) check(b.profile, SHAPE.profile, 'settings');
  for (const l of LISTS) { if (!Array.isArray(b[l])) bad(`${l} are missing`); const seen = new Set(); for (const r of b[l]) { check(r, SHAPE[l], l); const k = r[KEY[l] ?? 'id']; if (seen.has(k)) bad(`duplicate ${l}`); seen.add(k); } }
  const quests = new Set(b.quests.map(q => q.id));
  for (const o of b.occurrences) if (!quests.has(o.questID) || o.id !== occurrenceID(o.questID, o.original)) bad('a quest date has no quest');
  for (const l of b.ledger) if (l.key !== ledgerKey(l.subject, l.cycle, l.isReversal) || (l.isReversal ? l.delta > 0 : l.delta < 0)) bad("an XP entry doesn't add up");
}
const sorted = o => JSON.stringify(Object.fromEntries(Object.entries(o).sort(([a], [b]) => a < b ? -1 : 1)));
/** Combines two sets of data. Newest edit wins, XP is joined by key, and the result is the same whichever device does it. */
export function merge(a, b) {
  const newest = (l, date = 'updatedAt') => { const m = new Map(); for (const r of [...a[l], ...b[l]]) { const k = r[KEY[l] ?? 'id'], p = m.get(k); if (!p || r[date] > p[date] || (r[date] === p[date] && sorted(r) > sorted(p))) m.set(k, r); } return structuredClone([...m.values()]).sort(by(r => [r[KEY[l] ?? 'id']])); };
  const m = { format: 'resolve-backup', version: 2, exportedAt: Math.max(a.exportedAt, b.exportedAt) };
  m.profile = structuredClone(a.profile.updatedAt >= b.profile.updatedAt ? a.profile : b.profile); m.profile.onboarded = a.profile.onboarded || b.profile.onboarded;
  m.tombstones = newest('tombstones', 'deletedAt'); const dead = new Map(m.tombstones.map(t => [t.id, t.deletedAt])), alive = r => !(dead.get(r.id) >= r.updatedAt);
  for (const l of ['categories', 'goals', 'milestones', 'quests', 'restDays', 'targets', 'reflections', 'reminders', 'metricPoints']) m[l] = newest(l);
  m.milestones = m.milestones.filter(alive); m.reminders = m.reminders.filter(alive);
  const lines = new Map(); for (const l of [...a.ledger, ...b.ledger]) { const p = lines.get(l.key); if (!p || by(x => [x.createdAt, x.delta, x.title])(l, p) < 0) lines.set(l.key, l); }
  m.ledger = structuredClone([...lines.values()]).sort(by(l => [l.createdAt, l.key]));
  // The ledger decides what counts as done, so XP and check marks can never disagree.
  const chains = Map.groupBy(m.ledger, l => l.subject), archived = new Set(m.quests.filter(q => q.archivedAt).map(q => q.id));
  m.occurrences = newest('occurrences').filter(o => { const chain = chains.get(`quest:${o.id}`) ?? [];
    if (isAwarded(chain)) { o.status = 'completed'; o.completedAt ??= chain.at(-1).createdAt; } else if (o.status === 'completed') { o.status = 'pending'; delete o.completedAt; }
    return !(o.status === 'pending' && archived.has(o.questID)); });
  const ranks = new Map(); for (const r of [...a.ranks, ...b.ranks]) { const p = ranks.get(r.index); if (!p || by(x => [x.reachedAt, x.trigger])(r, p) < 0) ranks.set(r.index, r); }
  m.ranks = structuredClone([...ranks.values()]).sort((x, y) => x.index - y.index); return m;
}

/** Made-up sample data, the same as the Mac app's. Kept apart from real data. */
export function demo(today) {
  const start = addDays(weekStart(today), -63), t0 = moment(start); let n = 0; const id = () => `DE000000-0000-4000-8000-${String(++n).padStart(12, '0')}`;
  const b = emptyState(moment(today)); b.profile = { ownerID: id(), restWeekdays: [1], quietStart: 1320, quietEnd: 420, onboarded: true, createdAt: t0, updatedAt: t0 };
  b.categories = [['School', 'blue'], ['Robotics', 'orange'], ['Scouting', 'green'], ['Making', 'plum'], ['Routine', 'gray']].map(([name, color], order) => ({ id: id(), name, color, order, updatedAt: t0 }));
  const cat = i => b.categories[i].id, line = (subject, kind, title, day, createdAt) => b.ledger.push({ key: ledgerKey(subject, 0, false), subject, kind, cycle: 0, isReversal: false, delta: XP[kind], title, day, createdAt, rewardVersion: 1 });
  const goal = (title, c, from, to, m, unit = '', stones = []) => { const g = id(); b.goals.push({ id: g, categoryID: cat(c), title, notes: '', unit, metricStart: m?.[0], metricCurrent: m?.[1], metricTarget: m?.[2], start: addDays(start, from), target: to == null ? undefined : addDays(today, to), isMajor: true, status: 'active', createdAt: t0 + b.goals.length, updatedAt: t0 });
    stones.forEach(([name, done], i) => { const day = addDays(start, 14 + i * 14), at = moment(day, 1020), sid = id(); b.milestones.push({ id: sid, goalID: g, title: name, criteria: '', target: done ? day : addDays(today, 9 + (i - stones.filter(s => s[1]).length) * 20), earnsXP: true, order: i, completedAt: done ? at : undefined, createdAt: t0, updatedAt: t0 }); if (done) line(`milestone:${sid}`, 'milestone', name, day, at); }); return g; };
  const gpa = goal('Raise GPA to 3.80', 0, 0, 95, [3.5, 3.62, 3.8]); [[9, 3.52], [17, 3.51], [26, 3.55], [34, 3.58], [43, 3.57], [52, 3.6], [60, 3.62]].forEach(([i, value]) => { const day = addDays(start, i); b.metricPoints.push({ id: `${gpa}|${day}`, goalID: gpa, day, value, updatedAt: t0 }); });
  const bot = goal('District robotics event', 1, 3, 18, null, '', [['Drivetrain runs', 1], ['Intake finished', 1], ['Robot passes inspection', 0]]);
  const eagle = goal('Reach Eagle Scout', 2, 0, 250, [0, 14, 21], 'merit badges'); goal('Launch a small app', 3, 20, 170, null, '', [['Sketch the screens', 1], ['First working build', 0], ['Ten testers', 0]]); goal('Steadier sleep', 4, 0, null);
  const quest = (title, c, difficulty, day, min, dur, rec, pri, goalID, done, notes = '') => { const q = id(); b.quests.push({ id: q, goalID, categoryID: cat(c), title, notes, difficulty, recurrence: rec, start: day, startMinute: min, durationMinutes: dur, isPriority: !!pri, createdAt: t0, updatedAt: t0 });
    for (const x of rec ? repeatDays(parseRepeat(rec), day, today) : [day]) { const o = occurrenceID(q, x), ok = x <= today && done(x), at = moment(x, min + 20); b.occurrences.push({ id: o, questID: q, original: x, scheduled: x, status: ok ? 'completed' : 'pending', isPriority: !!pri, completedAt: ok ? at : undefined, updatedAt: t0 }); if (ok) line(`quest:${o}`, difficulty, title, x, at); } };
  const usual = k => d => d < today && daysBetween(start, d) % k !== k - 1, no = () => false, u = undefined;
  quest('Morning stretch', 4, 'routine', start, 420, u, 'weekly:2,3,4,5,6,7', 0, u, d => d === today || usual(5)(d)); quest('Read 20 pages', 4, 'routine', start, 1230, u, 'weekly:2,3,4,5,6,7', 0, u, usual(4)); quest('Lights out by 10:15', 4, 'routine', start, 1335, u, 'weekly:2,3,4,5,6', 0, u, usual(3));
  quest('Calculus practice', 0, 'standard', start, 880, 45, 'weekly:2,4,6', 0, gpa, usual(6)); quest('Build session', 1, 'major', start, 930, 120, 'weekly:3,5', 0, bot, usual(7));
  quest('Calculus problem set 6', 0, 'standard', today, 880, 45, u, 1, gpa, () => true); quest('Test the intake at practice', 1, 'major', today, 930, 120, u, 1, bot, no, 'Run twenty cycles with the new rollers. Write down every jam.'); quest('Draft the Eagle project plan', 2, 'standard', today, 1140, 60, u, 1, eagle, no);
  quest('History reading, chapter 14', 0, 'standard', addDays(today, 1), 960, 45, u, 0, u, no); quest('Wire the limit switch', 1, 'major', addDays(today, 1), 1020, 90, u, 0, bot, no); quest('Troop meeting', 2, 'standard', addDays(today, 2), 1140, 90, u, 0, eagle, no); quest('App sign-in screen', 3, 'major', addDays(today, 3), 600, 120, u, 0, u, no);
  b.ledger.sort(by(l => [l.createdAt, l.key])); let xp = 0, best = 0; for (const l of b.ledger) { xp += l.delta; while (best < standing(xp).index) b.ranks.push({ index: ++best, reachedAt: l.createdAt, trigger: l.key, corrected: false }); }
  return JSON.parse(JSON.stringify(b));
}
