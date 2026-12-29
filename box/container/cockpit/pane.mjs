// Pane & compositor renderers for the SwarmBox Terminal Cockpit:
// center @xterm/headless viewport, right panel of the bot + Goal Composer,
// and synchronized 24-bit frame composition with row diffing.

import {
  ESC,
  RESET,
  SYNC_END,
  SYNC_START,
  bgHex,
  buildRow,
  charDisplayWidth,
  fgHex,
  fitText,
  botStyle,
  visibleWidth,
  wrapText,
} from './ansi.mjs';
import { botPill, t } from './words.mjs';
import { keyById, shortChord } from './keys.mjs';

// The smallest terminal the cockpit draws in; below it the frame is one line that says so.
export const MIN_COLS = 40;
export const MIN_ROWS = 12;

// Below MIN_COLS×MIN_ROWS: every row empty but the middle one, which says the size needed and the size there is.
export function tinyFrame(W, H) {
  const vars = { need: `${MIN_COLS}×${MIN_ROWS}`, now: `${W}×${H}` };
  let text = t('tiny.full', vars);
  if (visibleWidth(text) > W) text = t('tiny.short', vars);
  text = fitText(text, Math.min(W, visibleWidth(text)));
  const rows = new Array(H).fill('');
  const y = Math.floor((H - 1) / 2);
  const x = Math.max(0, Math.floor((W - visibleWidth(text)) / 2));
  rows[y] = ' '.repeat(x) + text;
  return { W, H, x, y, text, rows };
}

export function isTiny(ctx) {
  return ctx.cols() < MIN_COLS || ctx.rows() < MIN_ROWS;
}

export function buildFrame(ctx) {
  if (isTiny(ctx)) {
    const f = tinyFrame(ctx.cols(), ctx.rows());
    ctx.hitboxes = [];
    ctx.goalCursorPos = null;
    return { L: { W: f.W, H: f.H, tiny: true }, rows: f.rows };
  }
  const L = ctx.layout();
  const pal = ctx.palette();
  ctx.hitboxes = [];
  ctx.goalCursorPos = null;
  const rows = new Array(L.H);

  rows[0] = ctx._renderTopBar(L, pal);

  const sidebarLines = L.sidebar ? ctx._renderSidebar(L.sidebar, pal) : null;
  const paneLines = ctx._renderTerminalPane(L.pane, pal);
  const panelLines = L.panel ? ctx._renderPanel(L.panel, pal) : null;
  const divLeft = `${bgHex(pal.bg)}${fgHex(pal.border)}│${RESET}`;
  const divRight = `${bgHex(pal.bg)}${fgHex(ctx.focus === 'goal' ? pal.borderStrong : pal.border)}│${RESET}`;

  for (let i = 0; i < L.bodyH; i++) {
    let line = '';
    if (sidebarLines) line += sidebarLines[i] + divLeft;
    line += paneLines[i];
    if (panelLines) line += divRight + panelLines[i];
    rows[L.bodyY + i] = line + RESET;
  }

  rows[L.footerY] = ctx._renderFooter(L, pal);

  if (ctx.helpOpen) {
    ctx._overlayHelp(rows, L, pal);
  }

  return { L, rows };
}

// Writes only what changed: the rows that differ from the last frame, and the cursor when it moved. A render that changed nothing writes
// zero bytes (no sync or cursor sequence).
export function renderFrame(ctx) {
  if (isTiny(ctx)) {
    const f = tinyFrame(ctx.cols(), ctx.rows());
    const key = `tiny:${f.W}x${f.H}:${f.text}`;
    if (ctx.prevRows.tiny === key) return;
    ctx.prevRows = [];
    ctx.prevRows.tiny = key;
    ctx.lastCursor = '';
    ctx.stdout.write(`${SYNC_START}${ESC}[?25l${RESET}${ESC}[2J${ESC}[${f.y + 1};${f.x + 1}H${f.text}${SYNC_END}`);
    return;
  }
  const { L, rows } = ctx.buildFrame();

  let body = '';
  for (let r = 0; r < L.H; r++) {
    if (ctx.prevRows[r] !== rows[r]) {
      body += `${ESC}[${r + 1};1H${rows[r]}`;
      ctx.prevRows[r] = rows[r];
    }
  }

  // Position real 1-indexed terminal cursor accurately; '' keeps it hidden
  let cursor = '';
  if (!ctx.helpOpen) {
    if (ctx.focus === 'goal' && ctx.goalCursorPos) {
      cursor = `${ESC}[${ctx.goalCursorPos.y + 1};${ctx.goalCursorPos.x + 1}H${ESC}[?25h`;
    } else if (ctx.xterm && ctx.scrollOffset === 0) {
      const b = ctx.xterm.buffer.active;
      const cx = Math.min(L.pane.innerW - 1, Math.max(0, b.cursorX));
      const cy = Math.min(L.pane.h - 1, Math.max(0, b.cursorY));
      cursor = `${ESC}[${L.pane.y + cy + 1};${L.pane.x + L.pane.pad + cx + 1}H${ESC}[?25h`;
    }
  }

  if (!body && cursor === ctx.lastCursor) return;
  ctx.lastCursor = cursor;
  ctx.stdout.write(SYNC_START + `${ESC}[?25l` + body + cursor + SYNC_END);
}

