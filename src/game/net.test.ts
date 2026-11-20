import assert from 'node:assert/strict';
import fs from 'node:fs';
import path from 'node:path';
import {
  EMPTY_INPUT,
  isValidRoomCode,
  makeRoomCode,
  NetSession,
  normalizeRoomCode,
} from './net';
import type { NetMessage, NetStatus, NetTransport } from './net';

// 1. Room codes are short, unambiguous and valid by construction
{
  const codes = new Set<string>();
  for (let i = 0; i < 500; i++) {
    const code = makeRoomCode();
    assert.equal(code.length, 5);
    assert.match(code, /^[ACDEFGHJKLMNPQRTUVWXY3479]{5}$/);
    assert.ok(isValidRoomCode(code));
    codes.add(code);
  }
  assert.ok(codes.size > 480, 'room codes must be well distributed');

  assert.equal(normalizeRoomCode(' k7-m2q '), 'K7M2Q');
  assert.equal(isValidRoomCode('AB'), false, 'too short to be a room');
  assert.equal(isValidRoomCode('ABCDEFGH'), true);
  assert.equal(isValidRoomCode('ABCDEFGHI'), false, 'over-long codes are rejected');
}

// 2. Guest input defaults are inert so a stalled guest never walks or swings
{
  assert.equal(EMPTY_INPUT.mx, 0);
  assert.equal(EMPTY_INPUT.mz, 0);
  assert.equal(EMPTY_INPUT.attack, false);
  assert.equal(EMPTY_INPUT.block, false);
  assert.equal(EMPTY_INPUT.grab, false);
  assert.equal(EMPTY_INPUT.berserk, false);
  assert.equal(EMPTY_INPUT.weapon, null);
}

// 3. Local relay session: two sessions in one process exchange messages (host/guest handshake)
{
  const received: string[] = [];
  const hostLog: string[] = [];
  const code = makeRoomCode();

  const host = new NetSession(code, 'host', 'coop', 'local', {
    onStatus: (s) => hostLog.push(s),
    onMessage: (m) => received.push(`host:${m.kind}`),
    onLatency: () => {},
  });
  const guest = new NetSession(code, 'guest', 'coop', 'local', {
    onStatus: () => {},
    onMessage: (m) => received.push(`guest:${m.kind}`),
    onLatency: () => {},
  });

  host.start();
  guest.start();
  guest.announceGuest();
  guest.send({ kind: 'input', input: EMPTY_INPUT });

  // BroadcastChannel is async; give the event loop a tick before asserting.
  await new Promise((r) => setTimeout(r, 60));

  assert.ok(hostLog.includes('creating') || hostLog.includes('waiting'), 'host must advertise the room');
  assert.ok(received.includes('host:hello'), 'host should receive the guest hello');
  assert.ok(received.includes('host:input'), 'host should receive guest input');
  assert.ok(received.includes('guest:welcome'), 'guest should be welcomed into the room');
  assert.equal(host.status, 'connected');
  assert.equal(guest.status, 'connected');

  host.close();
  guest.close();
  assert.equal(host.status, 'closed');
}

