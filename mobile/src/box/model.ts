/** One box as this telephone knows it: what it was told, kept up while the app is before the person, and what it can be asked. No screen here. */
import type { BoxConversation, BoxGroupDone, BoxDone, BoxGroups, BoxGroupState, BoxHello, BoxJob, BoxSession, BoxSessionList, BoxSessionOpen, BotsDone, BotsHello, BotsView, GatewayHello, GatewayDevice, VoiceHello, VoiceTranscription } from './contracts.ts';
import { changed, type Writing, written } from './bots.ts';
import { folded, type Sending, withOlder } from './conversation.ts';
import { type Asked, Door } from './door.ts';
import { BoxError, codeOf } from './errors.ts';
import { type Line, Live } from './live.ts';
import { type Sessions, withSession } from './sessions.ts';
import { Store } from './store.ts';

/** `out`: this telephone was let out of the box. `sign_in`: the login before the box wants the person. */
export type Status = 'new' | 'open' | 'joining' | 'lost' | 'out' | 'sign_in';
/** Asks the person to say that it is them; false: they would not. */
export type Person = (why: string) => Promise<boolean>;
export interface Picture { mime: 'image/png' | 'image/jpeg' | 'image/gif' | 'image/webp'; data: string }
type Known<K extends string> = K extends keyof BoxGroups ? BoxGroups[K] : Record<string, any>;

const TOUCH_MS = 60000;

/** What is watched by somebody, and forgotten a little after the last one left: a screen that is opened again finds it. */
interface Followed<T> { store: Store<T | null>; error: Store<string | null>; users: number; stop: () => void; timer: ReturnType<typeof setTimeout> | null }

export class Box {
  door: Door;
  status = new Store<Status>('new');
  hello = new Store<BoxHello | null>(null);
  me = new Store<GatewayDevice | null>(null);
  voice = new Store<boolean>(false);
  sessions = new Store<Sessions>(new Map());
  bots = new Store<BotsHello | null>(null);
  jobs = new Store<Map<string, BoxJob>>(new Map());
  /** Grows each time a group of the box is to be read again. */
  groups = new Store<Record<string, number>>({});
  /** What was written and the box has not said back yet, by session. */
  sending = new Store<Record<string, Sending[]>>({});

  private person: Person;
  private boxLine: Live;
  private botsLine: Live;
  private cursor: string | null = null;
  private botsCursor: string | null = null;
  private touchedAt = 0;
  private conversations = new Map<string, Followed<BoxConversation>>();
  private views = new Map<string, Followed<BotsView>>();
  private writings = new Map<string, Store<Writing | null>>();
  private bodies = new Map<string, object>();
  private now: () => number;

  constructor({ door, person, now = Date.now, open }: { door: Door; person: Person; now?: () => number; open?: ConstructorParameters<typeof Live>[0]['open'] }) {
    this.door = door;
    this.person = person;
    this.now = now;
    this.boxLine = new Live({ door, block: 'box', changed: (l) => this.lineIs(l), why: () => this.look(), open });
    this.botsLine = new Live({ door, block: 'bots', why: async () => !['out', 'sign_in'].includes(this.status.get()), open });
    this.boxLine.listen({ ask: () => ({ channel: 'events', after: this.cursor, types: null }), told: (m) => this.toldBox(m) });
    this.botsLine.listen({ ask: () => ({ channel: 'events', after: this.botsCursor, types: null }), told: (m) => this.toldBots(m) });
  }

  // ---- while the person is here

  /** The app came before the person: everything is brought up to now. */
  async open(): Promise<void> {
    if (this.status.get() !== 'open') this.status.set('joining');
    if (!(await this.look()) && ['out', 'sign_in'].includes(this.status.get())) return;
    await this.load().catch(() => {});
    this.boxLine.start();
    this.botsLine.start();
  }

  close(): void {
    this.boxLine.say({ op: 'here', id: 'here', state: 'background', what: 'client', quiet: true });
    this.boxLine.stop();
    this.botsLine.stop();
  }

  /** The person did something here: the box does not sleep under them. */
  touched(): void {
    if (this.now() - this.touchedAt < TOUCH_MS) return;
    this.touchedAt = this.now();
    this.boxLine.say({ op: 'here', id: 'here', state: 'foreground', what: 'client', quiet: false });
  }