export function cellSgr(cell, pal) {
  let fg = '';
  let bg = '';
  const ansi16 = pal.ansi16;
  if (cell.isFgDefault()) {
    fg = fgHex(pal.termFg);
  } else if (cell.isFgRGB()) {
    const c = cell.getFgColor();
    fg = `\x1b[38;2;${(c >> 16) & 255};${(c >> 8) & 255};${c & 255}m`;
  } else {
    const idx = cell.getFgColor();
    fg = ansi16 && idx >= 0 && idx < 16 ? fgHex(ansi16[idx]) : `\x1b[38;5;${idx}m`;
  }

  if (cell.isBgDefault()) {
    bg = bgHex(pal.bg);
  } else if (cell.isBgRGB()) {
    const c = cell.getBgColor();
    bg = `\x1b[48;2;${(c >> 16) & 255};${(c >> 8) & 255};${c & 255}m`;
  } else {
    const idx = cell.getBgColor();
    bg = ansi16 && idx >= 0 && idx < 16 ? bgHex(ansi16[idx]) : `\x1b[48;5;${idx}m`;
  }

  let attr = '\x1b[0m';
  if (cell.isBold()) attr += '\x1b[1m';
  if (cell.isDim()) attr += '\x1b[2m';
  if (cell.isItalic()) attr += '\x1b[3m';
  if (cell.isUnderline()) attr += '\x1b[4m';
  if (cell.isInverse()) attr += '\x1b[7m';
  return attr + fg + bg;
}

const waitingWord = (ctx) => (ctx.unanswered() ? 'pane.no_answer' : ctx.hcDown ? 'pane.reconnecting' : 'pane.connecting');

export function renderTerminalPane(ctx, box, pal) {
  const bgDefault = bgHex(pal.bg);
  const fgDefault = fgHex(pal.termFg);
  const padStr = box.pad > 0 ? `${bgDefault}${' '.repeat(box.pad)}` : '';
  const emptyRow = `${bgDefault}${fgDefault}${' '.repeat(box.w)}${RESET}`;

  if (!ctx.xterm) {
    const lines = new Array(box.h).fill(emptyRow);
    if (box.h > 2) {
      lines[Math.floor(box.h / 2)] = buildRow(box.w, bgDefault, [
        { text: `  ${t(waitingWord(ctx))}`, style: fgHex(pal.dim) },
      ]);
    }
    return lines;
  }

  const buf = ctx.xterm.buffer.active;
  const baseRow = Math.max(0, buf.viewportY - ctx.scrollOffset);
  const cell = buf.getNullCell();
  const out = [];

  for (let y = 0; y < box.h; y++) {
    const line = buf.getLine(baseRow + y);
    if (!line) {
      out.push(emptyRow);
      continue;
    }

    let rowStr = padStr;
    let lastStyle = '';
    let col = 0;

    while (col < box.innerW) {
      // past the end of a line (the buffer is narrower than the pane for a moment) getCell has no cell: a blank, never the last one again
      if (!line.getCell(col, cell)) {
        const blank = `${RESET}${fgDefault}${bgDefault}`;
        if (blank !== lastStyle) {
          rowStr += blank;
          lastStyle = blank;
        }
        rowStr += ' ';
        col += 1;
        continue;
      }
      const w = cell.getWidth();
      if (w === 0) {
        col += 1;
        continue;
      }
      let ch = cell.getChars();
      if (!ch || cell.isInvisible()) ch = ' ';
      if (ch.length === 1 && ch.charCodeAt(0) < 0x20) ch = ' ';

      const style = ctx._cellSgr(cell, pal);
      if (style !== lastStyle) {
        rowStr += style;
        lastStyle = style;
      }
      if (w === 2 && col + 1 >= box.innerW) {
        rowStr += ' ';
        col += 1;
      } else {
        rowStr += ch;
        col += w;
      }
    }
    if (box.pad > 0) rowStr += padStr;
    out.push(rowStr + RESET);
  }
  // the daemon is gone: one line over the stale output says so until it is back
  if (ctx.hcDown && out.length > 0) {
    out[0] = buildRow(box.w, bgHex(pal.band), [{ text: ` ⟳ ${t(waitingWord(ctx))}`, style: `${fgHex(pal.amber)}\x1b[1m` }]);
  }
  return out;
}

