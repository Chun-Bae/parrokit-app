import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:parrokit/core/content/add_sentence_controller.dart'
    show sentenceMaxLength;
import 'package:parrokit/core/content/default_conversation_sentences.dart';
import 'package:parrokit/core/content/loose_match.dart';
import 'package:parrokit/core/content/my_sentence_store.dart';
import 'package:parrokit/core/content/pasted_text.dart';
import 'package:parrokit/core/content/sentence_activity_store.dart';
import 'package:parrokit/data/local/app_database.dart';

/// 클립의 자막 줄을 내 문장으로 담고, 어느 줄이 담겨 있는지 안다.
///
/// 전에는 줄에서 단어만 담을 수 있어, 마음에 드는 줄은 외워 두었다가 문장 추가
/// 창에 손으로 적어야 했다(손님 눈 목록 48 '르3', 12-27).
class LineSentences extends ChangeNotifier {
  LineSentences({required this.accountId, this.author = ''}) {
    SentenceActivityStore.revision.addListener(_reload);
    unawaited(load());
  }

  final String accountId;

  /// 담은 문장에 남길 내 닉네임.
  final String author;

  Map<String, DefaultConversationSentence> _mine = const {};
  final _saving = <String>{};
  int _asked = 0;
  bool _closed = false;

  void _reload() => unawaited(load());

  Future<void> load() async {
    final asked = ++_asked;
    try {
      final all = await MySentenceStore.loadSoon(accountId);
      if (_closed || asked != _asked) return;
      _mine = {for (final s in all) sameSentenceKey(s.text): s};
      notifyListeners();
    } catch (_) {/* 표시만 없고 담는 것은 그대로 된다. */}
  }

  /// 그 줄로 담아 둔 내 문장. 없으면 null.
  DefaultConversationSentence? savedOf(Segment segment) =>
      _mine[sameSentenceKey(tidyPastedText(segment.original))];

  /// 한 번에 담기에는 긴 줄인지. 문장 추가 창에서 줄여 담는다.
  static bool tooLong(Segment segment) =>
      tidyPastedText(segment.original).length > sentenceMaxLength;

  /// 줄을 담고 담긴 문장을 준다. 이미 담는 중이거나 담겨 있으면 null.
  Future<DefaultConversationSentence?> save(
    Segment segment, {
    required String language,
  }) async {
    final text = tidyPastedText(segment.original);
    final key = sameSentenceKey(text);
    if (key.isEmpty || !_saving.add(key)) return null;
    try {
      final same = await MySentenceStore.findSame(accountId,
          language: language, text: text);
      if (same != null) {
        await load();
        return null;
      }
      final added = await MySentenceStore.add(
        accountId,
        language: language,
        text: text,
        translation: segment.trans,
        pronunciation: segment.pron,
        author: author,
      );
      await load();
      return added ? _mine[key] : null;
    } finally {
      _saving.remove(key);
    }
  }

  @override
  void dispose() {
    _closed = true;
    SentenceActivityStore.revision.removeListener(_reload);
    super.dispose();
  }
}