  /** Who the box takes this telephone for. False: there is no use in asking again. */
  private async look(): Promise<boolean> {
    try {
      const o = await this.door.get<GatewayHello>('/gateway/v1');
      this.voice.set(Boolean(o.blocks.voice));
      if (o.you.as !== 'device') { this.status.set('out'); return false; }
      this.me.set(o.you.device);
      return true;
    } catch (err) {
      const code = codeOf(err);
      if (code === 'unpaired' || code === 'unsigned') { this.status.set('out'); return false; }
      if (code === 'sign_in') { this.status.set('sign_in'); return false; }
      if (this.status.get() !== 'open') this.status.set('lost');
      return true;
    }
  }

  private lineIs(line: Line): void {
    if (['out', 'sign_in'].includes(this.status.get()) && line !== 'open') return;
    if (line === 'open') { this.touchedAt = 0; this.touched(); this.status.set('open'); } else if (line === 'lost') this.status.set('lost');
  }

  private async load(): Promise<void> {
    const [hello] = await Promise.all([this.door.get<BoxHello>('/box/v1'), this.list(), this.loadBots().catch(() => {})]);
    this.hello.set(hello);
  }

  private async list(): Promise<void> {
    const all: Sessions = new Map();
    let cursor: string | null = null;
    for (let page: string | null = null; ;) {
      const o: BoxSessionList = await this.door.get(`/box/v1/sessions${page ? `?page=${encodeURIComponent(page)}` : ''}`);
      cursor ??= o.cursor;
      for (const s of o.sessions) all.set(s.id, s);
      page = o.next;
      if (!page) break;
    }
    this.cursor = cursor;
    this.sessions.set(all);
  }

  private async loadBots(): Promise<void> {
    const o = await this.door.get<BotsHello>('/bots/v1');
    this.bots.set(o);
    this.botsCursor = o.journal.head;
  }

  private async toldBox(m: { op: string } & Record<string, any>): Promise<void> {
    if (m.op === 'reset') { this.cursor = null; this.everything(); this.list().catch(() => {}); return; }
    if (m.op !== 'events') return;
    this.cursor = m.cursor;
    for (const e of m.events) {
      if (e.data.session) this.sessions.update((all) => withSession(all, e.data.session));
      if (e.data.job) this.jobs.update((was) => new Map(was).set(e.data.job.id, e.data.job));
      if (e.type === 'group.changed') this.stir(e.data.group);
      if (e.type.startsWith('worktree.')) this.stir('worktrees');
    }
  }

  private async toldBots(m: { op: string } & Record<string, any>): Promise<void> {
    if (m.op === 'events') this.botsCursor = m.cursor;
    if (m.op === 'reset') this.botsCursor = null;
    if (m.op === 'events' || m.op === 'reset') this.door.get<BotsHello>('/bots/v1').then((o) => this.bots.set(o)).catch(() => {});
  }

  private stir(group: string): void { this.groups.update((was) => ({ ...was, [group]: (was[group] ?? 0) + 1 })); }
  private everything(): void { this.groups.update((was) => Object.fromEntries(Object.entries(was).map(([k, n]) => [k, n + 1]))); }

  // ---- asking

  /** Asks, and when the box wants the person themselves for it, asks them and then the box again. */
  async careful<T>(why: string, f: (how: Asked) => Promise<T>): Promise<T> {
    this.touched();
    try { return await f({}); } catch (err) {
      if (codeOf(err) !== 'confirmation_needed') throw err;
      if (!(await this.person(why))) throw new BoxError('stopped', 'the person would not');
      return f({ confirmed: true });
    }
  }

  async group<K extends string>(name: K, question = ''): Promise<Known<K>> {
    this.groups.get()[name.split('/')[0]!] ??= 0;
    return (await this.door.get<BoxGroupState>(`/box/v1/${name}${question ? `?${question}` : ''}`)).state as Known<K>;
  }

  /** `why`: said to the person when they must show that it is them. The job it began, if any, goes to `jobs`. */
  async act(group: string, action: string, target: string | null, args: object = {}, why = ''): Promise<BoxGroupDone> {
    const o = await this.careful(why, (how) => this.door.post<BoxGroupDone>(`/box/v1/${group}/actions`, { action, target, args }, { timeoutMs: 180000, ...how }));
    if (o.job) this.jobs.update((was) => (was.get(o.job!.id)?.ended_at ? was : new Map(was).set(o.job!.id, o.job!)));
    return o;
  }
  stopJob(id: string, why: string): Promise<unknown> { return this.careful(why, (how) => this.door.post(`/box/v1/jobs/${id}/actions`, { action: 'stop' }, how)); }

