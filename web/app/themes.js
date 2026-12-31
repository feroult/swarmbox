// Web Studio themes (synchronized with cockpit by a setting of the box) and live terminal appearance preferences.

import { applySettings } from './box-config.js';
import { state, dom, actions } from './state.js';

// Curated dark and light themes synchronized with the cockpit by a setting of the box.
// Default: Catppuccin Mocha. Every theme defines every token app.css reads (tests/fast/test_theme_tokens.py), and its `color-scheme`,
// so native controls (selects, scrollbars, spinners, autofill) are drawn dark or light to match.
export const DEFAULT_THEME = 'catppuccin';
export const THEMES = {
  catppuccin: {
    label: 'Catppuccin',
    css: {
      '--bg': '#11111b',
      '--code-bg': '#151523',
      '--code-head': '#1c1c2c',
      '--surface': '#181825',
      '--sheet': '#1a1a28',
      '--band': '#29293e',
      '--surface-2': '#1e1e2e',
      '--surface-hover': '#232334',
      '--surface-active': '#252538',
      '--border': 'rgba(205, 214, 244, 0.08)',
      '--border-strong': 'rgba(205, 214, 244, 0.15)',
      '--border-focus': 'rgba(205, 214, 244, 0.26)',
      '--ring': 'rgba(205, 214, 244, 0.28)',
      '--msg-bg': '#202030',
      '--hair-1': '#8839ef',
      '--hair-2': '#cba6f7',
      '--text': '#cdd6f4',
      '--text-muted': '#a6adc8',
      '--text-dim': '#8f92a5',
      '--accent': '#cba6f7',
      '--accent-bright': '#f5c2e7',
      '--accent-deep': '#8839ef',
      '--accent-bg': 'rgba(203, 166, 247, 0.14)',
      '--accent-glow': 'rgba(203, 166, 247, 0.38)',
      '--btn-grad-1': '#8e55d9',
      '--btn-grad-2': '#7448b5',
      '--btn-text': '#ffffff',
      '--surface-3': '#24243a',
      '--ok': '#a6e3a1',
      '--warn': '#f9e2af',
      '--error': '#f38ba8',
      'color-scheme': 'dark',
    },
    xterm: {
      background: '#11111b',
      foreground: '#cdd6f4',
      cursor: '#f5e0dc',
      selectionBackground: 'rgba(203, 166, 247, 0.28)',
      black: '#45475a',
      red: '#f38ba8',
      green: '#a6e3a1',
      yellow: '#f9e2af',
      blue: '#89b4fa',
      magenta: '#f5c2e7',
      cyan: '#94e2d5',
      white: '#bac2de',
    },
  },
  'purple-glow': {
    label: 'Purple Glow',
    css: {
      '--bg': '#0c0b10',
      '--code-bg': '#100e17',
      '--code-head': '#171422',
      '--surface': '#12101a',
      '--sheet': '#15121d',
      '--band': '#27222f',
      '--surface-2': '#1b1726',
      '--surface-hover': '#211d2b',
      '--surface-active': '#242030',
      '--border': 'rgba(244, 244, 245, 0.08)',
      '--border-strong': 'rgba(244, 244, 245, 0.15)',
      '--border-focus': 'rgba(244, 244, 245, 0.25)',
      '--ring': 'rgba(244, 244, 245, 0.26)',
      '--msg-bg': '#1c1a24',
      '--hair-1': '#6d28d9',
      '--hair-2': '#a78bfa',
      '--text': '#f4f4f5',
      '--text-muted': '#a1a1aa',
      '--text-dim': '#8c8c94',
      '--accent': '#a78bfa',
      '--accent-bright': '#c4b5fd',
      '--accent-deep': '#6d28d9',
      '--accent-bg': 'rgba(167, 139, 250, 0.14)',
      '--accent-glow': 'rgba(167, 139, 250, 0.42)',
      '--btn-grad-1': '#7c3aed',
      '--btn-grad-2': '#5b21b6',
      '--btn-text': '#ffffff',
      '--surface-3': '#1f1a2d',
      '--ok': '#4ade80',
      '--warn': '#fbbf24',
      '--error': '#ff6b78',
      'color-scheme': 'dark',
    },
    xterm: {
      background: '#0c0b10',
      foreground: '#d4d4d8',
      cursor: '#c4b5fd',
      cursorAccent: '#0c0b10',
      selectionBackground: '#6d28d9',
      selectionForeground: '#fafafa',
      black: '#1c1a24',
      red: '#e5484d',
      green: '#3dba7a',
      yellow: '#d9a441',
      blue: '#8b5cf6',
      magenta: '#d946ef',
      cyan: '#5eb5c9',
      white: '#d4d4d8',
      brightBlack: '#71717a',
      brightRed: '#ff6b78',
      brightGreen: '#4ade80',
      brightYellow: '#fbbf24',
      brightBlue: '#a78bfa',
      brightMagenta: '#e879f9',
      brightCyan: '#8ad7e6',
      brightWhite: '#fafafa',
    },
  },
  'tokyo-night': {
    label: 'Tokyo Night',
    css: {
      '--bg': '#16161e',
      '--code-bg': '#191a24',
      '--code-head': '#202333',
      '--surface': '#1a1b26',
      '--sheet': '#1d1f2c',
      '--band': '#282d42',
      '--surface-2': '#24283b',
      '--surface-hover': '#262a3d',
      '--surface-active': '#292e42',
      '--border': 'rgba(192, 202, 245, 0.08)',
      '--border-strong': 'rgba(192, 202, 245, 0.15)',
      '--border-focus': 'rgba(192, 202, 245, 0.26)',
      '--ring': 'rgba(192, 202, 245, 0.28)',
      '--msg-bg': '#222638',
      '--hair-1': '#3d59a1',
      '--hair-2': '#7aa2f7',
      '--text': '#c0caf5',
      '--text-muted': '#9aa5ce',
      '--text-dim': '#8d95b8',
      '--accent': '#7aa2f7',
      '--accent-bright': '#bb9af7',
      '--accent-deep': '#3d59a1',
      '--accent-bg': 'rgba(122, 162, 247, 0.14)',
      '--accent-glow': 'rgba(122, 162, 247, 0.38)',
      '--btn-grad-1': '#406ddb',
      '--btn-grad-2': '#3d59a1',
      '--btn-text': '#ffffff',
      '--surface-3': '#2a2f45',
      '--ok': '#9ece6a',
      '--warn': '#e0af68',
      '--error': '#f7768e',
      'color-scheme': 'dark',
    },
    xterm: {
      background: '#16161e',
      foreground: '#c0caf5',
      cursor: '#c0caf5',
      selectionBackground: 'rgba(122, 162, 247, 0.28)',
      black: '#15161e',
      red: '#f7768e',
      green: '#9ece6a',
      yellow: '#e0af68',
      blue: '#7aa2f7',
      magenta: '#bb9af7',
      cyan: '#7dcfff',
      white: '#a9b1d6',
    },
  },
  nord: {
    label: 'Nord',
    css: {
      '--bg': '#242933',
      '--code-bg': '#292f3b',
      '--code-head': '#333a49',
      '--surface': '#2e3440',
      '--sheet': '#313846',
      '--band': '#3e4759',
      '--surface-2': '#3b4252',
      '--surface-hover': '#3d4556',
      '--surface-active': '#424b5e',
      '--border': 'rgba(236, 239, 244, 0.085)',
      '--border-strong': 'rgba(236, 239, 244, 0.15)',
      '--border-focus': 'rgba(236, 239, 244, 0.26)',
      '--ring': 'rgba(236, 239, 244, 0.28)',
      '--msg-bg': '#363d4c',
      '--hair-1': '#5e81ac',
      '--hair-2': '#88c0d0',
      '--text': '#eceff4',
      '--text-muted': '#d8dee9',
      '--text-dim': '#adb7c6',
      '--accent': '#88c0d0',
      '--accent-bright': '#a8cccb',
      '--accent-deep': '#5e81ac',
      '--accent-bg': 'rgba(136, 192, 208, 0.1)',
      '--accent-glow': 'rgba(136, 192, 208, 0.36)',
      '--btn-grad-1': '#437b8d',
      '--btn-grad-2': '#4c7399',
      '--btn-text': '#ffffff',
      '--surface-3': '#394050',
      '--ok': '#b7d4a0',
      '--warn': '#ebcb8b',
      '--error': '#eea0a8',
      'color-scheme': 'dark',
    },
    xterm: {
      background: '#242933',
      foreground: '#eceff4',
      cursor: '#88c0d0',
      selectionBackground: 'rgba(136, 192, 208, 0.28)',
      black: '#3b4252',
      red: '#bf616a',
      green: '#a3be8c',
      yellow: '#ebcb8b',
      blue: '#81a1c1',
      magenta: '#b48ead',
      cyan: '#88c0d0',
      white: '#e5e9f0',
    },
  },
  'rose-pine': {
    label: 'Rosé Pine',
    css: {
      '--bg': '#191724',
      '--code-bg': '#1d1a2b',
      '--code-head': '#242036',
      '--surface': '#1f1d2e',
      '--sheet': '#221f32',
      '--band': '#2e2a45',
      '--surface-2': '#26233a',
      '--surface-hover': '#2c2840',
      '--surface-active': '#302c46',
      '--border': 'rgba(224, 222, 244, 0.08)',
      '--border-strong': 'rgba(224, 222, 244, 0.15)',
      '--border-focus': 'rgba(224, 222, 244, 0.26)',
      '--ring': 'rgba(224, 222, 244, 0.28)',
      '--msg-bg': '#262338',
      '--hair-1': '#907aa9',
      '--hair-2': '#c4a7e7',
      '--text': '#e0def4',
      '--text-muted': '#a6a3bb',
      '--text-dim': '#a09eb2',
      '--accent': '#c4a7e7',
      '--accent-bright': '#ebbcba',
      '--accent-deep': '#907aa9',
      '--accent-bg': 'rgba(196, 167, 231, 0.14)',
      '--accent-glow': 'rgba(196, 167, 231, 0.38)',
      '--btn-grad-1': '#8861b8',
      '--btn-grad-2': '#6d5191',
      '--btn-text': '#ffffff',
      '--surface-3': '#2c2943',
      '--ok': '#9ccfd8',
      '--warn': '#f6c177',
      '--error': '#eb6f92',
      'color-scheme': 'dark',
    },
    xterm: {
      background: '#191724',
      foreground: '#e0def4',
      cursor: '#ebbcba',
      selectionBackground: 'rgba(196, 167, 231, 0.28)',
      black: '#26233a',
      red: '#eb6f92',
      green: '#31748f',
      yellow: '#f6c177',
      blue: '#9ccfd8',
      magenta: '#c4a7e7',
      cyan: '#ebbcba',
      white: '#e0def4',
    },
  },
  'catppuccin-latte': {
    label: 'Catppuccin Latte',
    css: {
      '--bg': '#eff1f5',
      '--code-bg': '#f8f9fc',
      '--code-head': '#e6e9f1',
      '--surface': '#e6e9ef',
      '--sheet': '#f4f6fa',
      '--band': '#d4d8e2',
      '--surface-2': '#dce0e8',
      '--surface-hover': '#dce0e9',
      '--surface-active': '#ffffff',
      '--border': 'rgba(44, 47, 68, 0.085)',
      '--border-strong': 'rgba(44, 47, 68, 0.16)',
      '--border-focus': 'rgba(44, 47, 68, 0.28)',
      '--ring': 'rgba(44, 47, 68, 0.24)',
      '--msg-bg': '#e4e7f0',
      '--hair-1': '#8839ef',
      '--hair-2': '#7287fd',
      '--text': '#2c2f44',
      '--text-muted': '#444860',
      '--text-dim': '#4e536b',
      '--accent': '#6b21d6',
      '--accent-bright': '#5418b0',
      '--accent-deep': '#8839ef',
      '--accent-bg': 'rgba(136, 57, 239, 0.11)',
      '--accent-glow': 'rgba(136, 57, 239, 0.28)',
      '--btn-grad-1': '#7c3aed',
      '--btn-grad-2': '#6226c7',
      '--btn-text': '#ffffff',
      '--surface-3': '#d2d7e2',
      '--ok': '#1a6826',
      '--warn': '#854806',
      '--error': '#b00e30',
      'color-scheme': 'light',
    },
    xterm: {
      background: '#eff1f5',
      foreground: '#2c2f44',
      cursor: '#4c4f69',
      cursorAccent: '#eff1f5',
      selectionBackground: 'rgba(136, 57, 239, 0.22)',
      black: '#4c4f69',
      red: '#c11234',
      green: '#1f7a2c',
      yellow: '#9c5a00',
      blue: '#1e66f5',
      magenta: '#8839ef',
      cyan: '#179299',
      white: '#5c5f77',
      brightBlack: '#6c6f85',
      brightRed: '#b00e30',
      brightGreen: '#1a6826',
      brightYellow: '#854806',
      brightBlue: '#1652cc',
      brightMagenta: '#6b21d6',
      brightCyan: '#0f737a',
      brightWhite: '#2c2f44',
    },
  },
  'rose-pine-dawn': {
    label: 'Rosé Pine Dawn',
    css: {
      '--bg': '#faf4ed',
      '--code-bg': '#fffbf6',
      '--code-head': '#efe5dc',
      '--surface': '#f2e9e1',
      '--sheet': '#fffaf3',
      '--band': '#e2d7cc',
      '--surface-2': '#ebe0d6',
      '--surface-hover': '#e7dcd2',
      '--surface-active': '#fffaf3',
      '--border': 'rgba(55, 50, 82, 0.09)',
      '--border-strong': 'rgba(55, 50, 82, 0.16)',
      '--border-focus': 'rgba(55, 50, 82, 0.28)',
      '--ring': 'rgba(55, 50, 82, 0.24)',
      '--msg-bg': '#ede3da',
      '--hair-1': '#907aa9',
      '--hair-2': '#b4637a',
      '--text': '#373252',
      '--text-muted': '#4d4768',
      '--text-dim': '#595374',
      '--accent': '#68488e',
      '--accent-bright': '#8c354f',
      '--accent-deep': '#5a3d7c',
      '--accent-bg': 'rgba(144, 122, 169, 0.12)',
      '--accent-glow': 'rgba(144, 122, 169, 0.3)',
      '--btn-grad-1': '#7b59a3',
      '--btn-grad-2': '#624387',
      '--btn-text': '#ffffff',
      '--surface-3': '#e4d9ce',
      '--ok': '#1d6073',
      '--warn': '#894e12',
      '--error': '#a32e4c',
      'color-scheme': 'light',
    },
    xterm: {
      background: '#faf4ed',
      foreground: '#373252',
      cursor: '#575279',
      cursorAccent: '#faf4ed',
      selectionBackground: 'rgba(144, 122, 169, 0.24)',
      black: '#575279',
      red: '#b43e5c',
      green: '#286983',
      yellow: '#a36216',
      blue: '#3e7a8c',
      magenta: '#7c5c9e',
      cyan: '#9c4e5b',
      white: '#6e6a86',
      brightBlack: '#797593',
      brightRed: '#a32e4c',
      brightGreen: '#1d6073',
      brightYellow: '#894e12',
      brightBlue: '#2b6678',
      brightMagenta: '#68488e',
      brightCyan: '#8c354f',
      brightWhite: '#373252',
    },
  },
  'tokyo-night-day': {
    label: 'Tokyo Night Day',
    css: {
      '--bg': '#e6e7ed',
      '--code-bg': '#f3f4f8',
      '--code-head': '#dde0ea',
      '--surface': '#dcdfe8',
      '--sheet': '#f1f2f6',
      '--band': '#cbd1df',
      '--surface-2': '#d3d7e3',
      '--surface-hover': '#d2d6e3',
      '--surface-active': '#f1f2f6',
      '--border': 'rgba(39, 46, 71, 0.09)',
      '--border-strong': 'rgba(39, 46, 71, 0.16)',
      '--border-focus': 'rgba(39, 46, 71, 0.28)',
      '--ring': 'rgba(39, 46, 71, 0.24)',
      '--msg-bg': '#d9dde8',
      '--hair-1': '#2e7de9',
      '--hair-2': '#7847bd',
      '--text': '#272e47',
      '--text-muted': '#3d4665',
      '--text-dim': '#495273',
      '--accent': '#1750b0',
      '--accent-bright': '#582b9e',
      '--accent-deep': '#184ca3',
      '--accent-bg': 'rgba(46, 125, 233, 0.11)',
      '--accent-glow': 'rgba(46, 125, 233, 0.28)',
      '--btn-grad-1': '#2667cc',
      '--btn-grad-2': '#1c50a8',
      '--btn-text': '#ffffff',
      '--surface-3': '#ced4e2',
      '--ok': '#316112',
      '--warn': '#784b08',
      '--error': '#a01633',
      'color-scheme': 'light',
    },
    xterm: {
      background: '#e6e7ed',
      foreground: '#272e47',
      cursor: '#2e7de9',
      cursorAccent: '#e6e7ed',
      selectionBackground: 'rgba(46, 125, 233, 0.22)',
      black: '#343b58',
      red: '#ba203e',
      green: '#387016',
      yellow: '#8c580a',
      blue: '#2463c9',
      magenta: '#6e3cb8',
      cyan: '#006e91',
      white: '#565f89',
      brightBlack: '#6172b0',
      brightRed: '#ab1b38',
      brightGreen: '#316112',
      brightYellow: '#784b08',
      brightBlue: '#1750b0',
      brightMagenta: '#582b9e',
      brightCyan: '#005b78',
      brightWhite: '#272e47',
    },
  },
  obsidian: {
    label: 'Obsidian',
    css: {
      '--bg': '#09090b',
      '--code-bg': '#101013',
      '--code-head': '#151519',
      '--surface': '#111114',
      '--sheet': '#141418',
      '--band': '#222228',
      '--surface-2': '#18181c',
      '--surface-hover': '#202026',
      '--surface-active': '#24242b',
      '--border': 'rgba(255, 255, 255, 0.075)',
      '--border-strong': 'rgba(255, 255, 255, 0.14)',
      '--border-focus': 'rgba(255, 255, 255, 0.24)',
      '--ring': 'rgba(255, 255, 255, 0.24)',
      '--msg-bg': '#1b1b20',
      '--hair-1': '#52525b',
      '--hair-2': '#8b96fa',
      '--text': '#f1f2f6',
      '--text-muted': '#a1a1aa',
      '--text-dim': '#92929c',
      '--accent': '#8b96fa',
      '--accent-bright': '#c7d2fe',
      '--accent-deep': '#4f46e5',
      '--accent-bg': 'rgba(139, 150, 250, 0.14)',
      '--accent-glow': 'rgba(139, 150, 250, 0.34)',
      '--btn-grad-1': '#4f46e5',
      '--btn-grad-2': '#4338ca',
      '--btn-text': '#ffffff',
      '--surface-3': '#1e1e24',
      '--ok': '#4ade80',
      '--warn': '#fbbf24',
      '--error': '#f87171',
      'color-scheme': 'dark',
    },
    xterm: {
      background: '#09090b',
      foreground: '#f1f2f6',
      cursor: '#f1f2f6',
      cursorAccent: '#09090b',
      selectionBackground: 'rgba(139, 150, 250, 0.28)',
      black: '#27272a',
      red: '#f87171',
      green: '#4ade80',
      yellow: '#fbbf24',
      blue: '#60a5fa',
      magenta: '#c084fc',
      cyan: '#22d3ee',
      white: '#e4e4e7',
    },
  },
  'zinc-light': {
    label: 'Zinc Light',
    css: {
      '--bg': '#fcfcfd',
      '--code-bg': '#f7f7f9',
      '--code-head': '#eeeef2',
      '--surface': '#f5f5f7',
      '--sheet': '#ffffff',
      '--band': '#e4e4e7',
      '--surface-2': '#ededf0',
      '--surface-hover': '#e6e6ea',
      '--surface-active': '#ffffff',
      '--border': 'rgba(0, 0, 0, 0.08)',
      '--border-strong': 'rgba(0, 0, 0, 0.15)',
      '--border-focus': 'rgba(0, 0, 0, 0.28)',
      '--ring': 'rgba(0, 0, 0, 0.22)',
      '--msg-bg': '#ececef',
      '--hair-1': '#71717a',
      '--hair-2': '#3b44c4',
      '--text': '#18181b',
      '--text-muted': '#45454f',
      '--text-dim': '#4e4e5a',
      '--accent': '#3b44c4',
      '--accent-bright': '#2d35a3',
      '--accent-deep': '#3139b0',
      '--accent-bg': 'rgba(59, 68, 196, 0.10)',
      '--accent-glow': 'rgba(59, 68, 196, 0.26)',
      '--btn-grad-1': '#27272a',
      '--btn-grad-2': '#18181b',
      '--btn-text': '#ffffff',
      '--surface-3': '#e8e8ec',
      '--ok': '#046c4e',
      '--warn': '#92400e',
      '--error': '#b91c1c',
      'color-scheme': 'light',
    },
    xterm: {
      background: '#fcfcfd',
      foreground: '#18181b',
      cursor: '#18181b',
      cursorAccent: '#fcfcfd',
      selectionBackground: 'rgba(59, 68, 196, 0.20)',
      black: '#27272a',
      red: '#dc2626',
      green: '#059669',
      yellow: '#b45309',
      blue: '#2563eb',
      magenta: '#7c3aed',
      cyan: '#0891b2',
      white: '#52525b',
      brightBlack: '#71717a',
      brightRed: '#b91c1c',
      brightGreen: '#046c4e',
      brightYellow: '#92400e',
      brightBlue: '#1d4ed8',
      brightMagenta: '#6d28d9',
      brightCyan: '#0e7490',
      brightWhite: '#18181b',
    },
  },
};

