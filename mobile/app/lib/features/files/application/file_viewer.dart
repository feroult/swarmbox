import 'dart:typed_data';

import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:swarmbox_protocol/swarmbox_protocol.dart';

import '../../../core/connection/box_link.dart';
import '../../common/application/link_actions.dart';
import '../domain/file_doc.dart';

/// What the viewer was asked to show: a path as the person tapped it (`~/…`, `/tmp/…`, with a `:12` or `#L12-L30`),
/// relative to [cwd] when it is relative, and how much text to read ([max] bytes; the box's 256 KiB when null).
typedef FileRequest = ({String path, String? cwd, int? max});

/// The most text the viewer asks for when the person wants more of a truncated file (the box's own ceiling).
const fileReadMore = 2 * 1024 * 1024;

/// The file of [FileRequest], read as its renderer needs it: its stat, then its text or its bytes. Fails with a
/// [FileFailure], worded by the screen.
final fileDocProvider = FutureProvider.autoDispose.family<FileDoc, FileRequest>((ref, req) async {
  final link = ref.watch(boxLinkProvider);
  if (link == null) throw const FileFailure(FileProblem.unreachable);
  return guardFileRead(() async {
    final stat = await link.fileStat(req.path, cwd: req.cwd);
    if (stat.kind == FileKind.dir) throw const FileFailure(FileProblem.folder);
    final kind = _viewKind(stat);
    final base = FileDoc(
      path: stat.path,
      name: stat.name,
      dir: stat.dir,
      kind: kind,
      other: _otherKind(stat.category),
      mime: stat.mime,
      size: stat.size,
      mtime: stat.mtime,
      language: languageForName(stat.name),
      line: stat.line,
      endLine: stat.endLine,
    );
    switch (kind) {
      case FileViewKind.image:
        final raw = await link.fileRaw(stat.path);
        return _with(base, bytes: raw.bytes);
      case FileViewKind.other:
        return base;
      case FileViewKind.markdown || FileViewKind.code || FileViewKind.table || FileViewKind.json || FileViewKind.html:
        final text = await link.fileRead(stat.path, max: req.max);
        return _with(base, text: text.text, truncated: text.truncated);
    }
  });
}, retry: _noRetry);

/// The box's refusals are answers, not hiccups: the person pulls down to read again.
Duration? _noRetry(int count, Object error) => null;

/// A file's bytes (an image in a Markdown page, a sibling picture), kept while something shows them.
final fileBytesProvider = FutureProvider.autoDispose.family<Uint8List, String>((ref, path) async {
  final link = ref.watch(boxLinkProvider);
  if (link == null) throw const FileFailure(FileProblem.unreachable);
  return guardFileRead(() async => (await link.fileRaw(path)).bytes);
}, retry: _noRetry);

/// The pictures of [dir] in the box's order (folders first, then by name), to swipe between: their paths. Empty when
/// the folder cannot be listed.
final imageSiblingsProvider = FutureProvider.autoDispose.family<List<String>, String>((ref, dir) async {
  final link = ref.watch(boxLinkProvider);
  if (link == null) return const [];
  try {
    final list = await link.fileList(dir);
    return [
      for (final e in list.entries)
        if (e.kind == FileKind.file && e.category == FileCategory.image && !_isSvg(e.name)) e.path,
    ];
  } on Object {
    return const [];
  }
});

/// Shares files of the box through the system's share sheet: the file itself, so the sheet offers Open in…, AirDrop,
/// Save to Files.
final fileSharerProvider = Provider<FileSharer>(FileSharer.new);

class FileSharer {
  FileSharer(this._ref);

  final Ref _ref;

  /// Downloads [path] (`/files/raw`) and offers it, named [name]; [origin] anchors the sheet on a tablet. Fails with a
  /// [FileFailure] (too large, gone…).
  Future<void> share(String path, String name, {Rect? origin}) async {
    final link = _ref.read(boxLinkProvider);
    if (link == null) throw const FileFailure(FileProblem.unreachable);
    final raw = await guardFileRead(() => link.fileRaw(path));
    await _ref.read(linkActionsProvider).shareFile(raw.bytes, name: name, mime: raw.mime, origin: origin);
  }
}

/// Runs a read of the box's files, its failures turned into a [FileFailure].
Future<T> guardFileRead<T>(Future<T> Function() read) async {
  try {
    return await read();
  } on FileFailure {
    rethrow;
  } on LinkRefusal catch (r) {
    throw FileFailure.fromCode(r.code, r.message);
  } on Object catch (e) {
    throw FileFailure(FileProblem.unreachable, '$e');
  }
}

bool _isSvg(String name) => name.toLowerCase().endsWith('.svg');

FileViewKind _viewKind(FileStat s) => switch (s.category) {
  FileCategory.markdown => FileViewKind.markdown,
  FileCategory.json => FileViewKind.json,
  // An SVG is text the phone cannot draw as a picture: its source, highlighted.
  FileCategory.image => _isSvg(s.name) ? FileViewKind.code : FileViewKind.image,
  FileCategory.code => isTableName(s.name, s.mime) ? FileViewKind.table : FileViewKind.code,
  FileCategory.html => FileViewKind.html,
  FileCategory.pdf || FileCategory.video || FileCategory.audio => FileViewKind.other,
  // Text the box has no category for (`.txt`, `.log`, `.env.example`) is still text.
  FileCategory.binary ||
  FileCategory.unknown ||
  FileCategory.dir => s.mime.startsWith('text/') ? FileViewKind.code : FileViewKind.other,
};

OtherKind _otherKind(FileCategory c) => switch (c) {
  FileCategory.pdf => OtherKind.pdf,
  FileCategory.video => OtherKind.video,
  FileCategory.audio => OtherKind.audio,
  FileCategory.html => OtherKind.html,
  _ => OtherKind.binary,
};

FileDoc _with(FileDoc d, {String? text, bool truncated = false, Uint8List? bytes}) => FileDoc(
  path: d.path,
  name: d.name,
  dir: d.dir,
  kind: d.kind,
  other: d.other,
  mime: d.mime,
  size: d.size,
  mtime: d.mtime,
  language: d.language,
  line: d.line,
  endLine: d.endLine,
  text: text,
  truncated: truncated,
  bytes: bytes,
);

/// What a picture's Info says of its file: its size in bytes and when it last changed.
typedef FileFacts = ({int size, DateTime mtime});

/// [path]'s [FileFacts] (its `/files/stat`), null when the box cannot say.
final fileFactsProvider = FutureProvider.autoDispose.family<FileFacts?, String>((ref, path) async {
  final link = ref.watch(boxLinkProvider);
  if (link == null) return null;
  try {
    final stat = await link.fileStat(path);
    return (size: stat.size, mtime: stat.mtime);
  } on Object {
    return null;
  }
}, retry: _noRetry);
