import * as THREE from 'three';
import { clearAndDisposeGroup, configureWeaponGrip, createEliteBeam, createFighterRig, createWeaponMesh, disposeTree, FighterVisual } from './meshFactory';
import { createGraphicsPipeline, GRADE_PRESETS, GraphicsPipeline } from './graphics';
import { FxManager } from './fx';
import { animateRig, applyCastPose, applyMotionPose, clearCastPose, poseTwoHandedGrip, setWeaponTint } from './rig';
import { auraSpecFor, syncAura } from './aura';
import { createHpArc, updateHpArc } from './hpArc';
import { AIM_DISTANCE, nearestTargetDir, touchAttackIntent, touchInput } from './touchInput';
import { CorpseSpawn, Ragdoll } from './ragdoll';
import { GameSettings } from './settings';
import { WeaponId } from './types';
import { CAST_PROFILES, sampleCast, sampleRoll, sampleSpearCharge, sampleSpecial, sampleSwing, AbilityIdForAnim } from './weaponAnim';
import { BuiltLocation, buildLocation, getLocation, normalizeLighting } from './locations';
import { AFFIXES } from './waves';
import { ClientInput, EMPTY_INPUT, NetMode, RemoteFighter, WorldSnapshot } from './net';
import { FighterState, FloatingLabel, HudSnapshot } from './types';

interface RemoteArenaCallbacks {
  onHud: (hud: HudSnapshot) => void;
  onLabel: (label: FloatingLabel) => void;
  onInput: (input: ClientInput) => void;
}

interface RigEntry {
  vis: FighterVisual;
  beam: THREE.Group | null;
  beamKey: string;
  state: FighterState;
  lastX: number;
  lastZ: number;
  prev: { x: number; y: number; z: number; facing: number };
  next: { x: number; y: number; z: number; facing: number };
}

/**
 * Guest-side arena: renders the host's authoritative world from compact snapshots,
 * interpolating positions so 20 Hz updates still look smooth, and streams local input back.
 */
export class RemoteArena {
  private container: HTMLElement;
  private callbacks: RemoteArenaCallbacks;
  private scene = new THREE.Scene();
  private camera: THREE.PerspectiveCamera;
  private renderer: THREE.WebGLRenderer;
  private built: BuiltLocation | null = null;
  private locationId = '';
  private hemi!: THREE.HemisphereLight;
  private ambient!: THREE.AmbientLight;
  private sun!: THREE.DirectionalLight;
  private strikeGroup = new THREE.Group();
  private rigs = new Map<string, RigEntry>();
  private spectators: BuiltLocation['spectators'] = [];
  private spectatorMeshes = new Map<string, THREE.Group>();
  private projectileGroup = new THREE.Group();
  private pickupGroup = new THREE.Group();

  private raf = 0;
  private disposed = false;
  private lastTime = performance.now();
  private inputTimer = 0;
  private clock = 0;

  private latest: WorldSnapshot | null = null;
  private previous: WorldSnapshot | null = null;
  private lastSnapTime = 0;
  private snapInterval = 0.05;

  private keys = new Set<string>();
  private mouseNdc = new THREE.Vector2();
  private hasMouse = false;
  private raycaster = new THREE.Raycaster();
  private aimWorld = new THREE.Vector3(0, 0, 1);
  private mouse = { attack: false, block: false };
  private edge = {
    bash: false, dash: false, shove: false, grab: false, berserk: false,
    e: false, r: false, summon: false, finisher: false,
  };
  private weaponIndex = -1;
  private touchGrabWasHeld = false;
  private touchAttackWasHeld = false;
  /** A tapped attack is held for a moment so the host sees exactly one swing. */
  private touchSwingUntil = 0;
  private touchHold = false;
  private lastUnlocked: string[] = [];

  /** Sends a weapon swap once per key press, and only for unlocked weapons. */
  private pendingWeapon(): WeaponId | null {
    if (this.weaponIndex < 0) return null;
    const id = this.lastUnlocked[this.weaponIndex];
    this.weaponIndex = -1;
    return (id as WeaponId) ?? null;
  }
  private seq = 1;
  public mode: NetMode = 'coop';

  private pipeline: GraphicsPipeline | null = null;
  private fx!: FxManager;
  private clock2 = 0;
  private ragdolls: Ragdoll[] = [];
  private friction = 1;

