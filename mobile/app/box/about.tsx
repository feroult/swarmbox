import * as Clipboard from 'expo-clipboard';
import { Stack } from 'expo-router';
import { View } from 'react-native';
import { sure } from '../../src/ui/asking';
import { attempt, useBox, useDoing, useGroup } from '../../src/ui/boxes';
import { Button, Row, Screen, Section, Waiting } from '../../src/ui/parts';
import { space } from '../../src/ui/theme';
import { t } from '../../src/ui/words';

/** Which version the box is, what is not well in it, and starting it again. */
export default function About() {
  const box = useBox();
  const [doing, act] = useDoing();
  const about = useGroup<{ version: string; commit: string | null; health: string[]; public_key: string | null }>('box/about');
  const news = useGroup<{ current: string | null; latest: string | null; newer: boolean }>('box/updates');
  const whole = async (action: 'restart' | 'update', title: string) => { if (await sure({ title, about: t('restart_about'), action: title })) await act(() => box.act('box', action, null, {}, title), t(action === 'update' ? 'updating' : 'restarting')); };
  return (
    <Screen again={() => Promise.all([about.again(), news.again()])}>
      <Stack.Screen options={{ title: t('about') }} />
      {!about.state ? <Waiting /> : (
        <>
          <Section>
            <Row title={t('version', { v: about.state.version })} value={news.state && !news.state.newer && news.state.latest ? t('up_to_date') : undefined} />
            <Row accent title={t('checked')} busy={doing} onPress={() => act(async () => { await box.act('box', 'check', null); await news.again(); })} />
          </Section>
          {about.state.health.length ? <Section title={t('health')}>{about.state.health.map((h) => <Row key={h} icon="alert" title={h} lines={6} />)}</Section> : null}
          {about.state.public_key ? <Section title={t('key_of_box')} foot={t('key_of_box_about')}><Row mono title={about.state.public_key} value={t('copy')} onPress={() => attempt(() => Clipboard.setStringAsync(about.state!.public_key!), t('copied'))} /></Section> : null}
          <View style={{ paddingHorizontal: space.l, gap: space.m }}>
            {news.state?.newer ? <Button title={t('update_to', { v: news.state.latest! })} busy={doing} onPress={() => whole('update', t('update_to', { v: news.state!.latest! }))} /> : null}
            <Button kind="plain" title={t('restart')} busy={doing} onPress={() => whole('restart', t('restart'))} />
          </View>
        </>
      )}
    </Screen>
  );
}
