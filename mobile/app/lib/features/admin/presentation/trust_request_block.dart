import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:swarmbox_ui/swarmbox_ui.dart';

import '../../../core/l10n/l10n.dart';
import '../../../core/platform/adaptive.dart';
import '../application/admin_provider.dart';
import '../domain/admin.dart';
import 'job_sheet.dart';

/// Trust [path]'s devenv and build it: a confirm that says it runs the project's code, the step-up, then the job's
/// progress sheet.
Future<void> trustProject(BuildContext context, WidgetRef ref, String path) async {
  final l10n = context.l10n;
  final sure = await showConfirm(
    context,
    title: l10n.adminTrustConfirmTitle(path),
    body: l10n.adminTrustConfirmBody,
    confirmLabel: l10n.adminTrustAction,
    confirmKey: const Key('trust-confirm'),
  );
  if (!sure || !context.mounted) return;
  await runAdminWrite(context, ref, (c) => c.stack(path, StackAction.trust));
}

/// The trust requests of the box's stacks, as Inbox items (M56): each project waiting for trust, what loading it
/// means, and Trust and build. Nothing where there is none, or no administration.
class TrustRequests extends ConsumerWidget {
  const TrustRequests({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      for (final p in ref.watch(trustRequestsProvider)) ...[TrustRequestBlock(project: p), const SizedBox(height: 12)],
    ],
  );
}

/// One Inbox item: "~/proj wants to load its devenv: it runs the project's code", with Trust and build.
class TrustRequestBlock extends ConsumerWidget {
  const TrustRequestBlock({super.key, required this.project});

  final StackProject project;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = SbColors.of(context);
    final l10n = context.l10n;
    return Container(
      key: Key('trust-${project.path}'),
      padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
      decoration: BoxDecoration(
        color: c.surfaceRaised,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: c.attention.withValues(alpha: 0.35)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              ExcludeSemantics(
                child: Container(
                  width: 36,
                  height: 36,
                  decoration: BoxDecoration(color: c.attentionBg, borderRadius: BorderRadius.circular(10)),
                  child: Icon(Icons.layers_rounded, size: 20, color: c.attention),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      l10n.adminTrustTitle(project.path),
                      style: SbTheme.sans(
                        fontSize: 14.5,
                        height: 20 / 14.5,
                        fontWeight: FontWeight.w600,
                        color: c.text,
                      ),
                    ),
                    const SizedBox(height: 3),
                    Text(
                      [?project.recipe, l10n.adminTrustBody].join(' · '),
                      style: SbTheme.sans(fontSize: 12.5, height: 18 / 12.5, color: c.textMuted),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          FilledButton.icon(
            key: Key('trust-action-${project.path}'),
            style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(48)),
            onPressed: () => unawaited(trustProject(context, ref, project.path)),
            icon: const Icon(Icons.verified_user_rounded, size: 18),
            label: Text(l10n.adminTrustAction),
          ),
        ],
      ),
    );
  }
}
