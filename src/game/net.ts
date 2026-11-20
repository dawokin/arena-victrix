import { HudSnapshot, WeaponId } from './types';

export type NetMode = 'coop' | 'duel';
export type NetRole = 'host' | 'guest';
export type NetStatus =
  | 'idle'
  | 'creating'
  | 'waiting'
  | 'connecting'
  | 'connected'
  | 'error'
  | 'closed';

export type TransportKind = 'peer' | 'local';

/** Compact per-frame guest input (host is authoritative). */
export interface ClientInput {
  seq: number;
  t: number;
  mx: number;
  mz: number;
  aimX: number;
  aimZ: number;
  attack: boolean;
  block: boolean;
  bash: boolean;
  dash: boolean;
  shove: boolean;
  grab: boolean;
  berserk: boolean;
  abilityE: boolean;
  abilityR: boolean;
  /** Recruit the nearest spectator (T). */
  summon: boolean;
  /** Trigger the boss finisher (X). */
  finisher: boolean;
  weapon: WeaponId | null;
}

export const EMPTY_INPUT: ClientInput = {
  seq: 0,
  t: 0,
  mx: 0,
  mz: 0,
  aimX: 0,
  aimZ: 1,
  attack: false,
  block: false,
  bash: false,
  dash: false,
  shove: false,
  grab: false,
  berserk: false,
  abilityE: false,
  abilityR: false,
  summon: false,
  finisher: false,
  weapon: null,
};

export interface RemoteFighter {
  id: string;
  faction: 'player' | 'enemy' | 'conscript';
  x: number;
  y: number;
  z: number;
  facing: number;
  hp: number;
  maxHp: number;
  scale: number;
  radius: number;
  colorPrimary: number;
  colorPlume: number;
  name: string;
  affixes: string[];
  isBoss: boolean;
  /** Which unique location boss this is (drives its aura colour). */
  bossKind?: string;
  windupType: string;
  volleyHasGreen?: boolean;
  windupRatio: number;
  stun: boolean;
  blocking: boolean;
  grabbed: boolean;
  rally: boolean;
  weapon: string;
  isSelf: boolean;
  /** This fighter's own animation timelines (swing, ability cast, roll/charge/special). */
  anim?: {
    swingWeapon?: string;
    swingT?: number;
    flip?: number;
    castId?: string;
    castT?: number;
    motionKind?: string;
    motionT?: number;
    special?: string;
  };
}

export interface RemoteProjectile {
  x: number;
  y: number;
  z: number;
  kind: 'pilum' | 'net' | 'arrow';
  green?: boolean;
}

export interface RemotePickup {
  x: number;
  z: number;
  kind: string;
}

export interface RemoteLabel {
  id: number;
  text: string;
  color: string;
  x: number;
  y: number;
  z: number;
  large: boolean;
}

export interface DuelState {
  round: number;
  winsHost: number;
  winsGuest: number;
  phase: 'fight' | 'roundEnd' | 'matchEnd';
  timer: number;
  winner: 'host' | 'guest' | null;
}

export interface CorpseNet { x: number; z: number; vx: number; vz: number; scale: number; color: number; plume: number; boss: boolean; }

export interface WorldSnapshot {
  tick: number;
  time: number;
  mode: NetMode;
  fighters: RemoteFighter[];
  projectiles: RemoteProjectile[];
  pickups: RemotePickup[];
  labels: RemoteLabel[];
  deaths: CorpseNet[];
  hud: HudSnapshot;
  duel: DuelState | null;
  location: string;
  strikes: { x: number; z: number; radius: number; progress: number; color: number }[];
}

export type NetMessage =
  | { kind: 'hello'; mode: NetMode; lang: string }
  | { kind: 'welcome'; mode: NetMode; lang: string }
  | { kind: 'input'; input: ClientInput }
  | { kind: 'snapshot'; snap: WorldSnapshot }
  | { kind: 'choice'; optionId: string }
  | { kind: 'ping'; t: number }
  | { kind: 'pong'; t: number }
  | { kind: 'bye' };

const CODE_ALPHABET = 'ACDEFGHJKLMNPQRTUVWXY3479';
const HEARTBEAT_INTERVAL_MS = 1200;
const HEARTBEAT_TIMEOUT_MS = 6500;

export function makeRoomCode(length = 5): string {
  let out = '';
  const bytes = new Uint32Array(length);
  if (typeof crypto !== 'undefined' && crypto.getRandomValues) {
    crypto.getRandomValues(bytes);
    for (let i = 0; i < length; i++) out += CODE_ALPHABET[bytes[i] % CODE_ALPHABET.length];
  } else {
    for (let i = 0; i < length; i++)
      out += CODE_ALPHABET[Math.floor(Math.random() * CODE_ALPHABET.length)];
  }
  return out;
}

