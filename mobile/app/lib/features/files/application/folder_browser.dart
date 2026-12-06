import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:swarmbox_protocol/swarmbox_protocol.dart' show FileCategory, FileEntry, FileKind;

import '../../../core/connection/box_link.dart';
import '../domain/file_doc.dart';
import '../domain/folder.dart';
import 'file_viewer.dart';

/// A folder of the box (`GET /files/list`), as the browser shows it. Fails with a [FileFailure], worded by the screen;
/// the person pulls down to read it again.
final folderProvider = FutureProvider.autoDispose.family<Folder, String>((ref, path) async {
  final link = ref.watch(boxLinkProvider);
  if (link == null) throw const FileFailure(FileProblem.unreachable);
  return guardFileRead(() async {
    final list = await link.fileList(path);
    return Folder(
      path: list.path,
      items: [for (final e in list.entries) _item(e)],
      truncated: list.truncated,
      omitted: list.omitted,
      omittedAtLeast: list.omittedAtLeast,
    );
  });
}, retry: (_, _) => null);

/// Finds where a missing file's folder is now (the viewer's "Open its folder").
final folderFinderProvider = Provider<FolderFinder>(FolderFinder.new);

class FolderFinder {
  FolderFinder(this._ref);

  final Ref _ref;

  /// The nearest folder of [path] (a missing file's, `~/…` or `/…`, a `:12` or `#L12-L30` kept) that the box still
  /// lists: its own folder, else the one above, up to `~` or `/`. Null when none answers (the box out of reach).
  Future<String?> nearest(String path) async {
    final link = _ref.read(boxLinkProvider);
    if (link == null) return null;
    for (final dir in parentsOf(path)) {
      try {
        return (await link.fileList(dir)).path;
      } on Object {
        // Not there (or not readable): the one above.
      }
    }
    return null;
  }
}

/// The folders above [path], nearest first, ending at its root (`~` or `/`): `~/a/b.md` → `~/a`, `~`.
@visibleForTesting
List<String> parentsOf(String path) {
  var p = path.replaceFirst(RegExp(r'(#L\d+(-L?\d+)?|:\d+(:\d+)?)$', caseSensitive: false), '');
  while (p.length > 1 && p.endsWith('/')) {
    p = p.substring(0, p.length - 1);
  }
  final out = <String>[];
  while (true) {
    final cut = p.lastIndexOf('/');
    if (cut < 0) {
      if (p != '~') out.add('~');
      break;
    }
    p = cut == 0 ? '/' : p.substring(0, cut);
    out.add(p);
    if (p == '/' || p == '~') break;
  }
  return out;
}

FolderItem _item(FileEntry e) {
  final kind = _kindOf(e);
  return FolderItem(
    name: e.name,
    path: e.path,
    kind: kind,
    size: e.size,
    mtime: e.mtime,
    thumbnail: kind == FolderItemKind.image && !e.name.toLowerCase().endsWith('.svg') && e.size <= thumbnailMaxBytes,
  );
}

FolderItemKind _kindOf(FileEntry e) {
  if (e.kind == FileKind.dir) return FolderItemKind.folder;
  return switch (e.category) {
    FileCategory.image => FolderItemKind.image,
    FileCategory.markdown => FolderItemKind.markdown,
    FileCategory.json => FolderItemKind.json,
    FileCategory.code => isTableName(e.name, '') ? FolderItemKind.table : FolderItemKind.code,
    FileCategory.pdf || FileCategory.html => FolderItemKind.document,
    FileCategory.video || FileCategory.audio => FolderItemKind.media,
    _ => FolderItemKind.other,
  };
}

/// How the person likes to see folders: kept while the app runs, the same for every folder (as the Files app does).
@immutable
final class FolderView {
  const FolderView({this.layout = FolderLayout.list, this.sort = FolderSort.name, this.showHidden = false});

  final FolderLayout layout;
  final FolderSort sort;
  final bool showHidden;

  FolderView copyWith({FolderLayout? layout, FolderSort? sort, bool? showHidden}) =>
      FolderView(layout: layout ?? this.layout, sort: sort ?? this.sort, showHidden: showHidden ?? this.showHidden);
}

final folderViewProvider = NotifierProvider<FolderViewNotifier, FolderView>(FolderViewNotifier.new);

class FolderViewNotifier extends Notifier<FolderView> {
  @override
  FolderView build() => const FolderView();

  void toggleLayout() =>
      state = state.copyWith(layout: state.layout == FolderLayout.list ? FolderLayout.grid : FolderLayout.list);

  void showAs(FolderLayout layout) => state = state.copyWith(layout: layout);

  void sortBy(FolderSort sort) => state = state.copyWith(sort: sort);

  void toggleHidden() => state = state.copyWith(showHidden: !state.showHidden);
}
