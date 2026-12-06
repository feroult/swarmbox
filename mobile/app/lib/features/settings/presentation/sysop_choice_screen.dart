import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:swarmbox_ui/swarmbox_ui.dart';

import '../../../core/l10n/l10n.dart';
import '../../common/presentation/screen_frame.dart';
import '../../common/presentation/set_list.dart';
import '../../sysop/application/commands.dart' show CommandFailure;
import '../../sysop/presentation/command_words.dart';
import '../application/sysop_settings_provider.dart';
import '../domain/sysop_settings.dart';
import 'sysop_words.dart';

/// One of Settings › Sysop's lists, pushed: the sysop's brain, model, countdown or summaries, the box's checked. A tap
/// sends the change at once (a spinner in place of the check while it goes), a haptic when the box took it, and the
/// check moves to the box's answer; a refusal is said and nothing moves. Back returns to Settings.
class SysopChoiceScreen extends ConsumerStatefulWidget {
  const SysopChoiceScreen({super.key, required this.kind});

  final SysopChoiceKind kind;

  @override
  ConsumerState<SysopChoiceScreen> createState() => _SysopChoiceScreenState();
}

/// A choice of a list: the value it sends (null: shown, not chosen), its words and, for some, a second line.
typedef _Choice = ({Object? value, Object current, String label, String? detail});

class _SysopChoiceScreenState extends ConsumerState<SysopChoiceScreen> {
  /// The choice being sent.
  Object? _sending;

  @override
  Widget build(BuildContext context) {
    final c = SbColors.of(context);
    final l10n = context.l10n;
    final s = ref.watch(sysopSettingsProvider);
    final kind = widget.kind;
    final current = s == null ? null : _current(s);
    final choices = s == null ? const <_Choice>[] : _choices(l10n, s, current);
    final editable = s?.editable ?? false;
    return ScreenFrame(
      title: sysopChoiceTitle(l10n, kind),
      child: ListView(
        key: Key('sysop-choice-list-${kind.name}'),
        padding: const EdgeInsets.only(top: 16, bottom: 32),
        children: [
          SetGroup(
            children: [
              if (choices.isEmpty) SetRow(label: l10n.sysopSettingsNone, labelColor: c.textMuted),
              for (final choice in choices)
                Semantics(
                  selected: choice.current == current,
                  inMutuallyExclusiveGroup: true,
                  child: SetRow(
                    key: Key('sysop-choice-${kind.name}-${_keyOf(choice.current)}'),
                    label: choice.label,
                    detail: choice.detail,
                    labelColor: choice.value == null && choice.current != current ? c.textMuted : null,
                    chevron: false,
                    trailing: choice.value != null && choice.value == _sending
                        ? SizedBox.square(
                            dimension: 22,
                            child: Padding(
                              padding: const EdgeInsets.all(3),
                              child: CircularProgressIndicator(strokeWidth: 2, color: c.accent),
                            ),
                          )
                        : choice.current == current
                        ? Icon(Icons.check_rounded, size: 22, color: c.accent)
                        : const SizedBox.square(dimension: 22),
                    onTap: editable && _sending == null && choice.value != null && choice.current != current
                        ? () => _choose(choice.value!)
                        : null,
                  ),
                ),
            ],
          ),
          SetFoot(
            editable ? sysopChoiceFoot(l10n, kind) : l10n.sysopSettingsWhere,
            key: const Key('sysop-choice-foot'),
          ),
        ],
      ),
    );
  }

  Object? _current(SysopSettings s) => switch (widget.kind) {
    SysopChoiceKind.brain => s.brain,
    SysopChoiceKind.model => s.model,
    SysopChoiceKind.countdown => s.countdown,
    SysopChoiceKind.summaries => s.summaries,
  };

  List<_Choice> _choices(AppLocalizations l10n, SysopSettings s, Object? current) {
    switch (widget.kind) {
      case SysopChoiceKind.brain:
        return [
          for (final b in s.brains)
            if (b != customBrain) (value: b, current: b, label: brainName(l10n, b), detail: brainDetail(l10n, b)),
          // A command template is set on the box: shown while it is the brain, never offered.
          if (current == customBrain)
            (
              value: null,
              current: customBrain,
              label: brainName(l10n, customBrain),
              detail: l10n.sysopBrainCustomDetail,
            ),
        ];
      case SysopChoiceKind.model:
        return [for (final m in s.models) (value: m, current: m, label: modelName(l10n, m), detail: null)];
      case SysopChoiceKind.countdown:
        final odd = current is num && !countdownChoices.contains(current) ? current : null;
        return [
          for (final n in countdownChoices)
            (value: n, current: n, label: countdownName(l10n, n), detail: countdownMeaning(l10n, n)),
          // The box holds a countdown this list does not offer (set on the box): shown, checked.
          if (odd != null)
            (value: null, current: odd, label: countdownName(l10n, odd), detail: l10n.sysopCountdownOnBox),
        ];
      case SysopChoiceKind.summaries:
        return [
          for (final m in SummariesChoice.values)
            (value: m, current: m, label: summariesName(l10n, m), detail: summariesMeaning(l10n, m)),
        ];
    }
  }

  static String _keyOf(Object value) => value is Enum ? value.name : '$value';

  Future<void> _choose(Object value) async {
    setState(() => _sending = value);
    final writer = ref.read(sysopSettingsWriterProvider);
    try {
      await switch (widget.kind) {
        SysopChoiceKind.brain => writer.brain(value as String),
        SysopChoiceKind.model => writer.model(value as String),
        SysopChoiceKind.countdown => writer.countdown(value as int),
        SysopChoiceKind.summaries => writer.summaries(value as SummariesChoice),
      };
    } on CommandFailure catch (f) {
      if (mounted) {
        ScaffoldMessenger.of(context)
          ..hideCurrentSnackBar()
          ..showSnackBar(SnackBar(content: Text(context.failureWords(f.kind)), duration: const Duration(seconds: 3)));
      }
    } finally {
      if (mounted) setState(() => _sending = null);
    }
  }
}