// 4. Guest hello must wait for the data channel to open, not a timing guess.
{
  class DelayedTransport implements NetTransport {
    readonly kind = 'local' as const;
    onMessage: ((msg: NetMessage) => void) | null = null;
    onOpen: (() => void) | null = null;
    onClose: (() => void) | null = null;
    onError: ((reason: string) => void) | null = null;
    isOpen = false;
    closeCalls = 0;
    sent: NetMessage[] = [];

    send(msg: NetMessage): void {
      if (this.isOpen) this.sent.push(msg);
    }
    close(): void {
      this.closeCalls++;
      this.isOpen = false;
      this.onClose?.();
    }
    open(): void {
      this.isOpen = true;
      this.onOpen?.();
    }
    fail(reason: string): void {
      this.isOpen = false;
      this.onError?.(reason);
    }
    drop(): void {
      this.isOpen = false;
      this.onClose?.();
    }
  }

  const transport = new DelayedTransport();
  let factoryCalls = 0;
  const session = new NetSession('RACE1', 'guest', 'coop', 'local', {
    onStatus: () => {}, onMessage: () => {}, onLatency: () => {},
  }, () => { factoryCalls++; return transport; });

  session.start();
  try {
    assert.equal(factoryCalls, 1, 'session must use its injected transport');
    assert.equal(transport.sent.some((msg) => msg.kind === 'hello'), false, 'do not send hello before open');
    transport.open();
    assert.ok(transport.sent.some((msg) => msg.kind === 'hello'), 'send hello as soon as the transport opens');
  } finally {
    session.close();
  }

  // Duplicate handshake packets must not restart host game state or fire UI transitions twice.
  const hostTransport = new DelayedTransport();
  const hostStatuses: NetStatus[] = [];
  const host = new NetSession('RACE2', 'host', 'coop', 'local', {
    onStatus: (status) => hostStatuses.push(status), onMessage: () => {}, onLatency: () => {},
  }, () => hostTransport);
  host.start();
  hostTransport.open();
  hostTransport.onMessage?.({ kind: 'hello', mode: 'coop', lang: 'en' });
  hostTransport.onMessage?.({ kind: 'hello', mode: 'coop', lang: 'en' });
  assert.equal(hostStatuses.filter((status) => status === 'connected').length, 1, 'host connection transition is idempotent');
  assert.equal(hostTransport.sent.filter((msg) => msg.kind === 'welcome').length, 2, 'duplicate hello can recover a lost welcome');
  host.close();

  const guestTransport = new DelayedTransport();
  const guestStatuses: NetStatus[] = [];
  const guest = new NetSession('RACE3', 'guest', 'coop', 'local', {
    onStatus: (status) => guestStatuses.push(status), onMessage: () => {}, onLatency: () => {},
  }, () => guestTransport);
  guest.start();
  guestTransport.open();
  guestTransport.onMessage?.({ kind: 'welcome', mode: 'coop', lang: 'en' });
  guestTransport.onMessage?.({ kind: 'welcome', mode: 'coop', lang: 'en' });
  assert.equal(guestStatuses.filter((status) => status === 'connected').length, 1, 'guest connection transition is idempotent');
  guest.close();

  const failedTransport = new DelayedTransport();
  const failed = new NetSession('RACE4', 'guest', 'coop', 'local', {
    onStatus: () => {}, onMessage: () => {}, onLatency: () => {},
  }, () => failedTransport);
  failed.start();
  try {
    failedTransport.open();
    failedTransport.fail('signaling failed');
    assert.equal(failed.status, 'error');
    assert.equal(failedTransport.closeCalls, 1, 'failed transport must be torn down');
    assert.equal((failed as unknown as { pingTimer: number }).pingTimer, 0, 'failed session clears its heartbeat timer');
  } finally {
    failed.close();
  }

  const droppedTransport = new DelayedTransport();
  const dropped = new NetSession('RACE5', 'guest', 'coop', 'local', {
    onStatus: () => {}, onMessage: () => {}, onLatency: () => {},
  }, () => droppedTransport);
  dropped.start();
  try {
    droppedTransport.open();
    droppedTransport.drop();
    assert.equal(dropped.status, 'closed');
    assert.equal((dropped as unknown as { pingTimer: number }).pingTimer, 0, 'remote disconnect clears its heartbeat timer');
  } finally {
    dropped.close();
  }

  // A silent but still-open data channel must not leave a client connected forever.
  const silentTransport = new DelayedTransport();
  const silent = new NetSession('RACE6', 'guest', 'coop', 'local', {
    onStatus: () => {}, onMessage: () => {}, onLatency: () => {},
  }, () => silentTransport);
  silent.start();
  try {
    silentTransport.open();
    silentTransport.onMessage?.({ kind: 'welcome', mode: 'coop', lang: 'en' });
    await new Promise((resolve) => setTimeout(resolve, 7600));
    assert.equal(silent.status, 'closed', 'missed heartbeats must end a dead session');
    assert.equal((silent as unknown as { pingTimer: number }).pingTimer, 0, 'heartbeat timeout clears its timer');
  } finally {
    silent.close();
  }
}

// Disconnect handling must not use a render-time 'menu' closure or miss cleanup.
{
  const app = fs.readFileSync(path.join(process.cwd(), 'src/App.tsx'), 'utf8');
  assert.ok(app.includes('if (sessionRef.current !== session) return;'), 'ignore stale connection callbacks');
  assert.ok(!app.includes("status === 'closed' && view !== 'menu'"), 'a live connection must leave game view when transport closes');
}

console.log('ALL MULTIPLAYER TRANSPORT TESTS PASSED!');
