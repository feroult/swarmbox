import 'dart:convert';
import 'dart:io';

import 'package:json_annotation/json_annotation.dart';
import 'package:swarmbox_protocol/swarmbox_protocol.dart';
import 'package:test/test.dart';

const _examples = '../../../contracts/m-v1/examples';

Map<String, Object?> _read(File f) => jsonDecode(f.readAsStringSync()) as Map<String, Object?>;

Map<String, Object?> _example(String path) => _read(File('$_examples/$path'));

/// Each message of the contract, read and written back by its model.
final _models = <String, Map<String, Object?> Function(Map<String, Object?>)>{
  'meta': (j) => BoxMeta.fromJson(j).toJson(),
  'briefing': (j) => Briefing.fromJson(j).toJson(),
  'error': (j) => ErrorResponse.fromJson(j).toJson(),
  'snapshot': (j) => Snapshot.fromJson(j).toJson(),
  'event': (j) => BoxEvent.fromJson(j).toJson(),
  'frame': (j) => ControlFrame.fromJson(j).toJson(),
  'terminal-frame': (j) => TerminalFrame.fromJson(j).toJson(),
  'pair-offer': (j) => PairOffer.fromJson(j).toJson(),
  'pair-request': (j) => PairRequest.fromJson(j).toJson(),
  'pair-response': (j) => PairResponse.fromJson(j).toJson(),
  'auth-challenge-request': (j) => AuthChallengeRequest.fromJson(j).toJson(),
  'auth-challenge': (j) => AuthChallenge.fromJson(j).toJson(),
  'auth-token-request': (j) => AuthTokenRequest.fromJson(j).toJson(),
  'auth-token': (j) => AuthToken.fromJson(j).toJson(),
  'screen': (j) => AgentScreen.fromJson(j).toJson(),
  'goal-request': (j) => GoalRequest.fromJson(j).toJson(),
  'decision-request': (j) => DecisionRequest.fromJson(j).toJson(),
  'answer-request': (j) => AnswerRequest.fromJson(j).toJson(),
  'ack': (j) => CommandAck.fromJson(j).toJson(),
  'voice-result': (j) => VoiceResult.fromJson(j).toJson(),
  'send-request': (j) => SendRequest.fromJson(j).toJson(),
  'size-request': (j) => SizeRequest.fromJson(j).toJson(),
  'file-stat': (j) => FileStat.fromJson(j).toJson(),
  'file-list': (j) => FileList.fromJson(j).toJson(),
  'file-text': (j) => FileText.fromJson(j).toJson(),
  'preview-list': (j) => PreviewList.fromJson(j).toJson(),
  'usage-report': (j) => UsageReport.fromJson(j).toJson(),
  'worktree-detail': (j) => WorktreeDetail.fromJson(j).toJson(),
  'diff': (j) => WorktreeDiff.fromJson(j).toJson(),
  'push-job': (j) => PushStarted.fromJson(j).toJson(),
  'worktree-sync-request': (j) => SyncWorktreeRequest.fromJson(j).toJson(),
  'worktree-sync-result': (j) => SyncWorktreeResult.fromJson(j).toJson(),
  'worktree-remove-request': (j) => RemoveWorktreeRequest.fromJson(j).toJson(),
  'agent-create-request': (j) => CreateAgentRequest.fromJson(j).toJson(),
  'agent-close-request': (j) => CloseAgentRequest.fromJson(j).toJson(),
  'preview-share-result': (j) => PreviewShareResult.fromJson(j).toJson(),
  'preview-remove-request': (j) => RemovePreviewRequest.fromJson(j).toJson(),
  'preview-remove-result': (j) => PreviewRemoveResult.fromJson(j).toJson(),
  'parked-rename-request': (j) => RenameParkedRequest.fromJson(j).toJson(),
  'parked-forget-request': (j) => ForgetParkedRequest.fromJson(j).toJson(),
  'worktree-commit-request': (j) => CommitWorktreeRequest.fromJson(j).toJson(),
  'worktree-agent-result': (j) => WorktreeAgentResult.fromJson(j).toJson(),
  'repo-main-request': (j) => RepoMainRequest.fromJson(j).toJson(),
  'merge-all-request': (j) => MergeAllRequest.fromJson(j).toJson(),
  'merge-all-result': (j) => MergeAllResult.fromJson(j).toJson(),
  'box-settings': (j) => BoxSettings.fromJson(j).toJson(),
  'box-settings-request': (j) => UpdateBoxSettingsRequest.fromJson(j).toJson(),
  'sysop-config-request': (j) => UpdateSysopConfigRequest.fromJson(j).toJson(),
  'sysop-event-list': (j) => SysopEventList.fromJson(j).toJson(),
  'automation-list': (j) => AutomationList.fromJson(j).toJson(),
  'automation-action-request': (j) => AutomationActionRequest.fromJson(j).toJson(),
  'sysop-note-list': (j) => SysopNoteList.fromJson(j).toJson(),
  'sysop-note-delete-request': (j) => DeleteSysopNoteRequest.fromJson(j).toJson(),
  'repo-context': (j) => RepoContextDetail.fromJson(j).toJson(),
  'upload-result': (j) => UploadResult.fromJson(j).toJson(),
  'job': (j) => JobResponse.fromJson(j).toJson(),
  'job-list': (j) => JobList.fromJson(j).toJson(),
  'job-cancel-request': (j) => CancelJobRequest.fromJson(j).toJson(),
  'box-restart-request': (j) => RestartBoxRequest.fromJson(j).toJson(),
  'stack-list': (j) => StackList.fromJson(j).toJson(),
  'stack-project-request': (j) => StackProjectRequest.fromJson(j).toJson(),
  'stack-gc-request': (j) => StackGcRequest.fromJson(j).toJson(),
  'package-list': (j) => PackageList.fromJson(j).toJson(),
  'package-search-result': (j) => PackageSearchResult.fromJson(j).toJson(),
  'package-action-request': (j) => PackageActionRequest.fromJson(j).toJson(),
  'addon-list': (j) => AddonList.fromJson(j).toJson(),
  'addon-action-request': (j) => AddonActionRequest.fromJson(j).toJson(),
  'model-list': (j) => ModelList.fromJson(j).toJson(),
  'model-action-request': (j) => ModelActionRequest.fromJson(j).toJson(),
  'model-search-result': (j) => ModelSearchResult.fromJson(j).toJson(),
  'model-add-request': (j) => ModelAddRequest.fromJson(j).toJson(),
  'model-engine-request': (j) => ModelEngineRequest.fromJson(j).toJson(),
};

