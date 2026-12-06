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

  void sortBy(FolderSort sort) => state = state.copyWith(sort: sort);

  void toggleHidden() => state = state.copyWith(showHidden: !state.showHidden);
}
