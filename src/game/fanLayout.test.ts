import assert from 'node:assert/strict';
import fs from 'node:fs';
import path from 'node:path';
import { FAN_MAX_WIDTH_SHARE, FanSlot, fanCentre, fanLayout, fanRadii, fanSizesFor, fitFanSizes } from './fanLayout';

const INNER = ['block', 'dash', 'strike'];
const OUTER5 = ['grab', 'bash', 'summon', 'ability2', 'rage'];
const OUTER4 = ['grab', 'bash', 'summon', 'rage'];
const ROW = ['auto', 'weapon', 'finish'];

// Phones in landscape and a tablet: (width, height) in CSS pixels.
const SCREENS: [number, number][] = [
  [568, 320],
  [640, 360],
  [740, 360],
  [800, 360],
  [915, 412],
  [960, 540],
  [1280, 800],
];

const centre = (slot: FanSlot): { x: number; y: number } => ({ x: slot.right + slot.size / 2, y: slot.bottom + slot.size / 2 });
const dist = (a: FanSlot, b: FanSlot): number => Math.hypot(centre(a).x - centre(b).x, centre(a).y - centre(b).y);

for (const [w, h] of SCREENS) {
  for (const outerIds of [OUTER5, OUTER4]) {
    const sizes = fitFanSizes(w, h, INNER, outerIds, ROW);
    const layout = fanLayout(sizes, INNER, outerIds, ROW);
    const buttons = [layout.attack, ...layout.inner, ...layout.outer, ...layout.row];
    const label = `${w}x${h}/${outerIds.length}`;

    // Everything stays on screen, below the top bar, and never crosses the screen's left half.
    const TOP_BAR = 54;
    for (const b of buttons) {
      assert.ok(b.right >= 0 && b.bottom >= 0, `${label}: ${b.id} inside the corner`);
      assert.ok(b.bottom + b.size <= h - TOP_BAR, `${label}: ${b.id} stays below the top bar (${b.bottom + b.size} > ${h - TOP_BAR})`);
      assert.ok(b.right + b.size <= w * FAN_MAX_WIDTH_SHARE + 0.5, `${label}: ${b.id} stays in the right half`);
    }

    // No two buttons overlap (centres are at least the sum of the radii apart).
    for (let i = 0; i < buttons.length; i++) {
      for (let j = i + 1; j < buttons.length; j++) {
        const need = (buttons[i].size + buttons[j].size) / 2;
        assert.ok(dist(buttons[i], buttons[j]) >= need - 0.5, `${label}: ${buttons[i].id} overlaps ${buttons[j].id} (${dist(buttons[i], buttons[j]).toFixed(1)} < ${need.toFixed(1)})`);
      }
    }

    // The attack button is the biggest and sits in the corner.
    assert.equal(layout.attack.right, sizes.margin);
    assert.equal(layout.attack.bottom, sizes.margin);
    for (const b of buttons) if (b.id !== 'attack') assert.ok(b.size < layout.attack.size, `${label}: ${b.id} is smaller than attack`);

    // The cluster width/height cover every button (the aim zone starts beyond it).
    for (const b of buttons) {
      assert.ok(layout.width >= b.right + b.size);
      assert.ok(layout.height >= b.bottom + b.size);
    }
  }
}

// --- the arcs: block bottom-left of attack, dash on the diagonal, strike on top ---
{
  const sizes = fanSizesFor(360);
  const layout = fanLayout(sizes, INNER, OUTER5, ROW);
  const { cx, cy } = fanCentre(sizes);
  const radii = fanRadii(sizes);
  const [block, dash, strike] = layout.inner;

  // Block is level with the attack centre (pointing left), strike is straight above it.
  assert.ok(Math.abs(centre(block).y - cy) < 1e-6, 'block is level with attack');
  assert.ok(centre(block).x > cx, 'block is to the left of attack (further from the right edge)');
  assert.ok(Math.abs(centre(strike).x - cx) < 1e-6, 'strike is straight above attack');
  assert.ok(centre(strike).y > cy, 'strike is above attack');
  const dashAngle = Math.atan2(centre(dash).y - cy, centre(dash).x - cx);
  assert.ok(Math.abs(dashAngle - Math.PI / 4) < 1e-6, 'dash sits on the 45° diagonal');

  // All inner buttons share one radius, all outer buttons a larger one.
  for (const b of layout.inner) assert.ok(Math.abs(Math.hypot(centre(b).x - cx, centre(b).y - cy) - radii.inner) < 1e-6);
  for (const b of layout.outer) assert.ok(Math.abs(Math.hypot(centre(b).x - cx, centre(b).y - cy) - radii.outer) < 1e-6);
  assert.ok(radii.outer > radii.inner + sizes.ring / 2, 'two separate concentric arcs');

  // Outer arc order bottom → top: grab first (lowest), rage last (highest).
  const ys = layout.outer.map((b) => centre(b).y);
  for (let i = 1; i < ys.length; i++) assert.ok(ys[i] > ys[i - 1], 'outer arc climbs from grab to rage');
  assert.equal(layout.outer[0].id, 'grab');
  assert.equal(layout.outer[layout.outer.length - 1].id, 'rage');

  // The utility row hugs the bottom edge and lies LEFT of the lowest outer button.
  const grab = layout.outer[0];
  for (const r of layout.row) {
    assert.equal(r.bottom, sizes.margin, 'row sits on the bottom edge');
    assert.ok(r.right >= grab.right + grab.size, `${r.id} is left of grab`);
  }
  assert.equal(layout.row[0].id, 'auto', 'the auto toggle is the first button of the row');
  // The row is ordered outwards without gaps larger than the standard spacing.
  for (let i = 1; i < layout.row.length; i++) {
    assert.ok(Math.abs(layout.row[i].right - (layout.row[i - 1].right + layout.row[i - 1].size) - sizes.gap) < 1e-6);
  }
}

