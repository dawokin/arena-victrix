#!/usr/bin/env node
/**
 * Android build helper for Arena Victrix (Capacitor wrapper around the web build).
 *
 *   node scripts/android-setup.mjs doctor   – check Node / JDK / Android SDK
 *   node scripts/android-setup.mjs init     – build the web app, create android/, patch it, sync
 *   node scripts/android-setup.mjs sync     – rebuild the web app and copy it into android/
 *   node scripts/android-setup.mjs apk      – everything above + Gradle → release/arena-victrix-debug.apk
 *   node scripts/android-setup.mjs open     – open the project in Android Studio
 *
 * Capacitor is installed on demand with `npm install --no-save`, so `npm ci` keeps working
 * and the desktop/Electron builds are not affected.
 */
import { spawnSync } from 'node:child_process';
import fs from 'node:fs';
import path from 'node:path';
import { fileURLToPath, pathToFileURL } from 'node:url';

const root = path.resolve(path.dirname(fileURLToPath(import.meta.url)), '..');
const isWin = process.platform === 'win32';
const CAP_RANGE = '^7.0.0';
const cfg = JSON.parse(fs.readFileSync(path.join(root, 'capacitor.config.json'), 'utf8'));
const pkg = JSON.parse(fs.readFileSync(path.join(root, 'package.json'), 'utf8'));
const androidDir = path.join(root, 'android');
const log = (msg) => console.log(`\n▶ ${msg}`);

function run(cmd, args, opts = {}) {
  const r = spawnSync(cmd, args, {
    cwd: opts.cwd ?? root,
    stdio: 'inherit',
    shell: isWin,
    env: { ...process.env, ...(opts.env ?? {}) },
  });
  if (r.status !== 0) throw new Error(`"${cmd} ${args.join(' ')}" failed (exit ${r.status})`);
}

function capture(cmd, args) {
  const r = spawnSync(cmd, args, { encoding: 'utf8', shell: isWin });
  return { ok: r.status === 0, out: `${r.stdout ?? ''}${r.stderr ?? ''}` };
}

const npm = isWin ? 'npm.cmd' : 'npm';

/* ------------------------------ Capacitor ------------------------------ */

function capacitorInstalled() {
  return ['core', 'cli', 'android'].every((n) =>
    fs.existsSync(path.join(root, 'node_modules', '@capacitor', n, 'package.json'))
  );
}

function ensureCapacitor() {
  if (capacitorInstalled()) return;
  log(`Installing Capacitor ${CAP_RANGE} (not saved to package.json)…`);
  run(npm, [
    'install', '--no-save', '--no-audit', '--no-fund',
    `@capacitor/core@${CAP_RANGE}`, `@capacitor/cli@${CAP_RANGE}`, `@capacitor/android@${CAP_RANGE}`,
  ]);
}

function cap(...args) {
  const bin = path.join(root, 'node_modules', '@capacitor', 'cli', 'bin', 'capacitor');
  run(process.execPath, [bin, ...args]);
}

function buildWeb() {
  log('Building the web game (vite build)…');
  run(npm, ['run', 'build']);
  if (!fs.existsSync(path.join(root, 'dist', 'index.html'))) throw new Error('dist/index.html was not produced');
}

/* ------------------------------ Patching ------------------------------- */

function readText(p) {
  return fs.readFileSync(p, 'utf8');
}

function copyDir(from, to) {
  fs.mkdirSync(to, { recursive: true });
  for (const entry of fs.readdirSync(from, { withFileTypes: true })) {
    const a = path.join(from, entry.name);
    const b = path.join(to, entry.name);
    if (entry.isDirectory()) copyDir(a, b);
    else fs.copyFileSync(a, b);
  }
}

const MAIN_ACTIVITY = (appId) => `package ${appId};

import android.os.Bundle;
import android.view.WindowManager;
import androidx.core.view.WindowCompat;
import androidx.core.view.WindowInsetsCompat;
import androidx.core.view.WindowInsetsControllerCompat;
import com.getcapacitor.BridgeActivity;

/** Full-screen immersive landscape game: no status/navigation bars, screen stays awake. */
public class MainActivity extends BridgeActivity {
    @Override
    public void onCreate(Bundle savedInstanceState) {
        super.onCreate(savedInstanceState);
        getWindow().addFlags(WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON);
        hideSystemBars();
    }

    @Override
    public void onWindowFocusChanged(boolean hasFocus) {
        super.onWindowFocusChanged(hasFocus);
        if (hasFocus) hideSystemBars();
    }

    private void hideSystemBars() {
        WindowCompat.setDecorFitsSystemWindows(getWindow(), false);
        WindowInsetsControllerCompat controller =
            WindowCompat.getInsetsController(getWindow(), getWindow().getDecorView());
        controller.setSystemBarsBehavior(WindowInsetsControllerCompat.BEHAVIOR_SHOW_TRANSIENT_BARS_BY_SWIPE);
        controller.hide(WindowInsetsCompat.Type.systemBars());
    }
}
`;

