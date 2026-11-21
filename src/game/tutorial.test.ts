import assert from 'node:assert/strict';
import fs from 'node:fs';
import path from 'node:path';
import { CLEAR_DELAY, TUTORIAL_STEPS, TutorialController, pickText } from './tutorial';

const langs = ['en', 'ru'] as const;

// --- the script itself ---
{
  assert.ok(TUTORIAL_STEPS.length >= 14, 'a full tutorial');
  assert.equal(TUTORIAL_STEPS[0].id, 'intro');
  assert.equal(TUTORIAL_STEPS[TUTORIAL_STEPS.length - 1].id, 'finale');
  assert.equal(new Set(TUTORIAL_STEPS.map((s) => s.id)).size, TUTORIAL_STEPS.length, 'unique step ids');

  // Every mechanic the game has is covered by a step.
  const ids = TUTORIAL_STEPS.map((s) => s.id);
  for (const need of ['move', 'attack', 'block', 'counter', 'dash', 'ability_whirlwind', 'ability_pilum', 'special', 'grab', 'rage', 'crowd', 'weapons', 'archers', 'bosses']) {
    assert.ok(ids.includes(need), `step "${need}" exists`);
  }

  // Keyboard / mouse wording is for the PC build only.
  const singleKey = /(?<![A-Za-z'])[EQRFGT](?![A-Za-z'])/; // case-sensitive: "Can't" is not the T key
  const words = /WASD|Shift|mouse|keyboard|click|\bkeys?\b|LMB|RMB|мыш|клавиш|ЛКМ|ПКМ|цифр/i;
  const kbd = { test: (t: string): boolean => singleKey.test(t) || words.test(t) };
  for (const s of TUTORIAL_STEPS) {
    for (const lang of langs) {
      assert.ok(s.title[lang].length > 2, `${s.id} title (${lang})`);
      for (const platform of ['pc', 'touch'] as const) {
        const body = s.teach[platform][lang];
        assert.ok(body.length > 20, `${s.id}/${platform}/${lang} has text`);
        // Short & readable: no walls of text.
        assert.ok(body.length <= 300, `${s.id}/${platform}/${lang} is ${body.length} chars (max 300)`);
        assert.ok(body.split('\n').length <= 4, `${s.id}/${platform}/${lang} has at most 4 lines`);
        if (platform === 'touch') {
          assert.ok(!kbd.test(body), `${s.id}/touch/${lang} must not mention the keyboard or mouse: "${body}"`);
          assert.ok(!kbd.test(s.title[lang]), `${s.id} title must not mention keys`);
        }
        if (s.task) {
          const t = s.task.text[platform][lang];
          assert.ok(t.length > 4 && t.length <= 60, `${s.id} task text is short`);
          if (platform === 'touch') assert.ok(!kbd.test(t), `${s.id} touch task has no keys`);
        }
      }
    }
    if (s.task) {
      assert.ok(s.task.need >= 1);
      assert.ok(s.setup.length >= 1, `${s.id} prepares the arena for its task`);
    }
  }
  // Steps that teach a key on PC say which one.
  const pcBody = (id: string) => TUTORIAL_STEPS.find((s) => s.id === id)!.teach.pc.en;
  assert.match(pcBody('dash'), /Shift/);
  assert.match(pcBody('special'), /\bQ\b/);
  assert.match(pcBody('grab'), /\bG\b/);
  assert.match(pcBody('rage'), /\bF\b/);
  assert.match(pcBody('crowd'), /\bT\b/);
  assert.match(pcBody('ability_whirlwind'), /\bE\b/);
  assert.match(pcBody('ability_pilum'), /\bR\b/);
}

// --- flow: popup → task → clear flash → next step ---
{
  const c = new TutorialController(false);
  assert.equal(c.blocking, true, 'a popup freezes the world');
  assert.equal(c.phase, 'teach');
  assert.deepEqual(c.consumeSetups(), TUTORIAL_STEPS[0].setup, 'the first step prepares the arena');
  assert.deepEqual(c.consumeSetups(), [], 'setups are handed out once');

  // Intro has no task: dismissing goes straight on.
  c.dismiss();
  assert.equal(c.stepIndex, 1);
  assert.equal(c.phase, 'teach');
  assert.deepEqual(c.consumeSetups(), TUTORIAL_STEPS[1].setup);

  // Events during the popup do not count.
  c.emit({ type: 'moved', amount: 50 });
  assert.equal(c.progress, 0);
  c.dismiss();
  assert.equal(c.phase, 'task');
  assert.equal(c.blocking, false, 'the world runs while you do the task');

  // Wrong event types are ignored; fractional metres accumulate.
  c.emit({ type: 'dummyHit' });
  assert.equal(c.progress, 0);
  c.emit({ type: 'moved', amount: 5.5 });
  c.emit({ type: 'moved', amount: 5.5 });
  assert.equal(c.phase, 'task');
  c.emit({ type: 'moved', amount: 5 });
  assert.equal(c.progress, 12, 'progress is capped at the goal');
  assert.equal(c.phase, 'clear');

  // The "done!" flash, then the next step's popup.
  c.update(CLEAR_DELAY - 0.1);
  assert.equal(c.phase, 'clear');
  c.update(0.2);
  assert.equal(c.stepIndex, 2);
  assert.equal(c.phase, 'teach');
  assert.equal(c.progress, 0);
  assert.deepEqual(c.consumeSetups(), TUTORIAL_STEPS[2].setup, 'the next step spawns its actors');
  c.emit({ type: 'dummyHit' });
  assert.equal(c.progress, 0, 'late events from the previous scene do not leak in');
}

