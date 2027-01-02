import * as C from './core.js';
import { crest } from './crest.js';
import { art, facets, ring, numberChart, dots, bars, ladder, TIER } from './art.js';
const { addDays, weekStart, weekOf, weekday } = C;

// ---------- Text safety: everything put in a template is escaped unless it came from h`` or raw().
class Safe { constructor(s) { this.s = s; } toString() { return this.s; } }
const raw = s => new Safe(s), esc = v => String(v).replace(/[&<>"']/g, c => `&#${c.charCodeAt(0)};`);
const part = v => v == null || v === false || v === true ? '' : v instanceof Safe ? v.s : Array.isArray(v) ? v.map(part).join('') : esc(v);
const h = (s, ...v) => new Safe(s.reduce((a, x, i) => a + x + (i < v.length ? part(v[i]) : ''), ''));
const $ = (s, r = document) => r.querySelector(s);

const ICONS = { today: '<circle cx="12" cy="12" r="9"/><path d="m8.3 12.3 2.6 2.6 4.9-5.4"/>', goals: '<path d="M5.5 21V4.2c4-2 7.5 2 13 0v9.6c-5.5 2-9-2-13 0"/>', calendar: '<rect x="3.5" y="5" width="17" height="15.5" rx="3"/><path d="M3.5 10h17M8 2.8v4M16 2.8v4"/>', rank: '<path d="M12 2.8 19.5 5.5v6c0 4.8-3.2 8-7.5 9.7-4.3-1.7-7.5-4.9-7.5-9.7v-6z"/>', plus: '<path d="M12 5v14M5 12h14"/>',
  more: '<path d="M5 12h.01M12 12h.01M19 12h.01" stroke-width="3.2"/>', back: '<path d="m15 5-7 7 7 7"/>', next: '<path d="m9 5 7 7-7 7"/>', check: '<path d="m5 12.5 4.5 4.5L19 7.5"/>', minus: '<path d="M6 12h12"/>', moon: '<path d="M20 14.2A8.3 8.3 0 0 1 9.8 4 8.3 8.3 0 1 0 20 14.2z"/>', sun: '<circle cx="12" cy="12" r="4"/><path d="M12 2.5v2M12 19.5v2M2.5 12h2M19.5 12h2M5.3 5.3l1.4 1.4M17.3 17.3l1.4 1.4M18.7 5.3l-1.4 1.4M6.7 17.3l-1.4 1.4"/>' };
const icon = n => raw(`<svg class="i" viewBox="0 0 24 24" aria-hidden="true">${ICONS[n]}</svg>`), emblem = (i, s, l) => raw(crest(i, s, l));

// ---------- Saving. One record holds everything, so a change is all there or not there at all.
const openDB = () => new Promise((ok, no) => { const r = indexedDB.open('resolve', 1); r.onupgradeneeded = () => r.result.createObjectStore('data'); r.onsuccess = () => ok(r.result); r.onerror = () => no(r.error); });
let db; const CHANGED = 'Resolve was changed in another window, so this one has been refreshed. Try that again.';
const read = key => new Promise((ok, no) => { const r = db.transaction('data').objectStore('data').get(key); r.onsuccess = () => ok(r.result); r.onerror = () => no(r.error); });
function write(key, state, expect) {
  return new Promise((ok, no) => {
    const tx = db.transaction('data', 'readwrite', { durability: 'strict' }), st = tx.objectStore('data'), g = st.get(key); let clash = false;
    g.onsuccess = () => { const rev = g.result?.rev ?? 0; if (expect !== undefined && rev !== expect) { clash = true; tx.abort(); } else st.put({ rev: rev + 1, state }, key); };
    tx.oncomplete = () => ok(); tx.onabort = () => no(clash ? new C.ResolveError(CHANGED) : new C.ResolveError("That couldn't be saved. Your device may be low on storage. Nothing was changed."));
  });
}
const prefs = { get: k => { try { return localStorage.getItem('resolve-' + k); } catch { return null; } }, set: (k, v) => { try { v == null ? localStorage.removeItem('resolve-' + k) : localStorage.setItem('resolve-' + k, v); } catch { /* private browsing */ } } };
let store, key, rev = 0;
async function load(demo) {
  key = demo ? 'demo' : 'main'; const t = Date.now() / 1000; let rec = await read(key);
  if (!rec) { await write(key, demo ? C.demo(C.dayOf(new Date())) : C.emptyState(t)); rec = await read(key); }
  rev = rec.rev; const k = key; store = new C.Store(rec.state, { persist: async s => { try { await write(k, s, rev); rev++; } catch (e) { if (e.message === CHANGED) setTimeout(reload); throw e; } } });
  prefs.set('demo', demo ? '1' : null); await generate();
}
async function reload() { const rec = await read(key); if (rec && rec.rev !== rev) { rev = rec.rev; store.s = C.upgrade(rec.state); render(); } }
async function generate() { const t = store.today; await store.generate(addDays(t, -60), addDays(t, 42)); if (ui.route === 'calendar') { const w = weekStart(ui.day ?? t); await store.generate(w, addDays(w, 6)); } }

// ---------- Words
const noon = d => new Date(C.moment(d, 720) * 1000), fmt = (d, o) => noon(d).toLocaleDateString(undefined, o);
const long = d => fmt(d, { weekday: 'long' }), monthDay = d => fmt(d, { month: 'long', day: 'numeric' }), short = d => fmt(d, { month: 'short', day: 'numeric' }), full = d => fmt(d, { weekday: 'long', month: 'long', day: 'numeric' });
const clock = m => new Date(2027, 0, 4, 0, m).toLocaleTimeString(undefined, { hour: 'numeric', minute: '2-digit' }), n = v => v.toLocaleString(), join = (...a) => a.filter(Boolean).join(', ');
const dayName = (i, w = 'short') => fmt(addDays('2027-01-03', i - 1), { weekday: w }), ORDER = [2, 3, 4, 5, 6, 7, 1], cap = s => s[0].toUpperCase() + s.slice(1);
const weekTitle = d => { const s = weekStart(d), e = addDays(s, 6); return s.slice(0, 7) === e.slice(0, 7) ? `${monthDay(s)} to ${+e.slice(8)}` : `${short(s)} to ${short(e)}`; };
const repeatText = c => { const r = c && C.parseRepeat(c); return !r ? 'Never' : r.type === 'daily' || r.days?.length === 7 ? 'Every day' : r.type === 'weekly' ? ORDER.filter(d => r.days.includes(d)).map(d => dayName(d)).join(', ') : `Monthly on day ${r.day}`; };
const evidence = g => join(g.metric ? `${n(g.metricCurrent)} now, from ${n(g.metricStart)} to ${n(g.metricTarget)}${g.unit ? ' ' + g.unit : ''}` : g.milestones.length ? `${g.done} of ${g.milestones.length} milestones` : 'No number set', g.target && short(g.target));
const KINDS = { routine: 'Routine', standard: 'Standard quest', major: 'Major quest', dailyPriorities: 'Daily bonus', weeklyTarget: 'Weekly target', weeklyReflection: 'Weekly reflection', milestone: 'Milestone', goal: 'Yearly goal' };
const caption = s => s.next ? `${n(s.next - s.xp)} XP to ${C.rankName(s.index + 1)}` : `${n(s.xp)} lifetime XP`;

// ---------- Pieces
const ui = { route: 'today', arg: null, day: null, mode: 'week', filter: 'active', weeks: 8, allXP: false, offset: 0, weekly: false, picked: new Set() };
const line = (v, { color = 'var(--ink)', thick = false } = {}) => h`<div class="line ${thick ? 'thick' : ''}"><i style="width:${Math.round(v * 1000) / 10}%;--c:${color}"></i></div>`;
const check = (q, tint) => { const later = q.day > store.today && q.status === 'pending'; return h`<button class="check ${q.done ? 'on' : q.status === 'skipped' ? 'skip' : later ? 'later' : ''} ${tint ? q.color : ''}" data-act="toggle" data-id="${q.id}" ${later && raw('disabled')} aria-label="${q.status === 'pending' ? 'Complete' : 'Undo'} ${q.title}"><i>${q.done ? icon('check') : q.status === 'skipped' ? icon('minus') : ''}</i></button>`; };
const state = q => q.done ? 'off done' : q.status === 'skipped' ? 'off' : '';
const quest = (q, { big, dated } = {}) => { const d = join(dated ? join(short(q.day), q.category) : big ? join(q.category, q.minute != null && clock(q.minute)) : '', q.status === 'skipped' && 'Skipped');
  return h`<li class="quest ${big ? 'big' : ''} ${state(q)}">${check(q)}<button class="body" data-act="detail" data-id="${q.id}"><span class="t">${q.title}</span>${d && h`<span class="dim small">${d}</span>`}</button></li>`; };
const segment = (act, items, on, cls = '') => h`<div class="seg ${cls}">${items.map(([v, t]) => h`<button type="button" data-act="${act}" data-v="${v}" aria-pressed="${String(v === on)}">${t}</button>`)}</div>`;
const back = (to, extra = '') => h`<div class="row bar"><button class="icon" data-go="${to}" aria-label="Back">${icon('back')}</button>${extra}</div>`;
const poster = (color, body, { cls = '', w, h: tall, attr = '', tag = 'div' } = {}) => h`<${raw(tag)} class="poster ${color} ${cls}" ${raw(attr)}>${raw(art(color, w, tall))}<div class="on">${body}</div></${raw(tag)}>`;
const rankBadge = () => { const s = store.standing; return h`<button class="badge" data-go="rank" aria-label="Rank ${C.rankName(s.index)}, ${caption(s)}">${raw(ring(s.progress))}${emblem(s.index, 50, false)}</button>`; };
const figure = g => { const left = g.target ? C.daysBetween(store.today, g.target) : -1; return g.status === 'active' && left >= 0 && left <= 45 ? `${left} ${left === 1 ? 'day' : 'days'}` : g.metric ? n(g.metricCurrent) : g.milestones.length ? `${g.done}/${g.milestones.length}` : ''; };
/** The line under a goal's big number. `shown` is that number, so it isn't said twice. */
const counts = g => g.metric && g.metricStart === 0 && Number.isInteger(g.metricTarget) && g.metricTarget > 1 && g.metricTarget <= 60;
const goalLine = (g, shown) => g.metric ? `${shown === n(g.metricCurrent) ? counts(g) ? 'of' : 'Target' : n(g.metricCurrent) + ' of'} ${n(g.metricTarget)}${g.unit ? ' ' + g.unit : ''}` : g.milestones.length ? (shown?.includes('/') ? 'milestones done' : `${g.done} of ${g.milestones.length} milestones`) : g.target ? `Due ${short(g.target)}` : 'No number set';
const weekdays = on => h`<div class="days" data-days="${on.join()}">${ORDER.map(d => h`<button type="button" data-act="weekday" data-v="${d}" aria-pressed="${String(on.includes(d))}" aria-label="${dayName(d, 'long')}">${dayName(d, 'narrow')}</button>`)}</div>`;

const ios = /iPhone|iPad|iPod/.test(navigator.userAgent) || (navigator.platform === 'MacIntel' && navigator.maxTouchPoints > 1), installed = navigator.standalone === true || matchMedia('(display-mode: standalone)').matches;
const installNote = () => ios && !installed && h`<div class="note hint"><p class="strong">Add Resolve to your Home Screen first</p><p>In Safari, open the page menu beside the address, tap Share, then View More, then Add to Home Screen. Open Resolve from its new icon. Goals you enter in this tab won't move over by themselves.</p></div>`;

// ---------- Screens
const SCREENS = {
  today() {
    const t = store.today, items = store.between(t, t), late = store.carriedOver(), rest = store.isRest(t), pri = items.filter(q => q.isPriority), daily = items.filter(q => !q.isPriority && q.recurrence), other = items.filter(q => !q.isPriority && !q.recurrence);
    const active = items.filter(q => q.status !== 'skipped'), plan = pri.filter(q => q.status !== 'skipped'), left = plan.filter(q => !q.done).length;
    const sum = active.length && active.every(q => q.done) ? 'Everything you planned is done.' : rest ? 'Rest day. Anything here is optional.' : !items.length ? 'Nothing planned yet.' : !plan.length ? `${active.filter(q => q.done).length} of ${active.length} done.` : left ? `${left} ${left === 1 ? 'priority' : 'priorities'} left for the 50 XP bonus.` : 'Priorities done, 50 XP bonus added.';
    const group = (name, list, o) => list.length ? h`<section class="group"><h2>${name}</h2><ul>${list.map(q => quest(q, o))}</ul></section>` : '';
    const last = +prefs.get('exported') || store.s.profile.createdAt, due = key === 'main' && store.s.ledger.length && Date.now() / 1000 - last > 14 * 86400;
    // The next thing to do sits in front, whole. The rest stack behind it.
    const open = pri.filter(q => q.status === 'pending'), front = open[0], stack = [...pri.filter(q => q.status !== 'pending'), ...open.slice(1).reverse()], m = new Date().getHours() * 60 + new Date().getMinutes();
    const when = q => q.minute == null ? 'Any time' : q.duration && m >= q.minute && m < q.minute + q.duration ? `Now until ${clock(q.minute + q.duration)}` : clock(q.minute);
    return h`<div class="row bar"><span class="dim" style="padding-left:8px">${monthDay(t)}</span><button class="icon" data-act="more" aria-label="More">${icon('more')}</button></div><div class="row head"><div><h1>${long(t)}</h1><p class="dim" id="summary">${sum}</p></div>${rankBadge()}</div>
      ${!items.length && !late.length && h`<div class="note hint" style="margin-top:20px;padding:20px"><p style="font-size:1.15rem;font-weight:600">${rest ? 'Nothing planned. Enjoy it.' : 'Pick one thing that would make today count.'}</p><div><button class="btn main" data-act="new">Add a quest</button></div></div>`}
      <ul class="stack3">${stack.map(q => h`<li class="poster ${q.color} back quest big ${state(q)}">${raw(art(q.color))}<div class="on row"><button class="body" data-act="detail" data-id="${q.id}"><span class="t">${q.title}</span>${!q.done && h`<span class="small">${q.status === 'skipped' ? 'Skipped' : join(when(q), q.xp + ' XP')}</span>`}</button>${check(q)}</div></li>`)}
      ${front && h`<li class="poster ${front.color} front quest big">${raw(art(front.color))}<div class="on"><button class="body" data-act="detail" data-id="${front.id}"><span class="row strong"><span>${when(front)}</span><span class="fig">${front.xp} XP</span></span><span class="t">${front.title}</span>${front.notes && h`<span class="clip">${front.notes}</span>`}</button><button class="check wide" data-act="toggle" data-id="${front.id}" aria-label="Complete ${front.title}">Mark done</button></div></li>`}</ul>
      ${daily.length ? h`<section class="group"><h2>Every day</h2><ul class="tiles">${daily.map(q => h`<li class="${state(q)}"><button class="tile ${q.done ? 'on' : ''} ${q.color}" data-act="toggle" data-id="${q.id}" aria-label="${q.status === 'pending' ? 'Complete' : 'Undo'} ${q.title}">${q.done ? icon('check') : q.status === 'skipped' ? icon('minus') : ''}</button><button class="body" data-act="detail" data-id="${q.id}"><span class="t">${q.title}</span><span class="dim small">${q.status === 'skipped' ? 'Skipped' : q.minute != null ? clock(q.minute) : 'Any time'}</span></button></li>`)}</ul></section>` : ''}${group('Also today', other)}${group('From earlier days', late, { dated: true })}
      <div class="group"><button class="link dim small" data-act="rest" data-v="${t}">${icon2(rest ? 'sun' : 'moon')}${rest ? 'Plan today as a normal day' : 'Make today a rest day'}</button></div>
      ${due && h`<div class="note row" style="margin-top:12px"><span>It's been a while since your last backup.</span><button class="link strong under" data-go="settings">Back up</button></div>`}`;
  },
  goals() {
    const goals = store.goals().filter(g => g.status === ui.filter), empty = { active: 'No active goals. Add one when you know what you want this year to be about.', completed: 'Goals you finish will be kept here.', archived: 'Archived goals keep their history here.' };
    return h`<div class="stack" style="padding-top:16px;gap:18px"><div class="row wrap"><h1>Goals</h1><button class="btn slim main" data-act="newgoal">New goal</button></div>${segment('filter', [['active', 'Active'], ['completed', 'Completed'], ['archived', 'Archived']], ui.filter, 'full')}
      ${!goals.length && h`<p class="dim">${empty[ui.filter]}</p>`}${goals.length ? h`<div class="wall">${goals.map((g, i) => poster(g.color, h`<span class="fig">${figure(g)}</span><span class="foot"><span class="t">${g.title}</span><span class="small">${goalLine(g, figure(g))}</span>${g.fraction != null && h`<span class="meter"><i style="width:${g.fraction * 100}%"></i></span>`}</span>`, { tag: 'button', cls: i ? '' : 'lead', w: i ? 180 : 350, h: i ? 210 : 190, attr: `data-go="goal/${esc(g.id)}"` }))}</div>` : ''}</div>`;
  },
  goal() {
    const g = store.goals().find(g => g.id === ui.arg); if (!g) return h`${back('goals')}<p class="dim">This goal is gone.</p>`;
    const t = store.today, live = g.status === 'active', work = store.goalWork(g.id, 8), did = work.reduce((a, x) => a + x, 0), next = store.items(o => o.status === 'pending' && o.scheduled >= t).filter(q => store.s.quests.find(x => x.id === q.questID).goalID === g.id).filter((q, i, l) => l.findIndex(x => x.questID === q.questID) === i).slice(0, 4);
    const count = counts(g), left = g.metricTarget - g.metricCurrent, weeks = g.target ? C.daysBetween(t, g.target) / 7 : 0, per = left > 0 && weeks >= 1 && count ? weeks / left : 0;
    const even = g.metric && g.target && g.target > g.start && t <= g.target ? g.metricStart + (g.metricTarget - g.metricStart) * Math.min(1, Math.max(0, C.daysBetween(g.start, t) / C.daysBetween(g.start, g.target))) : null, places = Math.max(0, ...[g.metricStart, g.metricTarget, g.metricCurrent].map(v => String(v ?? '').split('.')[1]?.length ?? 0));
    const says = !live ? '' : g.fraction === 1 ? 'You reached your number.' : per ? (per >= 1.5 ? `${n(left)} to go. About one every ${Math.round(per)} weeks gets you there.` : `${n(left)} to go. About ${Math.ceil(1 / per)} a week gets you there.`) : even != null ? `A steady pace would put you at ${even.toFixed(places)} today.` : '';
    return h`${back('goals', h`<button class="icon" data-act="goalmenu" data-id="${g.id}" aria-label="Goal options">${icon('more')}</button>`)}<div class="stack" style="gap:14px">${poster(g.color, h`<span class="row strong"><span>${g.category ?? 'Goal'}</span><span>${g.target ? 'Due ' + short(g.target) : ''}</span></span><h1 class="t">${g.title}</h1><span class="foot"><span class="fig">${g.metric ? n(g.metricCurrent) : g.milestones.length ? `${g.done}/${g.milestones.length}` : ''}</span>${(g.metric || g.milestones.length > 0) && h`<span class="strong">${goalLine(g, g.metric ? n(g.metricCurrent) : '/')}</span>`}${g.fraction != null && h`<span class="meter"><i style="width:${g.fraction * 100}%"></i></span>`}</span>`, { cls: 'hero' })}
      ${g.notes && h`<p class="panel t" style="white-space:pre-wrap">${g.notes}</p>`}
      ${g.metric && h`<section class="panel gap ${g.color}"><h2>${count ? 'Progress' : 'How it has moved'}</h2>${raw(count ? dots(g.metricCurrent, g.metricTarget) : numberChart(store.metricHistory(g), g.metricTarget, g.target))}${!count && h`<div class="row small dim num"><span>${n(g.metricStart)} on ${short(g.start)}</span><span>Target ${n(g.metricTarget)}${g.target ? ', ' + short(g.target) : ''}</span></div>`}${says && h`<p class="small">${says}</p>`}
        ${live && h`<form class="row" data-form="metric" data-id="${g.id}" novalidate><input class="text" name="v" inputmode="decimal" autocomplete="off" aria-label="Current number" placeholder="Now ${n(g.metricCurrent)}"><button class="btn main">Update</button></form>`}</section>`}
      <section class="panel ${g.color}"><div class="row"><h2>Milestones</h2><button class="link strong" data-act="stone" data-goal="${g.id}">Add</button></div>${!g.milestones.length && h`<p class="dim">Break this into a few points you can recognize when you get there.</p>`}
        <ul class="track">${g.milestones.map(m => h`<li class="quest ${m.completedAt ? 'off done' : ''}"><button class="check ${m.completedAt ? 'on' : ''}" data-act="stonedone" data-id="${m.id}" data-v="${m.completedAt ? '' : '1'}" aria-label="${m.completedAt ? 'Undo' : 'Complete'} ${m.title}"><i>${m.completedAt && icon('check')}</i></button><button class="body" data-act="stone" data-goal="${g.id}" data-id="${m.id}"><span class="t">${m.title}</span><span class="dim small">${join(m.criteria, m.target && short(m.target), m.earnsXP && '500 XP')}</span></button></li>`)}</ul></section>
      <section class="panel ${g.color}"><h2>Work on this goal</h2>${did ? h`<div role="img" aria-label="Quests finished in the last 8 weeks: ${work.join(', ')}">${raw(bars(work, 'tint'))}</div><p class="small dim" style="margin-top:8px">${did} ${did === 1 ? 'quest' : 'quests'} finished in the last 8 weeks</p>` : h`<p class="dim" style="margin-top:4px">Quests you link to this goal show up here.</p>`}
        ${next.length ? h`<h3 style="margin-top:16px">Coming up</h3><ul>${next.map(q => h`<li><button class="row entry wide" data-act="detail" data-id="${q.id}"><span class="t">${q.title}</span><span class="dim small">${q.day === t ? 'Today' : short(q.day)}</span></button></li>`)}</ul>` : ''}${live && h`<button class="link strong" data-act="goalquest" data-id="${g.id}">Add a quest for this goal</button>`}</section>
      ${g.status !== 'archived' && h`<button class="btn main wide" data-act="goaldone" data-id="${g.id}" data-v="${g.status === 'completed' ? '' : '1'}">${g.status === 'completed' ? 'Mark as not finished' : g.fraction === 1 ? 'You got there. Complete this goal' : 'Complete goal'}</button>`}</div>`;
  },
  calendar() {
    const t = store.today, d = ui.day ?? t, wk = ui.mode === 'week', isNow = wk ? weekStart(d) === weekStart(t) : d === t;
    return h`<div class="row bar"><span class="row" style="gap:0"><button class="icon" data-act="move" data-v="-1" aria-label="Previous ${ui.mode}">${icon('back')}</button><button class="link strong" data-act="gotoday" ${isNow && raw('disabled')}>Today</button><button class="icon" data-act="move" data-v="1" aria-label="Next ${ui.mode}">${icon('next')}</button></span>${segment('mode', [['week', 'Week'], ['day', 'Day']], ui.mode)}</div><h1 style="margin:6px 0 ${wk ? 18 : 4}px">${wk ? weekTitle(d) : long(d)}</h1>${wk ? week(d, t) : dayView(d, t)}`;
  },
  rank() {
    const s = store.standing, tier = Math.floor(s.index / 3), lines = store.recentLedger(), show = ui.allXP ? lines : lines.slice(0, 6), hist = store.rankHistory(), wk = store.weeklyXP(8), past = wk.slice(0, -1).filter(Boolean), f = store.forecast(), src = store.xpSources(), total = Math.max(1, s.xp);
    const top = src.length > 5 ? [...src.slice(0, 4), { name: 'Everything else', color: 'gray', xp: src.slice(4).reduce((a, x) => a + x.xp, 0) }] : src;
    return h`<section class="tier" style="--tink:${TIER[tier][3]}">${raw(facets(tier))}<div>${emblem(s.index, 210)}<h1>${C.rankName(s.index)}</h1><p id="xp">${n(s.xp)} lifetime XP</p></div></section><div class="sheet stack" style="gap:26px">
      <section class="gap"><div class="row wrap"><h2>${s.next ? caption(s) : 'Highest rank'}</h2><span class="dim num">${s.next && n(s.next)}</span></div>${line(s.progress, { color: 'var(--rank)', thick: true })}${raw(ladder(s.index))}<p class="dim small">Step ${s.index + 1} of 22</p></section>
      ${tier < 7 && h`<ul class="ahead">${C.TIERS.map((name, i) => i > tier && h`<li style="--t:${TIER[i][1]}">${emblem(i * 3, 64, false)}<span class="strong">${name}</span><span class="small num">${n(C.TIER_STARTS[i])} XP</span></li>`)}</ul>`}
      ${past.length ? h`<section><div class="row wrap"><h2>XP each week</h2><span class="dim small num">${n(Math.round(past.reduce((a, x) => a + x, 0) / past.length))} on average</span></div><div role="img" aria-label="XP in the last 8 weeks: ${wk.map(n).join('; ')}">${raw(bars(wk, 'last'))}</div>${f && h`<p class="small" style="margin-top:10px">At your recent pace, ${C.TIERS[f.tier]} is about ${f.weeks} ${f.weeks === 1 ? 'week' : 'weeks'} away.</p>`}</section>` : ''}
      ${s.xp > 0 && h`<section class="gap"><h2>Where your XP came from</h2><div class="split" aria-hidden="true">${top.map(x => h`<i class="${x.color}" style="flex:${x.xp}"></i>`)}</div><ul class="legend">${top.map(x => h`<li class="${x.color}"><span class="dot"></span>${x.name}<b class="num">${Math.round(x.xp / total * 100)}%</b></li>`)}</ul></section>`}
      <section><h2>Recent XP</h2>${!lines.length && h`<p class="dim" style="margin-top:6px">Finish a quest and it will show up here with what it earned.</p>`}<ul>${show.map(l => h`<li class="row entry"><span><span class="t">${l.title}</span><br><span class="dim small">${l.isReversal ? 'Undone' : KINDS[l.kind]}, ${short(l.day)}</span></span><span class="fig small2">${l.delta > 0 ? '+' : ''}${n(l.delta)}</span></li>`)}</ul>${lines.length > 6 && h`<button class="link under" data-act="allxp">${ui.allXP ? 'Show less' : 'Show all'}</button>`}</section>
      ${hist.length ? h`<section><h2>Rank history</h2><ul>${hist.map(r => h`<li class="row entry"><span class="row">${emblem(r.index, 40, false)}<span><span class="strong">${C.rankName(r.index)}</span>${r.corrected && h`<br><span class="dim small">Corrected after an undo</span>`}</span></span><span class="dim">${short(C.dayOf(new Date(r.reachedAt * 1000)))}</span></li>`)}</ul></section>` : ''}</div>`;
  },
  insights() {
    const t = store.today, st = store.weekStats(ui.weeks), sum = k => st.reduce((a, x) => a + x[k], 0), done = sum('completed'), cats = store.categoryStats(addDays(weekStart(t), -7 * (ui.weeks - 1))), top = Math.max(1, ...cats.map(c => c.completed)), max = Math.max(1, ...st.map(x => x.completed)), goals = store.goals(), target = store.weeklyTarget(t)?.quests, wk = store.completedCount(t);
    return h`${back('today')}<div class="stack"><div class="gap"><h1>Insights</h1>${segment('weeks', [['4', '4 weeks'], ['8', '8 weeks'], ['26', '6 months']], String(ui.weeks), 'full')}</div>
      <section class="gap"><h2>This week</h2><div class="row"><span>${target ? `${wk} of ${target} quests` : `${wk} quests. Set a target to earn 150 XP.`}</span><span class="row" style="gap:6px"><button class="btn slim" data-act="target" data-v="${Math.max(3, (target ?? Math.max(3, wk) + 1) - 1)}" aria-label="Lower target">−</button><button class="btn slim" data-act="target" data-v="${(target ?? Math.max(2, wk)) + 1}" aria-label="Raise target">+</button></span></div>${target && line(Math.min(1, wk / target))}</section>
      ${!done ? h`<p class="dim">Once you've finished a few quests, this shows how your weeks are going.</p>` : h`<section class="gap"><h2>Quests finished each week</h2><div class="chart ${ui.weeks > 8 ? 'dense' : ''}" role="img" aria-label="${st.map(x => `Week of ${short(x.week)}: ${x.completed}`).join('. ')}">${st.map((x, i) => h`<span><b class="num">${x.completed}</b><i style="height:${Math.round(x.completed / max * 140)}px"></i>${ui.weeks <= 8 ? short(x.week) : i % 6 === 0 ? h`<span style="white-space:nowrap">${short(x.week)}</span>` : raw('&nbsp;')}</span>`)}</div></section>
      <section class="gap" style="gap:6px"><h2>Consistency</h2><p style="font-size:1.25rem">You finished ${done} of ${sum('eligible')} planned quests.</p><p class="dim small">Skipped quests and rest days aren't counted. Moved quests count on their new day.</p></section>
      <section class="gap" style="gap:14px"><h2>By category</h2>${cats.map(c => h`<div class="gap ${c.color}" style="gap:5px"><div class="row"><span>${c.name}</span><span class="strong num">${c.completed}</span></div>${line(c.completed / top, { color: 'var(--mark)', thick: true })}</div>`)}</section>`}
      ${routineGrid()}<section class="gap" style="gap:6px"><h2>Achieved so far</h2><p>${goals.filter(g => g.completedAt).length} goals and ${goals.reduce((a, g) => a + g.done, 0)} milestones</p></section></div>`;
  },
  reflection() {
    const d = addDays(store.today, ui.offset * (ui.weekly ? 7 : 1)), r = store.reflection(d, ui.weekly), box = (k, t) => h`<label class="gap"><span class="strong">${t}</span><textarea name="${k}" rows="3">${r?.[k] ?? ''}</textarea></label>`;
    return h`${back('today')}<form class="stack" style="gap:20px" data-form="reflection" data-day="${d}"><h1>Reflection</h1>${segment('weekly', [['', 'Day'], ['1', 'Week']], ui.weekly ? '1' : '', 'full')}<div class="row"><button type="button" class="icon" data-act="offset" data-v="-1" aria-label="Earlier">${icon('back')}</button><span class="strong">${ui.weekly ? weekTitle(d) : full(d)}</span><button type="button" class="icon" data-act="offset" data-v="1" aria-label="Later" ${ui.offset >= 0 && raw('disabled')}>${icon('next')}</button></div>
      <p class="dim small">${ui.weekly ? 'Optional. A weekly reflection earns 50 XP once.' : 'Optional, and only for you.'}</p>${box('wentWell', 'What went well')}${box('obstacles', 'What got in the way')}${box('next', "What's next")}<button class="btn main wide">Save</button></form>`;
  },
  settings() {
    const look = prefs.get('theme') ?? '', last = +prefs.get('exported');
    return h`${back('today')}<div class="stack"><h1>Settings</h1><section class="gap"><h2>Appearance</h2>${segment('theme', [['', 'System'], ['light', 'Light'], ['dark', 'Dark']], look, 'full')}</section>
      <section class="gap"><h2>Usual rest days</h2><div class="card"><div>${weekdays(store.s.profile.restWeekdays)}</div></div><p class="dim small">Rest days never lower your rank or your consistency.</p></section>
      <section class="gap"><h2>Categories</h2><div class="card">${store.categories().map(c => h`<button class="f wide ${c.color}" data-act="category" data-id="${c.id}"><span class="t">${c.name}</span><span class="dot"></span></button>`)}<button class="f wide strong" data-act="category">Add a category</button></div></section>
      <section class="gap"><h2>Your data</h2><p class="dim small">Everything is saved on this device only. ${ios ? "Deleting Resolve from your Home Screen, or clearing Safari's website data, erases it." : "Clearing this site's data in your browser erases it."} ${last && key === 'main' ? `Last backup: ${short(C.dayOf(new Date(last * 1000)))}.` : ''}</p><button class="btn main wide" data-act="export">Back up now</button><button class="btn wide" data-act="import">Open a backup</button>${prefs.get(`undo-${key}`) && h`<button class="link" data-act="undoimport">Undo the last import</button>`}<p class="dim small">To bring two devices together, back up on one, open the file on the other, and choose Combine. Nothing is counted twice.</p></section>
      <section class="gap"><h2>Reminders</h2><p class="dim small">The web version can't send reminders. The Mac app can, and reminders set there stay in your backups.</p></section>
      <section class="gap"><h2>Sample data</h2><div class="card"><label class="f"><span>Show sample data</span><input type="checkbox" data-change="demo" ${key === 'demo' && raw('checked')}></label>${key === 'demo' && h`<button class="f wide" data-act="resetdemo">Reset sample data</button>`}</div></section>
      ${key === 'main' && h`<button class="link bad" data-act="erase">Erase everything</button>`}<p class="dim small">Resolve has no account, ads or tracking, and it never sends your goals anywhere. Backups are plain files, so keep them somewhere private.</p></div>`;
  },
};
const routineGrid = () => { const { days, rows } = store.routineWeek(), word = { done: 'done', missed: 'not done', skipped: 'skipped', none: 'not planned', open: 'still to do' }; return rows.length ? h`<section class="gap"><h2>Routines, last 7 days</h2><table class="grid"><thead><tr><td></td>${days.map((d, i) => h`<th scope="col" class="${i === 6 ? 'strong' : ''}"><span aria-label="${long(d)}">${fmt(d, { weekday: 'narrow' })}</span></th>`)}</tr></thead><tbody>${rows.map(r => h`<tr><th scope="row" class="t">${r.title}</th>${r.days.map(x => h`<td><i class="${x}" role="img" aria-label="${word[x]}"></i></td>`)}</tr>`)}</tbody></table></section>` : ''; };
const icon2 = k => h`<span style="width:20px;height:20px;display:inline-grid">${icon(k)}</span>`;

function week(d, t) {
  const w = weekOf(d), all = store.between(w[0], w[6]), goals = store.goals().filter(g => g.status === 'active');
  return h`${w.map(x => { const mine = all.filter(q => q.day === x), rout = mine.filter(q => q.difficulty === 'routine'), rest = store.isRest(x), nd = rout.filter(q => q.done).length, word = rout.length === 1 ? 'routine' : 'routines';
    const due = [...goals.filter(g => g.target === x).map(g => 'Due: ' + g.title), ...goals.flatMap(g => g.milestones).filter(m => m.target === x && !m.completedAt).map(m => m.title)];
    return h`<section class="day"><button class="date" data-act="openday" data-v="${x}" aria-label="Open ${full(x)}">${fmt(x, { weekday: 'short' })}<b class="${x === t ? 'today' : ''}">${+x.slice(8)}</b></button><div class="list">${due.map(s => h`<p class="due">${icon('goals')}<span class="t">${s}</span></p>`)}
      ${mine.filter(q => q.difficulty !== 'routine').map(q => h`<button class="poster block ${q.color} ${q.difficulty} ${state(q)}" data-act="detail" data-id="${q.id}">${raw(art(q.color, 230, 110))}<span class="on row"><span class="t">${q.title}</span>${q.done ? icon('check') : q.status === 'skipped' ? icon('minus') : ''}</span></button>`)}${rest && h`<p class="due dim" style="font-weight:400">${icon('moon')}Rest day</p>`}
      ${rout.length ? h`<button class="link dim small" style="min-height:36px" data-act="openday" data-v="${x}">${!nd ? `${rout.length} ${word}` : nd === rout.length ? `${nd} ${word} done` : `${nd} of ${rout.length} ${word} done`}</button>` : ''}${!mine.length && !rest && h`<p class="dim small" style="padding-top:14px">Nothing planned</p>`}</div></section>`; })}`;
}
function dayView(d, t) {
  const items = store.between(d, d), rest = store.isRest(d), now = new Date(), m = now.getHours() * 60 + now.getMinutes();
  const slot = q => q.difficulty === 'routine' ? h`<li class="slot ${state(q)}"><span class="time num">${q.minute != null ? clock(q.minute) : 'Any time'}</span><div class="plain row"><button class="body" data-act="detail" data-id="${q.id}"><span class="t">${q.title}</span></button>${check(q, true)}</div></li>`
    : h`<li class="slot ${state(q)}"><span class="time num">${q.minute != null ? clock(q.minute) : 'Any time'}</span><div class="poster ${q.color} ${q.difficulty}">${raw(art(q.color, 260, 130))}<div class="on row"><button class="body" data-act="detail" data-id="${q.id}"><span class="t">${q.title}</span><span class="small">${join(q.category, `${q.xp} XP`)}</span></button>${check(q)}</div></div></li>`;
  const before = d === t ? items.filter(q => (q.minute ?? 1440) <= m) : items, after = d === t ? items.filter(q => (q.minute ?? 1440) > m) : [];
  return h`<p class="dim">${monthDay(d)}. ${items.length ? `${items.filter(q => q.done).length} of ${items.length} done` : rest ? 'Rest day' : 'Nothing planned'}</p>
    <div class="strip">${weekOf(d).map(x => { const r = store.isRest(x), on = x === d; return h`<button data-act="openday" data-v="${x}" aria-pressed="${String(on)}" aria-label="${full(x)}${r && ', rest day'}">${fmt(x, { weekday: 'narrow' })}<b class="${on ? 'today' : ''}">${r && !on ? icon('moon') : +x.slice(8)}</b></button>`; })}</div>
    <ul>${before.map(slot)}</ul>${d === t && h`<p class="now num" aria-label="Now, ${clock(m)}">${clock(m)}</p>`}<ul>${after.map(slot)}</ul>
    <div class="row wrap small dim" style="margin-top:10px"><button class="link" data-act="new" data-v="${d}">${icon2('plus')}Add a quest</button><button class="link" data-act="rest" data-v="${d}">${icon2(rest ? 'sun' : 'moon')}${rest ? 'End rest day' : 'Make a rest day'}</button></div>`;
}
const START = [['School', 'blue'], ['Robotics', 'orange'], ['Scouting', 'green'], ['Building things', 'plum'], ['Gaming', 'teal'], ['Routine', 'gray']];
const welcome = () => h`<form class="stack" style="padding-top:24px;gap:26px" data-form="start">${installNote()}<div class="gap" style="gap:8px"><h1>Set up your year</h1><p class="dim">Choose what matters, break it into small quests, and check them off. Finishing planned work earns XP and raises your rank. Days off never cost you anything.</p></div>
  <section class="gap"><h2>What are you working on?</h2><div class="pick">${START.map(([name, c]) => h`<button type="button" class="${c}" data-act="pick" data-v="${name}" aria-pressed="${String(ui.picked.has(name))}">${raw(art(c, 180, 90))}<span class="t">${name}</span><span data-tick ${!ui.picked.has(name) && raw('hidden')}>${icon('check')}</span></button>`)}</div></section>
  <section class="gap"><h2>Your first goal, if you have one</h2><input class="text" name="goal" aria-label="Goal" autocomplete="off" placeholder="Something you want done this year"><input class="text" name="quest" aria-label="First quest" autocomplete="off" placeholder="One small thing you can do today"></section>
  <p class="dim small">Everything stays on this device. There's no account, and your goals are never sent anywhere.</p><div class="gap"><button class="btn main wide">Start</button><button type="button" class="btn wide" data-act="import">Open a backup</button>${prefs.get('undo-main') && h`<button type="button" class="btn wide" data-act="undoimport">Undo the last erase</button>`}<button type="button" class="link" style="justify-content:center" data-act="demo">Look around with sample data</button></div></form>`;

// ---------- Sheets
let sheet;
function open(body, { title = '', tall = false, save, cls = '', left = 'Cancel' } = {}) {
  close(); const back = document.activeElement, id = back?.dataset?.id; const d = sheet = document.createElement('dialog'); d.className = tall ? 'tall' : ''; d.setAttribute('aria-label', title || 'Details');
  const top = h`<div class="top"><button type="button" class="link" data-act="close">${left}</button><span class="strong">${title}</span>${save ? h`<button class="link strong">Save</button>` : h`<span></span>`}</div>`;
  d.innerHTML = save ? h`<form novalidate>${top}<div class="in gap" style="gap:16px"><p class="err" role="alert" hidden></p>${body}</div></form>` : h`${title || left !== 'none' ? top : ''}<div class="in gap ${cls}" style="gap:16px">${body}</div>`;
  if (save) { const f = $('form', d); reveal(f); f.addEventListener('input', () => reveal(f)); f.addEventListener('submit', async e => { e.preventDefault(); const b = $('.top button:last-child', d); b.disabled = true; try { await save(values(f)); close(); await generate(); render(); } catch (x) { const p = $('.err', d); p.textContent = x.message; p.hidden = false; p.scrollIntoView({ block: 'nearest' }); b.disabled = false; } }); }
  d.addEventListener('click', e => { if (e.target === d && !save) close(); }); d.addEventListener('close', () => { d.remove(); if (sheet === d) sheet = null; (id && $(`main [data-id="${CSS.escape(id)}"]`) || $('#main')).focus({ preventScroll: true }); });
  document.body.append(d); d.tabIndex = -1; d.showModal(); d.focus(); return d;
}
const close = () => { if (sheet?.open) sheet.close(); };
/** Shows a field only when the one it depends on is set: data-when="name" or "name=value". */
function reveal(f) { for (const e of f.querySelectorAll('[data-when]')) { const [k, v] = e.dataset.when.split('='), x = f.elements[k]; e.hidden = v === undefined ? !(x.type === 'checkbox' ? x.checked : x.value) : !v.split('|').includes(x.value); }
  const g = f.elements.goalID, m = f.elements.milestoneID; if (g && m) { for (const o of m.options) o.hidden = o.disabled = !!o.value && o.dataset.goal !== g.value; if (m.selectedOptions[0]?.disabled) m.value = ''; m.closest('.f').hidden = ![...m.options].some(o => o.value && !o.disabled); } }
const values = f => { const o = {}; for (const e of f.elements) if (e.name) o[e.name] = e.type === 'checkbox' ? e.checked : e.value; const d = $('[data-days]', f); if (d) o.days = d.dataset.days; return o; };
const number = (t, what) => { t = String(t).trim(); if (!t) return undefined; const sep = (1.5).toLocaleString().includes(',') ? ',' : '.', v = Number(sep === ',' ? t.replaceAll('.', '').replace(',', '.') : t.replaceAll(',', '')); if (!Number.isFinite(v)) throw new C.ResolveError(`${what} needs to be a number, like ${(3.7).toLocaleString()}.`); return v; };
const hhmm = m => `${String(Math.floor(m / 60)).padStart(2, '0')}:${String(m % 60).padStart(2, '0')}`, minutes = t => { const [a, b] = t.split(':'); return a * 60 + +b; };
const field = (label, input, when) => h`<label class="f" ${when && raw(`data-when="${when}"`)}><span>${label}</span>${input}</label>`, toggle = (name, label, on) => field(label, h`<input type="checkbox" name="${name}" ${on && raw('checked')}>`);
const select = (name, opts, on) => h`<select name="${name}">${opts.map(([v, t, goal]) => h`<option value="${v}" ${goal && raw(`data-goal="${goal}"`)} ${(on ?? '') === v && raw('selected')}>${t}</option>`)}</select>`, date = (name, v) => h`<input type="date" name="${name}" value="${v}">`;

function questSheet(q, d, id) {
  const r = q.recurrence && C.parseRepeat(q.recurrence), goals = store.goals().filter(g => g.status === 'active' || g.id === q.goalID);
  open(h`<input class="text title" name="title" value="${q.title ?? ''}" autocomplete="off" aria-label="Title" placeholder="What will you do?">
    <div class="card">${field('Size', select('difficulty', ['routine', 'standard', 'major'].map(k => [k, `${cap(k)}, ${C.XP[k]} XP`]), q.difficulty))}${toggle('isPriority', 'Priority', q.isPriority)}</div><p class="dim small">Finish every priority planned for a day to earn a 50 XP bonus.</p>
    <div class="card">${field('Date', date('start', d))}${toggle('timed', 'Set a time', q.startMinute != null)}${field('Time', h`<input type="time" name="time" value="${hhmm(q.startMinute ?? 960)}">`, 'timed')}${field('Length', select('length', [['', 'Not set'], ...[15, 30, 45, 60, 90, 120, 180].map(m => [String(m), `${m} min`])], q.durationMinutes && String(q.durationMinutes)), 'timed')}
      ${field('Repeats', select('repeat', [['', 'Never'], ['daily', 'Every day'], ['weekly', 'Certain days'], ['monthly', 'Monthly']], r?.type))}<div data-when="repeat=weekly">${weekdays(r?.days ?? [weekday(d)])}</div>${field('Day of the month', h`<input type="number" name="monthday" min="1" max="31" inputmode="numeric" value="${r?.day ?? +d.slice(8)}">`, 'repeat=monthly')}<label class="f" data-when="repeat"><span>Set an end date</span><input type="checkbox" name="ends" ${q.end && raw('checked')}></label><label class="f" data-when="ends"><span>Ends</span>${date('end', q.end ?? addDays(d, 90))}</label></div>
    <div class="card">${field('Goal', select('goalID', [['', 'None'], ...goals.map(g => [g.id, g.title])], q.goalID))}${field('Milestone', select('milestoneID', [['', 'None'], ...goals.flatMap(g => g.milestones.map(m => [m.id, m.title, g.id]))], q.milestoneID))}${field('Category', select('categoryID', [['', 'Same as goal'], ...store.categories().map(c => [c.id, c.name])], q.categoryID))}</div>
    <textarea name="notes" aria-label="Notes" placeholder="Notes">${q.notes ?? ''}</textarea>`, { title: id ? 'Edit quest' : 'New quest', tall: true, async save(v) {
    if (v.repeat === 'weekly' && !v.days) throw new C.ResolveError('Choose at least one day.'); if (v.repeat === 'monthly' && !(+v.monthday >= 1 && +v.monthday <= 31 && Number.isInteger(+v.monthday))) throw new C.ResolveError('Choose a day from 1 to 31.');
    await store.saveQuest({ ...v, startMinute: v.timed && v.time ? minutes(v.time) : null, durationMinutes: v.length ? +v.length : null, recurrence: { '': null, daily: 'daily', weekly: `weekly:${v.days}`, monthly: `monthly:${+v.monthday}` }[v.repeat], end: v.ends ? v.end : null }, id);
  } });
}
function goalSheet(g, id) {
  open(h`<input class="text title" name="title" value="${g.title ?? ''}" autocomplete="off" aria-label="Title" placeholder="What do you want to achieve?"><div class="card">${field('Category', select('categoryID', [['', 'None'], ...store.categories().map(c => [c.id, c.name])], g.categoryID))}${field('Starts', date('start', g.start))}${toggle('dated', 'Set a target date', g.target)}${field('Target date', date('target', g.target ?? `${store.today.slice(0, 4)}-12-31`), 'dated')}</div>
    <div class="card">${toggle('tracked', 'Track a number', g.metricTarget != null)}${[['metricStart', 'Starting from', g.metricStart ?? 0], ['metricCurrent', 'Now', g.metricCurrent ?? 0], ['metricTarget', 'Target', g.metricTarget ?? '']].map(([k, t, v]) => field(t, h`<input name="${k}" inputmode="decimal" autocomplete="off" value="${v === '' ? '' : n(v)}">`, 'tracked'))}${field('Unit', h`<input name="unit" autocomplete="off" value="${g.unit ?? ''}" placeholder="badges, pages, GPA">`, 'tracked')}</div><p class="dim small">Skip this if the goal doesn't have a number. Milestones can show progress instead.</p>
    <div class="card">${toggle('isMajor', 'Major yearly goal', g.isMajor)}</div><p class="dim small">A major yearly goal earns 2,000 XP when you complete it.</p><textarea name="notes" aria-label="Notes" placeholder="Notes">${g.notes ?? ''}</textarea>`, { title: id ? 'Edit goal' : 'New goal', tall: true, async save(v) {
    if (v.tracked && !v.metricTarget.trim()) throw new C.ResolveError('Add a target number, or turn off Track a number.');
    await store.saveGoal({ ...v, target: v.dated ? v.target : null, metricStart: v.tracked ? number(v.metricStart, 'Starting from') : null, metricCurrent: v.tracked ? number(v.metricCurrent, 'Now') : null, metricTarget: v.tracked ? number(v.metricTarget, 'Target') : null }, id);
  } });
}
function stoneSheet(goalID, m = { earnsXP: true }) {
  open(h`<input class="text title" name="title" value="${m.title ?? ''}" autocomplete="off" aria-label="Title" placeholder="What will you reach?"><input class="text" name="criteria" value="${m.criteria ?? ''}" autocomplete="off" aria-label="Done when" placeholder="How will you know it's done?"><div class="card">${toggle('dated', 'Set a date', m.target)}${field('Date', date('target', m.target ?? addDays(store.today, 30)), 'dated')}${toggle('earnsXP', 'Big enough to earn 500 XP', m.earnsXP)}</div><p class="dim small">Use 500 XP for something that takes about a month.</p>${m.id && h`<button type="button" class="link bad" data-act="deletestone" data-id="${m.id}">Delete milestone</button>`}`,
    { title: m.id ? 'Edit milestone' : 'New milestone', tall: true, save: v => store.saveMilestone(goalID, { ...v, target: v.dated ? v.target : null }, m.id) });
}
function detailSheet(id) {
  const q = store.item(id); if (!q) return; const past = store.history(q.questID).filter(x => x.id !== id).slice(0, 8), fact = (k, v) => v && h`<dt>${k}</dt><dd class="t">${v}</dd>`;
  open(h`${poster(q.color, h`<span class="row strong"><span>${q.category ?? cap(q.difficulty)}</span><span class="fig">${q.xp} XP</span></span><h1 class="t">${q.title}</h1>`, { cls: 'mini ' + state(q) })}<dl class="facts" style="margin:0">${fact('When', join(full(q.day), q.minute != null && clock(q.minute), q.duration && `${q.duration} min`))}${fact('Moved', q.day !== q.original && `From ${short(q.original)}`)}${fact('Size', `${cap(q.difficulty)}, ${q.xp} XP`)}${fact('Repeats', repeatText(q.recurrence))}${fact('Category', q.category)}${fact('Goal', q.goal)}${fact('Milestone', q.milestone)}</dl>${q.notes && h`<p class="t dim" style="white-space:pre-wrap">${q.notes}</p>`}
    <div class="gap">${(q.status !== 'pending' || q.day <= store.today) && h`<button class="btn main wide" data-act="toggle" data-id="${id}">${q.status === 'pending' ? 'Complete' : 'Undo'}</button>`}${q.status === 'pending' && h`<div class="two"><button class="btn" data-act="to" data-id="${id}" data-v="${addDays(store.today, 1)}">Tomorrow</button><button class="btn" data-act="skip" data-id="${id}">Skip</button></div><div class="card"><label class="f"><span>Move to</span><input type="date" data-change="to" data-id="${id}" value="${q.day}"></label><label class="f"><span>Priority</span><input type="checkbox" data-change="priority" data-id="${id}" ${q.isPriority && raw('checked')}></label></div>`}</div>
    ${past.length ? h`<section class="gap" style="gap:6px"><h2>History</h2>${past.map(x => h`<div class="row small"><span>${fmt(x.day, { weekday: 'short', month: 'short', day: 'numeric' })}</span><span class="dim">${x.done ? 'Done' : 'Skipped'}</span></div>`)}</section>` : ''}<div class="row"><button class="link strong" data-act="edit" data-id="${id}">Edit</button><button class="link bad" data-act="stop" data-id="${q.questID}">Stop this quest</button></div>`, { left: 'Done' });
}
function ask(title, text, buttons) { return new Promise(ok => { const d = open(h`<h2>${title}</h2><p class="dim">${text}</p><div class="gap">${buttons.map(([t, cls], i) => h`<button class="btn wide ${cls ?? ''}" data-pick="${i}">${t}</button>`)}<button class="btn wide" data-act="close">Cancel</button></div>`, { left: 'none', cls: 'ask' }); let v = -1; $('.ask', d).style.paddingTop = '24px'; d.addEventListener('click', e => { const b = e.target.closest('[data-pick]'); if (b) { v = +b.dataset.pick; close(); } }); d.addEventListener('close', () => ok(v)); }); }
const menu = items => open(h`<div class="gap" style="padding-top:20px">${items.map(([t, attr]) => h`<button class="btn wide" ${raw(attr)}>${t}</button>`)}<button class="btn wide" data-act="close">Cancel</button></div>`, { left: 'none' });
function categorySheet(c = {}) {
  open(h`<input class="text title" name="name" value="${c.name ?? ''}" autocomplete="off" aria-label="Name" placeholder="Name"><div class="card">${field('Color', select('color', ['blue', 'orange', 'green', 'plum', 'teal', 'gray'].map(x => [x, cap(x)]), c.color ?? 'blue'))}</div>${c.id && h`<button type="button" class="link bad" data-act="archivecategory" data-id="${c.id}">Archive category</button>`}`, { title: c.id ? 'Edit category' : 'New category', save: v => store.saveCategory(v.name, v.color, c.id) });
}

// ---------- Backups
async function exportBackup() {
  const text = store.backup(), file = new File([text], `Resolve ${store.today}.json`, { type: 'application/json' }), kept = () => { if (key === 'main') prefs.set('exported', Math.floor(Date.now() / 1000)); render(); };
  if (ios && navigator.canShare?.({ files: [file] })) { try { await navigator.share({ files: [file] }); kept(); return; } catch (e) { if (e.name === 'AbortError') return; } }
  const a = document.createElement('a'); a.href = URL.createObjectURL(file); a.download = file.name; a.click(); setTimeout(() => URL.revokeObjectURL(a.href), 60000); kept();
}
function importBackup() {
  const i = document.createElement('input'); i.type = 'file'; i.accept = '.json,application/json';
  i.onchange = () => run(async () => {
    const text = await i.files[0].text(), b = C.decode(text), fresh = !store.s.profile.onboarded;
    const pick = fresh ? 1 : await ask('Open this backup?', `Saved ${new Date(b.exportedAt * 1000).toLocaleString(undefined, { dateStyle: 'medium', timeStyle: 'short' })}, with ${b.goals.length} goals, ${b.quests.length} quests and ${n(C.balance(b.ledger))} XP. A copy of what's here now is kept first.`, [["Combine with what's here", 'main'], ["Replace what's here", 'bad']]);
    if (pick < 0) return; await write(`before-import-${key}`, store.s); prefs.set(`undo-${key}`, '1'); await store.restore(text, pick ? 'replace' : 'merge'); await store.finishOnboarding(); toast('Backup opened.');
  });
  i.click();
}

// ---------- Actions
let toastTimer; function toast(text, label, act) { const t = $('#toast'); t.innerHTML = h`<div>${text}${label && h`<button class="link strong under" data-act="${act}">${label}</button>`}</div>`; clearTimeout(toastTimer); if (!label) toastTimer = setTimeout(() => t.textContent = '', 4000); }
async function run(f) { try { await f(); await generate(); } catch (e) { if (!(e instanceof C.ResolveError)) console.error(e.name); toast(e instanceof C.ResolveError ? e.message : 'Something went wrong. Nothing was changed.'); } render(); }
const draft = () => store.s.quests, blank = d => ({ difficulty: 'standard', start: d });
const ACTS = {
  toggle: b => { const q = store.item(b.dataset.id); if (sheet) close(); return run(() => q.status === 'pending' ? store.complete(q.id) : store.undo(q.id)); },
  skip: b => { close(); return run(() => store.skip(b.dataset.id)); }, to: b => { close(); return run(() => store.reschedule(b.dataset.id, b.dataset.v)); }, detail: b => detailSheet(b.dataset.id), new: b => { const d = b.dataset.v ?? store.today; questSheet(blank(d), d); }, close,
  edit: b => { const o = store.item(b.dataset.id), q = draft().find(q => q.id === o.questID); questSheet({ ...q, isPriority: o.isPriority }, q.recurrence ? q.start : o.day, q.id); },
  stop: async b => { const q = draft().find(q => q.id === b.dataset.id); if (await ask(`Stop "${q.title}"?`, 'Anything still planned is removed. What you finished, and its XP, stays.', [['Stop quest', 'bad']]) === 0) await run(() => store.archiveQuest(q.id)); },
  rest: b => run(() => store.setRest(b.dataset.v, !store.isRest(b.dataset.v))), more: () => menu([['Reflection', 'data-go="reflection"'], ['Insights', 'data-go="insights"'], ['Settings', 'data-go="settings"']]),
  newgoal: () => goalSheet({ start: store.today, target: `${store.today.slice(0, 4)}-12-31`, isMajor: true }), editgoal: b => goalSheet(store.s.goals.find(g => g.id === b.dataset.id), b.dataset.id), goalquest: b => questSheet({ ...blank(store.today), goalID: b.dataset.id }, store.today),
  goalmenu: b => { const g = store.s.goals.find(g => g.id === b.dataset.id), a = k => `data-act="${k}" data-id="${esc(g.id)}"`; menu([['Edit goal', a('editgoal')], ['New quest for this goal', a('goalquest')], [g.status === 'archived' ? 'Restore goal' : 'Archive goal', a('archivegoal')]]); },
  archivegoal: b => { const g = store.s.goals.find(g => g.id === b.dataset.id); close(); return run(() => store.setGoalArchived(g.id, g.status !== 'archived')); },
  goaldone: async b => { const g = store.s.goals.find(g => g.id === b.dataset.id), on = !!b.dataset.v; if (!on || await ask('Is this goal finished?', g.isMajor ? "You'll earn 2,000 XP once. You can undo this." : 'You can undo this.', [['Complete goal', 'main']]) === 0) await run(() => store.setGoalCompleted(g.id, on)); },
  stone: b => stoneSheet(b.dataset.goal, store.s.milestones.find(m => m.id === b.dataset.id)), stonedone: b => run(() => store.setMilestoneCompleted(b.dataset.id, !!b.dataset.v)), deletestone: b => { close(); return run(() => store.deleteMilestone(b.dataset.id)); },
  filter: b => { ui.filter = b.dataset.v; render(); }, weeks: b => { ui.weeks = +b.dataset.v; render(); }, allxp: () => { ui.allXP = !ui.allXP; render(); }, target: b => run(() => store.setWeeklyTarget(+b.dataset.v, store.today)),
  mode: b => { ui.mode = b.dataset.v; return run(async () => {}); }, move: b => { ui.day = addDays(ui.day ?? store.today, +b.dataset.v * (ui.mode === 'week' ? 7 : 1)); return run(async () => {}); }, gotoday: () => { ui.day = null; render(); }, openday: b => { ui.day = b.dataset.v; ui.mode = 'day'; return run(async () => {}); },
  weekly: b => { ui.weekly = !!b.dataset.v; ui.offset = 0; render(); }, offset: b => { ui.offset = Math.min(0, ui.offset + +b.dataset.v); render(); }, theme: b => { prefs.set('theme', b.dataset.v || null); theme(); render(); },
  weekday: b => { const box = b.closest('[data-days]'), on = new Set(box.dataset.days.split(',').filter(Boolean).map(Number)), d = +b.dataset.v; on.has(d) ? on.delete(d) : on.add(d); const list = [...on].sort((x, y) => x - y); if (!sheet) return run(() => store.updateProfile({ restWeekdays: list })); box.dataset.days = list.join(); b.setAttribute('aria-pressed', on.has(d)); },
  category: b => categorySheet(store.s.categories.find(c => c.id === b.dataset.id)), archivecategory: b => { close(); return run(() => store.archiveCategory(b.dataset.id)); },
  export: () => exportBackup(), import: importBackup, demo: () => run(() => load(true)), mine: () => run(() => load(false)), resetdemo: () => run(async () => { await write('demo', C.demo(store.today)); await load(true); toast('Sample data reset.'); }),
  undoimport: async () => { if (await ask('Go back to the earlier copy?', 'This puts back what you had just before the last import or erase. Anything added since then is removed.', [['Go back', 'bad']]) === 0) await run(async () => { const old = await read(`before-import-${key}`); await write(key, old.state); prefs.set(`undo-${key}`, null); shown = ''; await load(key === 'demo'); toast('Your earlier copy is back.'); }); },
  erase: async () => { if (await ask('Erase everything?', 'This removes your goals, quests, XP and reflections from this device. One copy is kept so you can undo it, but back up first if you might want them later.', [['Erase everything', 'bad']]) === 0) await run(async () => { await write('before-import-main', store.s); prefs.set('undo-main', '1'); await write('main', C.emptyState(Date.now() / 1000)); await load(false); go('today'); }); },
  pick: b => { const v = b.dataset.v, on = !ui.picked.has(v); on ? ui.picked.add(v) : ui.picked.delete(v); b.setAttribute('aria-pressed', on); $('[data-tick]', b).hidden = !on; }, update: () => { navigator.serviceWorker.getRegistration().then(r => r?.waiting?.postMessage('update')); },
};
const CHANGES = { demo: e => run(() => load(e.checked)), priority: e => run(() => store.setPriority(e.dataset.id, e.checked)), to: e => { if (C.isDay(e.value)) { close(); run(() => store.reschedule(e.dataset.id, e.value)); } } };
const FORMS = {
  metric: f => run(() => store.setMetric(f.dataset.id, number(f.elements.v.value, 'This') ?? NaN)), reflection: f => run(async () => { await store.saveReflection(f.dataset.day, ui.weekly, values(f)); toast('Saved.'); }),
  start: f => { const v = values(f); return run(async () => {
    for (const [name, c] of START) if (ui.picked.has(name)) await store.saveCategory(name, c); const categoryID = ui.picked.size === 1 ? store.categories()[0].id : null; let goalID;
    if (v.goal.trim()) goalID = await store.saveGoal({ title: v.goal, start: store.today, target: `${store.today.slice(0, 4)}-12-31`, isMajor: true, categoryID }); if (v.quest.trim()) await store.saveQuest({ ...blank(store.today), title: v.quest, isPriority: true, goalID, categoryID });
    await store.finishOnboarding(); navigator.storage?.persist?.(); scrollTo(0, 0);
  }); },
};
document.addEventListener('click', e => { const b = e.target.closest('[data-act],[data-go]'); if (!b || b.disabled) return; if (b.dataset.go) { if (b.tagName === 'A') e.preventDefault(); close(); go(b.dataset.go); } else ACTS[b.dataset.act](b); });
document.addEventListener('change', e => { const k = e.target.dataset?.change; if (k) CHANGES[k](e.target); });
document.addEventListener('submit', e => { const k = e.target.dataset.form; if (k) { e.preventDefault(); document.activeElement?.blur(); FORMS[k](e.target); } });

// ---------- Drawing and moving around
const go = to => { if (location.hash === '#' + to) { scrollTo(0, 0); if (to === 'calendar') { ui.day = null; render(); } } else location.hash = to; };
const TABS = [['today', 'Today'], ['goals', 'Goals'], ['calendar', 'Calendar'], ['rank', 'Rank']];
let shown = '';
function render() {
  const main = $('#main'), foot = $('#foot'), ready = store.s.profile.onboarded, tier = ready && ui.route === 'rank' ? TIER[Math.floor(store.standing.index / 3)] : null; document.body.classList.toggle('ranked', !!tier); document.body.style.setProperty('--sky', tier ? tier[1] : ''); const kind = ready ? `${ui.route}/${ui.arg}` : 'welcome', same = kind === shown, y = scrollY, f = document.activeElement, sel = f?.closest?.('main') && f.dataset && (f.dataset.id ? `[data-act="${f.dataset.act}"][data-id="${CSS.escape(f.dataset.id)}"]` : f.dataset.act ? `[data-act="${f.dataset.act}"]${f.dataset.v !== undefined ? `[data-v="${CSS.escape(f.dataset.v)}"]` : ''}` : null);
  if (same && (kind === 'welcome' || (ui.route === 'reflection' && main.contains(f) && f.tagName === 'TEXTAREA'))) return;   // don't wipe what's being typed
  main.innerHTML = ready ? h`${key === 'demo' && h`<div class="note row"><span class="strong">Sample data</span><button class="link under" data-act="mine">Use my own</button></div>`}${SCREENS[ui.route]()}` : welcome();
  foot.innerHTML = ready ? h`<nav aria-label="Main"><div class="in">${TABS.map(([r, t]) => h`<a href="#${r}" data-go="${r}" ${(ui.route === r || (r === 'goals' && ui.route === 'goal') || (r === 'today' && ['insights', 'reflection', 'settings'].includes(ui.route))) && raw('aria-current="page"')}>${icon(r)}${t}</a>`)}<button data-act="new">${icon('plus')}New quest</button></div></nav>` : '';
  scrollTo(0, same ? y : 0); if (same && sel) $(sel, main)?.focus({ preventScroll: true }); else if (!same && shown) main.focus({ preventScroll: true }); shown = kind;
  if (store.rankUp != null && !sheet) { const i = store.rankUp; store.rankUp = null; open(h`${emblem(i, 176)}<h1>${C.rankName(i)}</h1><p class="dim">You reached a new rank by finishing what you planned.</p><button class="btn main wide" data-act="close">Continue</button>`, { left: 'none', cls: 'pop' }); }
}
function route() { const [r, a] = location.hash.slice(1).split('/'); ui.route = SCREENS[r] ? r : 'today'; ui.arg = a ?? null; if (ui.route !== 'calendar') ui.day = null; close(); run(async () => {}); }
function theme() { const t = prefs.get('theme'); if (t) document.documentElement.dataset.theme = t; else delete document.documentElement.dataset.theme; document.querySelectorAll('meta[name=theme-color]').forEach((m, i) => m.content = (t ? t === 'dark' : i) ? '#000000' : '#ffffff'); }

let lastDay; const wake = async () => { if (!store || document.hidden) return; await reload(); if (store.today !== lastDay) { lastDay = store.today; ui.day = null; await run(async () => {}); } else if (ui.route === 'calendar' && ui.mode === 'day' && !sheet) render(); };
addEventListener('hashchange', route); document.addEventListener('visibilitychange', wake); addEventListener('pageshow', wake); setInterval(wake, 30000);
theme();
try {
  db = await openDB(); await load(prefs.get('demo') === '1'); lastDay = store.today; route();
} catch { $('#main').innerHTML = h`<div class="gap" style="padding-top:60px"><h1>Your data couldn't be opened</h1><p class="dim">Nothing has been deleted. Close Resolve and open it again. Private Browsing can also cause this.</p></div>`; }
if ('serviceWorker' in navigator && (location.protocol === 'https:' || ['localhost', '127.0.0.1'].includes(location.hostname))) {
  const had = !!navigator.serviceWorker.controller, r = await navigator.serviceWorker.register('sw.js', { updateViaCache: 'none' }).catch(() => null), ready = () => toast('An update is ready.', 'Update', 'update');
  if (r) { if (r.waiting && had) ready(); r.addEventListener('updatefound', () => { const w = r.installing; w?.addEventListener('statechange', () => { if (w.state === 'installed' && navigator.serviceWorker.controller) ready(); }); }); document.addEventListener('visibilitychange', () => { if (!document.hidden) r.update().catch(() => {}); }); }
  if (had) navigator.serviceWorker.addEventListener('controllerchange', () => location.reload(), { once: true });
}