export function patchAndroid(dir = androidDir) {
  log('Patching the Android project (landscape, fullscreen, icons, version)…');
  const main = path.join(dir, 'app', 'src', 'main');

  // 1. Manifest: lock to landscape, hardware acceleration.
  const manifestPath = path.join(main, 'AndroidManifest.xml');
  let manifest = readText(manifestPath);
  manifest = manifest.replace(/<activity\b([^>]*)>/, (m, attrs) =>
    /screenOrientation/.test(attrs) ? m : `<activity${attrs}\n            android:screenOrientation="sensorLandscape">`
  );
  manifest = manifest.replace(/<application\b([^>]*)>/, (m, attrs) =>
    /hardwareAccelerated/.test(attrs) ? m : `<application${attrs}\n        android:hardwareAccelerated="true">`
  );
  fs.writeFileSync(manifestPath, manifest);

  // 2. Immersive MainActivity.
  const javaDir = path.join(main, 'java', ...cfg.appId.split('.'));
  fs.mkdirSync(javaDir, { recursive: true });
  fs.writeFileSync(path.join(javaDir, 'MainActivity.java'), MAIN_ACTIVITY(cfg.appId));

  // 3. Launcher icons + background colour.
  const resSrc = path.join(root, 'android-res');
  if (fs.existsSync(resSrc)) copyDir(resSrc, path.join(main, 'res'));

  // 4. Draw under the notch / camera cut-out.
  const stylesPath = path.join(main, 'res', 'values', 'styles.xml');
  if (fs.existsSync(stylesPath)) {
    let styles = readText(stylesPath);
    if (!/windowLayoutInDisplayCutoutMode/.test(styles)) {
      styles = styles.replace(
        /(<style name="AppTheme\.NoActionBar"[^>]*>)/,
        '$1\n        <item name="android:windowLayoutInDisplayCutoutMode">shortEdges</item>'
      );
      fs.writeFileSync(stylesPath, styles);
    }
  }

  // 5. Version from package.json (e.g. 1.4.2 -> versionCode 10402).
  const gradlePath = path.join(dir, 'app', 'build.gradle');
  if (fs.existsSync(gradlePath)) {
    const [maj = 0, min = 0, pat = 0] = String(pkg.version ?? '0.0.1').split('.').map((n) => parseInt(n, 10) || 0);
    const code = process.env.ANDROID_VERSION_CODE ?? String(maj * 10000 + min * 100 + pat || 1);
    let gradle = readText(gradlePath);
    gradle = gradle.replace(/versionCode\s+\d+/, `versionCode ${code}`);
    gradle = gradle.replace(/versionName\s+"[^"]*"/, `versionName "${pkg.version ?? '0.0.1'}"`);
    fs.writeFileSync(gradlePath, gradle);
  }
}

/* ------------------------------- Commands ------------------------------ */

function doctor() {
  let ok = true;
  const check = (label, pass, hint) => {
    console.log(`${pass ? '✔' : '✘'} ${label}${pass ? '' : `  →  ${hint}`}`);
    if (!pass) ok = false;
  };
  const nodeMajor = parseInt(process.versions.node.split('.')[0], 10);
  check(`Node.js ${process.versions.node}`, nodeMajor >= 20, 'Capacitor 7 needs Node 20+ (22 recommended)');

  const java = capture('java', ['-version']);
  const m = /version "(\d+)/.exec(java.out);
  const javaMajor = m ? parseInt(m[1], 10) : 0;
  check(`Java ${javaMajor || 'not found'}`, javaMajor >= 21, 'install JDK 21 (e.g. Temurin) and put it on PATH / JAVA_HOME');

  const sdk = process.env.ANDROID_HOME || process.env.ANDROID_SDK_ROOT || '';
  check(`Android SDK ${sdk || '(ANDROID_HOME not set)'}`, Boolean(sdk) && fs.existsSync(sdk), 'install Android Studio (or the command-line tools) and set ANDROID_HOME');
  check('android/ project', fs.existsSync(androidDir), 'run: npm run android:setup');
  console.log(ok ? '\nEverything needed for `npm run android:apk` is in place.' : '\nFix the ✘ items above, then run `npm run android:apk`.');
  return ok;
}

function init() {
  ensureCapacitor();
  buildWeb();
  if (!fs.existsSync(androidDir)) {
    log('Creating the Android project (cap add android)…');
    cap('add', 'android');
  }
  patchAndroid();
  log('Copying the web build into the app (cap sync)…');
  cap('sync', 'android');
  patchAndroid(); // sync can rewrite some files; re-apply to be safe
}

function sync() {
  if (!fs.existsSync(androidDir)) return init();
  ensureCapacitor();
  buildWeb();
  cap('sync', 'android');
  patchAndroid();
}

function apk() {
  init();
  const gradlew = path.join(androidDir, isWin ? 'gradlew.bat' : 'gradlew');
  if (!isWin) fs.chmodSync(gradlew, 0o755);
  log('Building the debug APK with Gradle (first run downloads Gradle + SDK parts, be patient)…');
  run(gradlew, ['assembleDebug'], { cwd: androidDir });
  const built = path.join(androidDir, 'app', 'build', 'outputs', 'apk', 'debug', 'app-debug.apk');
  if (!fs.existsSync(built)) throw new Error(`APK not found at ${built}`);
  const outDir = path.join(root, 'release');
  fs.mkdirSync(outDir, { recursive: true });
  const out = path.join(outDir, 'arena-victrix-debug.apk');
  fs.copyFileSync(built, out);
  console.log(`\n✅ APK ready: ${out}\n   Copy it to the phone and open it (allow "install unknown apps"), or: adb install -r "${out}"`);
}

function openStudio() {
  if (!fs.existsSync(androidDir)) init();
  cap('open', 'android');
}

const isMain = process.argv[1] && import.meta.url === pathToFileURL(path.resolve(process.argv[1])).href;
if (isMain) {
  const command = process.argv[2] ?? 'help';
  try {
    if (command === 'doctor') process.exit(doctor() ? 0 : 1);
    else if (command === 'init') init();
    else if (command === 'sync') sync();
    else if (command === 'apk') apk();
    else if (command === 'open') openStudio();
    else {
      console.log('Usage: node scripts/android-setup.mjs <doctor|init|sync|apk|open>');
      process.exit(command === 'help' ? 0 : 1);
    }
  } catch (err) {
    console.error(`\n✘ ${err instanceof Error ? err.message : err}`);
    process.exit(1);
  }

}
