import 'package:material_ui/material_ui.dart';
import 'package:swarmbox_ui/swarmbox_ui.dart';

import '../../../core/l10n/l10n.dart';
import '../domain/file_doc.dart';
import 'file_states.dart';

/// A file the phone does not draw itself (PDF, video, audio, a web page, binary): what it is and how big, and the
/// primary action Open in… (the system's share sheet over the downloaded file, so another app opens it; never a raw
/// address behind the box's sign-in).
class OtherFileView extends StatelessWidget {
  const OtherFileView({super.key, required this.doc, required this.onOpenIn});

  final FileDoc doc;
  final void Function(BuildContext anchor) onOpenIn;

  IconData get _icon => switch (doc.other) {
    OtherKind.pdf => Icons.picture_as_pdf_outlined,
    OtherKind.video => Icons.movie_outlined,
    OtherKind.audio => Icons.audiotrack_outlined,
    OtherKind.html => Icons.language_rounded,
    OtherKind.binary => Icons.insert_drive_file_outlined,
  };

  @override
  Widget build(BuildContext context) {
    final c = SbColors.of(context);
    final l10n = context.l10n;
    return LayoutBuilder(
      builder: (context, box) => ListView(
        key: const Key('viewer-other'),
        physics: const AlwaysScrollableScrollPhysics(),
        children: [
          ConstrainedBox(
            constraints: BoxConstraints(minHeight: box.maxHeight * 0.85),
            child: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 420),
                child: Padding(
                  padding: const EdgeInsets.all(24),
                  child: Container(
                    padding: const EdgeInsets.fromLTRB(24, 28, 24, 24),
                    decoration: BoxDecoration(color: c.surfaceRaised, borderRadius: BorderRadius.circular(20)),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Container(
                          width: 72,
                          height: 72,
                          decoration: BoxDecoration(color: c.accentBg, borderRadius: BorderRadius.circular(18)),
                          child: Icon(_icon, size: 36, color: c.accentBright),
                        ),
                        const SizedBox(height: 16),
                        Text(
                          doc.name,
                          textAlign: TextAlign.center,
                          style: SbTheme.mono(
                            fontSize: 15,
                            height: 20 / 15,
                            fontWeight: FontWeight.w700,
                            color: c.text,
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          '${l10n.viewerKind(doc.other == OtherKind.binary ? 'other' : doc.other.name)} · '
                          '${formatSize(doc.size)}',
                          textAlign: TextAlign.center,
                          style: SbTheme.sans(fontSize: 14, height: 20 / 14, color: c.textMuted),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          l10n.viewerOtherHint,
                          textAlign: TextAlign.center,
                          style: SbTheme.sans(fontSize: 13, height: 18 / 13, color: c.textDim),
                        ),
                        const SizedBox(height: 20),
                        Builder(
                          builder: (anchor) => FilledButton.icon(
                            key: const Key('viewer-open-in'),
                            style: FilledButton.styleFrom(
                              minimumSize: const Size.fromHeight(50),
                              backgroundColor: c.accentStrong,
                              foregroundColor: c.onAccentStrong,
                            ),
                            onPressed: () => onOpenIn(anchor),
                            icon: Icon(shareIcon(context), size: 20),
                            label: Text(
                              l10n.viewerOpenIn,
                              style: SbTheme.sans(fontSize: 16, height: 22 / 16, fontWeight: FontWeight.w600),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