// --- narrow screens shrink the cluster instead of overflowing; roomy ones are not shrunk ---
{
  const tight = fitFanSizes(568, 320, INNER, OUTER5, ROW);
  const nominal = fanSizesFor(320);
  assert.ok(tight.atk <= nominal.atk, 'a tight screen never gets bigger buttons');
  assert.ok(tight.atk >= nominal.atk * 0.6, 'but they stay usable (>= 60%)');
  const roomy = fitFanSizes(1280, 800, INNER, OUTER5, ROW);
  assert.equal(roomy.atk, fanSizesFor(800).atk, 'a big screen keeps the full size');
}

// --- degenerate inputs ---
{
  const sizes = fanSizesFor(360);
  const one = fanLayout(sizes, ['block'], ['grab'], []);
  assert.equal(one.inner.length, 1);
  assert.equal(one.row.length, 0);
  assert.ok(one.width > 0 && one.height > 0);
  const none = fanLayout(sizes, [], [], []);
  assert.equal(none.inner.length + none.outer.length, 0);
  assert.ok(none.width >= sizes.margin + sizes.atk);
  // Sizes scale with the screen but stay clamped.
  assert.equal(fanSizesFor(200).atk, 66);
  assert.equal(fanSizesFor(2000).atk, 96);
  assert.ok(fanSizesFor(360).small >= 34);
}

// --- integration: the UI is wired the way the design asks ---
{
  const root = process.cwd();
  const read = (f: string): string => fs.readFileSync(path.join(root, f), 'utf8');
  const touch = read('src/components/TouchControls.tsx');
  const hud = read('src/components/HudOverlay.tsx');
  const engine = read('src/game/engine.ts');
  const remote = read('src/game/remoteArena.ts');
  const app = read('src/App.tsx');

  // Bottom-right fan: the three inner actions, the outer arc, the isolated AUTO toggle.
  assert.match(touch, /innerIds = \['block', 'dash', 'strike'\]/);
  for (const id of ["'grab'", "'bash'", "'summon'", "'rage'"]) assert.ok(touch.includes(id), `${id} is on the outer arc`);
  assert.match(touch, /label="AUTO"/, 'AUTO is its own small button');
  assert.ok(!/badge=\{touchInput\.autoAttack/.test(touch), 'the AUTO badge is detached from the attack button');
  assert.match(app, /onToggleAutoAttack=\{\(\) => updateSettings\(\{ touchAutoAttack/, 'the toggle flips the saved setting');

  // Top bar: one status block, one PAUSE button; sound / exit / the rage badge are gone from it.
  const a = hud.indexOf('COMPACT HUD');
  const b = hud.indexOf('TOP-LEFT: Player Vitals');
  assert.ok(a > 0 && b > a, 'compact HUD block found');
  const compact = hud.slice(a, b);
  assert.equal((compact.match(/onPause/g) ?? []).length, 1, 'exactly one PAUSE button');
  assert.ok(!compact.includes('onToggleMute') && !compact.includes('onExitToMenu'), 'no sound / exit buttons on the top bar');
  assert.ok(!compact.includes('VolumeX') && !compact.includes('LogOut'), 'no speaker / door icons');
  assert.ok(compact.includes('LV ') && compact.includes('hpPct') && compact.includes('xpPct') && compact.includes('ragePct'), 'level, health, xp and rage live in one block');
  assert.ok(!/hud\.rage\)\} \{Math\.round/.test(compact), 'no separate RAGE % badge');

  // Sound and exit are still reachable — in the pause menu.
  const pause = read('src/components/PauseOverlay.tsx');
  assert.ok(pause.includes('onToggleMute') && pause.includes('onExitToMenu'), 'the pause menu holds sound and exit');

  // Big centre popups become slim toasts without keyboard hints; the combo counter is smaller and left of centre.
  assert.match(hud, /compact:top-\[46px\]/, 'banners are slim toasts under the top bar');
  assert.match(hud, /compact:left-\[27%\][^"]*compact:scale-\[0\.72\]/, 'combo counter shrinks and moves left');
  assert.ok(engine.includes('stripKeyHints(chosen.subtitle)'), 'ability banners carry no key hints');

  // The health / stamina arc under the feet exists on the host and on the guest client.
  assert.ok(engine.includes('createHpArc(') && engine.includes('updateHpArc('), 'host draws the arc');
  assert.ok(remote.includes('createHpArc(') && remote.includes('updateHpArc('), 'guest draws the arc');
}

console.log('ALL FAN LAYOUT TESTS PASSED!');
