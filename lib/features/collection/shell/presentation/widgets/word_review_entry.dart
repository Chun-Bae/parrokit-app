import 'package:flutter/material.dart';
import 'package:parrokit/core/content/my_word_store.dart';
import 'package:parrokit/core/content/word_review_store.dart';
import 'package:parrokit/core/shared/widgets/app_bottom_sheet.dart';
import 'package:parrokit/core/shared/widgets/reward_celebration.dart';
import 'package:parrokit/features/collection/shell/presentation/widgets/word_collection_preview.dart';

/// 오늘 다시 볼 단어와 그 복습 기록.
@immutable
class DueWords {
  const DueWords({required this.words, required this.reviews});

  const DueWords.none()
      : words = const [],
        reviews = const {};

  /// 오늘 볼 단어만. 기한이 지난 것부터다(`WordReviewStore.dueWords` 순서).
  final List<MyWord> words;

  /// 그 단어들의 복습 기록. 복습 창이 다음 간격을 계산할 때 쓴다.
  final Map<String, WordReview> reviews;

  int get count => words.length;
  bool get isEmpty => words.isEmpty;
}

/// 이미 읽어 둔 단어·기록에서 오늘 볼 것을 고른다.
///
/// **기한 판단은 여기 한 줄뿐이다.** 보관함은 목록을 이미 들고 있어서 다시
/// 읽을 까닭이 없고(읽으면 화면을 그릴 때마다 기기를 뒤진다), 홈은 들고
/// 있지 않아 [loadDueWords]로 읽는다. 둘이 저마다 기한을 판단하면 한쪽만
/// 고쳐져 숫자가 갈라진다.
DueWords dueFrom({
  required List<MyWord> words,
  required Map<String, WordReview> reviews,
  DateTime? now,
}) =>
    DueWords(
      words: WordReviewStore.dueWords(words, reviews, now ?? DateTime.now()),
      reviews: reviews,
    );

/// 복습 창을 연다. **여는 자리는 이 함수 하나다.**
///
/// 보관함 단어 탭과 홈의 덱이 같이 쓴다. 창을 띄우는 꼴(바텀시트인지, 어떤
/// 값을 넘기는지)이 두 곳에 적히면 한쪽만 고쳐져 갈라진다.
///
/// 끝내지 않고 닫으면 푼 문제 수를 크래커 덮개와 같은 꼴로 띄운다(사용자
/// 요청 2026-12-08). 전에는 토스트 한 줄이었다.
Future<void> openWordReview(
  BuildContext context, {
  required String accountId,
  required DueWords due,
}) async {
  final progress = WordReviewProgress();
  await showAppSheet<void>(
    context: context,
    builder: (_) => WordReviewSheet(
      accountId: accountId,
      words: due.words,
      reviews: due.reviews,
      progress: progress,
    ),
  );
  // 창에서 쓴 기록을 한 번에 알린다(답마다 알리면 단어를 그만큼 다시 읽는다).
  if (progress.writes.isNotEmpty) {
    await Future.wait(progress.writes);
    WordReviewStore.notifyChanged();
  }
  final message = progress.unfinishedMessage;
  if (message == null || !context.mounted) return;
  await showDoneCelebration(context, title: '수고했어요!', text: message);
}