export function normalizeRoomCode(raw: string): string {
  return raw.toUpperCase().replace(/[^A-Z0-9]/g, '').slice(0, 8);
}

export function isValidRoomCode(raw: string): boolean {
  // Validate before truncation: a 9+ character string is not a valid room code.
  const cleaned = raw.toUpperCase().replace(/[^A-Z0-9]/g, '');
  return cleaned.length >= 4 && cleaned.length <= 8;
}

export interface NetTransport {
  readonly kind: TransportKind;
  send(msg: NetMessage): void;
  close(): void;
  onMessage: ((msg: NetMessage) => void) | null;
  onOpen: (() => void) | null;
  onClose: (() => void) | null;
  onError: ((reason: string) => void) | null;
}

export type NetTransportFactory = (
  roomCode: string,
  role: NetRole,
  kind: TransportKind
) => NetTransport;

/** Same-device relay: two browser tabs/windows share a room via BroadcastChannel. */
class LocalTransport implements NetTransport {
  readonly kind: TransportKind = 'local';
  private channel: BroadcastChannel | null = null;
  onMessage: ((msg: NetMessage) => void) | null = null;
  onOpen: (() => void) | null = null;
  onClose: (() => void) | null = null;
  onError: ((reason: string) => void) | null = null;

  constructor(roomCode: string) {
    try {
      this.channel = new BroadcastChannel(`avx-local-${roomCode}`);
      this.channel.onmessage = (ev: MessageEvent) => {
        const msg = ev.data as NetMessage;
        if (!msg || typeof msg !== 'object') return;
        this.onMessage?.(msg);
      };
      // BroadcastChannel has no handshake; open immediately.
      setTimeout(() => this.onOpen?.(), 0);
    } catch (err) {
      this.onError?.(err instanceof Error ? err.message : 'local relay unavailable');
    }
  }

  send(msg: NetMessage): void {
    this.channel?.postMessage(msg);
  }

  close(): void {
    this.channel?.close();
    this.channel = null;
    this.onClose?.();
  }
}

/** Internet relay through the public PeerJS broker: the room code IS the host peer id. */
class PeerTransport implements NetTransport {
  readonly kind: TransportKind = 'peer';
  onMessage: ((msg: NetMessage) => void) | null = null;
  onOpen: (() => void) | null = null;
  onClose: (() => void) | null = null;
  onError: ((reason: string) => void) | null = null;

  private peer: import('peerjs').Peer | null = null;
  private conn: import('peerjs').DataConnection | null = null;
  private disposed = false;

  constructor(roomCode: string, role: NetRole) {
    const peerId = `avx-${roomCode}`;
    import('peerjs')
      .then(({ default: Peer }) => {
        if (this.disposed) return;
        const peer = role === 'host' ? new Peer(peerId) : new Peer();
        this.peer = peer;

        peer.on('error', (err: Error & { type?: string }) => {
          const reason =
            err.type === 'unavailable-id'
              ? 'room code already taken'
              : err.type === 'peer-unavailable'
              ? 'no such room'
              : err.message || 'relay error';
          this.onError?.(reason);
        });

        if (role === 'host') {
          peer.on('open', () => this.onOpen?.());
          peer.on('connection', (conn) => {
            this.conn = conn;
            this.wireConnection(conn);
          });
        } else {
          peer.on('open', () => {
            const conn = peer.connect(peerId, { reliable: false, serialization: 'json' });
            this.conn = conn;
            this.wireConnection(conn);
          });
        }
      })
      .catch((err: unknown) => {
        this.onError?.(err instanceof Error ? err.message : 'peerjs unavailable');
      });
  }

  private wireConnection(conn: import('peerjs').DataConnection): void {
    conn.on('open', () => this.onOpen?.());
    conn.on('data', (data) => {
      const msg = data as NetMessage;
      if (!msg || typeof msg !== 'object') return;
      this.onMessage?.(msg);
    });
    conn.on('close', () => this.onClose?.());
    conn.on('error', (err: Error) => this.onError?.(err.message || 'connection error'));
  }

  send(msg: NetMessage): void {
    if (this.conn?.open) {
      try {
        this.conn.send(msg);
      } catch {
        /* drop on transient failure */
      }
    }
  }

  close(): void {
    this.disposed = true;
    try {
      this.conn?.close();
    } catch {
      /* ignore */
    }
    try {
      this.peer?.destroy();
    } catch {
      /* ignore */
    }
    this.conn = null;
    this.peer = null;
    this.onClose?.();
  }
}

