/** The boxes this telephone is paired with, and the one that is open. */
import type { BoxGroups } from '../box/contracts.ts';
import { createContext, type ReactNode, useContext, useEffect, useRef, useState, useSyncExternalStore } from 'react';
import { AppState, Platform } from 'react-native';
import * as Device from 'expo-device';
import { Access, type Grant, metadataOf } from '../box/access.ts';
import { Door } from '../box/door.ts';
import { BoxError, codeOf } from '../box/errors.ts';
import { Box, pair } from '../box/model.ts';
import { newKey } from '../box/sign.ts';
import { Store } from '../box/store.ts';
import { say } from './asking';
import { browser, feel, notes, person, random, secrets } from './phone';
import { saying } from './words';

export interface Known { id: string; name: string; base: string }
interface Secret { device: string; secret: string; grant: Grant | null }
const nameOf = (id: string) => `box.${id}`;

export const known = new Store<Known[]>([]);
export const current = new Store<{ known: Known; box: Box } | null>(null);
export const ready = new Store(false);

const accessOf = (grant: Grant | null, keep: (g: Grant) => void | Promise<void>) => new Access(grant, { random, browser, keep });

export function useStore<T>(s: Store<T>): T { return useSyncExternalStore(s.watch, s.get, s.get); }

export async function begin(): Promise<void> {
  const all: { boxes: Known[]; open: string | null } = (await notes.get('boxes')) ?? { boxes: [], open: null };
  known.set(all.boxes);
  const first = all.boxes.find((b) => b.id === all.open) ?? all.boxes[0];
  if (first) await enter(first.id);
  ready.set(true);
}
const remember = () => notes.set('boxes', { boxes: known.get(), open: current.get()?.known.id ?? null });

/** Opens one that is paired already. What it had the last time is there while it answers. */
export async function enter(id: string): Promise<void> {
  const k = known.get().find((b) => b.id === id);
  const s: Secret | null = k ? await secrets.get(nameOf(id)) : null;
  if (!k || !s) { known.update((l) => l.filter((b) => b.id !== id)); await remember(); return; }
  current.get()?.box.close();
  const access = accessOf(s.grant, (grant) => secrets.set(nameOf(id), { ...s, grant }));
  const box = new Box({ door: new Door({ base: k.base, me: { device: s.device, box: id, secret: s.secret }, access, random }), person });
  const last = await notes.get(`last.${id}`);
  if (Array.isArray(last)) box.sessions.set(new Map(last));
  current.set({ known: k, box });
  await remember();
  if (AppState.currentState !== 'background') box.open();
}

