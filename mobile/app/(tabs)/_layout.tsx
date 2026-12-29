import { NativeTabs } from 'expo-router/unstable-native-tabs';
import { needing } from '../../src/box/sessions.ts';
import { useBox, useStore } from '../../src/ui/boxes';
import { useColors } from '../../src/ui/theme';
import { t } from '../../src/ui/words';

export default function Tabs() {
  const c = useColors();
  const box = useBox();
  const agents = needing(useStore(box.sessions));
  const bots = (useStore(box.bots)?.bots ?? []).reduce((n, b) => n + b.asks, 0);
  return (
    <NativeTabs tintColor={c.accent} minimizeBehavior="onScrollDown">
      <NativeTabs.Trigger name="(agents)">
        <NativeTabs.Trigger.Label>{t('agents')}</NativeTabs.Trigger.Label>
        <NativeTabs.Trigger.Icon sf="bubble.left.and.bubble.right.fill" md="forum" />
        {agents ? <NativeTabs.Trigger.Badge>{String(agents)}</NativeTabs.Trigger.Badge> : null}
      </NativeTabs.Trigger>
      <NativeTabs.Trigger name="(bots)">
        <NativeTabs.Trigger.Label>{t('bots')}</NativeTabs.Trigger.Label>
        <NativeTabs.Trigger.Icon sf="sparkles" md="auto_awesome" />
        {bots ? <NativeTabs.Trigger.Badge>{String(bots)}</NativeTabs.Trigger.Badge> : null}
      </NativeTabs.Trigger>
      <NativeTabs.Trigger name="(box)">
        <NativeTabs.Trigger.Label>{t('box')}</NativeTabs.Trigger.Label>
        <NativeTabs.Trigger.Icon sf="shippingbox.fill" md="deployed_code" />
      </NativeTabs.Trigger>
    </NativeTabs>
  );
}
