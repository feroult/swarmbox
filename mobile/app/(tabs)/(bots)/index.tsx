import { useRouter } from 'expo-router';
import { useEffect, useMemo } from 'react';
import type { BotsBot } from '../../../src/box/contracts.ts';
import { threadName } from '../../../src/box/bots.ts';
import { plain } from '../../../src/box/markdown.ts';
import { useBox, useStore } from '../../../src/ui/boxes';
import { Empty, Row, Screen, Section, Waiting } from '../../../src/ui/parts';
import { Line } from '../../../src/ui/status';
import { useColors } from '../../../src/ui/theme';
import { t } from '../../../src/ui/words';

/** Every bot of the box and its conversations. What each one has is in its blocks: this asks what a bot has, never which bot it is. */
export default function Bots() {
  const box = useBox();
  const bots = useStore(box.bots);
  const status = useStore(box.status);
  return (
    <Screen again={() => box.open()}>
      <Line />
      {!bots ? (status === 'open' ? <Empty icon="bots" title={t('e_unavailable')} /> : <Waiting />) : bots.bots.length ? bots.bots.map((b) => <Bot key={b.id} b={b} />) : <Empty icon="bots" title={t('nothing')} />}
    </Screen>
  );
}

function Bot({ b }: { b: BotsBot }) {
  const c = useColors();
  const box = useBox();
  const router = useRouter();
  const followed = useMemo(() => box.bot(b.id), [box, b.id]);
  useEffect(() => followed.leave, [followed]);
  const view = useStore(followed.store);
  const threads = (view?.threads ?? []).filter((x) => !x.archived);
  const color = { off: c.faint, idle: c.good, queued: c.accent, working: c.accent, waiting: c.warn };
  const blocks: [string, 'clock' | 'book' | 'gear', number?][] = [['routines', 'clock', view?.blocks.routines?.filter((r) => r.state !== 'ended').length], ['memory', 'book', view?.blocks.memory?.length], ['settings', 'gear']];
  return (
    <Section title={b.name} foot={b.problem ? `${t('not_ready')}: ${b.problem.message}` : b.about}>
      {threads.length ? threads.map((x) => <Row key={x.id} dot={color[x.state]} title={threadName(x, b)} about={plain(x.preview) || t('no_turns')} value={x.asks.length ? t('b_waiting') : undefined} next onPress={() => router.push({ pathname: '/bot/[id]', params: { id: b.id, thread: x.id } })} />)
        : b.blocks.includes('conversation') ? <Row dot={color[b.state]} title={b.name} about={t('no_turns')} disabled={!b.installed} next onPress={() => router.push({ pathname: '/bot/[id]', params: { id: b.id } })} /> : null}
      {blocks.filter(([k]) => b.blocks.includes(k)).map(([k, icon, n]) => <Row key={k} icon={icon} title={t(k as 'routines')} value={n ? String(n) : undefined} next onPress={() => router.push({ pathname: '/bot/block', params: { id: b.id, block: k } })} />)}
    </Section>
  );
}