export const THEME_KEYS = Object.keys(THEMES);

export const LINE_HEIGHT_PRESETS = { compact: 1.15, studio: 1.26, airy: 1.38 };
export const CURSOR_STYLES = ['block', 'bar', 'underline'];
export const SCROLLBACK_OPTIONS = [1500, 3000, 6000, 10000];

state.currentThemeKey = DEFAULT_THEME;

state.fontOffset = (() => {
  try {
    const v = Number(localStorage.getItem('swarmbox-herdr-font-offset') || '0');
    return Number.isFinite(v) ? Math.max(-4, Math.min(8, v)) : 0;
  } catch (_) { return 0; }
})();

state.lineHeightPreset = (() => {
  try {
    const v = localStorage.getItem('swarmbox-herdr-lh');
    if (v && LINE_HEIGHT_PRESETS[v]) return v;
  } catch (_) {}
  return '';
})();

state.cursorStyle = (() => {
  try {
    const v = localStorage.getItem('swarmbox-herdr-cursor-style');
    if (CURSOR_STYLES.includes(v)) return v;
  } catch (_) {}
  return 'block';
})();

state.cursorBlink = (() => {
  try {
    const v = localStorage.getItem('swarmbox-herdr-cursor-blink');
    if (v === '0') return false;
    if (v === '1') return true;
  } catch (_) {}
  return true;
})();

