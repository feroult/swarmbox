import { useColorScheme } from 'react-native';

const light = { bg: '#f2f2f7', card: '#ffffff', raised: '#ffffff', fill: '#e8e6f0', line: '#d8d6e0', text: '#1c1b22', muted: '#66647a', faint: '#8d8a9e', accent: '#7c3aed', onAccent: '#ffffff', tint: '#efe7fd', good: '#1f8a4c', warn: '#b26a00', bad: '#c8324a', warnTint: '#fdf0dc', badTint: '#fde8eb', added: '#e3f6e9', removed: '#fde8eb', code: '#f1eff7' };
const dark: typeof light = { bg: '#0d0d14', card: '#1a1a26', raised: '#232333', fill: '#2a2a3c', line: '#2e2e40', text: '#e6e6f2', muted: '#a6adc8', faint: '#7f8298', accent: '#cba6f7', onAccent: '#1a1026', tint: '#2d2540', good: '#8fd99b', warn: '#f3c27a', bad: '#f38ba8', warnTint: '#33291a', badTint: '#35202a', added: '#173022', removed: '#381f29', code: '#14141f' };
export type Colors = typeof light;
export const useColors = (): Colors => (useColorScheme() === 'dark' ? dark : light);
export const useDark = (): boolean => useColorScheme() === 'dark';

export const MONO = 'Menlo, ui-monospace, monospace';
export const space = { xs: 4, s: 8, m: 12, l: 16, xl: 24 } as const;
/** What a finger needs. */
export const TOUCH = 44;
/** A line of text wider than this is not read. */
export const WIDE = 720;