/// A JSON value through an encode and decode, so maps and lists compare by value.
Object? _plain(Object? json) => jsonDecode(jsonEncode(json));

void main() {
  group('every example of the contract reads and writes back unchanged', () {
    for (final MapEntry(key: name, value: roundTrip) in _models.entries) {
      final files = Directory('$_examples/$name').listSync().whereType<File>().where((f) => f.path.endsWith('.json'));
      for (final file in files) {
        test('$name/${file.uri.pathSegments.last}', () {
          final json = _read(file);
          expect(_plain(roundTrip(json)), _plain(json));
        });
      }
    }
  });

  test('a frame is told from an event by the envelope version only events carry', () {
    for (final name in ['frame', 'event']) {
      for (final f in Directory(
        '$_examples/$name',
      ).listSync().whereType<File>().where((f) => f.path.endsWith('.json'))) {
        expect(ControlFrame.isFrame(_read(f)), name == 'frame', reason: f.path);
      }
    }
  });

  group('a newer box does not break the app', () {
    Map<String, Object?> agent() =>
        (_example('snapshot/the-design-box.json')['agents']! as List<Object?>).first! as Map<String, Object?>;

    test('a state, a kind or a context it does not know reads as unknown', () {
      final read = Agent.fromJson({...agent(), 'state': 'sleeping', 'kind': 'gemini', 'context': 'cached'});
      expect(read.state, AgentState.unknown);
      expect(read.kind, AgentKind.unknown);
      expect(read.context, SessionContext.unknown);
    });

    test('a field it does not know is ignored', () {
      expect(Agent.fromJson({...agent(), 'mood': 'cheerful'}), Agent.fromJson(agent()));
    });

    test('an event type it does not know is kept whole, and written back as it came', () {
      final json = {
        'v': 1,
        'seq': 'e7:20001',
        'ts': '2026-11-30T10:00:00Z',
        'type': 'hologram.shown',
        'subject': {'agent_id': 't1'},
        'data': {'colour': 'violet', 'depth': 3},
        'origin': {'source': 'box', 'device_id': null, 'client_id': null},
      };
      final event = BoxEvent.fromJson(json);
      expect(event.data, const EventData.unknown('hologram.shown', {'colour': 'violet', 'depth': 3}));
      expect(_plain(event.toJson()), _plain(json));
    });

    test('the box\'s theme reads as its family, one it does not know as unknown (1.12)', () {
      final event = BoxEvent.fromJson(_example('event/28-box.theme.json'));
      expect(event.data, const EventData.boxTheme(BoxThemeChanged(theme: BoxTheme.rosePine)));
      expect(BoxMeta.fromJson(_example('meta/box-1.12-with-theme.json')).theme, BoxTheme.nord);
      expect(
        BoxMeta.fromJson({..._example('meta/box-1.12-with-theme.json'), 'theme': 'solarized'}).theme,
        BoxTheme.unknown,
      );
    });

    test('a frame type it does not know reads as unknown', () {
      expect(ControlFrame.fromJson({'type': 'telepathy', 'level': 9}), const ControlFrame.unknown());
      expect(TerminalFrame.fromJson({'type': 'telepathy', 'level': 9}), const TerminalFrame.unknown());
    });

    test('a file category, a push state or a box language it does not know reads as unknown (1.9)', () {
      expect(
        FileStat.fromJson({..._example('file-stat/a-folder.json'), 'category': 'model3d'}).category,
        FileCategory.unknown,
      );
      final job = (_example('push-job/pushed.json')['job']! as Map<String, Object?>);
      expect(PushJob.fromJson({...job, 'state': 'queued'}).state, PushState.unknown);
      expect(
        BoxMeta.fromJson({..._example('meta/box-1.9-in-portuguese.json'), 'ui_language': 'es-ES'}).uiLanguage,
        UiLanguage.unknown,
      );
    });

    test('a capability it does not know is kept as text', () {
      final meta = BoxMeta.fromJson({
        ..._example('meta/box-with-sysop.json'),
        'capabilities': ['sysop', 'hologram.future'],
      });
      expect(meta.has('hologram.future'), isTrue);
      expect(meta.has('terminal'), isFalse);
    });
  });

  group('a message that breaks the contract is an error, naming the field', () {
    test('a known event without a required field', () {
      final json = _example('event/03-agent.status.json');
      final broken = {
        ...json,
        'data': {'agent_id': 't1', 'progress': 10},
      };
      expect(
        () => BoxEvent.fromJson(broken),
        throwsA(isA<CheckedFromJsonException>().having((e) => e.key, 'key', 'state')),
      );
    });

    test('an event without data', () {
      final json = _example('event/07-goal.started.json')..remove('data');
      expect(() => BoxEvent.fromJson(json), throwsFormatException);
    });

    test('a time that is not UTC', () {
      final json = {..._example('meta/box-with-sysop.json'), 'server_time': '2026-11-30T11:02:11-03:00'};
      expect(() => BoxMeta.fromJson(json), throwsA(isA<CheckedFromJsonException>()));
    });
  });

  group('Seq', () {
    test('reads and writes <epoch>:<n>', () {
      final seq = Seq.parse('e7:10452');
      expect((seq.epoch, seq.n), ('e7', 10452));
      expect(seq.toString(), 'e7:10452');
    });

    test('refuses what is not a seq', () {
      for (final text in ['10452', 'e7:', 'e7:-1', 'e7:01', 'E7:1', 'e7:1:2']) {
        expect(() => Seq.parse(text), throwsFormatException, reason: text);
      }
    });

    test('the next of a seq follows it; another epoch never does', () {
      final seq = Seq.parse('e7:10452');
      expect(seq.isFollowedBy(seq.next), isTrue);
      expect(seq.isFollowedBy(Seq.parse('e7:10454')), isFalse);
      expect(seq.isFollowedBy(Seq.parse('e8:10453')), isFalse);
    });

    test('orders inside an epoch and refuses to compare across epochs', () {
      expect(Seq.parse('e7:2').compareTo(Seq.parse('e7:10')), lessThan(0));
      expect(() => Seq.parse('e7:2').compareTo(Seq.parse('e8:2')), throwsArgumentError);
    });
  });

  test('a goal is live while queued, running or held', () {
    final goal = Snapshot.fromJson(_example('snapshot/the-design-box.json')).sysop!.goals.single;
    expect(goal.isLive, isTrue);
    expect(goal.copyWith(state: GoalState.done).isLive, isFalse);
  });

  test('the commands of 1.7 write the wire the box reads, omitting what is absent', () {
    expect(const CreateAgentRequest(kind: 'shell', cwd: '~/x').toJson(), {'kind': 'shell', 'cwd': '~/x'});
    expect(const CloseAgentRequest().toJson(), isEmpty);
    expect(const RespondDialogRequest(dialogId: 'dlg_1').toJson(), {'dialog_id': 'dlg_1'});
    expect(const UpdateSysopConfigRequest(autonomy: Autonomy.confirmRisky).toJson(), {'autonomy': 'confirm-risky'});
    final merge = MergeWorktreeResult.fromJson({
      'server_time': '2026-11-30T14:02:11Z',
      'seq': 'e7:10452',
      'ok': false,
      'merged': false,
      'conflict': true,
      'files': ['a.dart'],
      'message': null,
    });
    expect((merge.conflict, merge.message), (true, null));
    expect(merge.files, ['a.dart']);
    final heard = VoiceTranscriptResult.fromJson({
      'server_time': '2026-11-30T14:02:11Z',
      'seq': 'e7:10452',
      'ok': true,
      'text': 'hi',
      'confidence': 1,
      'risky_hint': false,
      'state': 'telepathy',
      'message': null,
    });
    expect((heard.confidence, heard.state), (1.0, VoiceTranscribeState.unknown));
  });

  test('the writes of 1.10 send confirm only where the box requires it', () {
    expect(const ForgetParkedRequest().toJson(), {'confirm': true});
    expect(const MergeAllRequest().toJson(), {'confirm': true});
    expect(RepoMainRequest.of(RepoMainAction.push).toJson(), {'action': 'push'});
    expect(RepoMainRequest.of(RepoMainAction.undoMerge).toJson(), {'action': 'undo_merge', 'confirm': true});
    expect(const CloseAgentRequest(park: true).toJson(), {'park': true});
    expect(() => CloseAgentRequest(park: true, dropPin: true), throwsA(isA<AssertionError>()));
  });

  test('a merge-all reason it does not know reads as unknown (1.10)', () {
    final json = _example('merge-all-result/two-merged-one-refused.json');
    final refused = (json['refused']! as List<Object?>).first! as Map<String, Object?>;
    final result = MergeAllResult.fromJson({
      ...json,
      'refused': [
        {...refused, 'reason': 'held_by_ci'},
      ],
    });
    expect(result.refused.single.reason, MergeAllReason.unknown);
  });

  test('the writes of 1.14 send confirm only where the box requires it', () {
    expect(const DeleteSysopNoteRequest().toJson(), {'confirm': true});
    expect(const CancelJobRequest().toJson(), {'confirm': true});
    expect(const RestartBoxRequest().toJson(), {'confirm': true});
    expect(const StackGcRequest().toJson(), {'confirm': true});
    expect(AutomationActionRequest.of(AutomationAction.pause).toJson(), {'action': 'pause'});
    expect(AutomationActionRequest.of(AutomationAction.cancel).toJson(), {'action': 'cancel', 'confirm': true});
    expect(PackageActionRequest.of(PackageAction.add).toJson(), {'action': 'add'});
    expect(PackageActionRequest.of(PackageAction.remove).toJson(), {'action': 'remove', 'confirm': true});
    expect(ModelActionRequest.of(ModelAction.makeDefault).toJson(), {'action': 'default'});
    expect(ModelActionRequest.of(ModelAction.remove).toJson(), {'action': 'remove', 'confirm': true});
    expect(ModelEngineRequest.of(ModelEngineAction.update).toJson(), {'action': 'update'});
    expect(ModelEngineRequest.of(ModelEngineAction.reset, backend: ModelEngineBackend.llamacpp).toJson(), {
      'action': 'reset',
      'backend': 'llamacpp',
      'confirm': true,
    });
  });

  test('1.14 enums it does not know read as unknown', () {
    final jobJson = _example('job/running.json');
    final job = jobJson['job']! as Map<String, Object?>;
    expect(AdminJob.fromJson({...job, 'state': 'paused'}).state, JobState.unknown);
    final stackJson = _example('stack-list/ready-with-untrusted.json');
    expect(StackList.fromJson({...stackJson, 'state': 'migrating'}).state, StackState.unknown);
    final metaJson = _example('meta/box-1.14-with-admin.json');
    final sysop = metaJson['sysop']! as Map<String, Object?>;
    expect(MetaSysop.fromJson({...sysop, 'summaries': 'digest'}).summaries, SummariesMode.unknown);
  });

  test('the app speaks the v1 major of the path', () {
    expect(apiBasePath, '/m/v${protocolVersion.split('.').first}');
  });
}