/** `step`: said on the screen while it happens. */
export async function connect(address: string, step: (s: 'connecting' | 'signing' | 'pairing') => void): Promise<void> {
  const base = baseOf(address);
  if (!base) throw new BoxError('bad_address', 'not an address');
  step('connecting');
  let grant: Grant | null = null;
  const access = accessOf(null, (g) => { grant = g; });
  const resource = `${base}/device`;
  let first: Response;
  try { first = await fetch(`${resource}/gateway/v1`, { redirect: 'manual' }); } catch (err) { throw new BoxError('offline', String(err)); }
  const metadata = metadataOf(first);
  if (metadata) {
    step('signing');
    if (!(await access.signIn(metadata, resource))) throw new BoxError('gave_up', 'closed');
    grant = access.grant;
  }
  step('pairing');
  const door = new Door({ base, me: null, access: metadata ? access : null, random });
  const hello = await door.get<{ api?: string; box: { id: string; name: string } | null }>('/gateway/v1').catch((err) => { throw codeOf(err) === 'sign_in' && !metadata ? new BoxError('unreadable', 'not a box') : err; });
  if (hello.api !== 'gateway-v1') throw new BoxError('unreadable', 'not a box');
  const { secret, publicKey } = newKey(random);
  const { device, box } = await pair(door, { publicKey, name: (Device.deviceName || Device.modelName || 'Phone').replace(/[\u0000-\u001f\u007f]/g, '').slice(0, 64), platform: Platform.OS });
  await secrets.set(nameOf(box), { device: device.id, secret, grant } satisfies Secret);
  known.update((l) => [...l.filter((b) => b.id !== box), { id: box, name: hello.box?.name ?? base.replace(/^https?:\/\//, ''), base }]);
  await enter(box);
  feel.good();
}

/** What a person types for an address, as an address: https, but at the machine itself. */
export function baseOf(text: string): string | null {
  const s = text.trim().replace(/\/+$/, '');
  try {
    const u = new URL(/^https?:\/\//i.test(s) ? s : `https://${s}`);
    const local = ['localhost', '127.0.0.1'].includes(u.hostname);
    if ((!u.hostname.includes('.') && !local) || (u.protocol === 'http:' && !local)) return null;
    return u.origin;
  } catch { return null; }
}

/** The login that stands before the box ended: the person signs in again, and the pairing stays. */
export async function signInAgain(): Promise<void> {
  const { box, known: k } = current.get()!;
  const resource = `${k.base}/device`;
  const metadata = metadataOf(await fetch(`${resource}/gateway/v1`, { redirect: 'manual' }));
  if (metadata) { await box.door.access!.signIn(metadata, resource); const s: Secret = await secrets.get(nameOf(k.id)); await secrets.set(nameOf(k.id), { ...s, grant: box.door.access!.grant }); }
  await box.open();
}

/** `tell`: the box is told too, when it can hear. */
export async function forget(id: string, tell: boolean): Promise<void> {
  const c = current.get();
  if (c?.known.id === id) {
    if (tell) await c.box.leave();
    c.box.close();
    await c.box.door.access?.signOut();
    current.set(null);
  }
  known.update((l) => l.filter((b) => b.id !== id));
  await Promise.all([secrets.drop(nameOf(id)), notes.drop(`last.${id}`), remember()]);
  const next = known.get()[0];
  if (!current.get() && next) await enter(next.id);
}

const Ctx = createContext<Box | null>(null);
/** The box of the screens below it. */
export function InBox({ box, children }: { box: Box; children: ReactNode }) { return <Ctx.Provider value={box}>{children}</Ctx.Provider>; }
export const useBox = (): Box => { const b = useContext(Ctx); if (!b) throw new Error('no box here'); return b; };

/** The box is listened to while the app is before the person, and only then. */
export function useForeground(): void {
  useEffect(() => {
    let was = AppState.currentState;
    const s = AppState.addEventListener('change', (now) => {
      const c = current.get();
      if (now === 'active' && was !== 'active') c?.box.open();
      if (now === 'background' && c) { c.box.close(); notes.set(`last.${c.known.id}`, [...c.box.sessions.get()].slice(0, 100)); }
      was = now;
    });
    return () => s.remove();
  }, []);
}

/** A group of the box as it is, read again whenever the box says that it changed. */
type Told<T> = { state: T | null; error: unknown; again: () => Promise<void> };
export function useGroup<K extends keyof BoxGroups>(name: K, question?: string): Told<BoxGroups[K]>;
export function useGroup<T = Record<string, any>>(name: string, question?: string): Told<T>;
export function useGroup<T = Record<string, any>>(name: string, question = ''): Told<T> {
  const box = useBox();
  const n = useStore(box.groups)[name.split('/')[0]!];
  const status = useStore(box.status);
  const [got, setGot] = useState<{ state: T | null; error: unknown }>({ state: null, error: null });
  const turn = useRef(0);
  const again = async () => {
    turn.current += 1;
    const mine = turn.current;
    try { const state = await box.group(name, question) as T; if (mine === turn.current) setGot({ state, error: null }); } catch (error) { if (mine === turn.current) setGot((was) => ({ state: was.state, error })); }
  };
  useEffect(() => { again(); }, [box, name, question, n, status === 'open']);
  return { ...got, again };
}

/** Does something and says what went wrong. True: it was done. */
export async function attempt(f: () => Promise<unknown>, done?: string): Promise<boolean> {
  try { await f(); if (done) say(done); feel.good(); return true; } catch (err) {
    if (codeOf(err) !== 'stopped') { feel.bad(); say(saying(err), true); }
    return false;
  }
}
/** The same, with whether it is under way, for a button. */
export function useDoing(): [boolean, (f: () => Promise<unknown>, done?: string) => Promise<boolean>] {
  const [doing, set] = useState(false);
  return [doing, async (f, done) => { if (doing) return false; set(true); try { return await attempt(f, done); } finally { set(false); } }];
}
