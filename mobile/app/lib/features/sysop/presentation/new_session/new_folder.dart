import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:swarmbox_ui/swarmbox_ui.dart';

import '../../../../core/feedback/haptics.dart';
import '../../../../core/l10n/l10n.dart';
import '../../../agents/application/sessions_provider.dart';
import '../../../agents/domain/sessions.dart';
import '../../../common/presentation/set_list.dart';
import '../../../files/application/folder_browser.dart';
import 'draft.dart';
import 'folder_pick.dart';

/// The route name of the New folder page, so the parent pick pushed from it comes back to it.
const newFolderRouteName = 'new-session-new-folder';

/// New session › Where › New folder…, pushed: the new folder's name (the keyboard up at once) and where it goes (In ›,
/// which browses the box's folders), with what is wrong with the name said under it as it is typed: not a name, or a
/// folder already there (with Use that folder). Nothing is made here: the box makes it when the session starts, so
/// Cancel leaves nothing behind.
class NewSessionNewFolder extends ConsumerStatefulWidget {
  const NewSessionNewFolder({super.key, required this.draft});

  final NewSessionDraft draft;

  @override
  ConsumerState<NewSessionNewFolder> createState() => _NewSessionNewFolderState();
}

class _NewSessionNewFolderState extends ConsumerState<NewSessionNewFolder> {
  final _name = TextEditingController();
  late String _parent;

  @override
  void initState() {
    super.initState();
    final d = widget.draft;
    // Edited again: its parent and name as they were; else where the box's repositories mostly are.
    if (d.newFolder) {
      final cut = d.cwd.lastIndexOf('/');
      _parent = cut <= 0 ? '/' : d.cwd.substring(0, cut);
      _name.text = d.cwd.substring(cut + 1);
    } else {
      _parent = newFolderParent([for (final g in ref.read(sessionsProvider)?.groups ?? const <SessionGroup>[]) g.path]);
    }
    _name.addListener(() => setState(() {}));
  }

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  String get _path => joinFolder(_parent, _name.text.trim());

  void _use(String cwd, {required bool isNew}) {
    ref.read(hapticsProvider).selection();
    if (isNew) {
      widget.draft.chooseNewFolder(cwd);
    } else {
      widget.draft.choosePlace(cwd);
    }
    Navigator.of(context).popUntil((r) => r.isFirst);
  }

