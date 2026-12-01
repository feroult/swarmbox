import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:swarmbox_ui/swarmbox_ui.dart';

import '../../../core/l10n/l10n.dart';
import '../../../router/routes.dart';
import '../../common/presentation/back_to_sysop.dart';
import '../application/connect_controller.dart';
import '../domain/pairing.dart';

/// 01 · Connect (design.css `.connect`): pair this phone with a box, or link to one it knows. The home of an app
/// without a box ([home]), or opened from the sysop to add another. The QR comes when the box prints one (plan 3.7).
class ConnectScreen extends ConsumerStatefulWidget {
  const ConnectScreen({super.key, this.home = false});

  /// The app's first screen: no Back.
  final bool home;

  @override
  ConsumerState<ConnectScreen> createState() => _ConnectScreenState();
}

class _ConnectScreenState extends ConsumerState<ConnectScreen> {
  var _form = false;

  void _linked() {
    if (!widget.home && mounted) context.go(Routes.sysop);
  }

  @override
  Widget build(BuildContext context) {
    final c = SbColors.of(context);
    final l10n = context.l10n;
    final boxes = ref.watch(boxEntriesProvider);
    // The command never breaks inside: its spaces do not wrap.
    const command = 'swarmbox\u00A0mobile\u00A0pair';
    final elsewhere = l10n.connectFineElsewhere(command).split(command);
    final fine = SbTheme.mono(fontSize: 11, height: 16 / 11, color: c.textDim);
    return Scaffold(
      body: SafeArea(
        child: LayoutBuilder(
          builder: (context, viewport) => SingleChildScrollView(
            child: ConstrainedBox(
              // At least the screen's height, the hero centred in what the rest leaves (no intrinsic sizing: a text
              // field's is an estimate).
              constraints: BoxConstraints(minHeight: viewport.maxHeight),
              child: Padding(
                padding: const EdgeInsets.fromLTRB(24, 0, 24, 24),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    if (!widget.home)
                      const Align(alignment: Alignment.centerLeft, child: BackToSysop())
                    else
                      const SizedBox(height: 24),
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 16),
                      child: Column(
                        children: [
                          // The cube of swarmbox.dev: a finger pushes its pixels; smaller while the form is open.
                          SbSwarmCube(
                            key: const Key('connect-cube'),
                            size: _form ? 144 : 240,
                            semanticLabel: l10n.cubeLabel,
                          ),
                          const SizedBox(height: 8),
                          Text(
                            l10n.appTitle, // the word mark: sans 30/36 · 700 · −0.02em
                            key: const Key('connect-wordmark'),
                            textAlign: TextAlign.center,
                            style: SbTheme.sans(
                              fontSize: 30,
                              height: 36 / 30,
                              fontWeight: FontWeight.w700,
                              color: c.text,
                            ).copyWith(letterSpacing: -0.6),
                          ),
                          const SizedBox(height: 8),
                          Text(
                            l10n.connectTagline, // prose: sans 15/22, muted
                            textAlign: TextAlign.center,
                            style: SbTheme.sans(fontSize: 15, height: 22 / 15, color: c.textMuted),
                          ),
                        ],
                      ),
                    ),
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        if (_form)
                          _PairForm(onCancel: () => setState(() => _form = false), onLinked: _linked)
                        else
                          FilledButton(
                            key: const Key('connect-with-code'),
                            style: FilledButton.styleFrom(
                              minimumSize: const Size.fromHeight(48),
                              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                            ),
                            onPressed: () => setState(() => _form = true),
                            child: Text(l10n.connectWithCode),
                          ),
                        if (boxes.isNotEmpty) ...[
                          const SizedBox(height: 24),
                          _KnownBoxes(boxes: boxes, onLinked: _linked),
                        ],
                        const SizedBox(height: 16),
                        // Fine print: mono 11/16, dim, centred, in two lines composed as two sentences.
                        Text(
                          l10n.connectFineAccess,
                          key: const Key('connect-fine'),
                          textAlign: TextAlign.center,
                          style: fine,
                        ),
                        Text.rich(
                          TextSpan(
                            children: [
                              TextSpan(text: elsewhere.first),
                              TextSpan(
                                text: command,
                                style: TextStyle(color: c.textMuted),
                              ),
                              if (elsewhere.length > 1) TextSpan(text: elsewhere.last),
                            ],
                          ),
                          key: const Key('connect-fine-command'),
                          textAlign: TextAlign.center,
                          style: fine,
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _PairForm extends ConsumerStatefulWidget {
  const _PairForm({required this.onCancel, required this.onLinked});

  final VoidCallback onCancel;
  final VoidCallback onLinked;

  @override
  ConsumerState<_PairForm> createState() => _PairFormState();
}

class _PairFormState extends ConsumerState<_PairForm> {
  final _address = TextEditingController();
  final _code = TextEditingController();
  TextEditingController? _name;

  @override
  void dispose() {
    _address.dispose();
    _code.dispose();
    _name?.dispose();
    super.dispose();
  }

  String _defaultName(BuildContext context) {
    final l10n = context.l10n;
    return switch (ref.read(devicePlatformProvider)) {
      DevicePlatform.ios => l10n.devicePhone('iOS'),
      DevicePlatform.android => l10n.devicePhone('Android'),
      DevicePlatform.web => l10n.deviceBrowser,
      DevicePlatform.linux || DevicePlatform.other => l10n.deviceComputer,
    };
  }

  Future<void> _pair() async {
    final name = _name!.text.trim().isEmpty ? _defaultName(context) : _name!.text;
    final ok = await ref
        .read(connectControllerProvider.notifier)
        .pair(address: _address.text, code: _code.text, deviceName: name);
    if (ok) widget.onLinked();
  }

  @override
  Widget build(BuildContext context) {
    final c = SbColors.of(context);
    final l10n = context.l10n;
    final state = ref.watch(connectControllerProvider);
    final name = _name ??= TextEditingController(text: _defaultName(context));
    void typing(String _) => ref.read(connectControllerProvider.notifier).clearFailure();
    return AutofillGroup(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _Field(
            key: const Key('connect-address'),
            controller: _address,
            label: l10n.connectAddress,
            hint: l10n.connectAddressHint,
            keyboard: TextInputType.url,
            onChanged: typing,
          ),
          // The code only when the box asks for one: through its Access login it pairs without (plan D-n).
          if (state.askCode) ...[
            const SizedBox(height: 12),
            _Field(
              key: const Key('connect-code'),
              controller: _code,
              label: l10n.connectCode,
              mono: true,
              onChanged: typing,
            ),
          ],
          const SizedBox(height: 12),
          _Field(
            key: const Key('connect-name'),
            controller: name,
            label: switch (ref.read(devicePlatformProvider)) {
              DevicePlatform.ios || DevicePlatform.android => l10n.connectDeviceName,
              _ => l10n.connectDeviceNameOther,
            },
            onChanged: typing,
          ),
          if (state.failure != null) ...[
            const SizedBox(height: 12),
            Text(
              _failureText(context, state.failure!),
              key: const Key('connect-failure'),
              style: SbTheme.sans(fontSize: 14, height: 20 / 14, color: c.danger),
            ),
          ],
          const SizedBox(height: 16),
          FilledButton(
            key: const Key('connect-pair'),
            style: FilledButton.styleFrom(
              minimumSize: const Size.fromHeight(48),
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
            ),
            onPressed: state.busy ? null : _pair,
            child: Text(state.busy ? l10n.connectPairing : l10n.connectPair),
          ),
          const SizedBox(height: 8),
          TextButton(
            key: const Key('connect-cancel'),
            style: TextButton.styleFrom(
              minimumSize: const Size.fromHeight(44),
              foregroundColor: c.textMuted,
              textStyle: SbTheme.sans(fontSize: 15, fontWeight: FontWeight.w600),
            ),
            onPressed: state.busy ? null : widget.onCancel,
            child: Text(l10n.connectCancel),
          ),
        ],
      ),
    );
  }
}

String _failureText(BuildContext context, PairFailure failure) {
  final l10n = context.l10n;
  return switch (failure) {
    PairFailure.badAddress => l10n.pairBadAddress,
    PairFailure.badCode => l10n.pairBadCode,
    PairFailure.codeNeeded => l10n.pairCodeNeeded,
    PairFailure.unreachable => l10n.pairUnreachable,
    PairFailure.notABox => l10n.pairNotABox,
    PairFailure.busy => l10n.pairBusy,
    PairFailure.signInUnfinished => l10n.pairSignInUnfinished,
    PairFailure.refused => l10n.pairRefused,
  };
}

/// A field of the form: label above, a filled box (surface-2, radius 12), no outline.
class _Field extends StatelessWidget {
  const _Field({
    super.key,
    required this.controller,
    required this.label,
    this.hint,
    this.mono = false,
    this.keyboard,
    this.onChanged,
  });

  final TextEditingController controller;
  final String label;
  final String? hint;
  final bool mono;
  final TextInputType? keyboard;
  final ValueChanged<String>? onChanged;

  @override
  Widget build(BuildContext context) {
    final c = SbColors.of(context);
    final style = mono
        ? SbTheme.mono(fontSize: 15, height: 22 / 15, color: c.text)
        : SbTheme.sans(fontSize: 15, height: 22 / 15, color: c.text);
    final field = TextField(
      controller: controller,
      onChanged: onChanged,
      keyboardType: keyboard,
      autocorrect: false,
      enableSuggestions: false,
      style: style,
      cursorColor: c.accent,
      decoration: InputDecoration(
        hintText: hint,
        hintStyle: style.copyWith(color: c.textDim),
        filled: true,
        fillColor: c.surfaceRaised,
        isDense: true,
        contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 13),
        border: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: BorderSide.none),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: BorderSide(color: c.accent),
        ),
      ),
    );
    return Semantics(
      label: label,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.only(left: 4, bottom: 6),
            child: ExcludeSemantics(
              child: Text(
                label,
                style: SbTheme.sans(fontSize: 13, height: 18 / 13, color: c.textMuted),
              ),
            ),
          ),
          field,
        ],
      ),
    );
  }
}

