/** A value and who watches it. What React reads with `useStore`, and a test with `get`. */
export class Store<T> {
  private value: T;
  private watchers = new Set<() => void>();
  constructor(value: T) { this.value = value; }
  get = (): T => this.value;
  set = (value: T): void => { if (Object.is(value, this.value)) return; this.value = value; for (const f of [...this.watchers]) f(); };
  update(f: (was: T) => T): void { this.set(f(this.value)); }
  watch = (f: () => void): (() => void) => { this.watchers.add(f); return () => { this.watchers.delete(f); }; };
}
