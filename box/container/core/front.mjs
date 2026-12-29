// The terminal or chat that is before the person: told to every client at once, and to the programs of the box one at a time, of those that wait only the
// last. Who types in one terminal and then in another would otherwise leave either of them in front.
export class Front {
  constructor({ tabs, screens }) { Object.assign(this, { tabs, screens, next: null, going: null }); }

  /** Done when the last one asked for is written down. */
  put(tab, by) {
    this.screens.putFront(tab, by);
    this.next = tab;
    this.going ??= this.write().finally(() => { this.going = null; });
    return this.going;
  }

  async write() {
    let failed = null;
    while (this.next) {
      const tab = this.next;
      this.next = null;
      failed = null;
      const over = this.screens.writes(tab);
      await this.tabs.run(['focus', tab]).then(() => over(true), (err) => { over(false); failed = err; });
    }
    if (failed) throw failed;
  }
}
