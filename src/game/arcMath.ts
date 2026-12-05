/** Pure helpers for the health / stamina arc drawn on the sand under a gladiator's feet. */

/** Number of ring segments the arc is built from. */
export const ARC_SEGMENTS = 40;

/** How many of the arc's segments are lit for a 0..1 fraction (a hurt hero never shows a 0-length arc until dead). */
export function arcSegmentsLit(frac: number, segments: number = ARC_SEGMENTS, alive = true): number {
  if (!Number.isFinite(frac) || frac <= 0) return 0;
  const f = Math.min(1, frac);
  // Any remaining health shows at least one segment, so "almost dead" is visible, not invisible.
  return Math.max(alive ? 1 : 0, Math.round(f * segments));
}

/** Index count to draw for a RingGeometry with one ring: 2 triangles = 6 indices per segment. */
export function arcDrawCount(frac: number, segments: number = ARC_SEGMENTS, alive = true): number {
  return arcSegmentsLit(frac, segments, alive) * 6;
}

/** Health colour: green when healthy, amber when hurt, red when critical. */
export function hpArcColor(frac: number): number {
  if (frac > 0.6) return 0x22c55e;
  if (frac > 0.3) return 0xf59e0b;
  return 0xef4444;
}

/** Stamina (dash charges): how full the arc is — whole charges plus the progress of the next one. */
export function staminaFraction(charges: number, maxCharges: number, cooldown: number, recharge: number): number {
  if (maxCharges <= 0) return 0;
  if (charges >= maxCharges) return 1;
  const next = recharge > 0 ? Math.max(0, Math.min(1, 1 - cooldown / recharge)) : 0;
  return Math.max(0, Math.min(1, (charges + next) / maxCharges));
}
