import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/l10n/l10n.dart';
import '../../../router/routes.dart';
import '../../common/presentation/set_list.dart';
import '../../usage/application/usage_provider.dart';

/// Settings' way into Usage (what the agents spent), on a box that reports it: one row that pushes the screen.
class UsageSection extends ConsumerWidget {
  const UsageSection({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (!ref.watch(usageServedProvider)) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(top: 12),
      child: SetGroup(
        children: [
          SetRow(key: const Key('to-usage'), label: context.l10n.usageTitle, onTap: () => context.push(Routes.usage)),
        ],
      ),
    );
  }
}
