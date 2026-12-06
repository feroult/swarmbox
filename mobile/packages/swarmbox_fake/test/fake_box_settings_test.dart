import 'package:swarmbox_fake/swarmbox_fake.dart';
import 'package:swarmbox_protocol/swarmbox_protocol.dart';
import 'package:test/test.dart';

/// The demo box's settings of 1.12 (04 §4.9): what it reads, what a change keeps, and its refusals.
void main() {
  Matcher refused(String code) => throwsA(isA<FakeBoxRefusal>().having((r) => r.error.code, 'code', code));

  test('a change keeps what it does not name, and the default agent comes first', () {
    final box = FakeBox.design();
    addTearDown(box.close);
    expect(box.meta.capabilities, containsAll(FakeBox.settingsOf112));
    final before = box.boxSettings();
    final after = box.updateBoxSettings(const UpdateBoxSettingsRequest(defaultAgent: 'codex'));
    expect(after.defaultAgent, 'codex');
    expect(after.agents.first.id, 'codex');
    expect((after.agentLanguage, after.worktreeMode), (before.agentLanguage, before.worktreeMode));
  });

  test('an empty change, an unknown value or an agent not installed is refused', () {
    final box = FakeBox.design();
    addTearDown(box.close);
    expect(() => box.updateBoxSettings(const UpdateBoxSettingsRequest()), refused('bad_body'));
    expect(
      () => box.updateBoxSettings(const UpdateBoxSettingsRequest(worktreeMode: WorktreeMode.unknown)),
      refused('bad_body'),
    );
    expect(
      () => box.updateBoxSettings(const UpdateBoxSettingsRequest(defaultAgent: 'gemini')),
      refused('unknown_agent'),
    );
  });

  test('set to ask, an agent where one already works in the main checkout is refused until a choice is made', () {
    final box = FakeBox.design();
    addTearDown(box.close);
    box.updateBoxSettings(const UpdateBoxSettingsRequest(worktreeMode: WorktreeMode.ask));
    expect(() => box.createAgent(kind: 'claude', cwd: '~/shop-api'), refused('worktree_collision'));
    expect(box.createAgent(kind: 'claude', cwd: '~/shop-api', worktreeChoice: 'same').kind, AgentKind.claude);
    expect(box.createAgent(kind: 'shell', cwd: '~/shop-api').kind, AgentKind.shell);
  });
}
