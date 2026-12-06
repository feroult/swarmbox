import 'package:flutter/foundation.dart';

/// How the folder browser lays out a folder: rows, or tiles with thumbnails.
enum FolderLayout { list, grid }

/// How the folder browser orders a folder's entries; folders always come first.
enum FolderSort { name, date, size }

/// What an entry is, for its icon.
enum FolderItemKind { folder, image, markdown, code, table, json, document, media, other }

/// One entry of a folder as the browser shows it.
@immutable
final class FolderItem {
  const FolderItem({
    required this.name,
    required this.path,
    required this.kind,
    required this.size,
    required this.mtime,
    this.thumbnail = false,
  });

  final String name;

  /// Where it resolves to, as the box gave it (the home as `~`).
  final String path;
  final FolderItemKind kind;
  final int size;
  final DateTime mtime;

  /// A picture small enough to draw as its own thumbnail (its bytes through `/files/raw`).
  final bool thumbnail;

  bool get isFolder => kind == FolderItemKind.folder;

  /// A dot file (`.env`, `.github`), hidden unless the person shows them.
  bool get hidden => name.startsWith('.');
}

/// A folder as the box listed it: its first entries, and whether there are more.
@immutable
final class Folder {
  const Folder({
    required this.path,
    required this.items,
    this.truncated = false,
    this.omitted = 0,
    this.omittedAtLeast = false,
  });

  /// The folder, resolved (the home as `~`).
  final String path;
  final List<FolderItem> items;

  /// The folder holds more than [items]; [omitted] names were read but not listed, and when [omittedAtLeast] the box
  /// stopped reading before the end.
  final bool truncated;
  final int omitted;
  final bool omittedAtLeast;
}

/// The biggest picture drawn as its own thumbnail: a larger one shows its icon (the phone would download megabytes to
/// draw a few dozen pixels).
const thumbnailMaxBytes = 1024 * 1024;

/// [items] as the browser shows them: dot files left out unless [showHidden], folders first, then by [sort] (names in
/// the order a person counts, `2` before `10`, case ignored; dates newest first; sizes largest first, folders by name).
List<FolderItem> arrangeFolder(List<FolderItem> items, {required FolderSort sort, required bool showHidden}) {
  final shown = [
    for (final i in items)
      if (showHidden || !i.hidden) i,
  ];
  return shown..sort((a, b) {
    if (a.isFolder != b.isFolder) return a.isFolder ? -1 : 1;
    if (sort == FolderSort.date) {
      final byDate = b.mtime.compareTo(a.mtime);
      if (byDate != 0) return byDate;
    }
    if (sort == FolderSort.size && !a.isFolder) {
      final bySize = b.size.compareTo(a.size);
      if (bySize != 0) return bySize;
    }
    return compareNatural(a.name, b.name);
  });
}

/// The entries of [items] whose name holds [query] (case ignored, spaces at its ends dropped); all of them when the
/// query is blank.
List<FolderItem> filterFolder(List<FolderItem> items, String query) {
  final q = query.trim().toLowerCase();
  if (q.isEmpty) return items;
  return [
    for (final i in items)
      if (i.name.toLowerCase().contains(q)) i,
  ];
}

/// Names compared as a person counts: runs of digits by their value, everything else case ignored.
int compareNatural(String a, String b) {
  final digits = RegExp(r'\d+|\D+');
  final pa = digits.allMatches(a.toLowerCase()).map((m) => m[0]!).toList();
  final pb = digits.allMatches(b.toLowerCase()).map((m) => m[0]!).toList();
  for (var i = 0; i < pa.length && i < pb.length; i++) {
    final na = int.tryParse(pa[i]);
    final nb = int.tryParse(pb[i]);
    final c = na != null && nb != null ? na.compareTo(nb) : pa[i].compareTo(pb[i]);
    if (c != 0) return c;
  }
  final byLength = pa.length.compareTo(pb.length);
  return byLength != 0 ? byLength : a.compareTo(b);
}

/// One step of a folder's breadcrumbs: its label and the folder it opens.
typedef FolderCrumb = ({String label, String path});

/// The breadcrumbs of [path], from the root the box shares it under: `~/shop-api/src` gives `~`, `shop-api`, `src`;
/// `/tmp/shots` gives `/tmp`, `shots`; any other absolute path starts at `/`.
List<FolderCrumb> folderCrumbs(String path) {
  var p = path.trim();
  while (p.length > 1 && p.endsWith('/')) {
    p = p.substring(0, p.length - 1);
  }
  final String root;
  if (p == '~' || p.startsWith('~/')) {
    root = '~';
  } else if (p == '/tmp' || p.startsWith('/tmp/')) {
    root = '/tmp';
  } else if (p.startsWith('/')) {
    root = '/';
  } else {
    root = '';
  }
  final crumbs = <FolderCrumb>[if (root.isNotEmpty) (label: root, path: root)];
  var at = root;
  final rest = root.isEmpty ? p : p.substring(root.length);
  for (final seg in rest.split('/')) {
    if (seg.isEmpty) continue;
    at = at.isEmpty ? seg : (at.endsWith('/') ? '$at$seg' : '$at/$seg');
    crumbs.add((label: seg, path: at));
  }
  return crumbs;
}

/// Whether [path] is [folder] itself or inside it.
bool isWithin(String path, String folder) =>
    path == folder || path.startsWith(folder.endsWith('/') ? folder : '$folder/');
