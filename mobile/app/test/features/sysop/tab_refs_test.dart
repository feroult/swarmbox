import 'package:flutter_test/flutter_test.dart';
import 'package:swarmbox/features/sysop/domain/tab_refs.dart';

/// The Studio's cases for `public/tabrefs.js` (box/tests/fast/test_herdr_backend.py), and a few of the app's.
const _tabs = [
  RefTab(address: 't2', name: 'swarmbox', aliases: ['shell'], sprite: 'claude'),
  RefTab(address: 't1x', name: 'Sysop Review', aliases: ['agy-wt-5f3e'], sprite: 'agy'),
  RefTab(address: 't6', name: 'sabrina', aliases: ['shell-4'], sprite: 'claude'),
  RefTab(address: 't3', name: 'winix', aliases: ['shell-3'], sprite: 'agy', live: false),
];

String _show(String s, [List<RefTab> tabs = _tabs]) => parseTabRefs(s, tabs)
    .map(
      (x) => switch (x) {
        RefText(:final v) => v,
        RefTabSeg(:final tab) => '[${tab.name}${tab.live ? '' : '*'}]',
        RefCode(:final v) => '<code:$v>',
        RefBold(:final v) => '<bold:$v>',
        RefOk(:final v) => '<ok:$v>',
        RefBad(:final v) => '<bad:$v>',
      },
    )
    .join();

void main() {
  test('base-36 addresses like t1x resolve to chips', () {
    expect(_show('read tab t1x and t2'), 'read tab [Sysop Review] and [swarmbox]');
  });

  test('ids in backticks or bare, a closed tab dimmed, a never-seen id still a chip', () {
    expect(
      _show('agentes: `t2` (~/swarmbox, ativa), t3 (~/winix) e t9.'),
      'agentes: [swarmbox] (~/swarmbox, ativa), [winix*] (~/winix) e [t9*].',
    );
  });

  test('the numbered label resolves; the id after it goes', () {
    expect(_show('- `1:shell` (`t2`, ativa): em ~/swarmbox'), '- [swarmbox] (ativa): em ~/swarmbox');
  });

  test('the herdr name is an alias of the shown name', () {
    expect(_show('a aba `sabrina` (t6) e shell-4'), 'a aba [sabrina] e [sabrina]');
  });

  test('a word, a product, a path, a file: never a tab', () {
    const s = 'voltou ao shell; SwarmBox em ~/swarmbox/x.py e swarmbox.md';
    expect(_show(s), s);
  });

  test('test results get their quiet colours; 0 failed is good news', () {
    expect(
      _show('`main`: 24 testes passaram, 2 failed, 0 failed'),
      '<code:main>: <ok:24 testes passaram>, <bad:2 failed>, <ok:0 failed>',
    );
  });

  test('a bare name alone is a chip', () {
    expect(_show('swarmbox'), '[swarmbox]');
  });

  test('a numbered label of a tab never seen is still a chip, by its name', () {
    expect(_show('- `9:escritorio`: fresh; and 7:gone'), '- [escritorio*]: fresh; and [gone*]');
  });

  test('a time is never a numbered label', () {
    expect(
      _show('Agendado: em 1 minuto (2026-11-27 13:24), de novo às `14:05`'),
      'Agendado: em 1 minuto (2026-11-27 13:24), de novo às <code:14:05>',
    );
  });

  test('bold renders cleanly and bold tab names become chips', () {
    expect(_show('**Resumo:** **swarmbox** e **`sabrina`** ok'), '<bold:Resumo:> [swarmbox] e [sabrina] ok');
  });

  test('a name with spaces, as the app titles tabs, and @n', () {
    const tabs = [RefTab(address: 't1', name: 'Auth Retry Fix'), RefTab(address: 't4', name: 'Rate Limits')];
    expect(
      _show('Auth Retry Fix (t1) runs; Rate Limits waits; see @4', tabs),
      '[Auth Retry Fix] runs; [Rate Limits] waits; see [@4*]',
    );
  });

  test('the name as a product (another case) is not a tab', () {
    expect(_show('Swarmbox is up'), 'Swarmbox is up');
  });
}
