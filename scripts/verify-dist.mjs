#!/usr/bin/env node
/**
 * Runs automatically after `npm run build` (npm "postbuild").
 *
 * The game ships as ONE self-contained dist/index.html (vite-plugin-singlefile): all JS and CSS
 * are inlined so it opens with a double click, inside Electron and inside the Android app.
 * If a build ever leaves an external stylesheet/script reference behind, the page loads from
 * file:// with NO styling (or a white screen). This check fails the build loudly instead.
 */
import fs from 'node:fs';
import path from 'node:path';
import { fileURLToPath, pathToFileURL } from 'node:url';

const root = path.resolve(path.dirname(fileURLToPath(import.meta.url)), '..');

/** Returns a list of problems found in the built HTML (empty = fine). */
export function findDistProblems(html) {
  const problems = [];
  const isRemote = (u) => /^(https?:)?\/\//i.test(u) || u.startsWith('data:');

  for (const m of html.matchAll(/<link\b[^>]*>/gi)) {
    const tag = m[0];
    const rel = /\brel=["']([^"']+)["']/i.exec(tag)?.[1] ?? '';
    const href = /\bhref=["']([^"']+)["']/i.exec(tag)?.[1] ?? '';
    if (!href || isRemote(href)) continue;
    if (/stylesheet|modulepreload|preload/i.test(rel)) {
      problems.push(`external ${rel} left in the page: ${href}`);
    }
  }
  for (const m of html.matchAll(/<script\b[^>]*\bsrc=["']([^"']+)["'][^>]*>/gi)) {
    if (!isRemote(m[1])) problems.push(`external script left in the page: ${m[1]}`);
  }
  if (!/<style\b[^>]*>[\s\S]{200,}<\/style>/i.test(html)) {
    problems.push('no inlined <style> block with real content (Tailwind CSS is missing)');
  }
  if (!/<script\b[^>]*type=["']module["'][^>]*>[\s\S]{1000,}<\/script>/i.test(html)) {
    problems.push('no inlined module <script> with the game code');
  }
  return problems;
}

const isMain = process.argv[1] && import.meta.url === pathToFileURL(path.resolve(process.argv[1])).href;
if (isMain) {
  const file = path.join(root, 'dist', 'index.html');
  if (!fs.existsSync(file)) {
    console.error('✘ dist/index.html is missing — did the build fail?');
    process.exit(1);
  }
  const problems = findDistProblems(fs.readFileSync(file, 'utf8'));
  if (problems.length) {
    console.error('✘ dist/index.html is not self-contained:\n  - ' + problems.join('\n  - '));
    console.error('  (The page would open unstyled / blank. Check vite.config.ts: do not set a custom "base".)');
    process.exit(1);
  }
  console.log('✔ dist/index.html is self-contained (CSS + JS inlined).');
}