  constructor(container: HTMLElement, mode: NetMode, callbacks: RemoteArenaCallbacks, settings?: GameSettings) {
    this.container = container;
    this.mode = mode;
    this.callbacks = callbacks;

    this.scene.background = new THREE.Color(0x1c140e);
    this.scene.fog = new THREE.FogExp2(0x261a12, 0.0085);

    const w = Math.max(1, container.clientWidth);
    const h = Math.max(1, container.clientHeight);
    this.camera = new THREE.PerspectiveCamera(52, w / h, 0.5, 320);
    this.camera.position.set(0, 30.5, 14.5);
    this.camera.lookAt(0, 0.5, -0.8);

    this.renderer = new THREE.WebGLRenderer({ antialias: true, powerPreference: 'high-performance' });
    this.renderer.setSize(w, h);
    this.renderer.setPixelRatio(Math.min(window.devicePixelRatio, 2));
    this.renderer.shadowMap.enabled = true;
    this.renderer.shadowMap.type = THREE.PCFShadowMap;
    this.renderer.toneMapping = THREE.ACESFilmicToneMapping;
    this.renderer.toneMappingExposure = 1.08;
    container.appendChild(this.renderer.domElement);

    const hemi = new THREE.HemisphereLight(0xfff1d6, 0x5c3d24, 0.9);
    this.hemi = hemi;
    this.ambient = new THREE.AmbientLight(0xffffff, 0.55);
    this.scene.add(this.ambient);
    this.scene.add(hemi);
    const sun = new THREE.DirectionalLight(0xffe2b0, 2.1);
    this.sun = sun;
    sun.position.set(22, 42, 18);
    sun.castShadow = true;
    sun.shadow.mapSize.set(1024, 1024);
    const d = 30;
    sun.shadow.camera.left = -d;
    sun.shadow.camera.right = d;
    sun.shadow.camera.top = d;
    sun.shadow.camera.bottom = -d;
    this.scene.add(sun);

    this.fx = new FxManager(this.scene, { gore: settings?.gore ?? true });
    this.pipeline = createGraphicsPipeline(
      this.renderer,
      this.scene,
      this.camera,
      settings?.graphics ?? 'high'
    );
    this.useLocation('colosseum');
    this.scene.add(this.projectileGroup, this.pickupGroup, this.strikeGroup);

    this.bind();
    this.loop(performance.now());
  }

  private bind(): void {
    window.addEventListener('resize', this.onResize);
    window.addEventListener('keydown', this.onKeyDown);
    window.addEventListener('keyup', this.onKeyUp);
    const dom = this.renderer.domElement;
    dom.addEventListener('mousemove', this.onMouseMove);
    dom.addEventListener('mousedown', this.onMouseDown);
    window.addEventListener('mouseup', this.onMouseUp);
    dom.addEventListener('contextmenu', this.onContext);
  }

  dispose(): void {
    this.disposed = true;
    cancelAnimationFrame(this.raf);
    window.removeEventListener('resize', this.onResize);
    window.removeEventListener('keydown', this.onKeyDown);
    window.removeEventListener('keyup', this.onKeyUp);
    const dom = this.renderer.domElement;
    dom.removeEventListener('mousemove', this.onMouseMove);
    dom.removeEventListener('mousedown', this.onMouseDown);
    window.removeEventListener('mouseup', this.onMouseUp);
    dom.removeEventListener('contextmenu', this.onContext);
    this.built?.dispose();
    for (const entry of this.rigs.values()) {
      this.scene.remove(entry.vis.root);
      disposeTree(entry.vis.root);
    }
    this.rigs.clear();
    clearAndDisposeGroup(this.projectileGroup);
    clearAndDisposeGroup(this.pickupGroup);
    clearAndDisposeGroup(this.strikeGroup);
    for (const rag of this.ragdolls) rag.dispose(this.scene);
    this.ragdolls = [];
    this.fx?.dispose();
    this.pipeline?.dispose();
    this.renderer.dispose();
    if (dom.parentElement === this.container) this.container.removeChild(dom);
  }

