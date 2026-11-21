/**
 * Geometry of the touch "combat fan": a big ATTACK button in the bottom-right corner with two
 * concentric arcs of buttons around it (like a thumb sweeping over the screen), plus a small row
 * of utility buttons along the bottom edge. Pure maths so it can be tested for overlaps/bounds.
 *
 * All coordinates are CSS pixels measured from the bottom-right corner of the screen:
 * `right` / `bottom` are the offsets of a button's own bottom-right corner.
 */

export interface FanSizes {
  /** The big attack button. */
  atk: number;
  /** Inner-arc buttons (block, dash, ability). */
  ring: number;
  /** Outer-arc buttons (a little smaller, so five fit around the arc). */
  outer: number;
  /** Small utility buttons on the bottom row (auto-attack toggle, weapon swap, finisher). */
  small: number;
  gap: number;
  margin: number;
}

const clamp = (lo: number, v: number, hi: number): number => Math.max(lo, Math.min(hi, v));

/** Sizes follow the screen height: from small phones to tablets. `scale` shrinks everything evenly. */
export function fanSizesFor(viewportHeight: number, scale = 1): FanSizes {
  const h = viewportHeight;
  const ring = clamp(44, h * 0.14, 62) * scale;
  return {
    atk: clamp(66, h * 0.22, 96) * scale,
    ring,
    outer: Math.round(ring * 0.9),
    small: clamp(34, h * 0.095, 44) * scale,
    gap: 8,
    margin: 14,
  };
}

export interface FanSlot {
  id: string;
  right: number;
  bottom: number;
  size: number;
}

/** Centre of the attack button, measured from the right / bottom edges. */
export function fanCentre(s: FanSizes): { cx: number; cy: number } {
  return { cx: s.margin + s.atk / 2, cy: s.margin + s.atk / 2 };
}

/** Radius of the inner arc (centre of its buttons) and of the outer arc. */
export function fanRadii(s: FanSizes): { inner: number; outer: number } {
  const inner = s.atk / 2 + s.ring / 2 + s.gap;
  return { inner, outer: inner + s.ring / 2 + s.outer / 2 + s.gap };
}

/**
 * Places `ids` evenly along an arc around the attack button. Angle 0° points straight left
 * (the bottom edge), 90° straight up — the quarter-circle the thumb can reach.
 */
function arc(ids: readonly string[], radius: number, size: number, s: FanSizes): FanSlot[] {
  const { cx, cy } = fanCentre(s);
  return ids.map((id, i) => {
    const deg = ids.length === 1 ? 45 : (90 * i) / (ids.length - 1);
    const a = (deg * Math.PI) / 180;
    return {
      id,
      right: cx + radius * Math.cos(a) - size / 2,
      bottom: cy + radius * Math.sin(a) - size / 2,
      size,
    };
  });
}

export interface FanLayout {
  attack: FanSlot;
  inner: FanSlot[];
  outer: FanSlot[];
  /** Small buttons along the bottom edge, to the left of the outer arc's lowest button. */
  row: FanSlot[];
  /** How far from the right edge the whole cluster reaches (for sizing the aim-stick zone). */
  width: number;
  /** How far from the bottom the cluster reaches. */
  height: number;
}

export function fanLayout(
  s: FanSizes,
  innerIds: readonly string[],
  outerIds: readonly string[],
  rowIds: readonly string[]
): FanLayout {
  const radii = fanRadii(s);
  const inner = arc(innerIds, radii.inner, s.ring, s);
  const outer = arc(outerIds, radii.outer, s.outer, s);

  // The row sits on the bottom edge, just left of the outermost bottom-arc button.
  let edge = outer.length > 0 ? outer[0].right + outer[0].size : inner.length > 0 ? inner[0].right + inner[0].size : s.margin + s.atk;
  const row: FanSlot[] = rowIds.map((id) => {
    const slot: FanSlot = { id, right: edge + s.gap, bottom: s.margin, size: s.small };
    edge = slot.right + s.small;
    return slot;
  });

  const attack: FanSlot = { id: 'attack', right: s.margin, bottom: s.margin, size: s.atk };
  const all = [attack, ...inner, ...outer, ...row];
  return {
    attack,
    inner,
    outer,
    row,
    width: Math.max(...all.map((b) => b.right + b.size)) + s.gap,
    height: Math.max(...all.map((b) => b.bottom + b.size)) + s.gap,
  };
}

/** The cluster may use at most this share of the screen width (the rest is for steering and aiming). */
export const FAN_MAX_WIDTH_SHARE = 0.5;

/**
 * Picks sizes for the actual screen: height decides the base size, and on narrow screens
 * everything is shrunk evenly until the whole cluster fits in the right half.
 */
export function fitFanSizes(
  viewportWidth: number,
  viewportHeight: number,
  innerIds: readonly string[],
  outerIds: readonly string[],
  rowIds: readonly string[]
): FanSizes {
  let scale = 1;
  let sizes = fanSizesFor(viewportHeight, scale);
  while (scale > 0.6 && fanLayout(sizes, innerIds, outerIds, rowIds).width > viewportWidth * FAN_MAX_WIDTH_SHARE) {
    scale = Math.round((scale - 0.03) * 100) / 100;
    sizes = fanSizesFor(viewportHeight, scale);
  }
  return sizes;
}