/// The boxes this phone knows (design.css `.set.known`): a dot, the name, and when it was paired.
class _KnownBoxes extends ConsumerWidget {
  const _KnownBoxes({required this.boxes, required this.onLinked});

  final List<BoxEntry> boxes;
  final VoidCallback onLinked;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = SbColors.of(context);
    final l10n = context.l10n;
    return ClipRRect(
      borderRadius: BorderRadius.circular(14),
      child: ColoredBox(
        color: c.surfaceRaised,
        child: Column(
          children: [
            for (final (i, b) in boxes.indexed) ...[
              if (i > 0)
                Padding(
                  padding: const EdgeInsets.only(left: 14),
                  child: Container(height: 1, color: c.separator),
                ),
              InkWell(
                key: Key('known-${b.boxId}'),
                onTap: b.revoked
                    ? null
                    : () async {
                        await ref.read(connectControllerProvider.notifier).select(b.boxId);
                        onLinked();
                      },
                child: ConstrainedBox(
                  constraints: const BoxConstraints(minHeight: 48),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                    child: Row(
                      children: [
                        SbStateDot(b.revoked ? SbDot.idle : SbDot.done),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                b.name,
                                overflow: TextOverflow.ellipsis,
                                style: SbTheme.sans(fontSize: 15, height: 20 / 15, color: c.text),
                              ),
                              Text(
                                b.host,
                                overflow: TextOverflow.ellipsis,
                                style: SbTheme.mono(fontSize: 11, height: 16 / 11, color: c.textDim),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(width: 12),
                        Text(
                          b.revoked
                              ? l10n.connectRevoked
                              : b.current
                              ? l10n.connectCurrent
                              : l10n.connectPairedOn(b.pairedAt.toLocal()),
                          style: SbTheme.mono(fontSize: 12, color: c.textDim),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
