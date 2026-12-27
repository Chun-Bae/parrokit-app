// 홈의 언어 고르기 옆 '다른 언어 복습 N'(손님 눈 목록 38 '제2', 12-26).
//
// 영어를 보는 동안 일본어 복습이 밀려도 홈에서는 알 길이 없었다.
//
// 실행: flutter test test/features/home/other_language_reviews_test.dart
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:parrokit/core/content/my_sentence_store.dart';
import 'package:parrokit/core/content/my_word_store.dart';
import 'package:parrokit/core/content/word_review_store.dart';
import 'package:parrokit/core/shared/theme/app_theme.dart';
import 'package:parrokit/features/home/dashboard/presentation/widgets/other_language_reviews.dart';
import 'package:shared_preferences/shared_preferences.dart';

MyWord _word(String word, String language) => MyWord(
    id: MyWordStore.idFor(language, word),
    language: language,
    word: word,
    meaning: '뜻');

void main() {
  late String picked;
  late ValueNotifier<int> refresh;

  setUp(() {
    MyWordStore.cloud = null;
    MySentenceStore.cloud = null;
    picked = '영어';
    refresh = ValueNotifier(0);
  });

  Future<void> save(List<MyWord> words) async {
    SharedPreferences.setMockInitialValues({
      'parrokit.my_words.v1.guest':
          jsonEncode([for (final w in words) w.toJson()]),
    });
  }

  Future<void> pump(WidgetTester tester) async {
    await tester.pumpWidget(MaterialApp(
      theme: AppTheme.light,
      home: Scaffold(
        body: StatefulBuilder(
          builder: (_, setState) => OtherLanguageReviews(
            accountId: 'guest',
            language: picked,
            onPick: (v) => setState(() => picked = v),
            refresh: refresh,
          ),
        ),
      ),
    ));
    await tester.pumpAndSettle();
  }

  testWidgets('고르지 않은 언어의 복습만 보이고, 누르면 그 언어로 바뀐다', (tester) async {
    await save([
      _word('apple', '영어'),
      _word('水', '일본어'),
      _word('犬', '일본어'),
    ]);
    await pump(tester);
    expect(find.text('🇯🇵'), findsOneWidget);
    expect(find.text('복습 2'), findsOneWidget);
    expect(find.text('🇺🇸'), findsNothing);
    expect(find.bySemanticsLabel('일본어 오늘 복습 2개, 일본어로 바꾸기'), findsOneWidget);
    expect(
        tester.getSize(find.byType(InkWell)).height, greaterThanOrEqualTo(40));

    await tester.tap(find.text('복습 2'));
    await tester.pumpAndSettle();
    expect(picked, '일본어');
    expect(find.text('🇯🇵'), findsNothing);
    expect(find.text('🇺🇸'), findsOneWidget);
    expect(find.text('복습 1'), findsOneWidget);
  });

  testWidgets('한 언어만 배우면 아무것도 없다', (tester) async {
    await save([_word('apple', '영어')]);
    await pump(tester);
    expect(find.byType(InkWell), findsNothing);
  });

  testWidgets('복습을 마치면 사라진다', (tester) async {
    await save([_word('水', '일본어')]);
    await pump(tester);
    expect(find.text('복습 1'), findsOneWidget);
    await WordReviewStore.record('guest', MyWordStore.idFor('일본어', '水'),
        rating: ReviewRating.known);
    await tester.pump(const Duration(seconds: 1));
    await tester.pumpAndSettle();
    expect(find.byType(InkWell), findsNothing);
  });

  testWidgets('서버에서 받아 온 뒤에 다시 센다', (tester) async {
    await save([]);
    await pump(tester);
    expect(find.byType(InkWell), findsNothing);
    (await SharedPreferences.getInstance()).setString(
        'parrokit.my_words.v1.guest', jsonEncode([_word('水', '일본어').toJson()]));
    refresh.value++;
    await tester.pump(const Duration(seconds: 1));
    await tester.pumpAndSettle();
    expect(find.text('복습 1'), findsOneWidget);
  });
}
