// 따라 말하기에서 점수가 낮았던 문장만 다시 해 보려는 사람(12-27, 손님 눈 목록 47
// '추3').
//
// 실행: flutter test test/features/collection/low_score_sentence_filter_test.dart
import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:parrokit/core/app/config/app_config.dart';
import 'package:parrokit/core/content/my_sentence_store.dart';
import 'package:parrokit/core/content/practice_log.dart';
import 'package:parrokit/core/content/sentence_topic_label.dart';
import 'package:parrokit/core/content/shared_sentence_repository.dart';
import 'package:parrokit/core/speech/speech_match.dart';
import 'package:parrokit/features/collection/shell/presentation/widgets/sentence_collection_preview.dart';
import 'package:shared_preferences/shared_preferences.dart';

Finder chip(String label) => find.widgetWithText(ChoiceChip, label);

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    AppConfig.homeLanguage = '영어';
    MySentenceStore.cloud = null;
  });

  String idOf(String text) => MySentenceStore.idFor('영어', text);

  Future<void> say(String text, double score) => PracticeLogStore.add(
      'guest',
      PracticeAttempt(
        at: DateTime.now(),
        sentenceId: idOf(text),
        score: score,
        heard: 'x',
        success: score >= speechPassScore,
        durationMs: 1000,
      ));

  Future<void> open(WidgetTester tester, {bool explore = false}) async {
    await tester.pumpWidget(MaterialApp(
        home: Scaffold(
            body: SentenceCollectionPreview(
                repository: FirestoreSharedSentenceRepository(
                    firestore: FakeFirebaseFirestore()),
                exploreOnly: explore))));
    await tester.pumpAndSettle();
  }

  test('칩에 적은 점수가 따라 말하기 통과선과 같다', () {
    expect(lowScoreSentenceChip, '${(speechPassScore * 100).round()}점 아래');
  });

  testWidgets('점수가 낮은 순으로 모으고, 다시 말해 통과하면 빠진다', (tester) async {
    for (final text in ['Good morning', 'See you', 'Take care', 'Nice one']) {
      await MySentenceStore.add('guest',
          language: '영어', text: text, translation: '뜻 $text');
    }
    await say('Good morning', 0.7);
    await say('See you', 0.4);
    await say('Take care', 0.95);
    await open(tester);
    expect(find.text('40점'), findsNothing);

    await tester.tap(chip(lowScoreSentenceChip));
    await tester.pumpAndSettle();
    expect(find.text('Take care'), findsNothing);
    expect(find.text('Nice one'), findsNothing);
    expect(find.text('40점'), findsOneWidget);
    expect(tester.getTopLeft(find.text('See you')).dy,
        lessThan(tester.getTopLeft(find.text('Good morning')).dy));

    await say('See you', 0.9);
    await tester.pumpAndSettle();
    expect(find.text('See you'), findsNothing);
    await say('Good morning', 0.8);
    await tester.pumpAndSettle();
    expect(find.text('80점 아래인 문장이 없어요'), findsOneWidget);
    await tester.tap(find.text('전체 보기'));
    await tester.pumpAndSettle();
    expect(find.text('See you'), findsOneWidget);
    expect(chip(lowScoreSentenceChip), findsNothing);
  });

  testWidgets('둘러보기 화면에는 이 칩이 없다', (tester) async {
    await MySentenceStore.add('guest',
        language: '영어', text: 'See you', translation: '또 봐');
    await say('See you', 0.4);
    await open(tester, explore: true);
    expect(chip(lowScoreSentenceChip), findsNothing);
  });
}
