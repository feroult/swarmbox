/** The turns of a conversation with a bot, any bot: what was asked, what it did, what it says, what it wants to be allowed. */
import { useEffect, useState } from 'react';
import { ActivityIndicator, Pressable, Text, View } from 'react-native';
import type { BotsAsk, BotsCommonAction, BotsTurn } from '../box/contracts.ts';
import { textOf, type Writing } from '../box/bots.ts';
import { askText } from './asking';
import { useBox, useDoing } from './boxes';
import { Code, Markdown } from './markdown';
import { Button, Icon } from './parts';
import { Said } from './talk';
import { space, TOUCH, useColors } from './theme';
import { known, t } from './words';

const doneWords = (a: BotsCommonAction) => {
  const args = Object.entries(a.args).filter(([k, v]) => k !== 'tab' && v !== '' && v !== null).map(([, v]) => String(v)).join(' · ');
  return `${known(`act_${a.name}`, a.name.replace(/_/g, ' '))}${args ? `: ${args}` : ''}`;
};

export function Turn({ turn, writing }: { turn: BotsTurn; writing: Writing | null }) {
  const c = useColors();
  const [open, setOpen] = useState(false);
  const live = ['running', 'waiting'].includes(turn.state);
  const now = writing && live ? textOf(writing) : '';
  const bad = turn.steps.filter((s) => s.outcome !== 'ok').length;
  return (
    <View style={{ gap: space.m }}>
      {turn.run ? <Text style={{ color: c.muted, fontSize: 14, textAlign: 'center' }}>{t('by_routine', { name: turn.run.name || turn.text })}</Text> : turn.text ? <Said text={turn.text} /> : null}
      {turn.steps.length ? (
        <View>
          <Pressable accessibilityRole="button" accessibilityState={{ expanded: open }} onPress={() => setOpen(!open)} style={{ flexDirection: 'row', alignItems: 'center', gap: space.s, minHeight: TOUCH - 8 }}>
            {live ? <ActivityIndicator size="small" color={c.accent} /> : <Icon name={bad ? 'alert' : 'check'} size={14} color={bad ? c.warn : c.faint} />}
            <Text numberOfLines={1} style={{ flexShrink: 1, color: c.muted, fontSize: 15 }}>{live && turn.doing ? doneWords(turn.doing) : turn.steps.length === 1 ? doneWords(turn.steps[0]!.action) : t('did', { n: turn.steps.length })}</Text>
            <Icon name={open ? 'down' : 'next'} size={12} color={c.faint} />
          </Pressable>
          {open ? turn.steps.map((s, i) => <View key={i} style={{ paddingVertical: space.xs, paddingLeft: space.xl }}><Text style={{ color: s.outcome === 'ok' ? c.text : c.warn, fontSize: 15, lineHeight: 20 }}>{doneWords(s.action)}</Text>{s.summary ? <Text style={{ color: c.muted, fontSize: 14 }}>{s.summary}</Text> : null}</View>) : null}
        </View>
      ) : null}
      {turn.asides.filter((a) => a.kind === 'said').map((a, i) => <Text key={i} style={{ color: c.muted, fontSize: 16, lineHeight: 22 }}>{a.text}</Text>)}
      {turn.reply ? <Markdown text={turn.reply} /> : now ? <Markdown text={now} /> : live && !turn.steps.length ? <Text style={{ color: c.muted, fontSize: 15 }}>{t('thinking')}</Text> : null}
      {turn.state === 'failed' && turn.problem ? <Text style={{ color: c.bad, fontSize: 15 }}>{turn.problem.message}</Text> : null}
      {turn.state === 'stopped' ? <Text style={{ color: c.muted, fontSize: 14 }}>{t('stopped_turn')}</Text> : null}
    </View>
  );
}

export function Wish({ bot, ask }: { bot: string; ask: BotsAsk }) {
  const c = useColors();
  const box = useBox();
  const [doing, act] = useDoing();
  const [left, setLeft] = useState<number | null>(null);
  useEffect(() => {
    if (ask.mode !== 'countdown' || !ask.deadline) return;
    const look = () => setLeft(Math.max(0, Math.ceil((Date.parse(ask.deadline!) - Date.now() - box.door.skew) / 1000)));
    look();
    const timer = setInterval(look, 500);
    return () => clearInterval(timer);
  }, [ask.deadline, ask.mode]);
  const send = (body: object) => act(() => box.toBot(bot, 'answers', { ask_id: ask.id, ...body }, ask.text));
  const color = ask.risk === 'high' ? c.bad : ask.risk === 'medium' ? c.warn : c.muted;
  return (
    <View accessibilityLiveRegion="polite" style={{ backgroundColor: ask.risk === 'high' ? c.badTint : c.warnTint, borderRadius: 16, padding: space.l, gap: space.m }}>
      <Text style={{ color, fontSize: 14, fontWeight: '600' }}>{ask.kind === 'question' ? t('asks_question') : `${t('wants')} · ${known(`risk_${ask.risk}`, String(ask.risk))}`}</Text>
      {ask.kind === 'question' ? <Text style={{ color: c.text, fontSize: 17, lineHeight: 24 }}>{ask.text}</Text> : <Code text={ask.text} />}
      {ask.reasons.map((r, i) => <Text key={i} style={{ color: c.muted, fontSize: 15 }}>{r}</Text>)}
      {left !== null ? <Text style={{ color: c.warn, fontSize: 15 }}>{t('counting', { s: left })}</Text> : null}
      {ask.kind === 'question' ? (
        <View style={{ gap: space.s }}>
          {ask.options.map((o) => <Button key={o} kind="plain" title={o} disabled={doing} onPress={() => send({ text: o })} />)}
          <Button title={t('own_words')} kind={ask.options.length ? 'plain' : 'main'} disabled={doing} onPress={async () => { const text = await askText({ title: ask.text, action: t('send') }); if (text) send({ text }); }} />
        </View>
      ) : (
        <View style={{ flexDirection: 'row', gap: space.m }}>
          <Button style={{ flex: 1 }} kind="bad" title={t('r_deny')} disabled={doing} onPress={() => send({ decision: 'deny' })} />
          <Button style={{ flex: 1 }} title={t('r_allow')} busy={doing} onPress={() => send({ decision: 'allow' })} />
        </View>
      )}
    </View>
  );
}