// --- eventId filtering (two different abilities) ---
{
  const c = new TutorialController(true);
  const idx = TUTORIAL_STEPS.findIndex((s) => s.id === 'ability_whirlwind');
  for (let i = 0; i < idx; i++) {
    c.dismiss();
    const t = TUTORIAL_STEPS[i].task;
    if (t) {
      c.emit({ type: t.event, id: t.eventId, amount: t.need });
      c.update(CLEAR_DELAY + 0.01);
    }
  }
  assert.equal(c.step.id, 'ability_whirlwind');
  c.dismiss();
  c.emit({ type: 'ability', id: 'pilum_volley' });
  assert.equal(c.phase, 'task', 'the wrong ability does not complete the task');
  c.emit({ type: 'ability', id: 'whirlwind' });
  assert.equal(c.phase, 'clear');
}

// --- skip, finish, full playthrough, views ---
{
  const s = new TutorialController(false);
  s.skip();
  assert.equal(s.finished, true);
  assert.equal(s.blocking, false);
  s.emit({ type: 'moved', amount: 99 });
  s.dismiss();
  assert.equal(s.finished, true);

  const c = new TutorialController(false);
  const visited: string[] = [];
  for (let guard = 0; guard < 200 && !c.finished; guard++) {
    visited.push(c.step.id);
    c.dismiss();
    if (c.finished) break;
    if (c.phase === 'task') {
      const t = c.step.task!;
      c.emit({ type: t.event, id: t.eventId, amount: t.need });
      assert.equal(c.phase, 'clear');
      c.update(CLEAR_DELAY + 0.01);
    }
  }
  assert.equal(c.finished, true, 'the tutorial can be completed');
  assert.deepEqual(visited, TUTORIAL_STEPS.map((x) => x.id), 'every step is visited exactly once, in order');

  // Views: right language, right platform, right button.
  const pc = new TutorialController(false);
  const touch = new TutorialController(true);
  pc.dismiss();
  touch.dismiss();
  const vp = pc.view('ru');
  const vt = touch.view('ru');
  assert.equal(vp.title, 'Ноги в руки');
  assert.match(vp.text, /WASD/);
  assert.match(vt.text, /стик/i);
  assert.ok(!/WASD/.test(vt.text));
  assert.equal(pc.view('en').button, 'Got it');
  assert.equal(pc.view('ru').button, 'Понял');
  assert.equal(vp.total, TUTORIAL_STEPS.length);
  assert.equal(pickText(TUTORIAL_STEPS[1].teach, true, 'en'), TUTORIAL_STEPS[1].teach.touch.en);

  // The last popup has its own button.
  const last = new TutorialController(false);
  while (last.step.id !== 'finale') {
    last.dismiss();
    const t = last.step.task;
    if (last.phase === 'task' && t) {
      last.emit({ type: t.event, id: t.eventId, amount: t.need });
      last.update(CLEAR_DELAY + 0.01);
    }
  }
  assert.equal(last.view('ru').button, 'В меню');
  last.dismiss();
  assert.equal(last.finished, true, 'closing the last popup ends the tutorial');
}

// --- integration: the engine feeds every task's event, and the main game has no hints ---
{
  const root = process.cwd();
  const read = (f: string): string => fs.readFileSync(path.join(root, f), 'utf8');
  const engine = read('src/game/engine.ts');
  const hud = read('src/components/HudOverlay.tsx');
  const touch = read('src/components/TouchControls.tsx');

  // Every event type a task waits for is emitted somewhere in the engine.
  const events = new Set(TUTORIAL_STEPS.flatMap((s) => (s.task ? [s.task.event] : [])));
  for (const ev of events) {
    if (ev === 'moved') {
      assert.match(engine, /type: 'moved'/, 'distance run is tracked');
    } else {
      assert.ok(engine.includes(`this.tEmit('${ev}'`), `engine emits "${ev}"`);
    }
  }
  assert.match(engine, /tutorialRole === 'dummy'/, 'dummies stand still');
  assert.match(engine, /if \(this\.tutorial\?\.blocking\)/, 'popups freeze the world');
  assert.match(engine, /Nobody dies in training/, 'no deaths in the training level');
  assert.match(engine, /if \(this\.tutorial\) this\.updateTutorial\(dt\)/, 'the tutorial replaces the wave director');

  // Normal play has no hints: no hover tag, no prompt stack, no key legend, no keyboard banner.
  assert.ok(!hud.includes('Hover Grab Hint Tag'), 'hover hint tag removed');
  assert.ok(!hud.includes('hud.summonAt') && !hud.includes('hud.backstabReady') && !hud.includes('hud.shoveAt'), 'contextual prompts removed');
  assert.ok(!hud.includes('LegendRow'), 'key legend removed');
  assert.ok(!engine.includes('Hold RMB to Block'), 'start banner no longer teaches keys');
  assert.ok(!engine.includes('HUG THE WALL'), 'no instructional floating text');

  // The touch controls use the combat-fan layout (all buttons on the right; the left half is clear).
  assert.ok(touch.includes('fitFanSizes') && touch.includes('fanLayout'), 'touch buttons come from the fan layout');
  assert.ok(!touch.includes('leftPos'), 'no button cluster on the left any more');
}

console.log('ALL TUTORIAL TESTS PASSED!');
