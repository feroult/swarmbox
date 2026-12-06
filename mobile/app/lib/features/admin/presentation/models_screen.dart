import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:swarmbox_ui/swarmbox_ui.dart';

import '../../../core/l10n/l10n.dart';
import '../../../core/platform/adaptive.dart';
import '../../../router/routes.dart';
import '../../common/presentation/screen_frame.dart';
import '../../common/presentation/set_list.dart';
import '../application/admin_provider.dart';
import '../domain/admin.dart';
import 'admin_load.dart';
import 'admin_words.dart';
import 'job_sheet.dart';

/// Local models (M56): where they run and the memory free, then the catalogue with each model's size and state. A tap
/// opens the model's action sheet (Load, Unload, Make default, and Remove in red, which confirms); "Add a model"
/// pushes the search.
class ModelsScreen extends ConsumerWidget {
  const ModelsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = SbColors.of(context);
    final l10n = context.l10n;
    final busy = {
      for (final j in ref.watch(adminJobsProvider))
        if (j.running && j.target != null) j.target!: j,
    };
    return ScreenFrame(
      title: l10n.adminModels,
      child: AdminLoad(
        key: const Key('models'),
        value: ref.watch(adminModelsProvider),
        onRefresh: () => ref.refresh(adminModelsProvider.future),
        data: (info) {
          if (!info.available) return [AdminEmpty(l10n.adminModelsUnavailable)];
          return [
            SetGroup(
              children: [
                SetRow(label: l10n.adminModelsRunsOn, value: info.gpu ? 'GPU' : 'CPU'),
                if (info.freeMb != null && info.totalMb != null)
                  SetRow(
                    label: l10n.adminModelsHeadroom,
                    value: l10n.adminModelsHeadroomValue(
                      context.megabytes(info.freeMb!),
                      context.megabytes(info.totalMb!),
                    ),
                  ),
              ],
            ),
            SetHead(l10n.adminModelsHead),
            SetGroup(
              children: [
                for (final m in info.models) _ModelRow(model: m, job: busy[m.id]),
                SetRow(
                  key: const Key('models-add'),
                  label: l10n.adminModelAdd,
                  labelColor: c.accent,
                  leading: Icon(Icons.add_circle_rounded, size: 22, color: c.accent),
                  onTap: () => context.push(Routes.adminModelAdd),
                ),
              ],
            ),
            SetFoot(l10n.adminModelsFoot),
          ];
        },
      ),
    );
  }
}

class _ModelRow extends ConsumerWidget {
  const _ModelRow({required this.model, this.job});

  final LocalModel model;
  final AdminJob? job;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = SbColors.of(context);
    final l10n = context.l10n;
    final running = job;
    final state = model.loaded
        ? 'loaded'
        : model.downloaded
        ? 'downloaded'
        : 'missing';
    return SetRow(
      key: Key('model-${model.id}'),
      label: model.id,
      detail: [
        if (model.sizeBytes != null) context.bytes(model.sizeBytes!),
        if (model.isDefault) l10n.adminModelDefault,
      ].join(' · '),
      leading: running != null
          ? JobRing(job: running, size: 22)
          : Icon(
              model.loaded ? Icons.bolt_rounded : Icons.memory_rounded,
              size: 22,
              color: model.loaded ? c.success : c.textMuted,
            ),
      trailing: Text(
        l10n.adminModelState(state),
        style: SbTheme.mono(fontSize: 12, height: 16 / 12, color: model.loaded ? c.success : c.textDim),
      ),
      onTap: running != null
          ? () => unawaited(showJobSheet(context, running.id))
          : () => unawaited(_actions(context, ref)),
    );
  }

  Future<void> _actions(BuildContext context, WidgetRef ref) async {
    final l10n = context.l10n;
    final size = model.sizeBytes == null ? null : context.bytes(model.sizeBytes!);
    final action = await showActionSheet<ModelAction>(
      context,
      title: model.id,
      message: size == null || model.needMb == null
          ? null
          : l10n.adminModelSheetMessage(size, context.megabytes(model.needMb!)),
      actions: [
        if (!model.loaded && model.downloaded)
          SbAction(key: const Key('model-load'), label: l10n.adminModelLoad, value: ModelAction.load),
        if (model.loaded)
          SbAction(key: const Key('model-unload'), label: l10n.adminModelUnload, value: ModelAction.unload),
        if (!model.isDefault)
          SbAction(key: const Key('model-default'), label: l10n.adminModelMakeDefault, value: ModelAction.makeDefault),
        SbAction(key: const Key('model-remove'), label: l10n.adminRemove, value: ModelAction.remove, destructive: true),
      ],
    );
    if (action == null || !context.mounted) return;
    if (action == ModelAction.remove) {
      final sure = await showConfirm(
        context,
        title: l10n.adminRemoveTitle(model.id),
        body: l10n.adminModelRemoveBody(size ?? ''),
        confirmLabel: l10n.adminRemove,
        destructive: true,
        confirmKey: const Key('model-remove-confirm'),
      );
      if (!sure || !context.mounted) return;
    }
    await runAdminWrite(context, ref, (c) => c.model(model.id, action));
  }
}
