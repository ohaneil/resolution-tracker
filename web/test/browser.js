// Drives the real app in a browser. With `python3 -m http.server 4173 --directory web` running, open http://localhost:4173 and run this in the console: await import("/test/browser.js"); console.log(await resolveTest)
// It works in a private copy of the sample and main data on that address, so never run it where you keep real goals.
window.resolveTest = (async () => {
  const $ = s => document.querySelector(s), wait = ms => new Promise(r => setTimeout(r, ms)), log = [], ok = (c, m) => log.push((c ? 'ok   ' : 'FAIL ') + m);
  // Waits for the result, not for a fixed time: a browser slows timers down in a tab that isn't in front.
  const need = async f => { const end = performance.now() + 6000; for (;;) { const v = f(); if (v || performance.now() > end) return v; await wait(30); } }, until = async (f, m) => ok(!!await need(f), m);
  const btn = (t, r = document) => [...r.querySelectorAll('button')].find(b => b.textContent.trim() === t), go = async r => { location.hash = r; await wait(250); }, set = (n, v) => { const e = $(`dialog [name=${n}]`); e.type === 'checkbox' ? e.checked = v : e.value = v; e.dispatchEvent(new Event('input', { bubbles: true })); };
  const save = async () => { $('dialog .top button:last-child').click(); await need(() => !$('dialog') || !$('.err').hidden && !$('dialog .top button:last-child').disabled); await wait(60); }, xp = async v => { await go('rank'); await need(() => $('#xp')?.textContent === `${v} lifetime XP`); ok($('#xp').textContent === `${v} lifetime XP`, `XP is ${v} (${$('#xp').textContent})`); await go('today'); };
  const has = t => $('#main').textContent.includes(t), chk = t => $(`[aria-label$="${t}"].check`);
  ok(!!btn('Start'), 'starts at setup'); btn('School').click(); $('[name=goal]').value = 'Synthetic <b>goal</b>'; $('[name=quest]').value = 'Synthetic "quest"'; btn('Start').click(); await until(() => $('#summary'), 'setup finishes');
  ok(has('Synthetic "quest"') && !$('#main b'), 'typed text is shown as text, never as code');
  const c = () => $('.quest.big .check'); c().click(); c().click(); c().click(); await wait(400); const on = c().classList.contains('on'); ok(on, 'three rapid taps end as done'); await xp(80);
  c().click(); await wait(200); await xp(0); c().click(); await wait(200); await xp(80);
  btn('New quest', $('footer')).click(); await wait(100); await save(); ok(!$('.err').hidden, 'a quest needs a title'); set('title', 'Repeats'); set('repeat', 'weekly'); ok($('[data-when="repeat=weekly"]').hidden === false && $('[data-when="repeat=monthly"]').hidden, 'only the matching repeat fields show');
  set('timed', true); set('time', '07:30'); set('difficulty', 'routine'); await save(); ok(!$('dialog') && has('Repeats'), 'a repeating quest appears today');
  await go('calendar'); $('[data-act=mode][data-v=day]').click(); await wait(250); await until(() => has('7:30'), 'Day view shows its time'); $('[data-act=move][data-v="1"]').click(); await wait(250); await until(() => !has('Repeats'), 'it is not on the next day'); $('[data-act=gotoday]').click(); await wait(100);
  await go('goals'); btn('New goal').click(); await wait(100); set('title', 'Numbers'); set('tracked', true); set('metricTarget', 'abc'); await save(); ok(/number/.test($('.err')?.textContent), 'a bad number is explained'); set('metricTarget', '12.5'); await save(); await until(() => has('Target 12.5'), 'a number goal shows progress');
  [...document.querySelectorAll('.wall .poster')].find(g => g.textContent.includes('Numbers')).click(); await need(() => $('[name=v]')); $('[name=v]').value = '6.25'; btn('Update').click(); await wait(250); await until(() => $('.hero .meter i').style.width === '50%', 'updating the number moves the bar to 50%');
  btn('Add').click(); await wait(100); set('title', 'Halfway'); await save(); (await need(() => $('[aria-label="Complete Halfway"]'))).click(); await until(() => $('dialog h1')?.textContent === 'Bronze II', 'a milestone brings up the new rank'); btn('Continue').click(); await wait(150); $('[name=v]').value = '8'; btn('Update').click(); await until(() => $('.plot') && has('steady pace'), 'the goal shows its chart'); await xp(580);
  c().closest('.quest').querySelector('.body').click(); await wait(100); ok(!!$('dialog .facts'), 'details open'); btn('Done').click(); await wait(100);
  $('[aria-label="Complete Repeats"]').closest('li').querySelector('.body').click(); await wait(100); btn('Tomorrow').click(); await until(() => !has('Repeats'), 'moving to tomorrow clears it from today'); await xp(580);
  await go('reflection'); $('[data-act=weekly][data-v="1"]').click(); await wait(100); $('[name=wentWell]').value = 'x'; btn('Save').click(); await wait(250); await xp(630);
  await go('rank'); ok($('.ladder .here') && $('.split') && !$('.bars'), 'Rank shows its charts, and no weekly bars until there is a past week'); await go('insights'); ok(has('planned quests'), 'Insights opens'); await go('settings'); ok(has('Back up now'), 'Settings opens');
  btn('Erase everything').click(); await need(() => $('dialog [data-pick]')); $('dialog [data-pick]').click(); await until(() => btn('Start') && btn('Undo the last erase'), 'erasing returns to setup and offers a way back');
  btn('Undo the last erase').click(); await need(() => $('dialog [data-pick]')); $('dialog [data-pick]').click(); await need(() => $('footer nav')); await xp(630);
  return log.join('\n');
})();
