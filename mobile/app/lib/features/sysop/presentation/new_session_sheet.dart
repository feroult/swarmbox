import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:swarmbox_ui/swarmbox_ui.dart';

import '../../../core/l10n/l10n.dart';
import '../../agents/application/sessions_provider.dart';
import '../../agents/domain/sessions.dart';
import '../application/sysop_home_provider.dart';
import 'command_words.dart';

/// Opens the New Session (+) bottom sheet: mirrors the Web Studio's `new-agent.js` flow (Kind: Claude/Codex/Agy/
/// OpenCode/Shell, Repository/Folder, Start-in subfolder & custom path, Workspace New worktree vs Same folder, optional
/// first task). A shell is one of the kinds, beside the agents: one button opens what is chosen.
Future<void> showNewSessionSheet(BuildContext context, {String? initialRepo, String initialKind = 'claude'}) =>
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: SbColors.of(context).surface,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(24))),
      builder: (_) => _NewSessionSheet(initialRepo: initialRepo, initialKind: initialKind),
    );

class _NewSessionSheet extends ConsumerStatefulWidget {
  const _NewSessionSheet({this.initialRepo, required this.initialKind});

  final String? initialRepo;
  final String initialKind;

  @override
  ConsumerState<_NewSessionSheet> createState() => _NewSessionSheetState();
}

class _NewSessionSheetState extends ConsumerState<_NewSessionSheet> {
  /// The kinds, each with its name: the agents' are product names, the shell's is a word of the app's language.
  static List<(String, String)> _kinds(AppLocalizations l10n) => [
    ('claude', 'Claude'),
    ('codex', 'Codex'),
    ('agy', 'Agy'),
    ('opencode', 'OpenCode'),
    ('shell', l10n.newSessionShell),
  ];

  late String _kind = widget.initialKind;
  String? _repoName;
  bool _homeSelected = false;
  bool _customSubfolder = false;
  bool _newWorktree = true;
  bool _submitting = false;
  String? _error;

  final _subfolder = TextEditingController();
  final _task = TextEditingController();

  @override
  void initState() {
    super.initState();
    _repoName = widget.initialRepo;
  }

  @override
  void dispose() {
    _subfolder.dispose();
    _task.dispose();
    super.dispose();
  }

  String _placeLabel(List<String> repoNames) {
    if (_homeSelected || repoNames.isEmpty) return '~';
    final repo = _repoName ?? repoNames.first;
    final sub = _customSubfolder ? _subfolder.text.trim() : '';
    return sub.isEmpty ? repo : '$repo/$sub';
  }

  String? _resolveCwd(List<SessionGroup> groups) {
    if (_homeSelected || groups.isEmpty) return '~';
    final name = _repoName ?? groups.first.name;
    final group = groups.where((g) => g.name == name).firstOrNull ?? groups.first;
    final sub = _customSubfolder ? _subfolder.text.trim() : '';
    if (sub.isEmpty) return group.path;
    if (sub.startsWith('/') || sub.startsWith('~')) return sub;
    final base = group.path.endsWith('/') ? group.path.substring(0, group.path.length - 1) : group.path;
    return '$base/$sub';
  }

