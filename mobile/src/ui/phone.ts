/** What only the telephone can do: keep a secret, say that it is really them, open the browser. In a browser (for the tests) each has a plain stand-in. */
import AsyncStorage from '@react-native-async-storage/async-storage';
import * as Crypto from 'expo-crypto';
import * as Haptics from 'expo-haptics';
import * as LocalAuthentication from 'expo-local-authentication';
import * as SecureStore from 'expo-secure-store';
import * as WebBrowser from 'expo-web-browser';
import { Platform } from 'react-native';
import { sure } from './asking';
import { t } from './words';

export const WEB = Platform.OS === 'web';
export const random = (n: number): Uint8Array => Crypto.getRandomBytes(n);

const SAFE = { keychainAccessible: SecureStore.WHEN_UNLOCKED_THIS_DEVICE_ONLY };
/** The key of a telephone and its sign-in: in the keychain, never in a backup. */
export const secrets = {
  get: async (name: string): Promise<any> => { const v = WEB ? localStorage.getItem(name) : await SecureStore.getItemAsync(name, SAFE); return v ? JSON.parse(v) : null; },
  set: async (name: string, value: unknown): Promise<void> => { if (WEB) localStorage.setItem(name, JSON.stringify(value)); else await SecureStore.setItemAsync(name, JSON.stringify(value), SAFE); },
  drop: async (name: string): Promise<void> => { if (WEB) localStorage.removeItem(name); else await SecureStore.deleteItemAsync(name, SAFE); },
};
/** What is no secret, and may be lost. */
export const notes = {
  get: async (name: string): Promise<any> => { try { const v = await AsyncStorage.getItem(name); return v ? JSON.parse(v) : null; } catch { return null; } },
  set: async (name: string, value: unknown): Promise<void> => { try { await AsyncStorage.setItem(name, JSON.stringify(value)); } catch { /* it is only faster with it */ } },
  drop: async (name: string): Promise<void> => { try { await AsyncStorage.removeItem(name); } catch { /* the same */ } },
};

/** A face, a finger or the code of the telephone. One without any of them asks in words. */
export async function person(why: string): Promise<boolean> {
  if (WEB || (await LocalAuthentication.getEnrolledLevelAsync()) === LocalAuthentication.SecurityLevel.NONE) return sure({ title: why || t('confirm_you'), action: t('confirm_press') });
  return (await LocalAuthentication.authenticateAsync({ promptMessage: why || t('confirm_you'), cancelLabel: t('cancel') })).success;
}

export async function browser(url: string, back: string): Promise<string | null> {
  const r = await WebBrowser.openAuthSessionAsync(url, back);
  return r.type === 'success' ? r.url : null;
}
export const visit = async (url: string): Promise<void> => { if (WEB) window.open(url, '_blank'); else await WebBrowser.openBrowserAsync(url); };

export const feel = {
  tap: (): void => { if (!WEB) Haptics.selectionAsync().catch(() => {}); },
  good: (): void => { if (!WEB) Haptics.notificationAsync(Haptics.NotificationFeedbackType.Success).catch(() => {}); },
  bad: (): void => { if (!WEB) Haptics.notificationAsync(Haptics.NotificationFeedbackType.Error).catch(() => {}); },
};
