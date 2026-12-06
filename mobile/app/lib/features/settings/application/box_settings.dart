import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:swarmbox_protocol/swarmbox_protocol.dart' as wire;

import '../../../core/connection/box_link.dart';
import '../../../core/connection/paired_link.dart';
import '../../admin/application/admin_provider.dart';
import '../../admin/domain/admin.dart';
import '../../sysop/application/commands.dart' show CommandFailure, CommandFailureKind, failureOf;
import '../domain/box_settings_info.dart';

/// Whether the linked box serves its settings (m-v1 1.12 `box.settings`) to this phone: not the Studio's read-only
/// view. False: Settings shows no This box section of its own.
final boxSettingsAvailableProvider = Provider<bool>((ref) {
  final link = ref.watch(boxLinkProvider);
  return link != null && link.kind != LinkKind.studio && link.capabilities.contains(BoxCapability.boxSettings);
});

/// The box's settings, read when Settings opens (`GET /box/settings`) and replaced by each change's answer; null
/// where the box does not serve them.
final boxSettingsProvider = AsyncNotifierProvider<BoxSettingsNotifier, BoxSettingsInfo?>(BoxSettingsNotifier.new);

class BoxSettingsNotifier extends AsyncNotifier<BoxSettingsInfo?> {
  @override
  Future<BoxSettingsInfo?> build() async {
    if (!ref.watch(boxSettingsAvailableProvider)) return null;
    final link = ref.watch(boxLinkProvider);
    if (link == null) return null;
    try {
      return boxSettingsInfoOf(await link.boxSettings());
    } on LinkRefusal catch (r) {
      throw CommandFailure(failureOf(r.code));
    }
  }

  /// Changes one setting on the box; the list shows the box's answer. Throws a [CommandFailure] the screen can say.
  Future<void> change({
    BoxLanguage? agentLanguage,
    BoxLanguage? uiLanguage,
    String? defaultAgent,
    NewSessionPlace? newSessions,
  }) async {
    final link = ref.read(boxLinkProvider) ?? (throw const CommandFailure(CommandFailureKind.unreachable));
    try {
      final after = await link.updateBoxSettings(
        wire.UpdateBoxSettingsRequest(
          agentLanguage: agentLanguage == null ? null : _wireLanguage(agentLanguage),
          uiLanguage: uiLanguage == null ? null : _wireLanguage(uiLanguage),
          defaultAgent: defaultAgent,
          worktreeMode: switch (newSessions) {
            null => null,
            NewSessionPlace.ask => wire.WorktreeMode.ask,
            NewSessionPlace.worktree => wire.WorktreeMode.newWorktree,
            NewSessionPlace.sameFolder => wire.WorktreeMode.sameFolder,
          },
        ),
      );
      state = AsyncData(boxSettingsInfoOf(after));
    } on LinkRefusal catch (r) {
      throw CommandFailure(failureOf(r.code));
    }
  }
}

/// The Studio of the paired box, for the escape hatch "More in the Web Studio": its web root, opened in the browser
/// view inside the app. Null in the demo, in the Studio's own view, and on a box whose administration the app has
/// natively (`box.admin`, m-v1 1.11).
final studioUrlProvider = Provider<String?>((ref) {
  final link = ref.watch(boxLinkProvider);
  if (link is! PairedLink || ref.watch(adminAccessProvider) == AdminAccess.allowed) return null;
  final b = link.base;
  return Uri(scheme: b.scheme, host: b.host, port: b.hasPort ? b.port : null, path: '/').toString();
});

/// The wire's settings as Settings shows them; a value this app does not know reads as null (not checked).
BoxSettingsInfo boxSettingsInfoOf(wire.BoxSettings s) => BoxSettingsInfo(
  agentLanguage: _language(s.agentLanguage),
  uiLanguage: _language(s.uiLanguage),
  defaultAgent: s.defaultAgent,
  agents: [for (final a in s.agents) BoxAgentChoice(id: a.id, name: a.name)],
  newSessions: switch (s.worktreeMode) {
    wire.WorktreeMode.ask => NewSessionPlace.ask,
    wire.WorktreeMode.newWorktree => NewSessionPlace.worktree,
    wire.WorktreeMode.sameFolder => NewSessionPlace.sameFolder,
    wire.WorktreeMode.unknown => null,
  },
  version: s.facts.version,
  commit: s.facts.commit,
  image: s.facts.image,
  voiceModel: s.facts.voiceModel,
  packages: s.facts.packages,
  localModels: s.facts.localModels,
  addons: s.facts.addons,
);

BoxLanguage? _language(wire.UiLanguage l) => switch (l) {
  wire.UiLanguage.auto => BoxLanguage.auto,
  wire.UiLanguage.enUs => BoxLanguage.english,
  wire.UiLanguage.ptBr => BoxLanguage.portuguese,
  wire.UiLanguage.unknown => null,
};

wire.UiLanguage _wireLanguage(BoxLanguage l) => switch (l) {
  BoxLanguage.auto => wire.UiLanguage.auto,
  BoxLanguage.english => wire.UiLanguage.enUs,
  BoxLanguage.portuguese => wire.UiLanguage.ptBr,
};