  async openSession(o: Omit<BoxSessionOpen, 'request'>): Promise<BoxSession> { this.touched(); return this.mine(await this.door.post<BoxDone>('/box/v1/sessions', o, { timeoutMs: 60000 })); }
  async does(id: string, action: string, more: object = {}): Promise<BoxSession> { this.touched(); return this.mine(await this.door.post<BoxDone>(`/box/v1/sessions/${id}/actions`, { action, ...more }, { timeoutMs: 60000 })); }
  async sets(id: string, values: object): Promise<BoxSession> { this.touched(); return this.mine(await this.door.patch<BoxDone>(`/box/v1/sessions/${id}`, values)); }
  async answer(id: string, ask: string, a: { option?: string; answers?: Record<string, any>; note?: string }): Promise<void> {
    this.touched();
    this.mine(await this.door.post<BoxDone>(`/box/v1/sessions/${id}/answers`, { ask_id: ask, option: a.option ?? null, answers: a.answers ?? null, note: a.note ?? null }));
  }
  private mine(o: BoxDone): BoxSession { this.sessions.update((all) => withSession(all, o.session)); return o.session; }

  // ---- what the person writes. It is shown at once, and what did not get there is sent again as the same message, so it is never given twice.

  async say(id: string, text: string, { images = [], when = 'now' }: { images?: Picture[]; when?: 'now' | 'idle' } = {}): Promise<void> {
    this.touched();
    const body = this.door.named({ content: { text, images }, when }) as { request: { id: string } };
    this.bodies.set(body.request.id, body);
    this.pend(id, (l) => [...l, { id: body.request.id, text, images: images.length, failed: null }]);
    await this.deliver(id, body.request.id);
  }

  again(id: string, sending: string): Promise<void> { this.pend(id, (l) => l.map((s) => (s.id === sending ? { ...s, failed: null } : s))); return this.deliver(id, sending); }
  forget(id: string, sending: string): void { this.bodies.delete(sending); this.pend(id, (l) => l.filter((s) => s.id !== sending)); }

  private async deliver(id: string, sending: string): Promise<void> {
    const body = this.bodies.get(sending);
    if (!body) return;
    try {
      const o = await this.door.call<BoxDone>('POST', `/box/v1/sessions/${id}/messages`, body, { timeoutMs: 60000 });
      this.mine(o);
      this.forget(id, sending);
    } catch (err) {
      const code = codeOf(err);
      this.pend(id, (l) => l.map((s) => (s.id === sending ? { ...s, failed: code } : s)));
      throw err;
    }
  }
  private pend(id: string, f: (l: Sending[]) => Sending[]): void { this.sending.update((was) => ({ ...was, [id]: f(was[id] ?? []) })); }

  // ---- what is followed while a screen shows it

  private follow<T>(all: Map<string, Followed<T>>, id: string, begin: (f: Followed<T>) => () => void): { store: Store<T | null>; error: Store<string | null>; leave: () => void } {
    let f = all.get(id);
    if (!f) { f = { store: new Store<T | null>(null), error: new Store<string | null>(null), users: 0, stop: () => {}, timer: null }; all.set(id, f); f.stop = begin(f); }
    const mine = f;
    mine.users += 1;
    if (mine.timer) { clearTimeout(mine.timer); mine.timer = null; }
    let left = false;
    return { store: mine.store, error: mine.error, leave: () => {
      if (left) return;
      left = true;
      mine.users -= 1;
      if (!mine.users) { mine.timer = setTimeout(() => { all.delete(id); mine.stop(); }, 30000); (mine.timer as any).unref?.(); }
    } };
  }