  private onContext = (e: Event) => e.preventDefault();
  private onResize = () => {
    const w = Math.max(1, this.container.clientWidth);
    const h = Math.max(1, this.container.clientHeight);
    this.camera.aspect = w / h;
    this.camera.updateProjectionMatrix();
    this.renderer.setSize(w, h);
    this.pipeline?.resize(w, h);
  };
  private onKeyDown = (e: KeyboardEvent) => {
    this.keys.add(e.code);
    if (e.code === 'Space') e.preventDefault();
    if (e.code === 'KeyQ') this.edge.bash = true;
    if (e.code === 'ShiftLeft' || e.code === 'ShiftRight') this.edge.dash = true;
    if (e.code === 'KeyF') this.edge.berserk = true;
    if (e.code === 'KeyE') this.edge.e = true;
    if (e.code === 'KeyR') this.edge.r = true;
    if (e.code === 'KeyG') this.edge.grab = true;
    if (e.code === 'KeyT') this.edge.summon = true;
    if (e.code === 'KeyX') this.edge.finisher = true;
    if (e.code === 'Digit1') this.weaponIndex = 0;
    if (e.code === 'Digit2') this.weaponIndex = 1;
    if (e.code === 'Digit3') this.weaponIndex = 2;
    if (e.code === 'Digit4') this.weaponIndex = 3;
    if (e.code === 'Digit5') this.weaponIndex = 4;
  };
  private onKeyUp = (e: KeyboardEvent) => {
    this.keys.delete(e.code);
    if (e.code === 'KeyG') this.edge.shove = true; // tap G = shove, mirroring the host controls
  };
  private onMouseMove = (e: MouseEvent) => {
    if (touchInput.enabled) return; // phantom mouse events after taps would freeze the aim
    const rect = this.renderer.domElement.getBoundingClientRect();
    this.mouseNdc.set(
      ((e.clientX - rect.left) / Math.max(1, rect.width)) * 2 - 1,
      -((e.clientY - rect.top) / Math.max(1, rect.height)) * 2 + 1
    );
    this.hasMouse = true;
    this.updateAimFromNdc();
  };
  /** Re-cast the cursor every tick: the camera follows the gladiator, so the aim point moves with it. */
  private updateAimFromNdc(): void {
    if (touchInput.enabled || !this.hasMouse) return;
    this.raycaster.setFromCamera(this.mouseNdc, this.camera);
    const dir = this.raycaster.ray.direction;
    if (Math.abs(dir.y) > 1e-5) {
      const t = -this.raycaster.ray.origin.y / dir.y;
      if (t > 0) {
        this.aimWorld.set(
          this.raycaster.ray.origin.x + dir.x * t,
          0,
          this.raycaster.ray.origin.z + dir.z * t
        );
      }
    }
  }
  private onMouseDown = (e: MouseEvent) => {
    if (touchInput.enabled) return;
    if (e.button === 0) this.mouse.attack = true;
    if (e.button === 2) this.mouse.block = true;
  };
  private onMouseUp = (e: MouseEvent) => {
    if (touchInput.enabled) return;
    if (e.button === 0) this.mouse.attack = false;
    if (e.button === 2) this.mouse.block = false;
  };

  /** Mirror the host's arena: geometry, crowd, lighting and weather. */
  private useLocation(id: string): void {
    if (id === this.locationId) return;
    this.built?.dispose();
    const def = getLocation(id);
    this.locationId = def.id;
    this.built = buildLocation(this.scene, def);
    this.spectators = this.built.spectators;
    this.spectatorMeshes = this.built.spectatorMeshes;
    const L = normalizeLighting(def.lighting);
    this.scene.background = new THREE.Color(L.background);
    this.scene.fog = new THREE.FogExp2(L.fog, L.fogDensity);
    this.hemi.color.setHex(L.hemiSky);
    this.hemi.groundColor.setHex(L.hemiGround);
    this.hemi.intensity = L.hemiIntensity;
    this.sun.color.setHex(L.sunColor);
    this.sun.intensity = L.sunIntensity;
    this.renderer.toneMappingExposure = L.exposure;
    this.pipeline?.setGrade(GRADE_PRESETS[def.id] ?? {});
    this.friction = def.friction;
  }

