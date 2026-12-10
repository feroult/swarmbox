import 'package:cupertino_ui/cupertino_ui.dart';
import 'package:material_ui/material_ui.dart';
import 'package:swarmbox_ui/swarmbox_ui.dart';

import '../../../../core/l10n/l10n.dart';
import '../../../../core/platform/adaptive.dart';
import '../../../agents/domain/sessions.dart';

/// What the New session form holds while it is open, shared by the form and the lists it pushes: the kind, the place
/// (a folder that is there, or a new one the box makes when the session starts, with git init or not), the worktree
/// switch, and whether the person chose each (a choice made is not replaced by a default read later).
class NewSessionDraft extends ChangeNotifier {
  NewSessionDraft({required this.kind, required this.cwd, required this.worktree});

  String kind;
  String cwd;
  bool worktree;
  bool kindChosen = false;
  bool placeChosen = false;
  bool worktreeChosen = false;

  /// [cwd] does not exist yet: the box makes it when the session starts (1.18, `new_folder`).
  bool newFolder = false;

  /// For a new folder: run git init in it.
  bool gitInit = true;

  /// Sending the request to the box.
  bool submitting = false;

  /// The box's refusal, in words, under the form.
  String? error;

  void chooseKind(String value) {
    kind = value;
    kindChosen = true;
    error = null;
    notifyListeners();
  }

  void choosePlace(String value) {
    cwd = value;
    newFolder = false;
    placeChosen = true;
    error = null;
    notifyListeners();
  }

  /// A new folder at [path], made when the session starts.
  void chooseNewFolder(String path) {
    cwd = path;
    newFolder = true;
    placeChosen = true;
    error = null;
    notifyListeners();
  }

  void chooseGitInit({required bool on}) {
    gitInit = on;
    error = null;
    notifyListeners();
  }

  void chooseWorktree({required bool on}) {
    worktree = on;
    worktreeChosen = true;
    error = null;
    notifyListeners();
  }

  void update(void Function() change) {
    change();
    notifyListeners();
  }
}

/// The product name of an agent kind ([boxName] for one this app does not know), or the word for a shell.
String newSessionKindName(AppLocalizations l10n, String kind, {String? boxName}) => switch (kind) {
  'claude' => 'Claude',
  'codex' => 'Codex',
  'agy' => 'Agy',
  'opencode' => 'OpenCode',
  'shell' => l10n.newSessionShell,
  _ => boxName ?? kind,
};

/// The group (repository or folder) [cwd] is in, the nearest one; null when it is in none.
SessionGroup? groupOf(String cwd, List<SessionGroup> groups) {
  SessionGroup? best;
  for (final g in groups) {
    final root = _trim(g.path);
    if ((cwd == root || cwd.startsWith('$root/')) && (best == null || root.length > _trim(best.path).length)) best = g;
  }
  return best;
}

/// [cwd] as the form says it: a repository by its name, a part of one as `repo/part`, else its last folder (`~` for the
/// home folder).
String placeName(String cwd, List<SessionGroup> groups) {
  final g = groupOf(cwd, groups);
  if (g != null) {
    final root = _trim(g.path);
    return cwd == root ? g.name : '${g.name}${cwd.substring(root.length)}';
  }
  final p = _trim(cwd);
  if (p == '~' || p == '/') return p;
  return p.substring(p.lastIndexOf('/') + 1);
}

String _trim(String p) => p.length > 1 && p.endsWith('/') ? p.substring(0, p.length - 1) : p;

/// A page of the sheet's own navigation, pushed in the platform's way (the iOS slide with its edge swipe back, or
/// Android's).
/// [name] names the route, for a page that pops back to it.
Route<T> newSessionRoute<T>(BuildContext context, WidgetBuilder builder, {String? name}) {
  // Each page is opaque in the sheet's colour, so a page sliding over another hides it, as on the platform.
  Widget page(BuildContext context) => ColoredBox(color: SbColors.of(context).surface, child: builder(context));
  final settings = RouteSettings(name: name);
  return isCupertino(context)
      ? CupertinoPageRoute<T>(builder: page, settings: settings)
      : MaterialPageRoute<T>(builder: page, settings: settings);
}

/// The top of a page of the sheet: [title] in the middle, Cancel (iOS) or a close button (Android) on the first page,
/// a back button on the pushed ones.
class NewSessionBar extends StatelessWidget {
  const NewSessionBar({super.key, required this.title, this.onClose});

  final String title;

  /// The first page's dismiss; the pushed pages go back instead.
  final VoidCallback? onClose;

  @override
  Widget build(BuildContext context) {
    final c = SbColors.of(context);
    final ios = isCupertino(context);
    final material = MaterialLocalizations.of(context);
    final Widget leading;
    if (onClose != null) {
      leading = ios
          ? TextButton(
              key: const Key('new-session-cancel'),
              onPressed: onClose,
              style: TextButton.styleFrom(foregroundColor: c.accent, minimumSize: const Size(48, 48)),
              child: Text(context.l10n.cancel, style: SbTheme.sans(fontSize: 16)),
            )
          : IconButton(
              key: const Key('new-session-cancel'),
              tooltip: material.closeButtonTooltip,
              onPressed: onClose,
              icon: SbIcon('x', size: 18, color: c.textMuted),
            );
    } else {
      leading = IconButton(
        key: const Key('new-session-back'),
        tooltip: material.backButtonTooltip,
        onPressed: () => Navigator.of(context).maybePop(),
        icon: SbIcon('back', size: 20, color: c.accent),
      );
    }
    return SizedBox(
      height: 52,
      child: NavigationToolbar(
        leading: Padding(padding: const EdgeInsets.only(left: 4), child: leading),
        middle: Semantics(
          header: true,
          child: Text(
            title,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: SbTheme.sans(fontSize: 17, height: 22 / 17, fontWeight: FontWeight.w600, color: c.text),
          ),
        ),
        // A balancing space, so the title sits in the middle of the sheet.
        trailing: const SizedBox(width: 64),
        middleSpacing: 8,
      ),
    );
  }
}

/// A row's check, when it is the one chosen (an empty space of the same size otherwise, so labels line up).
class NewSessionCheck extends StatelessWidget {
  const NewSessionCheck({super.key, required this.on});

  final bool on;

  @override
  Widget build(BuildContext context) => on
      ? Icon(Icons.check_rounded, size: 22, color: SbColors.of(context).accent)
      : const SizedBox.square(dimension: 22);
}