state.scrollbackLines = (() => {
  try {
    const v = Number(localStorage.getItem('swarmbox-herdr-scrollback') || '3000');
    if (SCROLLBACK_OPTIONS.includes(v)) return v;
  } catch (_) {}
  return 3000;
})();

export const savedTheme = (() => {
  try { return localStorage.getItem('swarmbox-herdr-theme') || DEFAULT_THEME; } catch (_) { return DEFAULT_THEME; }
})();

export function effectiveLineHeightKey() {
  if (state.lineHeightPreset && LINE_HEIGHT_PRESETS[state.lineHeightPreset]) return state.lineHeightPreset;
  return window.innerWidth <= 860 ? 'compact' : 'studio';
}

export function computeLineHeight() {
  return LINE_HEIGHT_PRESETS[effectiveLineHeightKey()] || 1.26;
}

// Whether the phone is upright. Not the window's shape: with the on-screen keyboard up the window is shorter than wide on an upright
// phone (393x333 on an iPhone), which gave the font of a turned one, more columns and a resize each time the keyboard came.
// A narrow desktop window has no keyboard over it: its own shape decides there.
export function isPortrait() {
  const shape = window.innerWidth < window.innerHeight;
  const touch = typeof window.matchMedia === 'function' && window.matchMedia('(pointer: coarse)').matches;
  if (!touch) return shape;
  try {
    const o = window.screen && window.screen.orientation && window.screen.orientation.type;
    if (typeof o === 'string' && o) return o.startsWith('portrait');
  } catch (_) {}
  if (typeof window.orientation === 'number') return window.orientation === 0 || window.orientation === 180;
  return shape;
}