  void _pickParent() {
    final l10n = context.l10n;
    Navigator.of(context).push(
      newSessionRoute<void>(
        context,
        (_) => NewSessionFolderPick(
          path: _parent,
          useLabel: l10n.newSessionNewFolderPutHere,
          onPick: (p) {
            setState(() => _parent = p);
            Navigator.of(context).popUntil((r) => r.settings.name == newFolderRouteName);
          },
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final c = SbColors.of(context);
    final l10n = context.l10n;
    final name = _name.text.trim();
    final problem = newFolderNameProblem(name);
    // A folder already there, by the parent's listing (the box refuses it too, if it appears meanwhile).
    final listing = ref.watch(folderProvider(_parent)).value;
    final there = problem == null && name.isNotEmpty && !name.contains('/') && listing != null
        ? listing.items.where((i) => i.name == name).firstOrNull
        : null;
    final ok = name.isNotEmpty && problem == null && there == null;
    final foot = switch ((problem, there)) {
      (NewFolderProblem.onlyName, _) => l10n.newSessionNewFolderOnlyName,
      (NewFolderProblem.notAName, _) => l10n.newSessionNewFolderNotAName,
      (_, final t?) => l10n.newSessionNewFolderThere(t.path),
      _ => name.isEmpty ? l10n.newSessionNewFolderFoot : l10n.newSessionNewFolderWillMake(_path),
    };
    final bad = problem != null || there != null;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        NewSessionBar(title: l10n.newSessionNewFolderTitle),
        Expanded(
          child: ListView(
            key: const Key('new-session-new-folder-page'),
            padding: const EdgeInsets.only(top: 8, bottom: 16),
            children: [
              SetGroup(
                children: [
                  TextField(
                    key: const Key('new-session-new-folder-name'),
                    controller: _name,
                    autofocus: true,
                    autocorrect: false,
                    enableSuggestions: false,
                    textCapitalization: TextCapitalization.none,
                    textInputAction: TextInputAction.done,
                    inputFormatters: [LengthLimitingTextInputFormatter(255)],
                    onSubmitted: (_) {
                      if (ok) _use(_path, isNew: true);
                    },
                    style: SbTheme.mono(fontSize: 16, height: 22 / 16, color: c.text),
                    decoration: InputDecoration(
                      labelText: l10n.newSessionNewFolderName,
                      hintText: l10n.newSessionNewFolderHint,
                      hintStyle: SbTheme.mono(fontSize: 16, height: 22 / 16, color: c.textDim),
                      border: InputBorder.none,
                      focusedBorder: InputBorder.none,
                      enabledBorder: InputBorder.none,
                      filled: false,
                      contentPadding: const EdgeInsets.fromLTRB(14, 10, 14, 10),
                    ),
                  ),
                  SetRow(
                    key: const Key('new-session-new-folder-in'),
                    leading: Icon(Icons.folder_outlined, size: 22, color: c.textMuted),
                    label: l10n.newSessionNewFolderIn,
                    value: _parent,
                    onTap: _pickParent,
                  ),
                ],
              ),
              Semantics(
                liveRegion: bad,
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(30, 8, 30, 0),
                  child: Text(
                    foot,
                    key: const Key('new-session-new-folder-foot'),
                    style: SbTheme.mono(fontSize: 11, height: 16 / 11, color: bad ? c.danger : c.textDim),
                  ),
                ),
              ),
              if (there != null && there.isFolder)
                Padding(
                  padding: const EdgeInsets.fromLTRB(18, 4, 18, 0),
                  child: Align(
                    alignment: AlignmentDirectional.centerStart,
                    child: TextButton(
                      key: const Key('new-session-new-folder-use-there'),
                      onPressed: () => _use(there.path, isNew: false),
                      style: TextButton.styleFrom(foregroundColor: c.accent, minimumSize: const Size(48, 44)),
                      child: Text(l10n.newSessionNewFolderUseThere, style: SbTheme.sans(fontSize: 15)),
                    ),
                  ),
                ),
            ],
          ),
        ),
        SafeArea(
          top: false,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
            child: FilledButton(
              key: const Key('new-session-new-folder-use'),
              onPressed: ok ? () => _use(_path, isNew: true) : null,
              style: FilledButton.styleFrom(
                minimumSize: const Size.fromHeight(50),
                backgroundColor: c.accentStrong,
                foregroundColor: c.onAccentStrong,
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
              ),
              child: Text(l10n.newSessionNewFolderUse, style: SbTheme.sans(fontSize: 15, fontWeight: FontWeight.w600)),
            ),
          ),
        ),
      ],
    );
  }
}

/// What is wrong with a new folder's name: a path where a name goes, or `.`/`..` (a name with `/` inside is a folder
/// within a new folder, which the box makes too).
enum NewFolderProblem { onlyName, notAName }

NewFolderProblem? newFolderNameProblem(String name) {
  if (name.startsWith('/') || name.startsWith('~')) return NewFolderProblem.onlyName;
  if (name.split('/').any((s) => s == '.' || s == '..') || name.endsWith('/')) return NewFolderProblem.notAName;
  return null;
}

/// [name] in [parent], as the box writes paths (`~/projects/app`).
String joinFolder(String parent, String name) {
  final p = parent.endsWith('/') && parent.length > 1 ? parent.substring(0, parent.length - 1) : parent;
  return p == '/' ? '/$name' : '$p/$name';
}

/// Where a new folder goes by default: the folder that holds the most of the box's repositories (`~/projects`), else
/// the home folder. [repos]: the repositories' paths.
String newFolderParent(Iterable<String> repos) {
  final counts = <String, int>{};
  for (final path in repos) {
    final cut = path.lastIndexOf('/');
    if (cut <= 0) continue;
    final parent = path.substring(0, cut);
    counts[parent] = (counts[parent] ?? 0) + 1;
  }
  var best = '~';
  var most = 1;
  for (final MapEntry(key: p, value: n) in counts.entries) {
    if (n > most) {
      best = p;
      most = n;
    }
  }
  return best;
}
