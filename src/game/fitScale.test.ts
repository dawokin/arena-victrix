import assert from 'node:assert/strict';
import { FIT_STEP, fitScaleSteps } from './fitScale';

const steps = fitScaleSteps(0.55);
assert.equal(steps[0], 1, 'a menu that fits is never scaled');
assert.ok(Math.abs(steps[steps.length - 1] - 0.55) < 1e-9, 'ends exactly at the minimum scale');
for (let i = 1; i < steps.length; i++) {
  assert.ok(steps[i] < steps[i - 1], 'strictly shrinking');
  assert.ok(steps[i - 1] - steps[i] <= FIT_STEP + 1e-9, 'small steps, so the fit is tight');
}
assert.ok(steps.length > 10 && steps.length < 40, 'cheap enough to try every step');

// Degenerate inputs stay sane.
assert.deepEqual(fitScaleSteps(1), [1]);
assert.ok(fitScaleSteps(0)[fitScaleSteps(0).length - 1] >= 0.2, 'never shrinks to nothing');
assert.deepEqual(fitScaleSteps(5), [1], 'a minimum above 1 means no scaling');

console.log('ALL FIT SCALE TESTS PASSED!');
