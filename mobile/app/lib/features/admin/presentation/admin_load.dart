import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:swarmbox_ui/swarmbox_ui.dart';

import '../../../core/l10n/l10n.dart';

/// An administration list as it reads: a spinner first, a line and Try again when the read failed, else [data]'s
/// list, which pulls down to read again ([onRefresh]).
class AdminLoad<T> extends StatelessWidget {
  const AdminLoad({super.key, required this.value, required this.onRefresh, required this.data});

  final AsyncValue<T> value;
  final Future<void> Function() onRefresh;
  final List<Widget> Function(T value) data;

  @override
  Widget build(BuildContext context) {
    final c = SbColors.of(context);
    final l10n = context.l10n;
    final got = value.value;
    if (got == null && value.hasError) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(32),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                l10n.adminLoadFailed,
                textAlign: TextAlign.center,
                style: SbTheme.sans(fontSize: 15, height: 20 / 15, color: c.textMuted),
              ),
              const SizedBox(height: 12),
              FilledButton.tonal(
                key: const Key('admin-retry'),
                style: FilledButton.styleFrom(minimumSize: const Size(48, 48)),
                onPressed: onRefresh,
                child: Text(l10n.adminTryAgain),
              ),
            ],
          ),
        ),
      );
    }
    if (got == null) return const Center(child: CircularProgressIndicator.adaptive());
    return RefreshIndicator.adaptive(
      onRefresh: onRefresh,
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.only(top: 8, bottom: 32),
        children: data(got),
      ),
    );
  }
}

/// A line where a list has nothing: centred, muted.
class AdminEmpty extends StatelessWidget {
  const AdminEmpty(this.text, {super.key});

  final String text;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(32, 24, 32, 8),
    child: Text(
      text,
      textAlign: TextAlign.center,
      style: SbTheme.sans(fontSize: 14, height: 20 / 14, color: SbColors.of(context).textMuted),
    ),
  );
}
