import 'package:material_ui/material_ui.dart';
import 'package:swarmbox_ui/swarmbox_ui.dart';

import '../../../core/l10n/l10n.dart';
import '../domain/file_doc.dart';

/// While the file loads: the shape of lines of text, still (no shimmer: the reduced-motion setting and the tests'
/// settling both prefer it).
class FileSkeleton extends StatelessWidget {
  const FileSkeleton({super.key});

  static const _widths = [0.62, 0.94, 0.88, 0.97, 0.4, 0.0, 0.91, 0.84, 0.95, 0.7, 0.0, 0.55, 0.93, 0.8];

  @override
  Widget build(BuildContext context) {
    final c = SbColors.of(context);
    return Semantics(
      label: context.l10n.viewerLoading,
      child: ListView(
        key: const Key('viewer-skeleton'),
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.fromLTRB(20, 20, 20, 32),
        children: [
          for (final (i, w) in _widths.indexed)
            Padding(
              padding: EdgeInsets.only(bottom: w == 0 ? 18 : 10),
              child: w == 0
                  ? const SizedBox.shrink()
                  : FractionallySizedBox(
                      alignment: Alignment.centerLeft,
                      widthFactor: w,
                      child: Container(
                        height: i == 0 ? 22 : 12,
                        decoration: BoxDecoration(color: c.surfaceRaised, borderRadius: BorderRadius.circular(6)),
                      ),
                    ),
            ),
        ],
      ),
    );
  }
}

/// Why the file could not be shown, worded, and what to do: pull down (it sits in a scroll view) or Try again.
class FileProblemView extends StatelessWidget {
  const FileProblemView({super.key, required this.problem, required this.onRetry});

  final FileProblem problem;
  final VoidCallback onRetry;

  IconData get _icon => switch (problem) {
    FileProblem.notFound => Icons.search_off_rounded,
    FileProblem.outsideRoot || FileProblem.restricted => Icons.lock_outline_rounded,
    FileProblem.tooLarge => Icons.sd_card_alert_outlined,
    FileProblem.folder => Icons.folder_outlined,
    FileProblem.notText => Icons.insert_drive_file_outlined,
    FileProblem.unsupported => Icons.system_update_alt_rounded,
    FileProblem.unreachable => Icons.cloud_off_rounded,
    FileProblem.other => Icons.error_outline_rounded,
  };

  bool get _canRetry => switch (problem) {
    FileProblem.unreachable || FileProblem.other => true,
    _ => false,
  };

  @override
  Widget build(BuildContext context) {
    final c = SbColors.of(context);
    final l10n = context.l10n;
    return LayoutBuilder(
      builder: (context, box) => ListView(
        key: Key('viewer-problem-${problem.name}'),
        physics: const AlwaysScrollableScrollPhysics(),
        children: [
          ConstrainedBox(
            constraints: BoxConstraints(minHeight: box.maxHeight * 0.8),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 32, vertical: 24),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(_icon, size: 40, color: c.textDim),
                  const SizedBox(height: 16),
                  Text(
                    l10n.viewerProblem(problem.name),
                    textAlign: TextAlign.center,
                    style: SbTheme.sans(fontSize: 17, height: 24 / 17, fontWeight: FontWeight.w600, color: c.text),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    l10n.viewerProblemHint(problem.name),
                    textAlign: TextAlign.center,
                    style: SbTheme.sans(fontSize: 14, height: 20 / 14, color: c.textMuted),
                  ),
                  if (_canRetry) ...[
                    const SizedBox(height: 20),
                    FilledButton.tonal(
                      key: const Key('viewer-retry'),
                      style: FilledButton.styleFrom(minimumSize: const Size(0, 48)),
                      onPressed: onRetry,
                      child: Text(l10n.viewerRetry),
                    ),
                  ],
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Said briefly at the foot of the screen (the system's snackbar).
void sayBriefly(BuildContext context, String text) => ScaffoldMessenger.maybeOf(context)
  ?..hideCurrentSnackBar()
  ..showSnackBar(SnackBar(content: Text(text), duration: const Duration(seconds: 2)));

/// Whether [context] should take the iOS idioms (the theme's platform is iOS or macOS).
bool looksCupertino(BuildContext context) => switch (Theme.of(context).platform) {
  TargetPlatform.iOS || TargetPlatform.macOS => true,
  _ => false,
};

/// The platform's share icon: the square with an arrow on iOS, the three dots joined on Android.
IconData shareIcon(BuildContext context) => looksCupertino(context) ? Icons.ios_share_rounded : Icons.share_rounded;
