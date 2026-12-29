/** What an agent waits for: a permission, questions, a plan. */
import { useState } from 'react';
import { Pressable, Text, View } from 'react-native';
import type { BoxAsk } from '../box/contracts.ts';
import { askText } from './asking';
import { useBox, useDoing } from './boxes';
import { Code, Diff, Markdown } from './markdown';
import { Button, Icon } from './parts';
import { space, TOUCH, useColors } from './theme';
import { known, t } from './words';

export function Ask({ session, ask }: { session: string; ask: BoxAsk }) {
  const c = useColors();
  const box = useBox();
  const [doing, act] = useDoing();
  const [picked, setPicked] = useState<string | null>(null);
  const choose = (option: string, note?: string) => { setPicked(option); act(() => box.answer(session, ask.id, { option, note })); };
  const no = ask.options.find((o) => o.role === 'deny' || o.role === 'keep_planning');
  const why = async () => { const note = await askText({ title: t('note'), action: t('send') }); if (note) choose(no!.id, note); };
  return (
    <View accessibilityLiveRegion="polite" style={{ backgroundColor: c.warnTint, borderRadius: 16, padding: space.l, gap: space.m }}>
      <Text style={{ color: c.warn, fontSize: 14, fontWeight: '600' }}>{t(`asks_${ask.kind}`)}</Text>
      {ask.kind === 'question' || ask.title === ask.command ? null : <Text style={{ color: c.text, fontSize: 17, fontWeight: '600' }}>{ask.title}</Text>}
      {ask.command ? <Code text={ask.command} /> : null}
      {ask.text ? <Markdown text={ask.text} /> : null}
      {ask.diffs.map((d, i) => <Diff key={i} title={d.file.path} lines={d.hunks.flatMap((h) => h.lines)} />)}
      {ask.kind === 'question' ? <Questions ask={ask} busy={doing} onAnswer={(answers) => act(() => box.answer(session, ask.id, { answers }))} /> : (
        <View style={{ gap: space.s }}>
          {ask.options.map((o) => <Button key={o.id} busy={doing && picked === o.id} disabled={doing && picked !== o.id} kind={['allow', 'approve'].includes(o.role) ? 'main' : o.role === 'deny' ? 'bad' : 'plain'} title={o.role === 'choice' ? o.label : known(`r_${o.role}`, o.label)} onPress={() => choose(o.id)} />)}
          {no ? <Pressable accessibilityRole="button" onPress={why} style={{ minHeight: TOUCH, alignItems: 'center', justifyContent: 'center' }}><Text style={{ color: c.accent, fontSize: 16 }}>{t('note')}</Text></Pressable> : null}
        </View>
      )}
    </View>
  );
}

/** One at a time: a small screen shows a question and its answers whole. */
function Questions({ ask, onAnswer, busy }: { ask: BoxAsk; onAnswer: (a: Record<string, string[]>) => void; busy: boolean }) {
  const c = useColors();
  const [at, setAt] = useState(0);
  const [answers, setAnswers] = useState<Record<string, string[]>>({});
  const q = ask.questions[at]!;
  const mine = answers[q.id] ?? [];
  const last = at === ask.questions.length - 1;
  const own = mine.find((a) => !q.options.some((o) => o.label === a));
  const toggle = (label: string) => setAnswers({ ...answers, [q.id]: q.many ? (mine.includes(label) ? mine.filter((x) => x !== label) : [...mine, label]) : [label] });
  const other = async () => { const v = await askText({ title: q.text, value: own ?? '', action: t('ok') }); if (v) setAnswers({ ...answers, [q.id]: q.many ? [...mine.filter((x) => x !== own), v] : [v] }); };
  const option = (label: string, about: string | null, on: boolean, press: () => void) => (
    <Pressable key={label} accessibilityRole={q.many ? 'checkbox' : 'radio'} accessibilityState={{ checked: on }} onPress={press} style={{ minHeight: TOUCH, borderRadius: 12, borderWidth: 1.5, borderColor: on ? c.accent : c.line, backgroundColor: c.card, padding: space.m, flexDirection: 'row', gap: space.m, alignItems: 'center' }}>
      <View style={{ flex: 1 }}><Text style={{ color: c.text, fontSize: 16 }}>{label}</Text>{about ? <Text style={{ color: c.muted, fontSize: 14 }}>{about}</Text> : null}</View>
      {on ? <Icon name="check" size={18} color={c.accent} /> : null}
    </Pressable>
  );
  return (
    <View style={{ gap: space.s }}>
      {ask.questions.length > 1 ? <Text style={{ color: c.muted, fontSize: 13 }}>{at + 1} / {ask.questions.length}</Text> : null}
      <Text style={{ color: c.text, fontSize: 17, fontWeight: '600' }}>{q.text}</Text>
      {q.options.map((o) => option(o.label, o.about, mine.includes(o.label), () => toggle(o.label)))}
      {q.free ? option(own ?? t('own_words'), null, Boolean(own), other) : null}
      <Button title={last ? t('answer') : t('next')} busy={busy} disabled={!mine.length} onPress={() => (last ? onAnswer(Object.fromEntries(ask.questions.map((x) => [x.id, answers[x.id] ?? []]))) : setAt(at + 1))} />
    </View>
  );
}
