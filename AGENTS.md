# Arena Victrix — AI Agent Guidelines

This repository contains **Arena Victrix**, a top-down 3D gladiator combat game built with React 19, Three.js, and Vite, deployable to Web, Desktop (Electron), and Mobile (Android via Capacitor).

## 🚀 Quick Start & Common Commands

```bash
# Development & Testing
npm run dev              # Launch Vite dev server
npm run build            # Build the web bundle (inlined via vite-plugin-singlefile)
npm run test:game        # Run game simulation, physics, and combat tests

# Android (Capacitor)
npm run android:doctor   # Verify environment (Node 22+, JDK 21, ANDROID_HOME)
npm run android:setup    # Initialize native android/ project with custom patches
npm run android:sync     # Rebuild web bundle and sync to android/
npm run android:apk      # Full build pipeline -> release/arena-victrix-debug.apk

# Desktop (Electron)
npm run desktop:run      # Build and run with Electron
npm run steam:linux      # Package Linux desktop release
npm run steam:windows    # Package Windows desktop release
```

---

## 🏛️ Project Architecture

* **`src/game/`**: Pure game logic, simulation, and 3D rendering.
  * `engine.ts`: Core game loop, tick updates, renderer lifecycle.
  * `sim.ts`, `physics.ts`, `ragdoll.ts`: Deterministic movement, collision detection, and ragdoll effects.
  * `combat.ts`, `weaponCombat.ts`, `combo.ts`: Melee/ranged attack chains, hitboxes, damage calculations.
  * `bosses.ts`, `waves.ts`: Boss state machines, procedural spawn logic, wave progression.
  * `remoteArena.ts`: WebRTC / PeerJS multiplayer synchronization.
  * `touchInput.ts`: Mobile virtual stick and button state translation.
* **`src/components/`**: React UI overlays and screens.
  * `TouchControls.tsx`: Virtual joysticks, ability buttons, attack/block controls for mobile.
  * `FitScreen.tsx`: Automatic UI scaling for mobile viewports and notches.
  * `HudOverlay.tsx`, `LobbyScreen.tsx`, `LevelUpModal.tsx`, `PauseOverlay.tsx`.
* **`scripts/`**: Automation scripts.
  * `android-setup.mjs`: Manages Capacitor initialization, manifest/Java patches (immersive landscape, keep screen on, notch support), and Gradle APK assembly.
  * `verify-dist.mjs`: Verifies `dist/index.html` is properly self-contained.

---

## 📱 Android & Mobile Rules

1. **Self-Contained Bundle**: Android WebView loads `dist/index.html`. All JS and CSS must be inlined via `vite-plugin-singlefile`.
2. **Display & Orientation**:
   * Mode: Forced `sensorLandscape` and immersive full-screen (`WindowInsetsControllerCompat`).
   * Keep screen awake enabled via `FLAG_KEEP_SCREEN_ON`.
   * Camera cutout handling via `windowLayoutInDisplayCutoutMode = shortEdges`.
3. **Touch Input**: Touch controls are automatically enabled on touch-capable devices or via URL query `?touch=1`.
4. **Performance**: Default to low graphics profile and disabled shadows on mobile devices (`src/game/graphics.ts`).

---

## 🧪 Testing & Verification

Always run `npm run test:game` after modifying combat, physics, wave, or input logic to ensure deterministic mechanics remain intact.
