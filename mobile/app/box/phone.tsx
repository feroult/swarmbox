import { Stack, useRouter } from 'expo-router';
import { askText, sure } from '../../src/ui/asking';
import { attempt, enter, forget, current, known as boxes, useBox, useStore } from '../../src/ui/boxes';
import { wantNotices } from '../../src/ui/notices';
import { Row, Screen, Section, ToggleRow } from '../../src/ui/parts';
import { known, t, when } from '../../src/ui/words';

/** This telephone before the box: its name, what it may do, what it is told of, and the other boxes it knows. */
export default function Phone() {
  const box = useBox();
  const router = useRouter();
  const me = useStore(box.me);
  const all = useStore(boxes);
  const at = useStore(current);
  const about: string[] = me?.notices?.about ?? [];
  const tell = (what: string) => (on: boolean) => attempt(async () => { await box.device({ notices: await wantNotices(on ? [...about, what] : about.filter((a) => a !== what)) }); });
  return (
    <Screen>
      <Stack.Screen options={{ title: t('this_phone') }} />
      <Section foot={me ? t('paired_when', { when: when(me.paired_at) }) : undefined}><Row title={t('d_name')} value={me?.name} next onPress={async () => { const name = await askText({ title: t('d_name'), value: me?.name }); if (name) await attempt(() => box.device({ name })); }} /></Section>
      <Section title={t('d_notices')}>
        <ToggleRow title={t('d_needs')} value={about.includes('needs')} onChange={tell('needs')} />
        <ToggleRow title={t('d_ended')} value={about.includes('ended')} onChange={tell('ended')} />
        <ToggleRow title={t('d_said')} value={about.includes('said')} onChange={tell('said')} />
        {about.length ? <Row accent title={t('d_try')} onPress={() => attempt(() => box.tryNotice(), t('d_tried'))} /> : null}
      </Section>
      <Section title={t('d_may')} foot={t('d_change')}>{(me?.permissions ?? []).map((p) => <Row key={p} icon="check" title={known(`may_${p}`, p)} />)}</Section>
      <Section title={t('other_boxes')}>
        {all.map((b) => <Row key={b.id} icon="box" title={b.name} about={b.base.replace(/^https?:\/\//, '')} value={b.id === at?.known.id ? t('this_one') : undefined} onPress={b.id === at?.known.id ? undefined : async () => { if (await attempt(() => enter(b.id))) router.dismissTo('/'); }} />)}
        <Row accent title={t('another_box')} onPress={() => router.push('/connect')} />
      </Section>
      <Section foot={t('d_leave_about')}><Row destructive title={t('d_leave')} onPress={async () => { if (await sure({ title: t('d_leave'), about: t('d_leave_about'), action: t('d_leave'), destructive: true })) await attempt(() => forget(at!.known.id, true)); }} /></Section>
    </Screen>
  );
}
