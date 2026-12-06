import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:swarmbox_ui/swarmbox_ui.dart';

import '../../../core/feedback/haptics.dart';
import '../../../core/l10n/l10n.dart';
import '../../../core/layout/adaptive_scaffold.dart';
import '../../../router/routes.dart';
import '../../common/presentation/back_to_sysop.dart';
import '../../common/presentation/screen_anchor.dart';
import '../../onboarding/application/onboarding_provider.dart';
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

  /// The demo box, in the app: home shows it at once (a pushed Connect goes home to it). It is the demo's story, the
  /// one a store reviewer can follow (M80; demoLinkFactoryProvider).
  void _tryDemo() {
    ref.read(hapticsProvider).selection();
    ref.read(demoActionsProvider).enter();
    if (!widget.home && mounted) context.go(Routes.sysop);
  }

  @override
  Widget build(BuildContext context) {
    final c = SbColors.of(context);
    final l10n = context.l10n;
    final boxes = ref.watch(boxEntriesProvider);
    final inDemo = ref.watch(inDemoProvider);
    final fine = SbTheme.mono(fontSize: 11, height: 16 / 11, color: c.textDim);
    return ScreenAnchor(
      ScreenIds.connect,
      child: Scaffold(
        body: AdaptiveSafeArea(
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
                              child: Semantics(identifier: 'connect.with-code', child: Text(l10n.connectWithCode)),
                            ),
                          // The second way in: the demo box, for a first look or a store review (no box needed).
                          if (!_form && !inDemo) ...[
                            const SizedBox(height: 8),
                            TextButton(
                              key: const Key('connect-try-demo'),
                              style: TextButton.styleFrom(
                                minimumSize: const Size.fromHeight(48),
                                foregroundColor: c.accent,
                                textStyle: SbTheme.sans(fontSize: 15, fontWeight: FontWeight.w600),
                                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                              ),
                              onPressed: _tryDemo,
                              child: Semantics(identifier: 'connect.try-demo', child: Text(l10n.onboardingTryDemo)),
                            ),
                          ],
                          if (boxes.isNotEmpty) ...[
                            const SizedBox(height: 24),
                            _KnownBoxes(boxes: boxes, onLinked: _linked),
                          ],
                          const SizedBox(height: 16),
                          // Fine print: mono 11/16, dim, centred.
                          Text(
                            l10n.connectFineAccess,
                            key: const Key('connect-fine'),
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
  TextEditingController? _name;

  @override
  void dispose() {
    _address.dispose();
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
    final typed = _name!.text.replaceAll(_unshown, '').trim();
    final name = typed.isEmpty ? _defaultName(context) : typed;
    final ok = await ref.read(connectControllerProvider.notifier).pair(address: _address.text, deviceName: name);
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
          const SizedBox(height: 12),
          _Field(
            key: const Key('connect-name'),
            controller: name,
            label: switch (ref.read(devicePlatformProvider)) {
              DevicePlatform.ios || DevicePlatform.android => l10n.connectDeviceName,
              _ => l10n.connectDeviceNameOther,
            },
            onChanged: typing,
            maxLength: _deviceNameMax,
            formatters: [FilteringTextInputFormatter.deny(_unshown)],
          ),
          if (state.failure != null) ...[
            const SizedBox(height: 12),
            Text(
              _failureText(context, state.failure!, state.detail),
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
            child: Semantics(
              identifier: 'connect.pair',
              child: Text(state.busy ? l10n.connectPairing : l10n.connectPair),
            ),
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

String _failureText(BuildContext context, PairFailure failure, String? detail) {
  final l10n = context.l10n;
  return switch (failure) {
    PairFailure.badAddress => l10n.pairBadAddress,
    PairFailure.boxTooOld => l10n.pairBoxTooOld,
    PairFailure.unreachable => l10n.pairUnreachable,
    PairFailure.notABox => l10n.pairNotABox,
    PairFailure.busy => l10n.pairBusy,
    PairFailure.signInUnfinished => l10n.pairSignInUnfinished,
    PairFailure.refused => l10n.pairRefused,
    PairFailure.full => l10n.pairFull(detail ?? ''),
  };
}

/// What the box refuses in a device's name (the gateway's `SHOWN_NAME`): control and format characters.
final _unshown = RegExp(r'[\p{Cc}\p{Cf}]', unicode: true);

/// The longest device name the box accepts (`pair-request`).
const _deviceNameMax = 64;

/// A field of the form: label above, a filled box (surface-2, radius 12), no outline; with [maxLength], a counter under
/// it.
class _Field extends StatelessWidget {
  const _Field({
    super.key,
    required this.controller,
    required this.label,
    this.hint,
    this.keyboard,
    this.onChanged,
    this.maxLength,
    this.formatters,
  });

  final TextEditingController controller;
  final String label;
  final String? hint;
  final TextInputType? keyboard;
  final ValueChanged<String>? onChanged;
  final int? maxLength;
  final List<TextInputFormatter>? formatters;

  @override
  Widget build(BuildContext context) {
    final c = SbColors.of(context);
    final style = SbTheme.sans(fontSize: 15, height: 22 / 15, color: c.text);
    final field = TextField(
      controller: controller,
      onChanged: onChanged,
      keyboardType: keyboard,
      maxLength: maxLength,
      inputFormatters: formatters,
      // The counter shows "7/64"; a screen reader hears the same count ("7 of 64 characters"), not what is left.
      buildCounter: maxLength == null
          ? null
          : (context, {required currentLength, required isFocused, required maxLength}) => Text(
              '$currentLength/$maxLength',
              semanticsLabel: context.l10n.onboardingCounter(currentLength, maxLength ?? 0),
              style: SbTheme.mono(fontSize: 11, height: 16 / 11, color: SbColors.of(context).textDim),
            ),
      autocorrect: false,
      enableSuggestions: false,
      style: style,
      cursorColor: c.accent,
      decoration: InputDecoration(
        hintText: hint,
        hintStyle: style.copyWith(color: c.textDim),
        counterStyle: SbTheme.mono(fontSize: 11, height: 16 / 11, color: c.textDim),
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
                              if (b.revoked)
                                Text(
                                  l10n.connectRevoked,
                                  style: SbTheme.mono(fontSize: 11, height: 16 / 11, color: c.textDim),
                                ),
                            ],
                          ),
                        ),
                        const SizedBox(width: 12),
                        // Unpaired by the box, the line can only be forgotten: nothing usable is lost, so no confirm.
                        if (b.revoked)
                          TextButton(
                            key: Key('forget-${b.boxId}'),
                            style: TextButton.styleFrom(
                              foregroundColor: c.accent,
                              textStyle: SbTheme.sans(fontSize: 14, fontWeight: FontWeight.w600),
                            ),
                            onPressed: () => ref.read(connectControllerProvider.notifier).forget(b.boxId),
                            child: Text(l10n.forgetConfirm, semanticsLabel: l10n.connectForgetBox(b.name)),
                          )
                        else
                          Text(
                            b.current ? l10n.connectCurrent : l10n.connectPairedOn(b.pairedAt.toLocal()),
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