export interface NetSessionCallbacks {
  onStatus: (status: NetStatus, detail?: string) => void;
  onMessage: (msg: NetMessage) => void;
  onLatency: (ms: number) => void;
}

/**
 * Room-code session: host advertises a code, guest dials it.
 * Falls back to the local relay when the internet broker is unreachable.
 */
export class NetSession {
  readonly roomCode: string;
  readonly role: NetRole;
  readonly mode: NetMode;
  readonly transportKind: TransportKind;
  status: NetStatus = 'idle';
  latency = 0;

  private transport: NetTransport | null = null;
  private transportFactory: NetTransportFactory;
  private pingTimer = 0;
  private lastMessageAt = 0;
  private callbacks: NetSessionCallbacks;

  constructor(
    roomCode: string,
    role: NetRole,
    mode: NetMode,
    transportKind: TransportKind,
    callbacks: NetSessionCallbacks,
    transportFactory?: NetTransportFactory
  ) {
    this.roomCode = normalizeRoomCode(roomCode);
    this.role = role;
    this.mode = mode;
    this.transportKind = transportKind;
    this.callbacks = callbacks;
    this.transportFactory = transportFactory ?? ((code, sessionRole, kind) =>
      kind === 'local' ? new LocalTransport(code) : new PeerTransport(code, sessionRole)
    );
  }

  start(): void {
    this.lastMessageAt = performance.now();
    this.setStatus(this.role === 'host' ? 'creating' : 'connecting');
    this.transport = this.transportFactory(this.roomCode, this.role, this.transportKind);

    this.transport.onOpen = () => {
      // A guest can connect before the host's open event fires; never downgrade the state.
      if (this.role === 'host' && this.status !== 'connected') this.setStatus('waiting');
      else if (this.role === 'guest' && this.status !== 'closed' && this.status !== 'error') this.announceGuest();
    };
    this.transport.onMessage = (msg) => {
      this.lastMessageAt = performance.now();
      if (msg.kind === 'hello' && this.role === 'host') {
        if (this.status !== 'connected') this.setStatus('connected');
        // Re-send welcome so an unreliable channel can recover a dropped handshake packet.
        this.send({ kind: 'welcome', mode: this.mode, lang: 'en' });
      } else if (msg.kind === 'welcome' && this.role === 'guest') {
        if (this.status !== 'connected') this.setStatus('connected');
      } else if (msg.kind === 'ping') {
        this.send({ kind: 'pong', t: msg.t });
        return;
      } else if (msg.kind === 'pong') {
        this.latency = Math.max(0, Math.round(performance.now() - msg.t));
        this.callbacks.onLatency(this.latency);
        return;
      }
      this.callbacks.onMessage(msg);
    };
    this.transport.onClose = () => this.finish('closed');
    this.transport.onError = (reason) => this.finish('error', reason);

    this.pingTimer = setInterval(() => {
      if (this.status === 'connected') {
        if (performance.now() - this.lastMessageAt >= HEARTBEAT_TIMEOUT_MS) {
          this.finish('closed', 'connection timed out');
          return;
        }
        this.send({ kind: 'ping', t: performance.now() });
      } else if (this.role === 'guest' && this.status === 'connecting') {
        this.announceGuest();
      }
    }, HEARTBEAT_INTERVAL_MS) as unknown as number;
  }

  /** Guest announces itself once the transport is live (local relay has no 'open' handshake). */
  announceGuest(): void {
    if (this.role !== 'guest') return;
    this.send({ kind: 'hello', mode: this.mode, lang: 'en' });
  }

  private finish(status: 'closed' | 'error', detail?: string): void {
    if (this.pingTimer) clearInterval(this.pingTimer);
    this.pingTimer = 0;

    const transport = this.transport;
    this.transport = null;
    if (transport) {
      transport.onMessage = null;
      transport.onOpen = null;
      transport.onClose = null;
      transport.onError = null;
      try {
        transport.close();
      } catch {
        /* ignore transport teardown failures */
      }
    }
    this.setStatus(status, detail);
  }

  private setStatus(status: NetStatus, detail?: string): void {
    this.status = status;
    this.callbacks.onStatus(status, detail);
  }

  send(msg: NetMessage): void {
    this.transport?.send(msg);
  }

  get connected(): boolean {
    return this.status === 'connected';
  }

  close(): void {
    if (this.status === 'closed' && !this.transport) return;
    this.send({ kind: 'bye' });
    this.finish('closed');
  }
}