export function renderPanel(ctx, box, pal) {
  const bgS = bgHex(pal.surface);
  const bg2 = bgHex(pal.surface2);
  const bgBand = bgHex(pal.band);
  const ss = botStyle(ctx.panel.state, pal);
  const out = [];

  // Header row + subtle hairline divider (matching left sidebar & Web UI)
  const headLeft = ` ● ${t('panel.title')}`;
  const headRight = `${botPill(ctx.panel.state)} `;
  const hGap = Math.max(1, box.w - visibleWidth(headLeft) - visibleWidth(headRight));
  out.push(
    buildRow(box.w, bgS, [
      { text: headLeft, style: `${fgHex(ss.color)}\x1b[1m` },
      { text: ' '.repeat(hGap), style: '' },
      { text: headRight, style: `${fgHex(ss.color)}\x1b[1m` },
    ]),
  );
  out.push(buildRow(box.w, bgS, [{ text: '─'.repeat(box.w), style: fgHex(pal.border) }]));

  // 3-row framed Goal Composer pinned cleanly at bottom of panel of the bot
  const composerRows = 3;
  const feedArea = Math.max(1, box.h - 2 - composerRows);
  const body = [];

  const makeDecisionButtonsRow = (denyLabel) => {
    const allowWord = t('panel.allow');
    const allowChord = shortChord(keyById('allow'), true).replace(' ', '');
    const vetoChord = shortChord(keyById('veto'), true).replace(' ', '');
    const full = 2 + visibleWidth(` ${allowWord} ${allowChord} `) + 1 + visibleWidth(` ${denyLabel} ${vetoChord} `) <= box.w;
    const allowLbl = full ? ` ${allowWord} ${allowChord} ` : ` ${allowWord} `;
    const vetoLbl = full ? ` ${denyLabel} ${vetoChord} ` : ` ${denyLabel} `;
    const rowStr = buildRow(box.w, bgBand, [
      { text: '▌', style: fgHex(pal.amber) },
      { text: ' ', style: '' },
      { text: allowLbl, style: `${bgHex(pal.accentDeep)}${fgHex(pal.text)}\x1b[1m` },
      { text: ' ', style: '' },
      { text: vetoLbl, style: `${bgHex(pal.surface2)}${fgHex(pal.red)}` },
    ]);
    const allowStart = 2;
    const allowEnd = allowStart + visibleWidth(allowLbl) - 1;
    const vetoStart = allowEnd + 2;
    const vetoEnd = vetoStart + visibleWidth(vetoLbl) - 1;
    return {
      raw: rowStr,
      onHit: (rowY) => {
        ctx.hitboxes.push({ x1: box.x + allowStart, x2: box.x + allowEnd, y1: rowY, y2: rowY, onClick: () => ctx._decide('approve') });
        ctx.hitboxes.push({ x1: box.x + vetoStart, x2: box.x + vetoEnd, y1: rowY, y2: rowY, onClick: () => ctx._decide('veto') });
      },
    };
  };

  if (ctx.panel.pending) {
    const p = ctx.panel.pending;
    const secs = typeof p.deadline === 'number' ? Math.max(0, Math.ceil(p.deadline - Date.now() / 1000)) : null;
    const tabObj = p.tab ? ctx.terminals.find((x) => x.tab === p.tab) : null;
    const tabTag = tabObj ? (tabObj.title || tabObj.name || p.tab) : (p.tab || '');
    const secsTxt = secs !== null ? ` · ${t('panel.secs', { n: secs })}` : '';
    const title = `${t(p.mode === 'veto' ? 'panel.sending' : 'panel.allow_q')}${secsTxt}`;
    const rightTag = tabTag ? `${tabTag} ` : '';
    const tGap = Math.max(1, box.w - 3 - visibleWidth(title) - visibleWidth(rightTag));
    body.push({
      raw: buildRow(box.w, bgBand, [
        { text: '▌ ', style: fgHex(pal.amber) },
        { text: '◆ ', style: fgHex(pal.amber) },
        { text: title, style: `${fgHex(pal.amber)}\x1b[1m` },
        { text: ' '.repeat(Math.max(1, tGap - 1)), style: '' },
        { text: rightTag, style: fgHex(pal.muted) },
      ]),
    });
    for (const ln of wrapText(p.text || t('panel.pending_fallback'), box.w - 4, 3)) {
      body.push({
        raw: buildRow(box.w, bgBand, [
          { text: '▌ ', style: fgHex(pal.amber) },
          { text: ln, style: fgHex(pal.text) },
        ]),
      });
    }
    if (secs !== null) {
      const barW = Math.max(8, Math.min(24, box.w - 4));
      const ratio = Math.max(0, Math.min(1, secs / Math.max(secs, 30)));
      const fill = Math.max(1, Math.round(ratio * barW));
      body.push({
        raw: buildRow(box.w, bgBand, [
          { text: '▌ ', style: fgHex(pal.amber) },
          { text: '▰'.repeat(fill), style: fgHex(pal.amber) },
          { text: '▱'.repeat(barW - fill), style: fgHex(pal.border) },
        ]),
      });
    }
    body.push(makeDecisionButtonsRow(t('panel.veto')));
    body.push({ raw: buildRow(box.w, bgS, [{ text: '─'.repeat(box.w), style: fgHex(pal.border) }]) });
    body.push({ raw: buildRow(box.w, bgS, []) });
  } else if (ctx.panel.blocked.length > 0) {
    const b = ctx.panel.blocked[0];
    body.push({
      raw: buildRow(box.w, bgBand, [
        { text: '▌ ', style: fgHex(pal.amber) },
        { text: `◆ ${t('panel.blocked', { name: b.name })}`, style: `${fgHex(pal.amber)}\x1b[1m` },
      ]),
    });
    for (const ln of wrapText(b.msg || t('panel.blocked_fallback'), box.w - 4, 2)) {
      body.push({
        raw: buildRow(box.w, bgBand, [
          { text: '▌ ', style: fgHex(pal.amber) },
          { text: ln, style: fgHex(pal.text) },
        ]),
      });
    }
    body.push(makeDecisionButtonsRow(t('panel.deny')));
    body.push({ raw: buildRow(box.w, bgS, [{ text: '─'.repeat(box.w), style: fgHex(pal.border) }]) });
    body.push({ raw: buildRow(box.w, bgS, []) });
  }

  // Activity feed
  const stepLines = [];
  if (!ctx.panel.up) {
    for (const ln of wrapText(t('panel.offline'), box.w - 2, 2)) {
      stepLines.push({ raw: buildRow(box.w, bgS, [{ text: ` ${ln}`, style: fgHex(pal.dim) }]) });
    }
    const { id, installed } = ctx.panel.bot;
    if (id && !installed) {
      stepLines.push({ raw: buildRow(box.w, bgS, [{ text: ` ${t('panel.offline_install')}`, style: fgHex(pal.dim) }]) });
      stepLines.push({ raw: buildRow(box.w, bgS, [{ text: ` swarmbox addon install ${id}`, style: fgHex(pal.muted) }]) });
    }
  } else if (ctx.panel.steps.length === 0) {
    stepLines.push({ raw: buildRow(box.w, bgS, [{ text: ` ${t('panel.ready')}`, style: fgHex(pal.muted) }]) });
    const goalKey = keyById('goal');
    const keys = `${shortChord(goalKey, true)} / ${shortChord(goalKey)}`;
    for (const ln of wrapText(t('panel.ready_hint', { keys }), box.w - 2, 4)) {
      stepLines.push({ raw: buildRow(box.w, bgS, [{ text: ` ${ln}`, style: fgHex(pal.dim) }]) });
    }
  } else {
    for (const st of ctx.panel.steps) {
      const icon = st.kind === 'goal' ? '❯' : st.kind === 'ok' ? '✓' : st.kind === 'err' ? '!' : '·';
      const col = st.kind === 'goal' ? pal.accentBright : st.kind === 'ok' ? pal.green : st.kind === 'err' ? pal.red : pal.muted;
      const wrapped = wrapText(st.text, box.w - 4, 3);
      wrapped.forEach((ln, idx) => {
        stepLines.push({
          raw: buildRow(box.w, bgS, [
            { text: ` ${idx === 0 ? icon : ' '} `, style: fgHex(col) },
            { text: ln, style: `${fgHex(col)}${st.kind === 'goal' && idx === 0 ? '\x1b[1m' : ''}` },
          ]),
        });
      });
    }
  }

  const availFeed = Math.max(0, feedArea - body.length);
  const leadingSpacer = body.length === 0 && stepLines.length > 0 && availFeed > stepLines.length
    ? [{ raw: buildRow(box.w, bgS, []) }]
    : [];
  const combined = [...body, ...leadingSpacer, ...stepLines.slice(-Math.max(0, availFeed - leadingSpacer.length))];

  for (let i = 0; i < feedArea; i++) {
    const item = combined[i];
    const rowY = box.y + 2 + i;
    if (!item) {
      out.push(buildRow(box.w, bgS, []));
    } else {
      out.push(item.raw);
      if (item.onHit) item.onHit(rowY);
    }
  }

  // Framed 3-row Goal Composer (outer │ keeps panel bgS so rounded corners are razor-clean!)
  const isGoal = ctx.focus === 'goal';
  const borderCol = isGoal ? pal.accentBright : pal.border;
  const innerBg = isGoal ? bgBand : bg2;
  const frameW = Math.max(10, box.w - 2); // 1-col margin left + right
  const innerW = frameW - 2;              // inside │ ... │
  const composerTopY = box.y + 2 + feedArea;

  // Top border: " ╭─ Goal ────────╮ "
  const topLabel = `─ ${t(isGoal ? 'goal.label_focus' : 'goal.label')} `;
  const topFill = Math.max(0, innerW - visibleWidth(topLabel));
  out.push(
    buildRow(box.w, bgS, [
      { text: ' ', style: '' },
      { text: '╭', style: fgHex(borderCol) },
      { text: topLabel, style: isGoal ? `${fgHex(pal.accentBright)}\x1b[1m` : fgHex(pal.dim) },
      { text: '─'.repeat(topFill), style: fgHex(borderCol) },
      { text: '╮', style: fgHex(borderCol) },
      { text: ' ', style: '' },
    ]),
  );

  // Input row: " │ ❯ <draft> │ " (symmetric 1-col left & right inner padding)
  const textAreaW = Math.max(3, innerW - 4); // ' ❯ '(3) + textAreaW + ' '(1)
  const draftChars = Array.from(ctx.goalDraft);
  const curIdx = Math.max(0, Math.min(draftChars.length, ctx.goalCursor));

  let shownDraft = '';
  let cursorOffsetCols = 0;
  if (!isGoal && draftChars.length === 0) {
    shownDraft = fitText(t('goal.placeholder'), textAreaW);
  } else {
    // Scroll window around cursor so typing never clips past right border
    let start = 0;
    let widthToCursor = 0;
    for (let k = 0; k < curIdx; k++) widthToCursor += charDisplayWidth(draftChars[k]);
    while (widthToCursor > Math.max(0, textAreaW - 1) && start < curIdx) {
      widthToCursor -= charDisplayWidth(draftChars[start]);
      start += 1;
    }
    let slice = '';
    let sw = 0;
    for (let k = start; k < draftChars.length; k++) {
      const cw = charDisplayWidth(draftChars[k]);
      if (sw + cw > textAreaW) break;
      slice += draftChars[k];
      sw += cw;
    }
    shownDraft = fitText(slice, textAreaW);
    cursorOffsetCols = widthToCursor;
  }

  out.push(
    buildRow(box.w, bgS, [
      { text: ' ', style: '' },
      { text: '│', style: fgHex(borderCol) },
      { text: ' ❯ ', style: `${innerBg}${isGoal ? fgHex(pal.accentBright) : fgHex(pal.dim)}` },
      { text: shownDraft, style: `${innerBg}${isGoal ? fgHex(pal.text) : fgHex(pal.dim)}` },
      { text: ' ', style: innerBg },
      { text: '│', style: fgHex(borderCol) },
      { text: ' ', style: '' },
    ]),
  );

  if (isGoal) {
    ctx.goalCursorPos = {
      x: box.x + 1 + 1 + 3 + Math.min(textAreaW - 1, cursorOffsetCols),
      y: composerTopY + 1,
    };
  }

  // Bottom border: " ╰─ Enter · Esc ─╯ "
  const goalK = keyById('goal');
  const botLabel = isGoal ? `─ ${t('goal.hint_focus')} ` : `─ ${shortChord(goalK, true)} · ${shortChord(goalK)} `;
  const botFill = Math.max(0, innerW - visibleWidth(botLabel));
  out.push(
    buildRow(box.w, bgS, [
      { text: ' ', style: '' },
      { text: '╰', style: fgHex(borderCol) },
      { text: botLabel, style: fgHex(pal.dim) },
      { text: '─'.repeat(botFill), style: fgHex(borderCol) },
      { text: '╯', style: fgHex(borderCol) },
      { text: ' ', style: '' },
    ]),
  );

  ctx.hitboxes.push({
    x1: box.x,
    x2: box.x + box.w - 1,
    y1: composerTopY,
    y2: composerTopY + 2,
    onClick: () => ctx._focusGoal(),
  });

  return out.slice(0, box.h);
}