  Future<void> _launch() async {
    if (_submitting) return;
    final sessions = ref.read(sessionsProvider);
    final groups = sessions?.groups ?? const <SessionGroup>[];
    final repoNames = <String>[for (final g in groups) g.name];
    final kind = _kind;
    final place = _placeLabel(repoNames);
    final cwd = _resolveCwd(groups);
    final task = _task.text.trim();
    final isGit = !_homeSelected && groups.isNotEmpty;
    final worktreeChoice = kind != 'shell' && isGit ? (_newWorktree ? 'new' : 'same') : null;

    setState(() {
      _submitting = true;
      _error = null;
    });
    try {
      final commands = ref.read(sysopCommandsProvider);
      final agentId = await commands.createAgent(kind: kind, cwd: cwd, worktreeChoice: worktreeChoice);
      if (kind != 'shell' && task.isNotEmpty) {
        await commands.send(agentId, input: false, text: task);
      }
      if (!mounted) return;
      final messenger = ScaffoldMessenger.of(context);
      final msg = context.l10n.newSessionRequested(kind, place);
      Navigator.of(context).pop();
      messenger
        ..hideCurrentSnackBar()
        ..showSnackBar(SnackBar(content: Text(msg), duration: const Duration(seconds: 2)));
    } on CommandFailure catch (f) {
      if (mounted) setState(() => _error = context.failureWords(f.kind));
    } finally {
      if (mounted) setState(() => _submitting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = SbColors.of(context);
    final l10n = context.l10n;
    final sessions = ref.watch(sessionsProvider);
    final repoNames = <String>[for (final g in sessions?.groups ?? const <SessionGroup>[]) g.name];
    final selectedRepo = _homeSelected || repoNames.isEmpty ? null : (_repoName ?? repoNames.first);
    final isShell = _kind == 'shell';
    final kinds = _kinds(l10n);
    final kindLabel = kinds.firstWhere((k) => k.$1 == _kind, orElse: () => kinds.first).$2;
    final place = _placeLabel(repoNames);
    final labelStyle = SbTheme.mono(fontSize: 10, color: c.textDim).copyWith(letterSpacing: 0.7);

    return SafeArea(
      key: const Key('new-session-sheet'),
      top: false,
      child: Padding(
        padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(16, 10, 16, 20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Center(
                child: Container(
                  width: 36,
                  height: 4,
                  margin: const EdgeInsets.only(bottom: 10),
                  decoration: BoxDecoration(
                    color: c.textDim.withValues(alpha: 0.35),
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
              ),
              Row(
                children: [
                  Expanded(
                    child: Text(
                      isShell ? l10n.newShellTitle : l10n.newSessionTitle,
                      style: SbTheme.sans(fontSize: 16, fontWeight: FontWeight.w700, color: c.text),
                    ),
                  ),
                  IconButton(
                    onPressed: () => Navigator.of(context).pop(),
                    icon: SbIcon('x', size: 16, color: c.textMuted),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              Text(l10n.newSessionKind.toUpperCase(), style: labelStyle),
              const SizedBox(height: 6),
              Row(
                children: [
                  for (final (i, (id, label)) in kinds.indexed) ...[
                    if (i > 0) const SizedBox(width: 6),
                    Expanded(
                      child: InkWell(
                        key: Key('kind-$id'),
                        borderRadius: BorderRadius.circular(12),
                        onTap: () => setState(() => _kind = id),
                        child: Container(
                          padding: const EdgeInsets.symmetric(vertical: 9),
                          decoration: BoxDecoration(
                            color: _kind == id ? c.accentBg : c.background,
                            borderRadius: BorderRadius.circular(12),
                            border: Border.all(color: _kind == id ? c.accent.withValues(alpha: 0.4) : c.separator),
                          ),
                          child: Column(
                            children: [
                              SbSprite(id, size: 16),
                              const SizedBox(height: 5),
                              Text(
                                label,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: SbTheme.sans(
                                  fontSize: 10.5,
                                  fontWeight: FontWeight.w600,
                                  color: _kind == id ? c.accent : c.textMuted,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ],
                ],
              ),
              const SizedBox(height: 14),
              Text(l10n.newSessionPlace.toUpperCase(), style: labelStyle),
              const SizedBox(height: 6),
              Wrap(
                spacing: 7,
                runSpacing: 7,
                children: [
                  for (final name in repoNames)
                    _ChoicePill(
                      label: name,
                      selected: selectedRepo == name,
                      onTap: () => setState(() {
                        _repoName = name;
                        _homeSelected = false;
                        _customSubfolder = false;
                      }),
                    ),
                  _ChoicePill(
                    label: l10n.newSessionHomeFolder,
                    selected: _homeSelected || repoNames.isEmpty,
                    onTap: () => setState(() {
                      _homeSelected = true;
                      _customSubfolder = false;
                    }),
                  ),
                ],
              ),
              if (selectedRepo != null) ...[
                const SizedBox(height: 14),
                Text(l10n.newSessionStartIn.toUpperCase(), style: labelStyle),
                const SizedBox(height: 6),
                Wrap(
                  spacing: 7,
                  runSpacing: 7,
                  children: [
                    _ChoicePill(
                      label: selectedRepo,
                      selected: !_customSubfolder,
                      onTap: () => setState(() => _customSubfolder = false),
                    ),
                    _ChoicePill(
                      label: l10n.newSessionOther,
                      selected: _customSubfolder,
                      onTap: () => setState(() => _customSubfolder = true),
                    ),
                  ],
                ),
                if (_customSubfolder) ...[
                  const SizedBox(height: 8),
                  TextField(
                    controller: _subfolder,
                    onChanged: (_) => setState(() {}),
                    style: SbTheme.mono(fontSize: 12.5, color: c.text),
                    decoration: InputDecoration(
                      isDense: true,
                      hintText: l10n.newSessionOtherHint,
                      hintStyle: SbTheme.mono(fontSize: 12.5, color: c.textDim),
                      filled: true,
                      fillColor: c.background,
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(11),
                        borderSide: BorderSide(color: c.separatorStrong),
                      ),
                    ),
                  ),
                ],
              ],
              if (!isShell && selectedRepo != null) ...[
                const SizedBox(height: 14),
                Text(l10n.newSessionWorkspace.toUpperCase(), style: labelStyle),
                const SizedBox(height: 6),
                Wrap(
                  spacing: 7,
                  children: [
                    _ChoicePill(
                      label: l10n.newSessionNewWorktree,
                      selected: _newWorktree,
                      onTap: () => setState(() => _newWorktree = true),
                    ),
                    _ChoicePill(
                      label: l10n.newSessionSameFolder,
                      selected: !_newWorktree,
                      onTap: () => setState(() => _newWorktree = false),
                    ),
                  ],
                ),
                const SizedBox(height: 14),
                Text(l10n.newSessionFirstTask.toUpperCase(), style: labelStyle),
                const SizedBox(height: 6),
                TextField(
                  controller: _task,
                  style: SbTheme.sans(fontSize: 13.5, color: c.text),
                  decoration: InputDecoration(
                    isDense: true,
                    hintText: l10n.newSessionFirstTaskHint,
                    hintStyle: SbTheme.sans(fontSize: 13.5, color: c.textDim),
                    filled: true,
                    fillColor: c.background,
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(11),
                      borderSide: BorderSide(color: c.separatorStrong),
                    ),
                  ),
                ),
              ],
              if (_error != null) ...[
                const SizedBox(height: 10),
                Text(_error!, style: SbTheme.mono(fontSize: 11.5, color: c.danger)),
              ],
              const SizedBox(height: 16),
              FilledButton(
                key: const Key('new-session-submit'),
                onPressed: _submitting ? null : _launch,
                style: FilledButton.styleFrom(
                  minimumSize: const Size.fromHeight(44),
                  backgroundColor: c.accentStrong,
                  foregroundColor: c.onAccentStrong,
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                ),
                child: Text(
                  isShell ? l10n.newSessionOpenShellInPlace(place) : l10n.newSessionStartInPlace(kindLabel, place),
                  style: SbTheme.sans(fontSize: 14, fontWeight: FontWeight.w600),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _ChoicePill extends StatelessWidget {
  const _ChoicePill({required this.label, required this.selected, required this.onTap});

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = SbColors.of(context);
    return InkWell(
      borderRadius: BorderRadius.circular(10),
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 7),
        decoration: BoxDecoration(
          color: selected ? c.accentBg : c.background,
          borderRadius: BorderRadius.circular(10),
          border: Border.all(color: selected ? c.accent.withValues(alpha: 0.4) : c.separator),
        ),
        child: Text(
          label,
          style: SbTheme.mono(
            fontSize: 11.5,
            fontWeight: selected ? FontWeight.w600 : FontWeight.w400,
            color: selected ? c.accent : c.textMuted,
          ),
        ),
      ),
    );
  }
}
