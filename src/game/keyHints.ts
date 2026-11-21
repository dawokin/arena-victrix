/**
 * The Android build never shows keyboard hints. Many UI strings carry a key in brackets
 * ("SHIELD BASH [Q] UPGRADE", "RAGE [F]"); on touch devices those tokens are removed.
 */
const KEY_TOKEN = /\s*\[(?:[A-Z0-9]|Shift|Space|Esc|LMB|RMB|Alt|Tab|Enter)\]/g;

export function stripKeyHints(text: string): string {
  if (!text.includes('[')) return text;
  return text
    .replace(KEY_TOKEN, '')
    .replace(/\s{2,}/g, ' ')
    .replace(/^\s+|\s+$/g, '');
}
