import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:swarmbox_ui/swarmbox_ui.dart';

import '../../../core/l10n/l10n.dart';
import '../../../core/platform/adaptive.dart';
import '../../common/presentation/screen_frame.dart';
import '../../common/presentation/set_list.dart';
import '../../previews/presentation/swipe_row.dart';
import '../application/admin_provider.dart';
import '../domain/admin.dart';
import 'admin_load.dart';
import 'admin_search_field.dart';
import 'job_sheet.dart';

/// Packages (M56): the box-wide packages, searchable from the field under the navigation bar. Without a query, the
/// installed ones, each swiping to Remove (with a confirm); with one, what nixpkgs has. A tap opens a package's sheet,
/// with Add (or Remove).
class PackagesScreen extends ConsumerStatefulWidget {
  const PackagesScreen({super.key});

  @override
  ConsumerState<PackagesScreen> createState() => _PackagesScreenState();
}

class _PackagesScreenState extends ConsumerState<PackagesScreen> {
  final _search = TextEditingController();
  var _query = '';

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final query = _query.trim();
    return AdaptiveFrame(
      title: l10n.adminPackages,
      search: AdminSearchField(
        controller: _search,
        placeholder: l10n.adminPackagesSearch,
        onChanged: (q) => setState(() => _query = q),
      ),
      child: query.isEmpty ? const _Installed() : _Results(query: query),
    );
  }
}

/// A screen with its navigation bar, a search field under it, and its body.
class AdaptiveFrame extends StatelessWidget {
  const AdaptiveFrame({super.key, required this.title, required this.search, required this.child});

  final String title;
  final Widget search;
  final Widget child;

  @override
  Widget build(BuildContext context) => ScreenFrame(
    title: title,
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        search,
        Expanded(child: child),
      ],
    ),
  );
}

class _Installed extends ConsumerWidget {
  const _Installed();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = SbColors.of(context);
    final l10n = context.l10n;
    final busy = {
      for (final j in ref.watch(adminJobsProvider))
        if (j.running && j.target != null) j.target!: j,
    };
    return AdminLoad(
      key: const Key('packages-installed'),
      value: ref.watch(adminPackagesProvider),
      onRefresh: () => ref.refresh(adminPackagesProvider.future),
      data: (info) {
        if (info.installed.isEmpty) return [AdminEmpty(l10n.adminPackagesNone)];
        return [
          SetHead(l10n.adminPackagesInstalledHead, first: true),
          SetGroup(
            children: [
              for (final p in info.installed)
                SwipeRow(
                  background: c.surfaceRaised,
                  fullSwipeLeading: false,
                  fullSwipeTrailing: true,
                  trailing: [
                    SwipeAction(
                      key: Key('package-remove-${p.name}'),
                      label: l10n.adminRemove,
                      icon: Icons.delete_rounded,
                      color: c.danger,
                      onTap: (_) => unawaited(removePackage(context, ref, p.name)),
                    ),
                  ],
                  child: _PackageRow(package: p, job: busy[p.name], inInstalled: true),
                ),
            ],
          ),
          SetFoot(l10n.adminPackagesFoot),
        ];
      },
    );
  }
}

class _Results extends ConsumerWidget {
  const _Results({required this.query});

  final String query;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = SbColors.of(context);
    final l10n = context.l10n;
    final found = ref.watch(packageSearchProvider(query));
    final hits = found.value;
    if (hits == null && !found.hasError) {
      return Padding(
        padding: const EdgeInsets.only(top: 24),
        child: Column(
          children: [
            const CircularProgressIndicator.adaptive(),
            const SizedBox(height: 12),
            Text(l10n.adminSearching, style: SbTheme.sans(fontSize: 14, color: c.textMuted)),
          ],
        ),
      );
    }
    return AdminLoad(
      key: const Key('packages-results'),
      value: found,
      onRefresh: () => ref.refresh(packageSearchProvider(query).future),
      data: (hits) => hits.isEmpty
          ? [AdminEmpty(l10n.adminNoResults(query))]
          : [
              SetHead(l10n.adminResultsHead, first: true),
              SetGroup(children: [for (final p in hits) _PackageRow(package: p)]),
            ],
    );
  }
}

