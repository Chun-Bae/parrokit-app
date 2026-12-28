// 단어 복습에서 뜻을 펼치면 예문의 뜻도 함께 나온다(12-29 아이폰).
//
// 전에는 예문만 나와서, 모르는 문장이면 창을 닫고 단어를 찾아 열어야 했다.
//
// 실행: flutter test test/features/collection/word_review_example_test.dart
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:parrokit/core/content/my_word_store.dart';
import 'package:parrokit/core/shared/theme/app_theme.dart';
import 'package:parrokit/features/collection/shell/presentation/widgets/word_collection_preview.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
            const MethodChannel('flutter_tts'), (_) async => 1);
  });

  final meaning = find.byKey(const ValueKey('review-example-meaning'));
  final reveal = find.byKey(const ValueKey('reveal-word'));
  final known = find.byKey(const ValueKey('review-known'));

  Future<void> open(WidgetTester tester, {String translation = ''}) async {
    await tester.pumpWidget(MaterialApp(
        theme: AppTheme.light,
        home: Scaffold(
            body: Align(
                alignment: Alignment.topCenter,
                child: WordReviewSheet(accountId: 'guest', words: [
                  MyWord(
                      id: 'a',
                      language: '영어',
                      word: 'trend',
                      meaning: '경향',
                      example: 'This style is a new trend.',
                      exampleTranslation: translation),
                ])))));
    await tester.pumpAndSettle();
  }

  testWidgets('뜻을 펼치기 전에는 없고, 펼치면 예문 아래에 나온다', (tester) async {
    await open(tester, translation: '이 스타일은 새로운 유행이에요.');
    expect(meaning, findsNothing);
    final before = tester.getTopLeft(reveal);

    await tester.tap(reveal);
    await tester.pumpAndSettle();
    expect(tester.widget<Text>(meaning).data, '이 스타일은 새로운 유행이에요.');
    expect(
        tester.getTopLeft(meaning).dy,
        greaterThan(
            tester.getTopLeft(find.text('This style is a new trend.')).dy));
    // 한 줄 늘어도 아래 단추는 그 자리다.
    expect(tester.getTopLeft(known).dy, before.dy);
  });

  testWidgets('예문의 뜻을 적지 않았으면 예문만 나온다', (tester) async {
    await open(tester, translation: ' ');
    await tester.tap(reveal);
    await tester.pumpAndSettle();
    expect(find.text('This style is a new trend.'), findsOneWidget);
    expect(meaning, findsNothing);
  });
}
