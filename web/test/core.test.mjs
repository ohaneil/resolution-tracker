import test from 'node:test'; import assert from 'node:assert/strict'; import { readFileSync, existsSync, writeFileSync } from 'node:fs';
import * as C from '../core.js';
const eq = assert.equal, make = (day = '2027-03-09') => { let t = C.moment(day, 600); const s = new C.Store(C.emptyState(t), { now: () => t += 1, today: () => s.day }); s.day = day; return s; };
const q = (s, o = {}) => s.saveQuest({ title: 'Synthetic', difficulty: 'standard', start: s.day, ...o }), occ = (id, d) => C.occurrenceID(id, d), xp = s => s.standing.xp;

test('every rank boundary', () => {
  eq(C.THRESHOLDS.length, 22);
  C.THRESHOLDS.forEach((t, i) => { eq(C.standing(t).index, i); if (t) eq(C.standing(t - 1).index, i - 1); });
  eq(C.standing(0).progress, 0); eq(C.standing(-5).xp, 0); eq(C.standing(1e6).next, null); eq(C.rankName(21), 'Legend'); eq(C.rankName(7), 'Gold II');
});
test('dates and repeats', () => {
  eq(C.addDays('2027-03-13', 1), '2027-03-14'); eq(C.addDays('2027-03-14', 1), '2027-03-15'); eq(C.addDays('2028-02-28', 1), '2028-02-29'); eq(C.weekStart('2027-01-03'), '2026-12-28'); eq(C.weekday('2027-03-07'), 1);
  assert(!C.isDay('2027-02-29')); assert(C.occurs(C.parseRepeat('monthly:31'), '2027-02-28')); for (const c of ['weekly:', 'weekly:8', 'monthly:0', 'monthly:32', 'x']) eq(C.parseRepeat(c), null);
});
test('rapid taps award once, and undo then redo balances', async () => {
  const s = make(), id = occ(await q(s), s.day); await Promise.all([s.complete(id), s.complete(id), s.complete(id)]); eq(xp(s), 30);
  await Promise.all([s.undo(id), s.undo(id)]); eq(xp(s), 0); await s.complete(id); eq(xp(s), 30); eq(s.s.ledger.length, 3);
});
test('daily bonus needs every priority, and planning more never takes it back', async () => {
  const s = make(), a = occ(await q(s, { isPriority: true }), s.day), b = occ(await q(s, { isPriority: true }), s.day);
  await s.complete(a); eq(xp(s), 30); await s.complete(b); eq(xp(s), 110); await q(s, { isPriority: true }); eq(xp(s), 110); await s.undo(b); eq(xp(s), 30);
});
test('skipping, resting and moving never cost XP; the future cannot be completed', async () => {
  const s = make(), a = occ(await q(s), s.day), b = occ(await q(s), s.day); await s.complete(a); await s.skip(b); await s.setRest(s.day, true); eq(xp(s), 30);
  const c = occ(await q(s), s.day); await s.reschedule(c, '2027-03-12'); await assert.rejects(s.complete(c), /later day/); eq(s.item(c).day, '2027-03-12'); eq(xp(s), 30);
});
test('weekly target, milestone, goal and reflection award once', async () => {
  const s = make(); await s.setWeeklyTarget(3, s.day); for (let i = 0; i < 4; i++) await s.complete(occ(await q(s), s.day)); eq(xp(s), 270);
  const g = await s.saveGoal({ title: 'G', start: s.day, isMajor: true }), m = await s.saveMilestone(g, { title: 'M', earnsXP: true }); await s.setMilestoneCompleted(m, true); await s.setMilestoneCompleted(m, true); eq(xp(s), 770); eq(s.rankUp, 1);
  await s.setGoalCompleted(g, true); eq(xp(s), 2770); await s.setGoalCompleted(g, false); eq(xp(s), 770); assert(s.s.ranks.find(r => r.index === 3).corrected);
  for (let i = 0; i < 2; i++) await s.saveReflection(s.day, true, { wentWell: 'x', obstacles: '', next: '' }); eq(xp(s), 820); await s.deleteMilestone(m); eq(xp(s), 820);
});
test('a failed save changes nothing', async () => { const s = make(), id = occ(await q(s), s.day); s.persist = async () => { throw Error('full'); }; await assert.rejects(s.complete(id)); eq(xp(s), 0); eq(s.item(id).status, 'pending'); });
test('schedule edits keep history', async () => {
  const s = make(), id = await q(s, { recurrence: 'daily' }); await s.generate('2027-03-09', '2027-03-15'); await s.generate('2027-03-09', '2027-03-15'); eq(s.s.occurrences.length, 7); await s.complete(occ(id, s.day));
  await s.saveQuest({ title: 'S', difficulty: 'standard', start: s.day, recurrence: 'weekly:5' }, id); assert.deepEqual(s.s.occurrences.map(o => o.scheduled), ['2027-03-09', '2027-03-11']); await s.archiveQuest(id); eq(s.s.occurrences.length, 1); eq(xp(s), 30);
  const one = await q(s); await s.saveQuest({ title: 'S', difficulty: 'standard', start: '2027-03-20' }, one); await s.generate('2027-03-09', '2027-03-31'); assert.deepEqual(s.s.occurrences.filter(o => o.questID === one).map(o => [o.original, o.scheduled]), [['2027-03-09', '2027-03-20']]);
});
test('two devices converge and count shared work once', async () => {
  const a = make(), id = await q(a, { recurrence: 'daily', isPriority: true }); await a.generate('2027-03-09', '2027-03-11'); const b = make(); await b.restore(a.backup(), 'replace'); eq(b.s.quests.length, 1);
  await a.complete(occ(id, a.day)); await b.complete(occ(id, a.day)); const ta = a.backup(), tb = b.backup(); await a.restore(tb, 'merge'); await b.restore(ta, 'merge'); eq(xp(a), 80); eq(xp(b), 80); assert.deepEqual(a.s.occurrences, b.s.occurrences); assert.deepEqual(a.s.ledger, b.s.ledger);
});
test('a day created later on one device never overrides an edit from the other', async () => {
  const a = make(), id = await q(a, { recurrence: 'daily' }), b = make(); await b.restore(a.backup(), 'replace'); await a.generate('2027-03-10', '2027-03-10'); await a.reschedule(occ(id, '2027-03-10'), '2027-03-12');
  const later = C.moment('2027-03-20'); b.now = () => later; await b.generate('2027-03-10', '2027-03-10'); await b.restore(a.backup(), 'merge'); eq(b.item(occ(id, '2027-03-10')).day, '2027-03-12');
});
test('goal history keeps one value a day, travels in backups, and older files still open', async () => {
  const s = make(), g = await s.saveGoal({ title: 'N', start: '2027-03-01', metricStart: 0, metricCurrent: 2, metricTarget: 10 }); await s.setMetric(g, 3); await s.setMetric(g, 4); s.day = '2027-03-12'; await s.setMetric(g, 6); s.day = '2027-03-15';
  const want = [['2027-03-01', 0], ['2027-03-09', 4], ['2027-03-12', 6], ['2027-03-15', 6]], rows = x => x.metricHistory(x.s.goals[0]).map(p => [p.day, p.value]); assert.deepEqual(rows(s), want);
  const b = make('2027-03-15'); await b.restore(s.backup(), 'merge'); assert.deepEqual(rows(b), want); const old = JSON.parse(s.backup()); old.version = 1; delete old.metricPoints; await b.restore(JSON.stringify(old), 'replace'); assert.deepEqual(rows(b), [['2027-03-01', 0], ['2027-03-15', 6]]);
});
test('chart numbers add up', async () => {
  const s = new C.Store(C.demo('2027-01-01'), { now: () => C.moment('2027-01-01', 900), today: () => '2027-01-01' }), xp = s.standing.xp;
  eq(s.xpSources().reduce((a, x) => a + x.xp, 0), xp); eq(s.weeklyXP(40).reduce((a, x) => a + x, 0), xp); eq(s.goalWork(s.s.goals[1].id, 10).reduce((a, x) => a + x, 0), s.between('2026-01-01', '2027-01-01').filter(q => q.done && q.goal === s.s.goals[1].title).length);
  const f = s.forecast(); eq(f.tier, 3); assert(f.weeks > 1 && f.weeks < 12); eq(s.routineWeek().rows.length, 5); eq(make().forecast(), null);
});
test('a newly set up device keeps the settings from the other', async () => {
  const a = make(), b = make('2027-04-01'); await a.updateProfile({ restWeekdays: [1, 7] }); await b.finishOnboarding(); await b.restore(a.backup(), 'merge'); assert.deepEqual(b.s.profile.restWeekdays, [1, 7]); eq(b.s.profile.onboarded, true);
});
test('bad files are refused and change nothing', async () => {
  const s = make(); await q(s); const good = JSON.parse(s.backup()), was = s.backup(); const n = s.s;
  for (const f of ['', '[]', '{"a":1}', JSON.stringify({ ...good, version: 3 }), JSON.stringify({ ...good, goals: undefined }), JSON.stringify({ ...good, quests: [] }), JSON.stringify({ ...good, quests: [...good.quests, ...good.quests] }), JSON.stringify({ ...good, quests: [{ ...good.quests[0], startMinute: 9999 }] })]) assert.throws(() => s.restore(f, 'replace'), /Nothing was changed/);
  eq(s.s, n); assert(was);
});
const mac = process.env.MAC_BACKUP;
test('opens a real Mac backup, and the sample data matches it', { skip: !mac || !existsSync(mac) }, async () => {
  const text = readFileSync(mac, 'utf8'), b = C.decode(text), s = make('2027-01-01'); await s.restore(text, 'replace'); eq(xp(s), C.balance(b.ledger));
  const d = C.demo('2027-01-01'), pick = l => l.map(r => JSON.stringify(Object.entries(r).sort())).sort(); for (const l of ['categories', 'goals', 'milestones', 'quests', 'occurrences', 'ledger', 'ranks', 'metricPoints']) assert.deepEqual(pick(d[l]), pick(b[l]), l);
  const s2 = new C.Store(d); s2._today = () => '2027-01-01'; await s2.complete(s2.between('2027-01-01', '2027-01-01').find(x => x.title.startsWith('Draft')).id); if (process.env.WEB_OUT) writeFileSync(process.env.WEB_OUT, s2.backup());
});
