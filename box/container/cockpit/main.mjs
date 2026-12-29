#!/usr/bin/env node
// The terminal cockpit: what `swarmbox` (or `sx`) opens in the terminal of the person (docs/cockpit.md). A client of the box like the pages and the phone: the
// terminals, one of them drawn from an @xterm/headless buffer, and the panel of the bot, all through the API of the box.
import path from 'node:path';
import { fileURLToPath } from 'node:url';
import { computeLayout } from './ansi.mjs';
import { Box } from './box.mjs';
import { BotLink } from './bot.mjs';
import { DEFAULT_THEME, THEMES } from './themes.mjs';
import {
  clearPrefix,
  enterPrefix,
  handleAltKey,
  handleGoalKey,
  handleMouse,
  handlePrefixKey,
  handleStdin,
  handleWheel,
  scrollBuffer,
} from './input.mjs';
import {
  overlayHelp,
  renderFooter,
  renderSidebar,
  renderTopBar,
} from './chrome.mjs';
import {
  buildFrame,
  cellSgr,
  renderFrame,
  renderPanel,
  renderTerminalPane,
} from './pane.mjs';
import {
  attachTo, closeActiveTab, createTab, cycleTab, cycleTheme, decide, ensureAttached, focusGoal, onTerminals, shutdownCockpit, startCockpit, submitGoal, switchIndex,
  syncPaneSize, togglePanel, toggleSidebar, type,
} from './session.mjs';

// A window being dragged sends a storm of resize events: the frame is redrawn at once, the pane (buffer and box) is resized once
// the storm has been quiet this long.
export const RESIZE_DEBOUNCE_MS = 50;

export class Cockpit {
  constructor(options = {}) {
    this.stdin = options.stdin || process.stdin;
    this.stdout = options.stdout || process.stdout;
    this.env = options.env || process.env;
    this.box = options.box || new Box({ env: this.env });
    this.bots = options.bots || new BotLink({ env: this.env });

    this.themeName = DEFAULT_THEME;
    this.choosing = 0;
    this.terminals = [];
    this.active = null;      // the tab in front here
    this.typedAt = 0;
    this.panel = this.bots.panel([]);

    this.sidebarPref = null; // null = auto by width
    this.panelPref = null;   // null = auto by width
    this.layoutPriority = 'sidebar';
    this.focus = 'terminal'; // 'terminal' | 'goal'
    this.goalDraft = '';
    this.goalCursor = 0;     // character index inside Array.from(this.goalDraft)
    this.prefixMode = false;
    this.prefixTimer = null;
    this.helpOpen = false;
    this.toast = '';
    this.toastHref = '';
    this.toastTimer = null;
    this.scrollOffset = 0;

    this.attached = null;    // the tab that is drawn
    this.stream = null;
    this.held = [];          // typed before the terminal it is for is here
    this.againAt = 0;
    this.awaySince = Date.now(); // 0 while the box answers
    this.patienceMs = options.patienceMs ?? 10000;
    this.againMs = options.againMs ?? 1500; // before a terminal that could not be shown is tried again
    this.opening = false;
    this.xterm = null;
    this.xtermCols = 0;
    this.xtermRows = 0;

    // Frame cache for flicker-free row diffing + clickable regions
    this.prevRows = [];
    this.hitboxes = [];
    this.goalCursorPos = null; // { x, y } 0-indexed coordinates computed during render
    this.renderQueued = false;
    this.closed = false;
    this.pollTimer = null;
    this.stdinCarry = Buffer.alloc(0); // a mouse sequence cut by the end of a read
    this.resizeDebounceMs = options.resizeDebounceMs ?? RESIZE_DEBOUNCE_MS;
    this.resizeTimer = null;
    this._onDataBound = (chunk) => this._onStdin(chunk);
    this._onResizeBound = () => this._onResize();
  }

  palette() {
    return THEMES[this.themeName].colors;
  }

  cols() {
    return this.stdout.columns || Number(process.env.COLUMNS) || 100;
  }

  rows() {
    return this.stdout.rows || Number(process.env.LINES) || 30;
  }

  unanswered() { return this.awaySince > 0 && Date.now() - this.awaySince > this.patienceMs; }

  layout() {
    const W = this.cols();
    const H = this.rows();
    const autoPanel = W >= 124 || Boolean(this.panel.pending && W >= 80) || this.focus === 'goal';
    return computeLayout(W, H, {
      sidebarOpen: this.sidebarPref !== null ? this.sidebarPref : W >= 100,
      panelOpen: this.panelPref !== null ? this.panelPref : autoPanel,
      priority: this.focus === 'goal' || this.panel.pending ? 'panel' : this.layoutPriority,
    });
  }

