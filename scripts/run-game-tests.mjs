import { readdirSync } from 'node:fs';
import { spawnSync } from 'node:child_process';
import { fileURLToPath } from 'node:url';
import path from 'node:path';

const root = path.resolve(path.dirname(fileURLToPath(import.meta.url)), '..');
const testsDir = path.join(root, 'src', 'game');
const tests = readdirSync(testsDir).filter((name) => name.endsWith('.test.ts')).sort();

if (tests.length === 0) {
  console.error(`No game tests found in ${testsDir}`);
  process.exit(1);
}

for (const test of tests) {
  console.log(`\n== ${path.join('src', 'game', test)} ==`);
  const result = spawnSync(process.execPath, ['--import', 'tsx', path.join(testsDir, test)], {
    cwd: root,
    stdio: 'inherit',
  });
  if (result.error) {
    console.error(result.error);
    process.exit(1);
  }
  if (result.status !== 0) {
    process.exit(result.status ?? 1);
  }
}

console.log(`\nALL ${tests.length} GAME TEST FILES PASSED`);
