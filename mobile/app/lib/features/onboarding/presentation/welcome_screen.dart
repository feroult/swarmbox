import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:swarmbox_ui/swarmbox_ui.dart';

import '../../../core/feedback/haptics.dart';
import '../../../core/l10n/l10n.dart';
import '../../common/presentation/screen_anchor.dart';
import '../application/onboarding_provider.dart';
import 'welcome_art.dart';

/// The welcome: three full-screen pages (the sysop is home, approvals, Speak), swiped or stepped with Continue, with
/// page dots; Skip and Continue at the bottom, under the thumb. Shown by home on the first run, before Connect, and
/// again from Settings › Help ([pushed]: it then closes as it opened).
class WelcomeScreen extends ConsumerStatefulWidget {
  const WelcomeScreen({super.key, this.pushed = false});

  /// Opened from Settings (a full-screen page over it), not home's first run.
  final bool pushed;

  @override
  ConsumerState<WelcomeScreen> createState() => _WelcomeScreenState();
}

class _WelcomeScreenState extends ConsumerState<WelcomeScreen> {
  final _pages = PageController();
  var _page = 0;

  static const _count = 3;

  @override
  void dispose() {
    _pages.dispose();
    super.dispose();
  }

  void _done() {
    ref.read(onboardingProvider.notifier).welcomeSeen();
    if (widget.pushed && context.canPop()) context.pop();
  }

  void _next() {
    ref.read(hapticsProvider).selection();
    if (_page == _count - 1) {
      _done();
      return;
    }
    final still = MediaQuery.disableAnimationsOf(context);
    if (still) {
      _pages.jumpToPage(_page + 1);
    } else {
      _pages.nextPage(duration: const Duration(milliseconds: 320), curve: Curves.easeOutCubic);
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = SbColors.of(context);
    final l10n = context.l10n;
    final pages = [
      (l10n.onboardingHomeTitle, l10n.onboardingHomeBody, const WelcomeHomeArt()),
      (l10n.onboardingApprovalsTitle, l10n.onboardingApprovalsBody, const WelcomeApprovalArt()),
      (l10n.onboardingSpeakTitle, l10n.onboardingSpeakBody, const WelcomeSpeakArt()),
    ];
    final last = _page == _count - 1;
    return ScreenAnchor(
      ScreenIds.welcome,
      child: Scaffold(
        key: const Key('welcome'),
        body: SafeArea(
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 560),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Expanded(
                    child: PageView(
                      key: const Key('welcome-pages'),
                      controller: _pages,
                      onPageChanged: (i) => setState(() => _page = i),
                      children: [
                        for (final (i, (title, body, art)) in pages.indexed)
                          _WelcomePage(key: Key('welcome-page-$i'), title: title, body: body, art: art),
                      ],
                    ),
                  ),
                  _Dots(page: _page, count: _count),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
                    child: Row(
                      children: [
                        // Skip is gone on the last page: Get started says the same.
                        Visibility.maintain(
                          visible: !last,
                          child: TextButton(
                            key: const Key('welcome-skip'),
                            style: TextButton.styleFrom(
                              minimumSize: const Size(88, 48),
                              foregroundColor: c.textMuted,
                              textStyle: SbTheme.sans(fontSize: 15, fontWeight: FontWeight.w600),
                            ),
                            onPressed: last ? null : _done,
                            child: Semantics(identifier: 'welcome.skip', child: Text(l10n.onboardingSkip)),
                          ),
                        ),
                        const Spacer(),
                        FilledButton(
                          key: const Key('welcome-continue'),
                          style: FilledButton.styleFrom(
                            minimumSize: const Size(148, 48),
                            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                            textStyle: SbTheme.sans(fontSize: 15, fontWeight: FontWeight.w600),
                          ),
                          onPressed: _next,
                          child: Text(last ? l10n.onboardingStart : l10n.onboardingContinue),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _WelcomePage extends StatelessWidget {
  const _WelcomePage({super.key, required this.title, required this.body, required this.art});

  final String title;
  final String body;
  final Widget art;

  @override
  Widget build(BuildContext context) {
    final c = SbColors.of(context);
    return LayoutBuilder(
      // Short screens (a phone on its side, large text) scroll; tall ones centre the page.
      builder: (context, viewport) => SingleChildScrollView(
        padding: const EdgeInsets.symmetric(horizontal: 32),
        child: ConstrainedBox(
          constraints: BoxConstraints(minHeight: viewport.maxHeight),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              const SizedBox(height: 24),
              FittedBox(child: art),
              const SizedBox(height: 32),
              Semantics(
                header: true,
                child: Text(
                  title,
                  textAlign: TextAlign.center,
                  style: SbTheme.sans(
                    fontSize: 26,
                    height: 32 / 26,
                    fontWeight: FontWeight.w700,
                    color: c.text,
                  ).copyWith(letterSpacing: -0.4),
                ),
              ),
              const SizedBox(height: 12),
              Text(
                body,
                textAlign: TextAlign.center,
                style: SbTheme.sans(fontSize: 16, height: 24 / 16, color: c.textMuted),
              ),
              const SizedBox(height: 24),
            ],
          ),
        ),
      ),
    );
  }
}

/// The page dots: the current one a longer pill in the accent.
class _Dots extends StatelessWidget {
  const _Dots({required this.page, required this.count});

  final int page;
  final int count;

  @override
  Widget build(BuildContext context) {
    final c = SbColors.of(context);
    return Semantics(
      key: const Key('welcome-dots'),
      label: context.l10n.onboardingPage(page + 1, count),
      child: ExcludeSemantics(
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            for (var i = 0; i < count; i++)
              AnimatedContainer(
                duration: const Duration(milliseconds: 200),
                margin: const EdgeInsets.symmetric(horizontal: 4),
                width: i == page ? 22 : 8,
                height: 8,
                decoration: BoxDecoration(
                  color: i == page ? c.accent : c.separatorStrong,
                  borderRadius: BorderRadius.circular(4),
                ),
              ),
          ],
        ),
      ),
    );
  }
}