  setToast(msg, ms = 2600, href = '') {
    this.toast = String(msg || '');
    this.toastHref = String(href || '');
    if (this.toastTimer) clearTimeout(this.toastTimer);
    this.toastTimer = setTimeout(() => {
      this.toast = '';
      this.toastHref = '';
      this.toastTimer = null;
      this.scheduleRender();
    }, ms);
    if (this.toastTimer.unref) this.toastTimer.unref();
    this.scheduleRender();
  }

  start() { return startCockpit(this); }
  shutdown(code = 0) { return shutdownCockpit(this, code); }

  _onResize() {
    this.prevRows = [];
    if (this.resizeTimer) clearTimeout(this.resizeTimer);
    this.resizeTimer = setTimeout(() => {
      this.resizeTimer = null;
      if (this.closed) return;
      this._syncPaneSize();
      this.scheduleRender(true);
    }, this.resizeDebounceMs);
    if (this.resizeTimer.unref) this.resizeTimer.unref();
    this.scheduleRender(true);
  }

  // The pane follows the layout: the panel of the bot opening on a pending action, or the goal box closing, changes the pane's width
  // without a resize event. Before drawing, a pane box that differs from the size last given to the buffer and the box is synced
  // (except during a resize storm, which syncs once it settles).
  _followLayout() {
    if (!this.xterm || this.resizeTimer) return;
    const P = this.layout().pane;
    if (P.innerW !== this.xtermCols || P.h !== this.xtermRows) this._syncPaneSize();
  }

  _syncPaneSize() { return syncPaneSize(this); }
  _onTerminals(list) { return onTerminals(this, list); }
  _ensureAttached() { return ensureAttached(this); }
  _attachTo(tab, options) { return attachTo(this, tab, options); }
  _type(bytes) { return type(this, bytes); }
  _createTab(what, fail) { return createTab(this, what, fail); }
  _closeActiveTab() { return closeActiveTab(this); }
  _switchIndex(idx) { return switchIndex(this, idx); }
  _cycleTab(delta) { return cycleTab(this, delta); }
  _cycleTheme() { return cycleTheme(this); }
  _toggleSidebar() { return toggleSidebar(this); }
  _togglePanel() { return togglePanel(this); }
  _focusGoal() { return focusGoal(this); }
  _submitGoal() { return submitGoal(this); }
  _decide(action) { return decide(this, action); }

  _wheel(dir, btn, x, y) { return handleWheel(this, dir, btn, x, y); }
  _scroll(delta) { return scrollBuffer(this, delta); }
  _onStdin(chunk) { return handleStdin(this, chunk); }
  _enterPrefix() { return enterPrefix(this); }
  _clearPrefix() { return clearPrefix(this); }
  _handlePrefixKey(byte) { return handlePrefixKey(this, byte); }
  _handleAltKey(ch) { return handleAltKey(this, ch); }
  _handleGoalKey(buf) { return handleGoalKey(this, buf); }
  _handleMouse(btn, x, y, press) { return handleMouse(this, btn, x, y, press); }

  scheduleRender(forceFull = false) {
    if (forceFull) this.prevRows = [];
    if (this.renderQueued || this.closed) return;
    this.renderQueued = true;
    setImmediate(() => {
      this.renderQueued = false;
      if (!this.closed) this.render();
    });
  }

  buildFrame() { return buildFrame(this); }
  render() {
    this._followLayout();
    return renderFrame(this);
  }
  _renderTopBar(L, pal) { return renderTopBar(this, L, pal); }
  _renderSidebar(box, pal) { return renderSidebar(this, box, pal); }
  _renderTerminalPane(box, pal) { return renderTerminalPane(this, box, pal); }
  _cellSgr(cell, pal) { return cellSgr(cell, pal); }
  _renderPanel(box, pal) { return renderPanel(this, box, pal); }
  _renderFooter(L, pal) { return renderFooter(this, L, pal); }
  _overlayHelp(rows, L, pal) { return overlayHelp(rows, L, pal); }
}

if (process.argv[1] && path.resolve(process.argv[1]) === fileURLToPath(import.meta.url)) {
  const cockpit = new Cockpit();
  process.on('SIGTERM', () => cockpit.shutdown(0));
  process.on('SIGINT', () => cockpit.shutdown(0));
  process.on('SIGHUP', () => cockpit.shutdown(0)); // the person closed the window
  process.on('uncaughtException', (err) => {
    cockpit.shutdown(null);
    console.error('swarmbox cockpit:', err.message);
    process.exit(1);
  });
  cockpit.start();
}