  applySnapshot(snap: WorldSnapshot): void {
    if (snap.location) this.useLocation(snap.location);
    for (const d of snap.deaths ?? []) {
      const spawn: CorpseSpawn = {
        x: d.x, z: d.z, impulseX: d.vx, impulseZ: d.vz,
        impulseY: 3.4, scale: d.scale, colorPrimary: d.color,
        colorPlume: d.plume, isBoss: d.boss, shielded: false,
      };
      if (this.ragdolls.length >= 18) this.ragdolls.shift()?.dispose(this.scene);
      this.ragdolls.push(new Ragdoll(spawn, this.scene, { friction: this.friction }));
    }
    const now = performance.now();
    if (this.latest) {
      this.snapInterval = Math.max(0.02, Math.min(0.2, (now - this.lastSnapTime) / 1000));
      this.previous = this.latest;
    }
    this.lastSnapTime = now;
    this.latest = snap;
    this.mode = snap.mode;
    this.lastUnlocked = snap.hud.unlockedWeapons as unknown as string[];
    this.callbacks.onHud(snap.hud);
    for (const l of snap.labels) {
      this.emitLabel(l);
    }
  }

  private emitLabel(l: { id: number; text: string; color: string; x: number; y: number; z: number; large: boolean }): void {
    const v = new THREE.Vector3(l.x, l.y, l.z).project(this.camera);
    const rect = this.renderer.domElement.getBoundingClientRect();
    this.callbacks.onLabel({
      id: l.id,
      text: l.text,
      color: l.color,
      large: l.large,
      screenX: ((v.x + 1) * 0.5) * rect.width,
      screenY: ((-v.y + 1) * 0.5) * rect.height,
    });
  }

  private loop = (now: number) => {
    if (this.disposed) return;
    this.raf = requestAnimationFrame(this.loop);
    const dt = Math.min(0.05, (now - this.lastTime) / 1000);
    this.lastTime = now;
    this.clock += dt;

    // Stream input at ~33 Hz
    this.inputTimer -= dt;
    if (this.inputTimer <= 0) {
      this.inputTimer = 0.03;
      this.callbacks.onInput(this.sampleInput());
    }

    if (this.latest) this.applyInterpolated(dt);
    this.built?.update(this.clock, dt, this.fx);
    this.animateCrowd(dt);
    this.clock2 += dt;
    this.fx.update(dt);
    if (this.ragdolls.length) {
      const obstacles: { x: number; z: number; radius: number }[] = [];
      for (let i = this.ragdolls.length - 1; i >= 0; i--) {
        const rag = this.ragdolls[i];
        rag.step(Math.min(dt, 0.035), obstacles, this.ragdolls, []);
        if (rag.age > rag.maxAge - 2.5) rag.fade(Math.max(0, (rag.maxAge - rag.age) / 2.5));
        if (rag.age >= rag.maxAge) { rag.dispose(this.scene); this.ragdolls.splice(i, 1); }
      }
    }
    if (this.pipeline) this.pipeline.render(dt);
    else this.renderer.render(this.scene, this.camera);
  };

  /** Folds the on-screen controls (touchInput.ts) into the same edges/aim the keyboard fills. */
  private applyTouchControls(): void {
    if (!touchInput.enabled) return;
    for (const action of touchInput.drain()) {
      if (action === 'dash') this.edge.dash = true;
      else if (action === 'ability_e') this.edge.e = true;
      else if (action === 'ability_r') this.edge.r = true;
      else if (action === 'special') this.edge.bash = true;
      else if (action === 'shove') this.edge.shove = true;
      else if (action === 'berserk') this.edge.berserk = true;
      else if (action === 'finisher') this.edge.finisher = true;
      else if (action === 'summon') this.edge.summon = true;
      else if (action === 'weapon_next' && this.lastUnlocked.length > 1) {
        const cur = this.latest ? this.lastUnlocked.indexOf(this.latest.hud.equippedWeapon) : -1;
        this.weaponIndex = (cur + 1) % this.lastUnlocked.length;
      }
    }
    // Hold-to-grab mirrors the G key: press starts the grab, release ends it (a tap shoves).
    const grab = touchInput.held.grab;
    if (grab && !this.touchGrabWasHeld) this.edge.grab = true;
    if (!grab && this.touchGrabWasHeld) this.edge.shove = true;
    this.touchGrabWasHeld = grab;

    // What the attack controls mean (tap = one swing; hold only with auto-attack on).
    const attackHeld = touchInput.held.attack;
    const intent = touchAttackIntent({
      autoAttack: touchInput.autoAttack,
      attackHeld,
      prevAttackHeld: this.touchAttackWasHeld,
      stickAttacking: touchInput.attacking,
    });
    this.touchAttackWasHeld = attackHeld;
    if (intent.swingNow) this.touchSwingUntil = performance.now() + 140;
    this.touchHold = intent.hold;

    // Aim stick points the weapon; without it an attack turns to the nearest enemy, else to the walk.
    const self = this.latest?.fighters.find((f) => f.isSelf);
    if (self) {
      const aim = touchInput.aim;
      const move = touchInput.move;
      if (aim.active && aim.magnitude > 0) {
        this.aimWorld.set(self.x + aim.x * AIM_DISTANCE, 0, self.z + aim.z * AIM_DISTANCE);
      } else {
        const assist =
          attackHeld || intent.hold
            ? nearestTargetDir(
                self.x,
                self.z,
                (this.latest?.fighters ?? []).filter((f) => f.faction === 'enemy' && f.hp > 0)
              )
            : null;
        if (assist) this.aimWorld.set(self.x + assist.x * AIM_DISTANCE, 0, self.z + assist.z * AIM_DISTANCE);
        else if (move.magnitude > 0) this.aimWorld.set(self.x + move.x * AIM_DISTANCE, 0, self.z + move.z * AIM_DISTANCE);
      }
    }
  }

