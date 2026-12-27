// 문장 복습(사용자 요청 2026-12-02: "문장도 단어처럼 복습 프로세스 만들자. 단어에
// 이미 있으니까 같은 거 가져와서 쓰면 되겠네").
//
// 단어 복습과 **같은 간격 규칙(SM-2)과 같은 기록 꼴**을 쓴다(`SpacedReviewBook`).
// 다른 것은 키 앞머리와 '바뀌었다' 알림뿐이다. 문장을 보고 뜻을 떠올린 뒤
// 다시/알아요/쉬워요를 고르면 다음에 나올 날이 정해진다.

import 'package:flutter/foundation.dart';

import 'package:parrokit/core/content/default_conversation_sentences.dart';
import 'package:parrokit/core/content/spaced_review_book.dart';
import 'package:parrokit/core/content/word_review_store.dart';

class SentenceReviewStore {
  SentenceReviewStore._();

  /// 이 저장소 키의 앞머리. `progress_transfer.dart`의 문장 갈래 목록에도 있다
  /// (백업·이어받기에 담긴다). 판을 올리면 그 목록도 함께 고친다.
  static const String keyPrefix = 'parrokit.sentence_reviews.v1.';

  /// 복습 기록이 바뀌면 오른다. 문장 목록의 '오늘 복습' 수가 듣는다.
  static final ValueNotifier<int> revision = ValueNotifier<int>(0);

  static final SpacedReviewBook book =
      SpacedReviewBook(keyPrefix: keyPrefix, revision: revision);

  static Future<Map<String, WordReview>> loadAll(String accountId) =>
      book.loadAll(accountId);

  static Future<WordReview> record(
    String accountId,
    String sentenceId, {
    required ReviewRating rating,
    DateTime? now,
    bool notify = true,
    void Function(WordReview? before)? onBefore,
  }) =>
      book.record(accountId, sentenceId,
          rating: rating, now: now, notify: notify, onBefore: onBefore);

  /// [now] 기준으로 복습할 문장. 기한이 지난 것부터, 처음 보는 문장은 뒤에.
  static List<DefaultConversationSentence> dueSentences(
    List<DefaultConversationSentence> sentences,
    Map<String, WordReview> reviews,
    DateTime now,
  ) =>
      SpacedReviewBook.dueOf(sentences, (s) => s.id, reviews, now);
}
