/**
 * The scales FitScreen tries, from 1 (no change) down to `minScale`, in small steps.
 * Pure so it can be tested; the component picks the first one at which the menu stops overflowing.
 */
export const FIT_STEP = 0.025;

export function fitScaleSteps(minScale: number, step: number = FIT_STEP): number[] {
  const floor = Math.max(0.2, Math.min(1, minScale));
  const out: number[] = [];
  for (let k = 1; k >= floor - 1e-9; k = Math.round((k - step) * 1000) / 1000) out.push(k);
  if (out[out.length - 1] > floor + 1e-9) out.push(floor);
  return out;
}
