import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:parrokit/core/content/my_sentence_store.dart';
import 'package:parrokit/core/content/sentence_topic_label.dart';
import 'package:parrokit/core/shared/theme/components/typography/app_texts_theme.dart';
import 'package:parrokit/core/shared/utils/action_failed_text.dart';
import 'package:parrokit/core/shared/widgets/app_bottom_sheet.dart';

/// 창의 첫 줄.
const String wordExampleAddLabel = '내 문장에 추가';

/// 같은 문장이 이미 내 문장에 있을 때의 첫 줄(눌리지 않는다).
const String wordExampleAlreadyLabel = '내 문장에 있어요';

/// 방금 담았을 때의 첫 줄. 잠깐 보이고 창이 닫힌다.
const String wordExampleAddedLabel = '내 문장에 담았어요';

/// 결과를 보여 준 뒤 창을 닫기까지.
const Duration wordExampleDoneStay = Duration(milliseconds: 900);

/// 단어의 예문을 길게 눌렀을 때 뜨는 창(사용자 요청 2026-12-28: "단어에 들어간
/// 예문 꾹 누르면 문장에 추가할 수 있는 안내 뜨게 하자").
///
/// 예문은 단어 안에만 있어서 앵무새가 말하지도, 따라 말하지도 못했다. 내 문장에
/// 담으면 다른 문장과 똑같이 연습한다. 전에는 길게 누르면 글자를 골라 복사했다.
/// 복사는 이 창의 둘째 줄로 남긴다.
Future<void> showWordExampleActions(
  BuildContext context, {
  required String accountId,
  required String language,
  required String text,
  String translation = '',
  String topic = '',
  String author = '',
}) async {
  final sentence = text.trim();
  if (sentence.isEmpty) return;
  var already = false;
  try {
    already = await MySentenceStore.findSame(accountId,
            language: language, text: sentence) !=
        null;
  } catch (_) {
    // 못 읽으면 없는 것으로 본다. 담을 때 같은 문장은 한 번 더 걸러진다.
  }
  if (!context.mounted) return;
  await showAppSheet<void>(
    context: context,
    fullHeight: false,
    scrolls: true,
    builder: (_) => _WordExampleActions(
      accountId: accountId,
      language: language,
      text: sentence,
      translation: translation.trim(),
      topic:
          pickableSentenceTopics.contains(topic) ? topic : myOwnSentenceTopic,
      author: author,
      already: already,
    ),
  );
}

class _WordExampleActions extends StatefulWidget {
  const _WordExampleActions({
    required this.accountId,
    required this.language,
    required this.text,
    required this.translation,
    required this.topic,
    required this.author,
    required this.already,
  });

  final String accountId;
  final String language;
  final String text;
  final String translation;
  final String topic;
  final String author;
  final bool already;

  @override
  State<_WordExampleActions> createState() => _WordExampleActionsState();
}

class _WordExampleActionsState extends State<_WordExampleActions> {
  late bool _already = widget.already;
  bool _busy = false;

  /// 방금 한 일. 그 줄의 글이 이 말로 바뀌고 잠깐 뒤 창이 닫힌다. 알림(SnackBar)은
  /// 단어 창 뒤에 가려 안 보였다(에뮬레이터에서 봄).
  String? _added;
  String? _copied;

  Future<void> _closeSoon() async {
    await Future<void>.delayed(wordExampleDoneStay);
    if (mounted) Navigator.pop(context);
  }

  Future<void> _add() async {
    if (_busy || _already) return;
    setState(() => _busy = true);
    try {
      final added = await MySentenceStore.add(
        widget.accountId,
        language: widget.language,
        text: widget.text,
        translation: widget.translation,
        topic: widget.topic,
        author: widget.author,
      );
      if (!mounted) return;
      setState(() {
        _already = true;
        _added = added ? wordExampleAddedLabel : wordExampleAlreadyLabel;
      });
      unawaited(_closeSoon());
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _added = sentenceSaveFailedMessage;
      });
    }
  }

  Future<void> _copy() async {
    await Clipboard.setData(ClipboardData(text: widget.text));
    if (!mounted) return;
    setState(() => _copied = '복사했어요');
    unawaited(_closeSoon());
  }

  @override
  Widget build(BuildContext context) {
    final done = Theme.of(context).colorScheme.primary;
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(8, 0, 8, 12),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
              child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(widget.text,
                        style: context.texts.bodyLarge
                            .copyWith(fontWeight: FontWeight.w700)),
                    if (widget.translation.isNotEmpty) ...[
                      const SizedBox(height: 2),
                      Text(widget.translation, style: context.texts.bodySmall),
                    ],
                  ]),
            ),
            Semantics(
              liveRegion: _added != null,
              child: ListTile(
                key: const ValueKey('word-example-add'),
                enabled: !_already && !_busy,
                leading: Icon(
                    _added == wordExampleAddedLabel
                        ? Icons.check_rounded
                        : Icons.add_rounded,
                    color: _added == wordExampleAddedLabel ? done : null),
                title: Text(_added ??
                    (_already ? wordExampleAlreadyLabel : wordExampleAddLabel)),
                onTap: _add,
              ),
            ),
            Semantics(
              liveRegion: _copied != null,
              child: ListTile(
                key: const ValueKey('word-example-copy'),
                enabled: _copied == null,
                leading: Icon(
                    _copied == null ? Icons.copy_rounded : Icons.check_rounded,
                    color: _copied == null ? null : done),
                title: Text(_copied ?? '복사'),
                onTap: _copy,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