  private sampleInput(): ClientInput {
    this.updateAimFromNdc();
    this.applyTouchControls();
    let mx = 0;
    let mz = 0;
    if (this.keys.has('KeyW') || this.keys.has('ArrowUp')) mz -= 1;
    if (this.keys.has('KeyS') || this.keys.has('ArrowDown')) mz += 1;
    if (this.keys.has('KeyA') || this.keys.has('ArrowLeft')) mx -= 1;
    if (this.keys.has('KeyD') || this.keys.has('ArrowRight')) mx += 1;
    if (mx === 0 && mz === 0 && touchInput.moving) {
      mx = touchInput.move.x;
      mz = touchInput.move.z;
    }

    const input: ClientInput = {
      ...EMPTY_INPUT,
      seq: this.seq++,
      t: performance.now(),
      mx,
      mz,
      aimX: this.aimWorld.x,
      aimZ: this.aimWorld.z,
      attack: this.mouse.attack || (touchInput.enabled && (this.touchHold || performance.now() < this.touchSwingUntil)),
      block: this.mouse.block || this.keys.has('Space') || (touchInput.enabled && touchInput.held.block),
      bash: this.edge.bash,
      dash: this.edge.dash,
      shove: this.edge.shove,
      grab: this.edge.grab,
      berserk: this.edge.berserk,
      abilityE: this.edge.e,
      abilityR: this.edge.r,
      summon: this.edge.summon,
      finisher: this.edge.finisher,
      weapon: this.pendingWeapon(),
    };
    this.edge = {
      bash: false, dash: false, shove: false, grab: false, berserk: false,
      e: false, r: false, summon: false, finisher: false,
    };
    return input;
  }

  private ensureRig(f: RemoteFighter): RigEntry {
    const existing = this.rigs.get(f.id);
    if (existing) return existing;

    const stub = {
      id: f.id,
      isPlayer: f.faction === 'player',
      faction: f.faction,
      archetype: 'pit_fighter',
      name: f.name,
      x: f.x,
      y: f.y,
      z: f.z,
      vx: 0,
      vy: 0,
      vz: 0,
      facing: f.facing,
      hp: f.hp,
      maxHp: f.maxHp,
      radius: f.radius,
      scale: f.scale,
      shielded: false,
      blocking: f.blocking,
      stunTimer: f.stun ? 1 : 0,
      hitFlashTimer: 0,
      counterGlowTimer: 0,
      berserkTimer: 0,
      exhaustTimer: 0,
      rallyTimer: f.rally ? 1 : 0,
      slowTimer: 0,
      bleedTimer: 0,
      bleedDps: 0,
      isGrabbed: f.grabbed,
      isBoss: f.isBoss,
      affixes: f.affixes,
      colorPrimary: f.colorPrimary,
      colorPlume: f.colorPlume,
    } as unknown as FighterState;

    const vis = createFighterRig(stub, 'gladius');
    this.scene.add(vis.root);
    const entry: RigEntry = {
      vis,
      beam: null,
      beamKey: '',
      state: stub,
      lastX: f.x,
      lastZ: f.z,
      prev: { x: f.x, y: f.y, z: f.z, facing: f.facing },
      next: { x: f.x, y: f.y, z: f.z, facing: f.facing },
    };
    this.rigs.set(f.id, entry);
    return entry;
  }

