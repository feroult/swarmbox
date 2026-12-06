import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:swarmbox_ui/swarmbox_ui.dart';

import '../../../core/l10n/l10n.dart';
import '../../../core/platform/adaptive.dart';
import '../../common/presentation/set_list.dart';
import '../application/admin_provider.dart';
import '../domain/admin.dart';
import 'admin_load.dart';
import 'admin_search_field.dart';
import 'admin_words.dart';
import 'job_sheet.dart';
import 'packages_screen.dart' show AdaptiveFrame;

/// Add a model (M56): search Hugging Face from the field under the navigation bar; each model found says its size and
/// whether it fits. A tap opens its sheet, with the headroom check, before the download job.
class ModelSearchScreen extends ConsumerStatefulWidget {
  const ModelSearchScreen({super.key});

  @override
  ConsumerState<ModelSearchScreen> createState() => _ModelSearchScreenState();
}

class _ModelSearchScreenState extends ConsumerState<ModelSearchScreen> {
  final _search = TextEditingController();
  var _query = '';

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = SbColors.of(context);
    final l10n = context.l10n;
    final query = _query.trim();
    // The box's memory, for each model's headroom check.
    ref.watch(adminModelsProvider);
    final found = query.isEmpty ? null : ref.watch(modelSearchProvider(query));
    return AdaptiveFrame(
      title: l10n.adminModelAdd,
      search: AdminSearchField(
        controller: _search,
        placeholder: l10n.adminModelSearch,
        onChanged: (q) => setState(() => _query = q),
      ),
      child: found == null
          ? AdminEmpty(l10n.adminModelSearchHint)
          : found.value == null && !found.hasError
          ? Padding(
              padding: const EdgeInsets.only(top: 24),
              child: Column(
                children: [
                  const CircularProgressIndicator.adaptive(),
                  const SizedBox(height: 12),
                  Text(l10n.adminSearching, style: SbTheme.sans(fontSize: 14, color: c.textMuted)),
                ],
              ),
            )
          : AdminLoad(
              key: const Key('model-results'),
              value: found,
              onRefresh: () => ref.refresh(modelSearchProvider(query).future),
              data: (hits) => hits.isEmpty
                  ? [AdminEmpty(l10n.adminNoResults(query))]
                  : [
                      SetHead(l10n.adminResultsHead, first: true),
                      SetGroup(
                        children: [
                          for (final h in hits)
                            SetRow(
                              key: Key('model-hit-${h.repo}'),
                              label: h.repo,
                              detail: [h.file, if (h.sizeBytes != null) context.bytes(h.sizeBytes!)].join(' · '),
                              trailing: Text(
                                h.fits ? l10n.adminModelFits : l10n.adminModelTooBig,
                                style: SbTheme.mono(
                                  fontSize: 12,
                                  height: 16 / 12,
                                  color: h.fits ? c.success : c.warning,
                                ),
                              ),
                              chevron: true,
                              onTap: () => unawaited(_open(h)),
                            ),
                        ],
                      ),
                    ],
            ),
    );
  }

  Future<void> _open(ModelHit hit) async {
    final totalMb = ref.read(adminModelsProvider).value?.totalMb;
    final go = await showSbSheet<bool>(
      context,
      builder: (_, _) => _HitSheet(hit: hit, totalMb: totalMb),
    );
    if (go != true || !mounted) return;
    await runAdminWrite(context, ref, (c) => c.addModel(hit.ref));
  }
}

/// A model found: its file, size, the memory it needs and the box's, the headroom check in words, and the
/// download (a warning colour and "Download anyway" when it does not fit).
class _HitSheet extends StatelessWidget {
  const _HitSheet({required this.hit, this.totalMb});

  final ModelHit hit;

  /// The memory the box has for models.
  final int? totalMb;

  @override
  Widget build(BuildContext context) {
    final c = SbColors.of(context);
    final l10n = context.l10n;
    final need = hit.needMb == null ? null : context.megabytes(hit.needMb!);
    final total = totalMb == null ? null : context.megabytes(totalMb!);
    final size = hit.sizeBytes == null ? '' : context.bytes(hit.sizeBytes!);
    return SafeArea(
      key: const Key('model-hit-sheet'),
      top: false,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 4, 20, 12),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              hit.repo,
              style: SbTheme.mono(fontSize: 16, height: 22 / 16, fontWeight: FontWeight.w700, color: c.text),
            ),
            const SizedBox(height: 14),
            Container(
              decoration: BoxDecoration(color: c.surfaceRaised, borderRadius: BorderRadius.circular(14)),
              child: Column(
                children: [
                  SetRow(label: l10n.adminModelFile, value: hit.file),
                  if (size.isNotEmpty) SetRow(label: l10n.adminModelSize, value: size),
                  if (need != null) SetRow(label: l10n.adminModelNeeds, value: need),
                  if (total != null) SetRow(label: l10n.adminModelFreeNow, value: total),
                ],
              ),
            ),
            if (need != null && total != null) ...[
              const SizedBox(height: 14),
              Row(
                key: const Key('model-headroom'),
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  ExcludeSemantics(
                    child: Icon(
                      hit.fits ? Icons.check_circle_rounded : Icons.warning_rounded,
                      size: 20,
                      color: hit.fits ? c.success : c.warning,
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      hit.fits ? l10n.adminModelHeadroomOk(need, total) : l10n.adminModelHeadroomNo(need, total),
                      style: SbTheme.sans(fontSize: 14, height: 20 / 14, color: c.text),
                    ),
                  ),
                ],
              ),
            ],
            const SizedBox(height: 20),
            if (hit.fits)
              FilledButton.icon(
                key: const Key('model-download'),
                style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(50)),
                onPressed: () => Navigator.of(context).pop(true),
                icon: const Icon(Icons.download_rounded),
                label: Text(l10n.adminModelDownload(size)),
              )
            else
              OutlinedButton.icon(
                key: const Key('model-download'),
                style: OutlinedButton.styleFrom(
                  minimumSize: const Size.fromHeight(50),
                  foregroundColor: c.warning,
                  side: BorderSide(color: c.warning.withValues(alpha: 0.6)),
                ),
                onPressed: () => Navigator.of(context).pop(true),
                icon: const Icon(Icons.download_rounded),
                label: Text(l10n.adminModelDownloadAnyway),
              ),
          ],
        ),
      ),
    );
  }
}