// Dynamic column-aware font sizing:
// Desktop defaults to a comfortable 16.5px (adjustable via Settings or Alt+-/=/0).
// On phones (<= 860px), pick the exact font size so >= 51 columns fit upright (keeping the
// single-line Starship prompt completely unbroken).
export function computeFontSize() {
  const w = window.innerWidth;
  let base;
  if (w > 860) {
    base = 16.5;
  } else {
    const usable = Math.max(240, ((dom.termWrapEl && dom.termWrapEl.clientWidth) || w) - 18);
    const targetCols = isPortrait() ? 51 : 94;
    const raw = usable / (targetCols * 0.605);
    base = Math.max(10.5, Math.min(15, Math.round(raw * 2) / 2));
  }
  return Math.max(9.5, Math.min(26, Math.round((base + state.fontOffset) * 2) / 2));
}

export function formatFontPx(sz) {
  return Number.isInteger(sz) ? `${sz}px` : `${sz.toFixed(1)}px`;
}

export function syncAppearanceControls() {
  if (!state.settingsOpen || state.settingsSection !== 'appearance' || !dom.settingsBodyEl) return;
  const sz = computeFontSize();
  const valEl = dom.settingsBodyEl.querySelector('#s-font-val');
  if (valEl) valEl.textContent = formatFontPx(sz);
  const rangeEl = dom.settingsBodyEl.querySelector('#s-font-range');
  if (rangeEl) rangeEl.value = String(state.fontOffset);
  const prevEl = dom.settingsBodyEl.querySelector('#s-font-preview');
  if (prevEl) {
    prevEl.style.fontSize = `${Math.min(22, Math.max(11, sz))}px`;
    prevEl.style.lineHeight = String(computeLineHeight());
  }
  dom.settingsBodyEl.querySelectorAll('.theme-dot').forEach((el) => {
    const on = el.dataset.theme === state.currentThemeKey;
    el.classList.toggle('active', on);
    el.setAttribute('aria-pressed', on ? 'true' : 'false');
  });
  const nameEl = dom.settingsBodyEl.querySelector('#s-theme-name');
  if (nameEl) nameEl.textContent = THEMES[state.currentThemeKey]?.label || state.currentThemeKey;
}