  conversation(id: string) {
    return this.follow(this.conversations, id, (f) => this.boxLine.listen({
      ask: () => ({ channel: 'conversation', session_id: id, after: f.store.get()?.cursor ?? null }),
      told: (m) => {
        if (m.op === 'conversation') { // the whole again keeps the older pages this telephone had asked for
          const was = f.store.get();
          const first = m.conversation.items[0]?.id;
          const at = was && first ? was.items.findIndex((i) => i.id === first) : -1;
          f.store.set(at > 0 ? { ...m.conversation, items: [...was!.items.slice(0, at), ...m.conversation.items], older: was!.older } : m.conversation);
          f.error.set(null);
        } else if (m.op === 'changes' && f.store.get()) {
          const now = folded(f.store.get()!, m.changes);
          if (now) f.store.set(now); else { f.store.set({ ...f.store.get()!, cursor: 'lost:0' }); this.whole(id, f.store); }
        } else if (m.op === 'refused') f.error.set(m.error.code);
      },
    }));
  }
  private async whole(id: string, store: Store<BoxConversation | null>): Promise<void> { try { store.set(await this.door.get(`/box/v1/sessions/${id}/conversation`)); } catch { /* the line says it when it is back */ } }
  async older(id: string): Promise<void> {
    const f = this.conversations.get(id);
    const first = f?.store.get()?.items[0];
    if (!f || !first || !f.store.get()!.older) return;
    const page = await this.door.get<BoxConversation>(`/box/v1/sessions/${id}/conversation?before=${encodeURIComponent(first.id)}`);
    f.store.update((c) => (c ? withOlder(c, page) : c));
  }

  bot(id: string) {
    const writing = this.writing(id);
    return { ...this.follow(this.views, id, (f) => {
      const stops = [this.botsLine.listen({
        ask: () => ({ channel: 'bot', bot_id: id, after: f.store.get()?.cursor ?? null }),
        told: (m) => {
          if (m.op === 'view') { f.store.set(m.view); f.error.set(null); } else if (m.op === 'changes' && f.store.get()) f.store.set(changed(f.store.get()!, m.changes)); else if (m.op === 'refused') f.error.set(m.error.code);
          const w = writing.get();
          if (w && !['queued', 'running', 'waiting'].includes(f.store.get()?.turns.find((t) => t.id === w.turn)?.state ?? 'running')) writing.set(null);
        },
      }), this.botsLine.listen({
        ask: () => ({ channel: 'live', bot_id: id }),
        told: (m) => { if (m.op === 'live') writing.set(written(writing.get(), m as any)); },
      })];
      return () => stops.forEach((s) => s());
    }), writing };
  }
  private writing(id: string): Store<Writing | null> { let s = this.writings.get(id); if (!s) { s = new Store<Writing | null>(null); this.writings.set(id, s); } return s; }

  // ---- the bots. What a bot has is in its blocks; nothing here knows which bot it is.

  toBot(id: string, where: string, body: object, why = ''): Promise<BotsDone> { return this.careful(why, (how) => this.door.post<BotsDone>(`/bots/v1/bots/${id}/${where}`, body, { timeoutMs: 60000, ...how })); }
  setBot(id: string, revision: string, values: object, why: string): Promise<BotsDone> { return this.careful(why, (how) => this.door.patch<BotsDone>(`/bots/v1/bots/${id}/settings`, { revision, values }, how)); }

  // ---- this telephone, and the voice

  /** Its name, and how it is told that it is needed. */
  async device(values: object): Promise<void> { const o = await this.door.patch<{ device: GatewayDevice | null }>(`/gateway/v1/devices/${this.door.me!.device}`, values); if (o.device) this.me.set(o.device); }
  tryNotice(): Promise<unknown> { return this.door.post(`/gateway/v1/devices/${this.door.me!.device}/actions`, { action: 'try_notice' }); }
  async leave(): Promise<void> { try { await this.door.post(`/gateway/v1/devices/${this.door.me!.device}/actions`, { action: 'revoke' }); } finally { this.close(); } }
  hearing(): Promise<VoiceHello> { return this.door.get('/voice/v1'); }
  async transcribe(wav: Uint8Array): Promise<string> { this.touched(); return (await this.door.call<VoiceTranscription>('POST', '/voice/v1/transcriptions', wav, { type: 'audio/wav', timeoutMs: 120000 })).text; }
}

/** A telephone and a box that did not know each other: { me, name }. */
export async function pair(door: Door, { publicKey, name, platform }: { publicKey: string; name: string; platform: string }): Promise<{ device: GatewayDevice; box: string }> {
  const o = await door.call<{ device: GatewayDevice; box_id: string }>('POST', '/gateway/v1/devices', { public_key: publicKey, name, platform });
  return { device: o.device, box: o.box_id };
}
