// 오늘 복습을 한 판 20장으로 끊고 이어서 하기(사용자 요청 2026-12-25).
//
// 전에는 단어 500개를 불러오면 514장이 한 판으로 나왔다.
//
// 실행: flutter test test/features/collection/review_batch_test.dart
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:parrokit/core/content/default_conversation_sentences.dart';
import 'package:parrokit/core/content/my_word_store.dart';
import 'package:parrokit/core/content/practice_reward.dart';
import 'package:parrokit/core/content/review_batch.dart';
import 'package:parrokit/core/shared/theme/app_theme.dart';
import 'package:parrokit/core/shared/widgets/app_bottom_sheet.dart';
import 'package:parrokit/features/collection/shell/presentation/widgets/sentence_review_sheet.dart';
import 'package:parrokit/features/collection/shell/presentation/widgets/word_collection_preview.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
            const MethodChannel('flutter_tts'), (_) async => 1);
  });

  group('끊는 규칙', () {
    test('스무 장씩이고, 다섯 장까지는 넘쳐도 끊지 않는다', () {
      expect(nextReviewBatch(0), 0);
      expect(nextReviewBatch(8), 8);
      expect(nextReviewBatch(20), 20);
      expect(nextReviewBatch(25), 25, reason: '20장과 5장으로 나누지 않는다');
      expect(nextReviewBatch(26), 20);
      expect(nextReviewBatch(514), 20);
    });

    test('차례를 지켜 앞에서부터 떼고, 이어 떼면 빠지거나 겹치는 것이 없다', () {
      final all = List.generate(67, (i) => i);
      final seen = <int>[];
      var left = all;
      final sizes = <int>[];
      while (left.isNotEmpty) {
        final next = splitReviewBatch(left);
        seen.addAll(next.batch);
        sizes.add(next.batch.length);
        left = next.rest;
      }
      expect(seen, all);
      expect(sizes, [20, 20, 20, 7]);
    });
  });

  String textOf(WidgetTester tester, String key) =>
      tester.widget<Text>(find.byKey(ValueKey(key))).data!;

  group('문장 복습', () {
    Future<void> open(WidgetTester tester, int count) async {
      await tester.pumpWidget(MaterialApp(
        theme: AppTheme.light,
        home: Scaffold(
          body: Align(
            alignment: Alignment.topCenter,
            child: SentenceReviewSheet(accountId: 'guest', sentences: [
              for (var i = 0; i < count; i++)
                DefaultConversationSentence(
                    id: 's$i',
                    language: '영어',
                    text: 'Sentence $i',
                    translation: '뜻 $i',
                    pronunciation: '',
                    topic: '일상'),
            ]),
          ),
        ),
      ));
      await tester.pump();
    }

    Future<void> answer(WidgetTester tester, {bool again = false}) async {
      await tester.tap(find.byKey(const ValueKey('reveal-sentence')));
      await tester.pump();
      await tester.tap(find.byKey(
          ValueKey(again ? 'sentence-review-again' : 'sentence-review-known')));
      await tester.pump();
    }

    testWidgets('많으면 1 / 20으로 시작하고, 끝나면 이어서 더 할 수 있다', (tester) async {
      await open(tester, 60);
      expect(find.text('1 / 20'), findsOneWidget);
      for (var i = 0; i < 20; i++) {
        await answer(tester);
      }
      expect(textOf(tester, 'sentence-review-done'), '20개를 마쳤어요');
      expect(
          textOf(tester, 'sentence-review-tally'), '알아요 20개 · 다시 0개 · 남은 40개');

      await tester.tap(find.text('20개 더 하기'));
      await tester.pump();
      expect(find.text('1 / 20'), findsOneWidget);
      expect(textOf(tester, 'sentence-review-text'), 'Sentence 20');
    });

    testWidgets('마지막 판까지 하면 오늘 것을 마쳤다고 하고 더 하기가 없다', (tester) async {
      await open(tester, 30);
      for (var i = 0; i < 20; i++) {
        await answer(tester);
      }
      await tester.tap(find.text('10개 더 하기'));
      await tester.pump();
      for (var i = 0; i < 10; i++) {
        await answer(tester);
      }
      expect(textOf(tester, 'sentence-review-done'), '오늘 문장 복습을 마쳤어요');
      expect(find.byKey(const ValueKey('sentence-review-next-batch')),
          findsNothing);
    });

    testWidgets("'다시' 고른 채 넘어가면 그 문장이 맨 뒤에 다시 나온다", (tester) async {
      await open(tester, 30);
      await answer(tester, again: true); // Sentence 0
      for (var i = 0; i < 19; i++) {
        await answer(tester);
      }
      // 다시 볼 것이 먼저라 그쪽이 채운 단추다.
      expect(find.widgetWithText(FilledButton, "'다시' 고른 1개 한 번 더"),
          findsOneWidget);
      expect(find.widgetWithText(OutlinedButton, '11개 더 하기'), findsOneWidget);

      await tester.tap(find.text('11개 더 하기'));
      await tester.pump();
      expect(find.text('1 / 11'), findsOneWidget);
      for (var i = 0; i < 10; i++) {
        await answer(tester);
      }
      expect(textOf(tester, 'sentence-review-text'), 'Sentence 0');
    });

    testWidgets('적으면 전처럼 한 판이다', (tester) async {
      await open(tester, 3);
      expect(find.text('1 / 3'), findsOneWidget);
      for (var i = 0; i < 3; i++) {
        await answer(tester);
      }
      expect(textOf(tester, 'sentence-review-done'), '오늘 문장 복습을 마쳤어요');
      expect(textOf(tester, 'sentence-review-tally'), '알아요 3개 · 다시 0개');
    });
  });

  group('단어 복습', () {
    late WordReviewProgress progress;

    Future<void> open(WidgetTester tester, int count) async {
      progress = WordReviewProgress();
      await tester.pumpWidget(MaterialApp(
        theme: AppTheme.light,
        home: Scaffold(
          body: WordReviewSheet(
            accountId: 'guest',
            progress: progress,
            grantReward: (_, __) async => const RewardGrant(crackers: 1),
            words: [
              for (var i = 0; i < count; i++)
                MyWord(
                    id: 'w$i', language: '영어', word: 'word$i', meaning: '뜻$i'),
            ],
          ),
        ),
      ));
      await tester.pump();
    }

    Future<void> answer(WidgetTester tester) async {
      await tester.tap(find.byKey(const ValueKey('reveal-word')));
      await tester.pump();
      await tester.tap(find.byKey(const ValueKey('review-known')));
      await tester.pump();
    }

    String? overlay(WidgetTester tester) {
      final found = find.byKey(const ValueKey('reward-celebration-amount'));
      return found.evaluate().isEmpty ? null : tester.widget<Text>(found).data;
    }

    Future<void> closeOverlay(WidgetTester tester) async {
      await tester.pump(const Duration(seconds: 4));
      await tester.pumpAndSettle();
    }

    testWidgets('한 판마다 덮개를 띄우고, 다음 판의 덮개는 그 판에서 받은 것만 적는다', (tester) async {
      await open(tester, 50);
      expect(find.text('1 / 20'), findsOneWidget);
      for (var i = 0; i < 20; i++) {
        await answer(tester);
      }
      await tester.pumpAndSettle();
      expect(overlay(tester), practiceRewardEarned(20));
      await closeOverlay(tester);

      expect(textOf(tester, 'review-done-title'), '20개를 마쳤어요');
      expect(textOf(tester, 'word-review-tally'), '알아요 20개 · 다시 0개 · 남은 30개');
      await tester.tap(find.text('20개 더 하기'));
      await tester.pumpAndSettle();
      expect(textOf(tester, 'review-word'), 'word20');

      for (var i = 0; i < 20; i++) {
        await answer(tester);
      }
      await tester.pumpAndSettle();
      expect(overlay(tester), practiceRewardEarned(20), reason: '합한 40이 아니다');
      await closeOverlay(tester);
    });

    testWidgets('다음 판을 하다 닫으면 푼 수는 앞 판까지 합한 것이다', (tester) async {
      await open(tester, 50);
      for (var i = 0; i < 20; i++) {
        await answer(tester);
      }
      await closeOverlay(tester);
      expect(progress.unfinishedMessage, isNull, reason: '한 판을 다 했다');

      await tester.tap(find.text('20개 더 하기'));
      await tester.pumpAndSettle();
      await answer(tester);
      expect(progress.solved, 21);
      expect(progress.unfinishedMessage, isNotNull);
      await tester.pumpAndSettle();
    });
  });

  // 가로로 눕힌 폰은 높이가 400dp쯤이다. 위아래로 쌓으면 외울 낱말이 0으로 줄어
  // 안 보이고 단추가 화면 밖으로 밀렸다(손님 눈 목록 19 '먀', 12-25).
  group('가로로 눕힌 폰', () {
    // 둘째는 화면을 나눠 두 앱을 쓰는 폰의 반쪽이다(손님 눈 목록 22 '바2').
    var screen = const Size(914, 411);
    const half = Size(411, 452);
    setUp(() => screen = const Size(914, 411));

    Future<void> open(WidgetTester tester, Widget sheet) async {
      tester.view.physicalSize = screen;
      tester.view.devicePixelRatio = 1;
      tester.view.padding = const FakeViewPadding(top: 24, bottom: 24);
      addTearDown(tester.view.reset);
      tester.platformDispatcher.textScaleFactorTestValue = 1.3;
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      await tester.pumpWidget(MaterialApp(
        theme: AppTheme.light,
        home: Scaffold(
          body: Builder(
            builder: (context) => TextButton(
              onPressed: () =>
                  showAppSheet<void>(context: context, builder: (_) => sheet),
              child: const Text('열기'),
            ),
          ),
        ),
      ));
      await tester.tap(find.text('열기'));
      await tester.pumpAndSettle();
    }

    void inside(WidgetTester tester, String key) {
      final rect = tester.getRect(find.byKey(ValueKey(key)));
      expect(rect.height, greaterThan(10), reason: key);
      expect(rect.bottom, lessThanOrEqualTo(screen.height), reason: key);
      expect(rect.top, greaterThanOrEqualTo(0), reason: key);
    }

    Future<void> run(WidgetTester tester,
        {required String text,
        required String reveal,
        required String prefix,
        required List<String> end}) async {
      expect(tester.takeException(), isNull);
      inside(tester, text);
      inside(tester, reveal);
      for (var i = 0; i < 20; i++) {
        await tester.tap(find.byKey(ValueKey(reveal)));
        await tester.pump();
        if (i == 0) {
          expect(tester.takeException(), isNull);
          inside(tester, text);
          inside(tester, '$prefix-again');
          inside(tester, '$prefix-easy');
        }
        await tester
            .tap(find.byKey(ValueKey('$prefix-${i == 0 ? 'again' : 'known'}')));
        await tester.pump();
      }
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      for (final key in end) {
        inside(tester, key);
      }
    }

    for (final size in [const Size(914, 411), half]) {
      testWidgets('문장: 문장도 답 단추도 끝 화면의 단추 셋도 화면 안에 있다 $size', (tester) async {
        screen = size;
        await open(
            tester,
            SentenceReviewSheet(accountId: 'guest', sentences: [
              for (var i = 0; i < 40; i++)
                DefaultConversationSentence(
                    id: 's$i',
                    language: '영어',
                    text: 'Sentence $i',
                    translation: '뜻 $i',
                    pronunciation: '',
                    topic: '일상'),
            ]));
        await run(tester,
            text: 'sentence-review-text',
            reveal: 'reveal-sentence',
            prefix: 'sentence-review',
            end: [
              'sentence-review-done',
              'sentence-review-again-round',
              'sentence-review-next-batch',
              'finish-sentence-review',
            ]);
      });

      testWidgets('단어: 낱말도 답 단추도 끝 화면의 단추 셋도 화면 안에 있다 $size', (tester) async {
        screen = size;
        await open(
            tester,
            WordReviewSheet(
              accountId: 'guest',
              grantReward: (_, __) async => const RewardGrant(crackers: 0),
              words: [
                for (var i = 0; i < 40; i++)
                  MyWord(
                      id: 'w$i',
                      language: '영어',
                      word: 'word$i',
                      meaning: '뜻$i'),
              ],
            ));
        await run(tester,
            text: 'review-word',
            reveal: 'reveal-word',
            prefix: 'review',
            end: [
              'review-done-title',
              'review-result-list',
              'review-again-round',
              'word-review-next-batch',
              'finish-word-review',
            ]);
      });
    }

    // 단추 안쪽 여백이 좁은 칸을 다 먹어 '다시·알아요·쉬워요'가 점처럼 줄었고, 뜻은
    // 두 줄에서 잘렸다(12-25 에뮬레이터).
    testWidgets('반쪽 화면에서도 답 단추의 글자가 읽히고, 긴 뜻은 밀어서 끝까지 본다', (tester) async {
      screen = half;
      const meaning = '내일 아침까지 최종 원고를 마쳐야 한다고 매니저가 말했는데 아직 절반도 못 썼어요 끝';
      final sheets = [
        (
          'reveal-word',
          WordReviewSheet(
            accountId: 'guest',
            grantReward: (_, __) async => const RewardGrant(crackers: 0),
            words: [
              MyWord(id: 'w', language: '영어', word: 'draft', meaning: meaning),
            ],
          )
        ),
        (
          'reveal-sentence',
          const SentenceReviewSheet(accountId: 'guest', sentences: [
            DefaultConversationSentence(
                id: 's',
                language: '영어',
                text: 'The manager needs the final draft.',
                translation: meaning,
                pronunciation: '',
                topic: '일상'),
          ])
        ),
      ];
      for (final (reveal, sheet) in sheets) {
        await open(tester, sheet);
        await tester.tap(find.byKey(ValueKey(reveal)));
        await tester.pump();
        expect(tester.takeException(), isNull);
        for (final label in ['다시', '알아요', '쉬워요']) {
          expect(tester.getRect(find.text(label)).height, greaterThan(12),
              reason: '$reveal $label');
        }
        final text = tester.widget<Text>(find.text(meaning));
        expect(text.maxLines, isNull);
        final before = tester.getRect(find.text(meaning)).bottom;
        await tester.drag(find.text(meaning), const Offset(0, -200));
        await tester.pumpAndSettle();
        expect(tester.getRect(find.text(meaning)).bottom, lessThan(before));
        await tester.pumpWidget(const SizedBox());
      }
    });
  });
}