class _PackageRow extends ConsumerWidget {
  const _PackageRow({required this.package, this.job, this.inInstalled = false});

  final AdminPackage package;
  final AdminJob? job;

  /// In the installed list, where "Installed" goes without saying.
  final bool inInstalled;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = SbColors.of(context);
    final l10n = context.l10n;
    final running = job;
    return SetRow(
      key: Key('package-${package.name}'),
      label: package.name,
      detail: package.description,
      leading: running != null ? JobRing(job: running, size: 22) : null,
      trailing: package.installed && running == null && !inInstalled
          ? Text(
              l10n.adminPackageInstalled,
              style: SbTheme.mono(fontSize: 12, height: 16 / 12, color: c.success),
            )
          : null,
      chevron: true,
      onTap: running != null
          ? () => unawaited(showJobSheet(context, running.id))
          : () => unawaited(_open(context, ref)),
    );
  }

  Future<void> _open(BuildContext context, WidgetRef ref) async {
    final add = await showPackageSheet(context, package);
    if (add == null || !context.mounted) return;
    if (add) {
      await runAdminWrite(context, ref, (c) => c.package(package.name, add: true));
    } else {
      await removePackage(context, ref, package.name);
    }
  }
}

/// Remove [name] from the box: a destructive confirm, the step-up, then its job.
Future<void> removePackage(BuildContext context, WidgetRef ref, String name) async {
  final l10n = context.l10n;
  final sure = await showConfirm(
    context,
    title: l10n.adminRemoveTitle(name),
    body: l10n.adminPackageRemoveBody,
    confirmLabel: l10n.adminRemove,
    destructive: true,
    confirmKey: const Key('package-remove-confirm'),
  );
  if (!sure || !context.mounted) return;
  await runAdminWrite(context, ref, (c) => c.package(name, add: false));
}

/// A package's sheet: its name, what it is and its version, and Add to the box (or, installed, Remove). True when the
/// person chose Add, false for Remove, null when the sheet was dismissed.
Future<bool?> showPackageSheet(BuildContext context, AdminPackage package) =>
    showSbSheet<bool>(context, builder: (_, _) => _PackageSheet(package: package));

class _PackageSheet extends StatelessWidget {
  const _PackageSheet({required this.package});

  final AdminPackage package;

  @override
  Widget build(BuildContext context) {
    final c = SbColors.of(context);
    final l10n = context.l10n;
    return SafeArea(
      key: const Key('package-sheet'),
      top: false,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 4, 20, 12),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              package.name,
              style: SbTheme.mono(fontSize: 18, height: 24 / 18, fontWeight: FontWeight.w700, color: c.text),
            ),
            if (package.description != null) ...[
              const SizedBox(height: 4),
              Text(
                package.description!,
                style: SbTheme.sans(fontSize: 14.5, height: 20 / 14.5, color: c.textMuted),
              ),
            ],
            const SizedBox(height: 16),
            Container(
              decoration: BoxDecoration(color: c.surfaceRaised, borderRadius: BorderRadius.circular(14)),
              child: Column(
                children: [
                  if (package.version != null) SetRow(label: l10n.adminVersion, value: package.version),
                  if (package.installed)
                    SetRow(
                      label: l10n.adminPackageInstalled,
                      trailing: Icon(Icons.check_circle_rounded, size: 20, color: c.success),
                    ),
                ],
              ),
            ),
            const SizedBox(height: 20),
            if (!package.installed)
              FilledButton.icon(
                key: const Key('package-add'),
                style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(50)),
                onPressed: () => Navigator.of(context).pop(true),
                icon: const Icon(Icons.add_rounded),
                label: Text(l10n.adminPackageAdd),
              )
            else
              OutlinedButton.icon(
                key: const Key('package-sheet-remove'),
                style: OutlinedButton.styleFrom(
                  minimumSize: const Size.fromHeight(50),
                  foregroundColor: c.danger,
                  side: BorderSide(color: c.danger.withValues(alpha: 0.5)),
                ),
                onPressed: () => Navigator.of(context).pop(false),
                icon: const Icon(Icons.delete_rounded),
                label: Text(l10n.adminRemove),
              ),
          ],
        ),
      ),
    );
  }
}
