/** Being told while the app is not before the person: the address of this telephone for notices, and what one opens. */
import * as Notifications from 'expo-notifications';
import Constants from 'expo-constants';
import { useRouter } from 'expo-router';
import { useEffect } from 'react';
import { Platform } from 'react-native';
import { current, ready, useStore } from './boxes';
import { WEB } from './phone';
import { language, locale, t } from './words';

if (!WEB) Notifications.setNotificationHandler({ handleNotification: async () => ({ shouldShowBanner: false, shouldShowList: false, shouldPlaySound: false, shouldSetBadge: false }) }); // the app is open: it shows by itself

export async function wantNotices(about: string[]): Promise<object | null> {
  if (!about.length) return null;
  if (WEB) throw new Error(t('d_no_address', { why: 'web' }));
  if (Platform.OS === 'android') await Notifications.setNotificationChannelAsync('default', { name: 'SwarmBox', importance: Notifications.AndroidImportance.HIGH });
  if (!(await Notifications.requestPermissionsAsync()).granted) throw new Error(t('d_no_address', { why: t('no') }));
  const projectId = Constants.expoConfig?.extra?.eas?.projectId ?? Constants.easConfig?.projectId;
  try { return { service: 'expo', token: (await Notifications.getExpoPushTokenAsync({ projectId })).data, about, language: /^[a-z]{2,3}(-[A-Za-z0-9]{2,8})*$/.test(locale) ? locale : language }; } catch (err) { throw new Error(t('d_no_address', { why: (err as Error).message })); }
}

export function useNotices(): void {
  const router = useRouter();
  const is = useStore(ready);
  useEffect(() => {
    if (WEB || !is) return;
    const go = (r: Notifications.NotificationResponse | null) => {
      const data = r?.notification.request.content.data as { session_id?: string; bot_id?: string } | undefined;
      if (!data || !current.get()) return;
      Notifications.clearLastNotificationResponse();
      if (data.session_id) router.push(`/session/${data.session_id}`); else if (data.bot_id) router.push(`/bot/${data.bot_id}`);
    };
    go(Notifications.getLastNotificationResponse());
    const s = Notifications.addNotificationResponseReceivedListener(go);
    return () => s.remove();
  }, [is]);
}
