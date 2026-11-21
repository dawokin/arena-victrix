import React, { useCallback, useEffect, useLayoutEffect, useRef } from 'react';
import { fitScaleSteps } from '../game/fitScale';

/**
 * Makes a full-screen menu fit the viewport WITHOUT scrolling — on a phone in landscape, a small
 * desktop window, anywhere. Wrap exactly one screen root (an element that is `fixed inset-0`).
 *
 * How it works: the screen is laid out in a virtual viewport of size (vw/k × vh/k) and then
 * scaled down by k, so it still fills the real screen. k starts at 1 (nothing changes on a big
 * screen) and shrinks in small steps until the screen's own scroll container stops overflowing,
 * down to `minScale`. Below that the screen keeps its normal scrolling as a last resort.
 *
 * Pointer events work as usual (the browser maps touches through the transform).
 */

interface FitScreenProps {
  children: React.ReactNode;
  /** The z-index the wrapped screen had (the wrapper takes its place in the stacking order). */
  zIndex: number;
  /** Smallest allowed scale (text stays legible above ~0.55). */
  minScale?: number;
}

export const FitScreen: React.FC<FitScreenProps> = ({ children, zIndex, minScale = 0.55 }) => {
  const hostRef = useRef<HTMLDivElement | null>(null);
  const frame = useRef(0);

  const fit = useCallback(() => {
    const host = hostRef.current;
    const root = host?.firstElementChild as HTMLElement | null | undefined;
    if (!host || !root) return;
    const vw = window.innerWidth;
    const vh = window.innerHeight;
    const apply = (k: number): void => {
      host.style.width = `${vw / k}px`;
      host.style.height = `${vh / k}px`;
      host.style.transform = k === 1 ? 'none' : `scale(${k})`;
    };
    let chosen = minScale;
    for (const k of fitScaleSteps(minScale)) {
      apply(k);
      const overflows = root.scrollHeight > root.clientHeight + 1 || root.scrollWidth > root.clientWidth + 1;
      if (!overflows) {
        chosen = k;
        break;
      }
    }
    apply(chosen);
  }, [minScale]);

  const schedule = useCallback(() => {
    cancelAnimationFrame(frame.current);
    frame.current = requestAnimationFrame(fit);
  }, [fit]);

  // Fit before the first paint so the menu never flashes at full size.
  useLayoutEffect(() => {
    fit();
  }, [fit]);

  useEffect(() => {
    const host = hostRef.current;
    if (!host) return undefined;
    // Content changes (a panel opens, text wraps differently, images arrive) → fit again.
    const mo = new MutationObserver(schedule);
    mo.observe(host, { childList: true, subtree: true, characterData: true, attributes: true, attributeFilter: ['class'] });
    window.addEventListener('resize', schedule);
    window.addEventListener('orientationchange', schedule);
    host.addEventListener('load', schedule, true);
    void document.fonts?.ready?.then(schedule);
    return () => {
      cancelAnimationFrame(frame.current);
      mo.disconnect();
      window.removeEventListener('resize', schedule);
      window.removeEventListener('orientationchange', schedule);
      host.removeEventListener('load', schedule, true);
    };
  }, [schedule]);

  return (
    <div className="fixed inset-0 overflow-hidden" style={{ zIndex }}>
      <div ref={hostRef} style={{ position: 'absolute', left: 0, top: 0, transformOrigin: '0 0' }}>
        {children}
      </div>
    </div>
  );
};

export default FitScreen;
