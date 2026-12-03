import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:swarmbox_ui/swarmbox_ui.dart';

import '../../../core/l10n/l10n.dart';
import '../application/sysop_home_provider.dart';
import '../domain/turn.dart';
import 'command_words.dart';

/// The sysop asks (screen 03), in the conversation: the question, its time left, one row per option, or an answer in
/// your words. Leaving it does not answer it. What goes wrong is said under it.
class QuestionBlock extends ConsumerStatefulWidget {
  const QuestionBlock({super.key, required this.question});

  final SysopQuestion question;

  @override
  ConsumerState<QuestionBlock> createState() => _QuestionBlockState();
}

class _QuestionBlockState extends ConsumerState<QuestionBlock> {
  final _words = TextEditingController();
  bool _busy = false;
  String? _failure;

  @override
  void dispose() {
    _words.dispose();
    super.dispose();
  }

  Future<void> _answer(String text) async {
    if (_busy || text.trim().isEmpty) return;
    setState(() {
      _busy = true;
      _failure = null;
    });
    try {
      await ref.read(sysopCommandsProvider).answer(widget.question.questionId, text.trim());
      _words.clear();
    } on CommandFailure catch (f) {
      if (mounted) _failure = context.failureWords(f.kind);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = SbColors.of(context);
    final l10n = context.l10n;
    final q = widget.question;
    final left = ref.watch(timeLeftProvider(q.deadline));
    final unable = ref.watch(unableProvider);
    final can = unable == null && !_busy;
    return SbDecisionBlock(
      key: Key('question-${q.questionId}'),
      question: q.text,
      timeLeft: left == null ? null : '${left.inMinutes}:${(left.inSeconds % 60).toString().padLeft(2, '0')}',
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (final (i, option) in q.options.indexed)
            // .opt: one row per option, 44 high, a hairline between, chevron on the right.
            InkWell(
              key: Key('option-$i'),
              borderRadius: BorderRadius.circular(8),
              onTap: can ? () => _answer(option) : null,
              child: Container(
                constraints: const BoxConstraints(minHeight: 44),
                alignment: Alignment.centerLeft,
                decoration: BoxDecoration(
                  border: i == 0 ? null : Border(top: BorderSide(color: c.separator)),
                ),
                child: Row(
                  children: [
                    Expanded(
                      child: Text(
                        option, // mono 12.5/19
                        style: SbTheme.mono(fontSize: 12.5, height: 19 / 12.5, color: can ? c.text : c.textDim),
                      ),
                    ),
                    const SizedBox(width: 8),
                    SbIcon('chev-right', size: 12, color: can ? c.textDim : c.textDim.withValues(alpha: 0.4)),
                  ],
                ),
              ),
            ),
          const SizedBox(height: 8),
          // .free: the answer in your words
          Container(
            constraints: const BoxConstraints(minHeight: 44),
            padding: const EdgeInsets.fromLTRB(12, 0, 4, 0),
            alignment: Alignment.centerLeft,
            decoration: BoxDecoration(
              color: c.quiet,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: c.separator),
            ),
            child: Row(
              children: [
                Expanded(
                  child: TextField(
                    key: const Key('answer-words'),
                    controller: _words,
                    enabled: can,
                    textInputAction: TextInputAction.send,
                    onSubmitted: _answer,
                    cursorColor: c.accent,
                    style: SbTheme.sans(fontSize: 14, color: c.text),
                    decoration: InputDecoration(
                      isCollapsed: true,
                      border: InputBorder.none,
                      hintText: l10n.answerInWords,
                      hintStyle: SbTheme.sans(fontSize: 14, color: c.textDim),
                    ),
                  ),
                ),
                ListenableBuilder(
                  listenable: _words,
                  builder: (context, _) {
                    if (_words.text.trim().isEmpty) return const SizedBox(width: 8);
                    return IconButton(
                      key: const Key('answer-send'),
                      tooltip: l10n.dockSend,
                      constraints: const BoxConstraints.tightFor(width: 34, height: 34),
                      padding: EdgeInsets.zero,
                      style: IconButton.styleFrom(
                        backgroundColor: c.accentStrong,
                        foregroundColor: c.onAccentStrong,
                        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                      ),
                      onPressed: can ? () => _answer(_words.text) : null,
                      icon: SbIcon('send', size: 15, color: c.onAccentStrong),
                    );
                  },
                ),
              ],
            ),
          ),
        ],
      ),
      footer: _busy ? l10n.sending : (_failure ?? (unable == null ? null : context.unableWords(unable))),
      footerAlarm: _failure != null && !_busy,
    );
  }
}
