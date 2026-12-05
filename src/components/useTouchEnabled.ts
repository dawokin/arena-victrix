import { useSyncExternalStore } from 'react';
import { touchInput } from '../game/touchInput';

/** True while the on-screen touch controls are active (phones / the Android build). */
export function useTouchEnabled(): boolean {
  return useSyncExternalStore(
    (cb) => touchInput.subscribe(cb),
    () => touchInput.enabled,
    () => false
  );
}