export function setFontOffset(next) {
  state.fontOffset = Math.max(-4, Math.min(8, Math.round(next * 2) / 2));
  try { localStorage.setItem('swarmbox-herdr-font-offset', String(state.fontOffset)); } catch (_) {}
  if (typeof actions.fitAndResize === 'function') actions.fitAndResize();
  syncAppearanceControls();
}

export function adjustFontOffset(delta) {
  setFontOffset(delta === 0 ? 0 : state.fontOffset + delta);
  if (typeof actions.focusTerminalIfDesktop === 'function') actions.focusTerminalIfDesktop();
}

export function applyTerminalPrefs() {
  const lh = computeLineHeight();
  for (const sess of state.tabSessions.values()) {
    sess.term.options.lineHeight = lh;
    sess.term.options.cursorStyle = state.cursorStyle;
    sess.term.options.cursorBlink = state.cursorBlink;
    sess.term.options.scrollback = state.scrollbackLines;
  }
  if (typeof actions.fitAndResize === 'function') actions.fitAndResize();
  syncAppearanceControls();
}

export function applyTheme(name, persist = false) {
  const key = THEMES[name] ? name : DEFAULT_THEME;
  state.currentThemeKey = key;
  const t = THEMES[key];
  const scheme = t.css['color-scheme'] || 'dark';
  for (const [k, v] of Object.entries(t.css)) {
    document.documentElement.style.setProperty(k, v);
  }
  document.documentElement.dataset.theme = key;
  document.documentElement.dataset.colorScheme = scheme;
  for (const sess of state.tabSessions.values()) {
    sess.term.options.theme = t.xterm;
    sess.term.options.minimumContrastRatio = scheme === 'light' ? 4.5 : 1;
  }
  const meta = document.querySelector('meta[name="theme-color"]');
  if (meta) meta.setAttribute('content', t.css['--bg']);
  try { localStorage.setItem('swarmbox-herdr-theme', key); } catch (_) {}
  syncAppearanceControls();
  if (persist) {
    applySettings({ theme: key }, { settings: {} }).catch(() => {});
  }
}