  private applyInterpolated(dt: number): void {
    const snap = this.latest!;
    const prev = this.previous ?? snap;
    const age = Math.min(1, (performance.now() - this.lastSnapTime) / 1000 / Math.max(0.02, this.snapInterval));
    const seen = new Set<string>();

    for (const f of snap.fighters) {
      seen.add(f.id);
      const entry = this.ensureRig(f);
      const old = prev.fighters.find((p) => p.id === f.id);
      const from = old ? { x: old.x, y: old.y, z: old.z, facing: old.facing } : entry.next;
      entry.prev = from;
      entry.next = { x: f.x, y: f.y, z: f.z, facing: f.facing };

      const x = THREE.MathUtils.lerp(entry.prev.x, entry.next.x, age);
      const z = THREE.MathUtils.lerp(entry.prev.z, entry.next.z, age);
      const y = THREE.MathUtils.lerp(entry.prev.y, entry.next.y, age);
      const facingDiff = Math.atan2(
        Math.sin(entry.next.facing - entry.prev.facing),
        Math.cos(entry.next.facing - entry.prev.facing)
      );
      entry.vis.root.position.set(x, y, z);
      entry.vis.bodyGroup.rotation.y = entry.prev.facing + facingDiff * age;

      // Keep the visible weapon in sync with the authoritative loadout so a
      // guest wielding a spear/hammer actually sees it (held in two hands).
      const wantWeapon = (f.weapon || 'enemy_club') as FighterVisual['currentWeaponId'];
      if (entry.vis.currentWeaponId !== wantWeapon) {
        entry.vis.weaponPivot.remove(entry.vis.weaponMesh);
        disposeTree(entry.vis.weaponMesh);
        entry.vis.weaponMesh = createWeaponMesh(wantWeapon);
        entry.vis.weaponPivot.add(entry.vis.weaponMesh);
        entry.vis.currentWeaponId = wantWeapon;
        configureWeaponGrip(entry.vis, wantWeapon);
      }

      // Drive the same articulated animator the host uses, from snapshot deltas
      const st = entry.state;
      const movedX = x - entry.lastX;
      const movedZ = z - entry.lastZ;
      const stepDt = Math.max(dt, 1 / 60);
      st.vx = movedX / stepDt;
      st.vz = movedZ / stepDt;
      entry.lastX = x;
      entry.lastZ = z;
      st.x = x;
      st.y = y;
      st.z = z;
      st.facing = entry.vis.bodyGroup.rotation.y;
      st.blocking = f.blocking;
      st.isGrabbed = f.grabbed;
      st.stunTimer = f.stun ? 1 : 0;
      st.rallyTimer = f.rally ? 1 : 0;
      st.isBoss = f.isBoss;
      st.affixes = f.affixes;
      st.hp = f.hp;
      st.maxHp = f.maxHp;
      // Windup poses the weapon exactly like the host does, so the trail ribbon reads too
      clearCastPose(entry.vis);
      const swing = f.windupRatio > 0 ? f.windupRatio : f.windupType === 'none' ? 0 : 0;
      const fa = f.anim;
      if (fa?.swingWeapon && fa.swingT !== undefined) {
        const pose = sampleSwing(fa.swingWeapon as WeaponId, fa.swingT);
        const flip = fa.swingWeapon === 'twin_blades' ? (fa.flip ?? 1) : 1;
        entry.vis.weaponPivot.rotation.x = pose.pitch;
        entry.vis.weaponPivot.rotation.y = pose.yaw * flip;
        entry.vis.weaponPivot.rotation.z = pose.roll * flip;
        entry.vis.hips.position.z = pose.lunge;
        entry.vis.hips.rotation.y += pose.torso;
      } else if (entry.vis.twoHanded) {
        const rest = entry.vis.restWeaponRot;
        entry.vis.weaponPivot.rotation.x = THREE.MathUtils.lerp(entry.vis.weaponPivot.rotation.x, rest.x, Math.min(1, dt * 14));
        entry.vis.weaponPivot.rotation.y = THREE.MathUtils.lerp(entry.vis.weaponPivot.rotation.y, rest.y, Math.min(1, dt * 14));
        entry.vis.weaponPivot.rotation.z = THREE.MathUtils.lerp(entry.vis.weaponPivot.rotation.z, rest.z, Math.min(1, dt * 14));
      } else {
        entry.vis.weaponPivot.rotation.x = -0.75 * swing;
        entry.vis.weaponPivot.rotation.y = -0.6 * swing;
      }
      entry.vis.bodyGroup.rotation.order = 'YXZ';
      entry.vis.bodyGroup.rotation.x = 0;
      entry.vis.bodyGroup.rotation.z = 0;
      entry.vis.bodyGroup.position.set(0, 0, 0);
      animateRig(entry.vis, st, dt, this.clock2, { friction: this.friction });
      if (fa?.castId && fa.castT !== undefined) {
        const castId = fa.castId as AbilityIdForAnim;
        if (CAST_PROFILES[castId]) applyCastPose(entry.vis, sampleCast(castId, fa.castT));
      }
      if (fa?.motionKind && fa.motionT !== undefined) {
        const motion =
          fa.motionKind === 'roll' ? sampleRoll(fa.motionT)
          : fa.motionKind === 'spear_charge' ? sampleSpearCharge(fa.motionT)
          : sampleSpecial(fa.special ?? '', fa.motionT);
        applyMotionPose(entry.vis, motion);
        if (fa.motionKind === 'roll') this.fx.dustPuff(x, 0.18, z, 0xd6b27c, 1, 0.6);
      }
      // Both hands onto the haft for two-handed / dual weapons.
      if (entry.vis.twoHanded) poseTwoHandedGrip(entry.vis);
      if (Math.hypot(st.vx, st.vz) > 3.4 && y <= 0.06) {
        this.fx.dustPuff(x, 0.1, z, this.friction < 1 ? 0xdceef8 : 0xc8a878, 1, 0.45);
      }

      // Status ring + telegraph colours mirror the host's rules
      // Two-handed / dual weapons have no scutum — mirror the host's grip.
      if (f.isSelf && this.latest?.hud.weaponCombat) {
        entry.vis.shieldGroup.visible = this.latest.hud.weaponCombat.grip === 'shield';
      }
      const ringMat = entry.vis.statusRing.material as THREE.MeshBasicMaterial;
      let auraIntensity = 1;
      if (f.windupRatio > 0 && f.faction === 'enemy') {
        // Same read-out as the host: the weapon turns green (parryable) or red (not).
        const parryable = f.windupType === 'green' || (f.windupType === 'volley' && Boolean(f.volleyHasGreen));
        setWeaponTint(entry.vis, parryable ? 'parry' : 'danger', f.windupRatio, this.clock2);
        auraIntensity = 1.7;
      } else {
        setWeaponTint(entry.vis, null);
        ringMat.color.setHex(
          f.isSelf
            ? 0x38bdf8
            : f.faction === 'player'
            ? 0x22d3ee
            : f.faction === 'conscript'
            ? 0xc084fc
            : f.isBoss
            ? 0xfacc15
            : f.affixes.length > 0
            ? AFFIXES[f.affixes[0]]?.colorHex ?? 0xef4444
            : 0xef4444
        );
      }
      // Every gladiator (you and your partner) carries a health arc on the sand under the feet.
      if (f.faction === 'player') {
        if (!entry.vis.hpArc) {
          entry.vis.hpArc = createHpArc(f.radius, false);
          entry.vis.root.add(entry.vis.hpArc.group);
        }
        updateHpArc(entry.vis.hpArc, f.hp / Math.max(1, f.maxHp), null, f.hp > 0);
      }
      syncAura(
        entry.vis,
        auraSpecFor({ faction: f.faction, isBoss: f.isBoss, affixes: f.affixes, bossKind: f.bossKind }),
        f.radius,
        dt,
        auraIntensity
      );
      ringMat.opacity = f.isSelf ? 0.9 : f.isBoss ? 0.95 : 0.5;
      entry.vis.stunGroup.visible = f.stun;
      if (f.stun) entry.vis.stunGroup.rotation.y += dt * 5;

      if (f.faction !== 'player') {
        const ratio = Math.max(0.01, f.hp / Math.max(1, f.maxHp));
        entry.vis.hpBarFill.scale.x = ratio;
        entry.vis.hpBarFill.position.x = -(1 - ratio) * 0.59;
      }

      // Elite / boss light columns
      const beamKey = f.isBoss ? 'boss' : f.affixes[0] || '';
      if (beamKey !== entry.beamKey) {
        if (entry.beam) {
          entry.vis.root.remove(entry.beam);
          entry.beam = null;
        }
        entry.beamKey = beamKey;
        if (beamKey) {
          const color = f.isBoss ? 0xfacc15 : AFFIXES[beamKey]?.colorHex ?? 0xef4444;
          entry.beam = createEliteBeam(color, f.isBoss);
          entry.vis.root.add(entry.beam);
        }
      }
      if (entry.beam) entry.beam.rotation.y += dt * (f.isBoss ? 1.2 : 2.2);
    }

    // Remove rigs that vanished on the host
    for (const [id, entry] of this.rigs) {
      if (!seen.has(id)) {
        this.scene.remove(entry.vis.root);
        disposeTree(entry.vis.root);
        this.rigs.delete(id);
      }
    }

    // Projectiles & pickups are rebuilt cheaply each snapshot (they are few)
    clearAndDisposeGroup(this.projectileGroup);
    for (const p of snap.projectiles) {
      const m = new THREE.Mesh(
        p.kind === 'net'
          ? new THREE.TorusGeometry(0.55, 0.08, 6, 14)
          : new THREE.CylinderGeometry(0.05, 0.05, 1.8, 6),
        new THREE.MeshBasicMaterial({
          color: p.green ? 0x22ff66 : p.kind === 'net' ? 0x38bdf8 : p.kind === 'arrow' ? 0xfbbf24 : 0x7dd3fc,
        })
      );
      if (p.kind !== 'net') m.rotation.x = Math.PI / 2;
      else m.rotation.x = Math.PI / 2;
      m.position.set(p.x, p.y, p.z);
      this.projectileGroup.add(m);
    }
    clearAndDisposeGroup(this.pickupGroup);
    for (const pk of snap.pickups) {
      const color =
        pk.kind === 'heal' ? 0x22c55e : pk.kind === 'laurel' ? 0xfacc15 : pk.kind === 'coins' ? 0xf59e0b : 0xf97316;
      const m = new THREE.Mesh(
        new THREE.OctahedronGeometry(0.42, 0),
        new THREE.MeshStandardMaterial({ color, emissive: color, emissiveIntensity: 0.5 })
      );
      m.position.set(pk.x, 0.7 + Math.sin(this.clock * 4 + pk.x) * 0.14, pk.z);
      this.pickupGroup.add(m);
    }

    // Telegraphed weather strikes (lightning, meteors, icicles)
    clearAndDisposeGroup(this.strikeGroup);
    for (const st of snap.strikes ?? []) {
      const fill = new THREE.Mesh(
        new THREE.CircleGeometry(st.radius * Math.max(0.05, st.progress), 32),
        new THREE.MeshBasicMaterial({ color: st.color, transparent: true, opacity: 0.12 + st.progress * 0.38, depthWrite: false })
      );
      fill.rotation.x = -Math.PI / 2;
      fill.position.set(st.x, 0.06, st.z);
      const ring = new THREE.Mesh(
        new THREE.RingGeometry(st.radius * 0.9, st.radius, 32),
        new THREE.MeshBasicMaterial({ color: st.color, transparent: true, opacity: 0.8, side: THREE.DoubleSide, depthWrite: false })
      );
      ring.rotation.x = -Math.PI / 2;
      ring.position.set(st.x, 0.07, st.z);
      this.strikeGroup.add(fill, ring);
    }

    // Camera follows the guest's own gladiator
    const self = snap.fighters.find((f) => f.isSelf);
    if (self) {
      const tx = self.x * 0.52;
      const tz = self.z * 0.52;
      this.camera.position.x = THREE.MathUtils.lerp(this.camera.position.x, tx, Math.min(1, dt * 5));
      this.camera.position.z = THREE.MathUtils.lerp(this.camera.position.z, tz + 14.5, Math.min(1, dt * 5));
      this.camera.position.y = 30.5;
      this.camera.lookAt(this.camera.position.x, 0.5, this.camera.position.z - 15.3);
    }
  }

  private animateCrowd(dt: number): void {
    for (const s of this.spectators) {
      s.cheerBoost = Math.max(0, s.cheerBoost - dt);
      const m = this.spectatorMeshes.get(s.id);
      if (!m) continue;
      const amp = 0.08 + s.cheerBoost * 0.24;
      m.position.y = s.baseY + Math.abs(Math.sin(this.clock * (3.5 + s.cheerBoost * 8) + s.bobPhase)) * amp;
    }
  }
}
