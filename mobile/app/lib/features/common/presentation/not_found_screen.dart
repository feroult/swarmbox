import 'dart:async';

import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:swarmbox_ui/swarmbox_ui.dart';

import '../../../core/l10n/l10n.dart';
import '../../../core/layout/adaptive_scaffold.dart';
import '../../../router/routes.dart';
import 'back_to_sysop.dart';
import 'link_sheet.dart';
import 'screen_anchor.dart';

/// A path the app does not know (an old or mistyped deep link): an illustration and one sentence, Back to home under
/// the thumb, and, when the link came from outside the app (nothing to go back to: a notification, a shared link), Ask
/// the sysop. The raw path waits behind Details.
class NotFoundScreen extends StatefulWidget {
  const NotFoundScreen({super.key, required this.location});

  final String location;

  @override
  State<NotFoundScreen> createState() => _NotFoundScreenState();
}

class _NotFoundScreenState extends State<NotFoundScreen> {
  bool _details = false;

  @override
  Widget build(BuildContext context) {
    final c = SbColors.of(context);
    final l10n = context.l10n;
    final fromOutside = !context.canPop();
    return ScreenAnchor(
      ScreenIds.notFound,
      child: AdaptiveScaffold(
        body: Column(
          key: const Key('not-found'),
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Padding(
              padding: EdgeInsets.fromLTRB(4, 4, 16, 4),
              child: Align(alignment: AlignmentDirectional.centerStart, child: BackToSysop()),
            ),
            Expanded(
              child: Center(
                child: SingleChildScrollView(
                  padding: const EdgeInsets.symmetric(horizontal: 32, vertical: 16),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      ExcludeSemantics(
                        child: Container(
                          width: 88,
                          height: 88,
                          decoration: BoxDecoration(color: c.accentBg, borderRadius: BorderRadius.circular(26)),
                          child: Icon(Icons.wrong_location_outlined, size: 40, color: c.accent),
                        ),
                      ),
                      const SizedBox(height: 24),
                      Semantics(
                        header: true,
                        child: Text(
                          l10n.notFoundLine,
                          textAlign: TextAlign.center,
                          style: SbTheme.sans(
                            fontSize: 22,
                            height: 28 / 22,
                            fontWeight: FontWeight.w700,
                            color: c.text,
                          ),
                        ),
                      ),
                      const SizedBox(height: 8),
                      Text(
                        l10n.notFoundHint,
                        textAlign: TextAlign.center,
                        style: SbTheme.sans(fontSize: 15, height: 22 / 15, color: c.textMuted),
                      ),
                      const SizedBox(height: 16),
                      _Details(
                        open: _details,
                        location: widget.location,
                        onToggle: () => setState(() => _details = !_details),
                      ),
                    ],
                  ),
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  FilledButton(
                    key: const Key('not-found-home'),
                    style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(48)),
                    onPressed: () => context.go(Routes.sysop),
                    child: Text(l10n.notFoundHome),
                  ),
                  if (fromOutside) ...[
                    const SizedBox(height: 8),
                    OutlinedButton(
                      key: const Key('not-found-ask'),
                      style: OutlinedButton.styleFrom(minimumSize: const Size.fromHeight(48)),
                      onPressed: () => unawaited(
                        tellSysopAbout(context, widget.location, draft: l10n.notFoundAskDraft(widget.location)),
                      ),
                      child: Text(l10n.notFoundAsk),
                    ),
                  ],
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// "Details ›": a disclosure that shows the raw path, selectable, for a bug report.
class _Details extends StatelessWidget {
  const _Details({required this.open, required this.location, required this.onToggle});

  final bool open;
  final String location;
  final VoidCallback onToggle;

  @override
  Widget build(BuildContext context) {
    final c = SbColors.of(context);
    return Column(
      children: [
        Semantics(
          button: true,
          expanded: open,
          child: InkWell(
            key: const Key('not-found-details'),
            borderRadius: BorderRadius.circular(12),
            onTap: onToggle,
            child: ConstrainedBox(
              constraints: const BoxConstraints(minHeight: 48, minWidth: 96),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    context.l10n.notFoundDetails,
                    style: SbTheme.sans(fontSize: 15, height: 20 / 15, fontWeight: FontWeight.w500, color: c.accent),
                  ),
                  const SizedBox(width: 4),
                  AnimatedRotation(
                    turns: open ? 0.25 : 0,
                    duration: MediaQuery.disableAnimationsOf(context)
                        ? Duration.zero
                        : const Duration(milliseconds: 160),
                    child: SbIcon('chev-right', color: c.accent),
                  ),
                ],
              ),
            ),
          ),
        ),
        if (open)
          Container(
            key: const Key('not-found-path'),
            margin: const EdgeInsets.only(top: 4),
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
            decoration: BoxDecoration(color: c.sunken, borderRadius: BorderRadius.circular(12)),
            child: SelectableText(
              location,
              textAlign: TextAlign.center,
              style: SbTheme.mono(fontSize: 12, height: 18 / 12, color: c.textMuted),
            ),
          ),
      ],
    );
  }
}
