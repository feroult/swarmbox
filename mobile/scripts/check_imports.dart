// The dependency rules of 02-project-structure.md, checked on the imports of the code:
//
//   app ──► swarmbox_ui, swarmbox_terminal, swarmbox_client, swarmbox_protocol
//   swarmbox_terminal ──► swarmbox_ui
//   swarmbox_client, swarmbox_fake ──► swarmbox_protocol
//   swarmbox_protocol, swarmbox_ui ──► (no package of the workspace)
//   swarmbox_protocol, swarmbox_client, swarmbox_fake: pure Dart (no Flutter, no dart:ui)
//   app/lib/features/*/presentation ──► its feature's or another's application/ and domain/, presentation/ widgets,
//       core/l10n, core/platform (the adaptive dialogs and sheets), core/feedback (haptics), core/layout (breakpoints and
//       the adaptive frame), core/shortcuts (the hardware keyboard's keys and their list), router/routes.dart (the
//       paths) and swarmbox_ui; never
//       data/, the rest of core/, swarmbox_client, swarmbox_fake, swarmbox_protocol or dart:io
//   app/lib: dialogs and bottom sheets only through core/platform/adaptive.dart (no raw AlertDialog, showDialog,
//       showModalBottomSheet, showCupertinoDialog or showCupertinoModalPopup elsewhere), so each takes the platform's
//       idiom (mobile plan §0.5)
//
//   dart scripts/check_imports.dart [MOBILE_DIR]     (exit 1 and one line per broken rule)
import 'dart:io';

const _workspace = {
  'swarmbox_protocol',
  'swarmbox_client',
  'swarmbox_fake',
  'swarmbox_terminal',
  'swarmbox_ui',
  'swarmbox_testing',
};

/// What each package's lib/ may import from the workspace.
const _allowed = <String, Set<String>>{
  'swarmbox_protocol': {},
  'swarmbox_client': {'swarmbox_protocol'},
  'swarmbox_fake': {'swarmbox_protocol'},
  'swarmbox_terminal': {'swarmbox_ui'},
  'swarmbox_ui': {},
  'swarmbox_testing': _workspace,
};

const _pureDart = {'swarmbox_protocol', 'swarmbox_client', 'swarmbox_fake'};

final _import = RegExp(r'''^\s*(?:import|export)\s+['"]([^'"]+)['"]''', multiLine: true);

void main(List<String> args) {
  final root = Directory(args.isEmpty ? '.' : args.first).resolveSymbolicLinksSync();
  final problems = <String>[..._checkPackages(root), ..._checkPresentation(root), ..._checkAdaptive(root)];
  for (final p in problems) {
    stderr.writeln(p);
  }
  if (problems.isNotEmpty) {
    stderr.writeln('check_imports: ${problems.length} broken rule(s) of 02-project-structure.md');
    exit(1);
  }
  stdout.writeln('check_imports: the dependency rules hold');
}

Iterable<File> _dartFiles(String dir) {
  final d = Directory(dir);
  if (!d.existsSync()) return const [];
  return d
      .listSync(recursive: true)
      .whereType<File>()
      .where((f) => f.path.endsWith('.dart') && !f.path.contains('/generated/') && !f.path.endsWith('.g.dart'));
}

List<String> _imports(File f) => [for (final m in _import.allMatches(f.readAsStringSync())) m.group(1)!];

String _rel(String root, String path) => path.startsWith('$root/') ? path.substring(root.length + 1) : path;

Iterable<String> _checkPackages(String root) sync* {
  final packages = Directory('$root/packages');
  if (!packages.existsSync()) return;
  for (final dir in packages.listSync().whereType<Directory>()) {
    final name = dir.uri.pathSegments.where((s) => s.isNotEmpty).last;
    final allowed = _allowed[name];
    for (final file in _dartFiles('${dir.path}/lib')) {
      for (final uri in _imports(file)) {
        final where = _rel(root, file.path);
        if (uri.startsWith('package:')) {
          final pkg = uri.substring(8).split('/').first;
          if (_workspace.contains(pkg) && pkg != name && !(allowed ?? const {}).contains(pkg)) {
            yield '$where: $name may not import $pkg ($uri)';
          }
          if (_pureDart.contains(name) && (pkg == 'flutter' || pkg == 'material_ui' || pkg.startsWith('flutter_'))) {
            yield '$where: $name is pure Dart and may not import $uri';
          }
        } else if (uri == 'dart:ui' && _pureDart.contains(name)) {
          yield '$where: $name is pure Dart and may not import dart:ui';
        }
      }
    }
  }
}

Iterable<String> _checkPresentation(String root) sync* {
  final lib = '$root/app/lib';
  final features = Directory('$lib/features');
  if (!features.existsSync()) return;
  for (final file in _dartFiles(features.path).where((f) => f.path.contains('/presentation/'))) {
    final where = _rel(root, file.path);
    for (final uri in _imports(file)) {
      if (uri == 'dart:io' ||
          uri.startsWith('package:swarmbox_client/') ||
          uri.startsWith('package:swarmbox_fake/') ||
          uri.startsWith('package:swarmbox_protocol/')) {
        yield '$where: a screen may not import $uri (go through an application/ provider)';
        continue;
      }
      final String target;
      if (uri.startsWith('package:swarmbox/')) {
        target = uri.substring('package:swarmbox/'.length);
      } else if (!uri.contains(':')) {
        target = _rel(lib, File.fromUri(file.uri.resolve(uri)).absolute.path);
      } else {
        continue; // another package or dart: library: the rules above cover the ones that matter
      }
      final inFeature = RegExp(r'^features/[^/]+/(application|domain|presentation)/').hasMatch(target);
      // router/routes.dart is the paths only (no state, no router): a screen navigates by them.
      if (!inFeature &&
          !target.startsWith('core/l10n/') &&
          !target.startsWith('core/platform/') &&
          !target.startsWith('core/feedback/') &&
          !target.startsWith('core/layout/') &&
          !target.startsWith('core/shortcuts/') &&
          target != 'router/routes.dart') {
        yield '$where: a screen may import only application/, domain/, presentation/, core/l10n, core/platform, core/feedback, core/layout, core/shortcuts and router/routes.dart, not $target';
      }
    }
  }
}

/// The platform-agnostic dialog and sheet calls that core/platform/adaptive.dart wraps.
final _rawDialog = RegExp(
  r'\b(AlertDialog|showDialog|showModalBottomSheet|showCupertinoDialog|showCupertinoModalPopup)\b',
);
const _adaptive = 'app/lib/core/platform/adaptive.dart';

Iterable<String> _checkAdaptive(String root) sync* {
  for (final file in _dartFiles('$root/app/lib')) {
    final where = _rel(root, file.path);
    if (where == _adaptive) continue;
    final lines = file.readAsLinesSync();
    for (var i = 0; i < lines.length; i++) {
      final code = lines[i].replaceFirst(RegExp(r'//.*'), ''); // a comment may name them
      final m = _rawDialog.firstMatch(code);
      if (m != null) {
        yield '$where:${i + 1}: ${m.group(1)} outside $_adaptive (use showConfirm, showActionSheet or showSbSheet)';
      }
    }
  }
}
