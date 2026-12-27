// 글자를 가장 크게 키워도 단어 게임 화면이 넘치지 않는다(2026-12-11).
//
// 더보기의 글자 크기는 1.3배까지 커진다(`maxAppTextScale`). 긴 글을 넣고 게임
// 화면을 처음부터 결과까지 넘긴다. 넘치는 곳이 있으면 Flutter가 오류를 내고
// 테스트가 깨진다.
//
// 화면은 셋이다. 가장 작은 아이폰(SE, 375x667)은 바닥 시트로, 아이패드는
// 가운데 창으로 뜬다(`usesCenteredSheet`). 아이패드는 세로와 가로를 다 본다.
//
// 실행: flutter test test/features/collection/word_game_large_text_test.dart
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:parrokit/core/content/my_word_store.dart';
import 'package:parrokit/core/content/word_game.dart';
import 'package:parrokit/core/content/word_review_store.dart';
import 'package:parrokit/core/shared/theme/app_theme.dart';
import 'package:parrokit/core/shared/widgets/app_bottom_sheet.dart';
import 'package:parrokit/core/state/provider/theme_provider.dart';
import 'package:parrokit/features/collection/shell/presentation/widgets/word_game_frame.dart';
import 'package:parrokit/features/collection/shell/presentation/widgets/word_game_match_sheet.dart';
import 'package:parrokit/features/collection/shell/presentation/widgets/word_game_picker_sheet.dart';
import 'package:parrokit/features/collection/shell/presentation/widgets/word_game_play_sheet.dart';
import 'package:parrokit/features/collection/shell/presentation/widgets/word_game_typing_sheet.dart';
import 'package:shared_preferences/shared_preferences.dart';

const _smallPhone = Size(375, 667);

/// 살펴볼 화면들.
const _screens = [
  ('작은 아이폰(바닥 시트)', _smallPhone),
  ('아이패드 미니 세로(가운데 창)', Size(744, 1133)),
  ('아이패드 가로(가운데 창)', Size(1366, 1024)),
  // 안드로이드 폰은 폭 360이 흔하다. 가장 작은 폰은 320이다(2026-12-12에
  // 더했다 - 전에는 375보다 좁은 화면을 본 적이 없었다).
  ('흔한 안드로이드 폰(바닥 시트)', Size(360, 640)),
  ('가장 작은 폰(바닥 시트)', Size(320, 568)),
  // 가로로 눕힌 폰. 문제와 답을 양옆에 둔다(12-25).
  ('가로로 눕힌 폰(바닥 시트)', Size(914, 411)),
  ('가로로 눕힌 낮은 폰(바닥 시트)', Size(640, 360)),
];

/// 그 화면에 뜨는 자판의 높이. 눕힌 폰의 자판은 낮다.
double _keyboardOf(Size screen) => screen.height < 480 ? 200 : 300;

// 앱이 받는 가장 긴 글(`wordMaxLength`·`meaningMaxLength`·`exampleMaxLength`).
// 띄어쓰기가 없는 것과 있는 것을 섞는다 - 띄어쓰기가 없으면 줄이 글자
// 사이에서만 바뀐다.
final String _longestWord =
    ('pneumonoultramicroscopicsilicovolcanoconiosis' * 2)
        .substring(0, wordMaxLength);
final String _longestMeaning =
    '${('아주길고띄어쓰기가하나도없는뜻풀이가이어지는경우' * 10).substring(0, 100)} '
    '${('잘 부러지는, 깨지기 쉬운, 불안정한, 쉽게 상하는, 오래가지 못하는, ' * 5).substring(0, meaningMaxLength - 101)}';
final String _longestExample =
    ('$_longSentence ' * 3).substring(0, exampleMaxLength);
final String _longestTranslation =
    ('$_longTranslation ' * 8).substring(0, exampleMaxLength);

const _longSentence =
    'It was such an unexpectedly overwhelming afternoon that nobody could '
    'remember what the original schedule had been in the first place.';
const _longTranslation = '너무나 뜻밖에 정신없는 오후여서 애초에 원래 일정이 무엇이었는지 아무도 기억하지 못했다.';
const _longMeaning = '잘 부러지는, 깨지기 쉬운, 불안정한, 쉽게 상하는, 오래가지 못하는';
const _longWord = 'counterproductively';

void main() {
  var screen = _smallPhone;

  /// 지금 살펴보는 화면에 가장 큰 글자로 [sheet]를 앱이 띄우는 것처럼 띄운다.
  Future<void> openSheet(
    WidgetTester tester,
    Widget sheet, {
    double keyboard = 0,
  }) async {
    tester.view.physicalSize = screen;
    tester.view.devicePixelRatio = 1;
    if (keyboard > 0) {
      tester.view.viewInsets = FakeViewPadding(bottom: keyboard);
    }
    addTearDown(tester.view.reset);
    await tester.pumpWidget(MaterialApp(
      theme: AppTheme.light,
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(context)
            .copyWith(textScaler: const TextScaler.linear(maxAppTextScale)),
        child: child!,
      ),
      home: Scaffold(
        body: Builder(
          builder: (context) => TextButton(
            onPressed: () => showAppSheet<void>(
                context: context, dismissible: false, builder: (_) => sheet),
            child: const Text('열기'),
          ),
        ),
      ),
    ));
    await tester.tap(find.text('열기'));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  }

  Future<void> tapKey(WidgetTester tester, String key) async {
    final target = find.byKey(ValueKey(key));
    await tester.ensureVisible(target);
    await tester.pump();
    await tester.tap(target);
    await tester.pump();
    expect(tester.takeException(), isNull, reason: key);
  }

  test('앱이 키우는 글자는 1.3배까지다', () {
    expect(maxAppTextScale, 1.3);
  });

  test('작은 화면은 바닥 시트로, 아이패드는 가운데 창으로 띄운다', () {
    expect(usesCenteredSheet(_screens[0].$2), isFalse);
    expect(usesCenteredSheet(_screens[1].$2), isTrue);
    expect(usesCenteredSheet(_screens[2].$2), isTrue);
  });

  // 짝 맞추기 카드의 글이 칸 높이보다 길어 아래가 잘리면 안 된다. 넘치는
  // 오류는 나지 않고 글만 잘려서 따로 잰다.
  group('짝 맞추기 카드의 글이 세로로 잘리지 않는다', () {
    const meanings = [
      '잘 부러지는, 깨지기 쉬운',
      '미리 정해 둔 시간이나 일의 차례',
      '어떤 방향으로 쏠리는 흐름, 유행',
      '마음이 조마조마하고 불안한',
    ];
    final cards = [
      for (final (i, meaning) in meanings.indexed) ...[
        WordMatchCard(wordId: 'w$i', text: 'word$i', isWord: true),
        WordMatchCard(wordId: 'w$i', text: meaning, isWord: false),
      ],
    ];

    testWidgets('글자를 작게 봐도 카드 칸은 줄지 않는다', (tester) async {
      Future<double> cardHeightAt(double scale) async {
        tester.view.physicalSize = _smallPhone;
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.reset);
        await tester.pumpWidget(MaterialApp(
          theme: AppTheme.light,
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(context)
                .copyWith(textScaler: TextScaler.linear(scale)),
            child: child!,
          ),
          home: Scaffold(
            body: WordMatchSheet(title: '카드 짝 맞추기', cards: cards),
          ),
        ));
        return tester
            .getSize(find.byKey(const ValueKey('word-match-card-0')))
            .height;
      }

      final normal = await cardHeightAt(1.0);
      expect(await cardHeightAt(minAppTextScale), normal);
      expect(await cardHeightAt(maxAppTextScale), greaterThan(normal));
    });

    for (final scale in [1.0, 1.15, maxAppTextScale]) {
      testWidgets('작은 아이폰, 글자 $scale배', (tester) async {
        tester.view.physicalSize = _smallPhone;
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.reset);
        await tester.pumpWidget(MaterialApp(
          theme: AppTheme.light,
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(context)
                .copyWith(textScaler: TextScaler.linear(scale)),
            child: child!,
          ),
          home: Scaffold(
            body: WordMatchSheet(title: '카드 짝 맞추기', cards: cards),
          ),
        ));
        for (final meaning in meanings) {
          // 여러 낱말로 된 뜻은 띄어쓰기에서 줄을 나눠 그린다. 그때는 원래 글이
          // 화면 읽기용 글에 있다.
          final card = find.byWidgetPredicate((widget) =>
              widget is Text &&
              (widget.semanticsLabel ?? widget.data) == meaning);
          await tester.ensureVisible(card);
          final paragraph = tester.renderObject<RenderParagraph>(
              find.descendant(of: card, matching: find.byType(RichText)));
          final needed = paragraph.getMaxIntrinsicHeight(paragraph.size.width);
          expect(paragraph.size.height, greaterThanOrEqualTo(needed - 0.5),
              reason: '$meaning: 칸 ${paragraph.size.height}, 글 $needed');
        }
      });
    }
  });

  for (final (name, size) in _screens) {
    group(name, () {
      setUp(() => screen = size);

      testWidgets('고르는 게임: 긴 예문·긴 보기로 문제, 답한 뒤, 결과까지', (tester) async {
        const questions = [
          WordGameQuestion(
            wordId: 'a',
            prompt: 'It was such an $wordGameBlank overwhelming afternoon that '
                'nobody could remember what the original schedule had been.',
            hint: _longTranslation,
            reveal: _longSentence,
            say: _longSentence, // 답한 뒤 긴 글 옆에 듣기 단추가 선다
            choices: [
              _longWord,
              'unexpectedly',
              'straightforwardly',
              'disproportionately',
            ],
            answerIndex: 1,
          ),
          WordGameQuestion(
            wordId: 'b',
            prompt: _longWord,
            hint: '카운터프로덕티블리',
            choices: [_longMeaning, '$_longMeaning 2', '$_longMeaning 3', '일정'],
            answerIndex: 0,
          ),
        ];
        await openSheet(
            tester,
            WordGamePlaySheet(
                title: '예문 빈칸 채우기',
                questions: questions,
                onWrongAnswer: (_) {}));

        await tapKey(tester, 'word-game-choice-0'); // 틀림: 정답과 채운 예문이 뜬다
        await tapKey(tester, 'word-game-next');
        await tapKey(tester, 'word-game-choice-3'); // 틀림
        await tapKey(tester, 'word-game-next');
        expect(
            find.byKey(const ValueKey('word-game-wrong-list')), findsOneWidget);
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
      });

      test('가장 긴 글은 앱이 받는 한도만큼이다', () {
        expect(_longestWord, hasLength(wordMaxLength));
        expect(_longestMeaning, hasLength(meaningMaxLength));
        expect(_longestExample, hasLength(exampleMaxLength));
        expect(_longestTranslation, hasLength(exampleMaxLength));
      });

      testWidgets('가장 긴 글로 고르는 게임을 끝까지', (tester) async {
        // 고르기: 예문 빈칸(가장 긴 예문·풀이, 가장 긴 보기)과 뜻 고르기.
        await openSheet(
            tester,
            WordGamePlaySheet(
              title: '예문 빈칸 채우기',
              questions: [
                WordGameQuestion(
                  wordId: 'a',
                  prompt: _longestExample.replaceFirst(
                      'unexpectedly', wordGameBlank),
                  hint: _longestTranslation,
                  reveal: _longestExample,
                  say: _longestExample,
                  choices: [
                    _longestWord,
                    'unexpectedly',
                    '${_longestWord.substring(1)}a',
                    '${_longestWord.substring(1)}b',
                  ],
                  answerIndex: 1,
                  recap: (_longestWord, _longestMeaning),
                ),
                WordGameQuestion(
                  wordId: 'b',
                  prompt: _longestWord,
                  hint: _longestMeaning,
                  choices: [
                    _longestMeaning,
                    '${_longestMeaning.substring(1)}가',
                    '${_longestMeaning.substring(1)}나',
                    '${_longestMeaning.substring(1)}다',
                  ],
                  answerIndex: 0,
                  recap: (_longestWord, _longestMeaning),
                ),
              ],
              onWrongAnswer: (_) {},
            ));
        await tapKey(tester, 'word-game-choice-0'); // 틀림
        await tapKey(tester, 'word-game-next');
        await tapKey(tester, 'word-game-choice-3'); // 틀림
        await tapKey(tester, 'word-game-next');
        expect(
            find.byKey(const ValueKey('word-game-wrong-list')), findsOneWidget);
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
      });

      testWidgets('가장 긴 글로 쓰는 게임을 끝까지(자판이 올라온 채로)', (tester) async {
        // 쓰기: 가장 긴 뜻을 적는 문제와 가장 긴 단어를 적는 문제, 자판이 올라온 채로.
        await openSheet(
            tester,
            WordTypingSheet(
              title: '뜻 그대로 쓰기',
              inputHint: '뜻을 적어요',
              questions: [
                WordTypingQuestion(
                    wordId: 'a',
                    prompt: _longestWord,
                    answer: _longestMeaning,
                    say: _longestWord),
                WordTypingQuestion(
                    wordId: 'b',
                    prompt: _longestMeaning,
                    answer: _longestWord,
                    say: _longestWord),
              ],
              onWrongAnswer: (_) {},
            ),
            keyboard: _keyboardOf(screen));
        for (var i = 0; i < 2; i++) {
          await tapKey(tester, 'word-game-hint-button');
          await tester.enterText(find.byKey(const ValueKey('word-game-input')),
              _longestMeaning.substring(0, 60));
          await tester.pump();
          await tapKey(tester, 'word-game-next'); // 확인: 틀림
          await tapKey(tester, 'word-game-next'); // 다음
        }
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
      });

      testWidgets('가장 긴 글로 짝 맞추기를 끝까지', (tester) async {
        // 짝 맞추기: 가장 긴 단어와 가장 긴 뜻 여섯 짝.
        await openSheet(
            tester,
            WordMatchSheet(title: '카드 짝 맞추기', cards: [
              for (var i = 0; i < 6; i++) ...[
                WordMatchCard(
                    wordId: 'w$i',
                    text: '$i${_longestWord.substring(1)}',
                    isWord: true),
                WordMatchCard(
                    wordId: 'w$i',
                    text: '$i${_longestMeaning.substring(1)}',
                    isWord: false),
              ],
            ]));
        await tapKey(tester, 'word-match-card-0');
        await tapKey(tester, 'word-match-card-3'); // 틀린 짝
        await tester.pumpAndSettle(const Duration(seconds: 1));
        for (var i = 0; i < 12; i += 2) {
          await tapKey(tester, 'word-match-card-$i');
          await tapKey(tester, 'word-match-card-${i + 1}');
        }
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
      });

      testWidgets('OX 퀴즈: 긴 단어와 긴 뜻 두 줄', (tester) async {
        await openSheet(
            tester,
            const WordGamePlaySheet(title: 'OX 퀴즈', questions: [
              WordGameQuestion(
                wordId: 'a',
                prompt: '$_longWord\n$_longMeaning',
                choices: wordGameTrueFalseChoices,
                answerIndex: 1,
                reveal: '$_longWord\n$_longMeaning 2',
                wrongNote: '뜻은 $_longMeaning 2',
                recap: (_longWord, '$_longMeaning 2'),
                say: _longWord,
              ),
            ]));
        await tapKey(tester, 'word-game-choice-0');
        await tapKey(tester, 'word-game-next');
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
      });

      group('듣는 문제', () {
        const channel = MethodChannel('flutter_tts');
        setUp(() => TestDefaultBinaryMessengerBinding
                .instance.defaultBinaryMessenger
                .setMockMethodCallHandler(channel, (call) async {
              if (call.method == 'isLanguageAvailable') return true;
              return 1;
            }));
        tearDown(() => TestDefaultBinaryMessengerBinding
            .instance.defaultBinaryMessenger
            .setMockMethodCallHandler(channel, null));

        testWidgets('듣기 단추와 긴 보기', (tester) async {
          await openSheet(
              tester,
              const WordGamePlaySheet(
                title: '듣고 고르기',
                language: '영어',
                questions: [
                  WordGameQuestion(
                    wordId: 'a',
                    prompt: '',
                    speak: _longWord,
                    reveal: _longWord,
                    choices: [_longMeaning, '$_longMeaning 2', '일정', '경향'],
                    answerIndex: 0,
                  ),
                ],
              ));
          await tapKey(tester, 'word-game-choice-1');
          await tester.pumpAndSettle();
          expect(tester.takeException(), isNull);
        });
      });

      testWidgets('쓰는 게임: 자판이 올라온 채로 긴 문제, 틀린 뒤, 결과까지', (tester) async {
        await openSheet(
          tester,
          WordTypingSheet(
            title: '뜻 그대로 쓰기',
            inputHint: '뜻을 적어요',
            spelling: false,
            onWrongAnswer: (_) {},
            questions: const [
              WordTypingQuestion(
                  wordId: 'a',
                  prompt: _longWord,
                  answer: _longMeaning,
                  hint: '카운터프로덕티블리'),
              WordTypingQuestion(
                  wordId: 'b',
                  prompt: _longMeaning,
                  answer: _longWord,
                  say: _longWord),
            ],
          ),
          keyboard: _keyboardOf(screen),
        );

        await tester.enterText(
            find.byKey(const ValueKey('word-game-input')), '잘 부러지는');
        await tester.pump();
        await tapKey(tester, 'word-game-next'); // 확인: 틀림. 정답이 뜬다
        await tapKey(tester, 'word-game-next'); // 다음
        await tapKey(tester, 'word-game-give-up');
        await tapKey(tester, 'word-game-next'); // 결과 보기
        expect(
            find.byKey(const ValueKey('word-game-wrong-list')), findsOneWidget);
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
      });

      testWidgets('카드 짝 맞추기: 긴 글 여섯 짝, 틀린 뒤, 결과까지', (tester) async {
        final cards = [
          for (var i = 0; i < wordMatchPairCount; i++) ...[
            WordMatchCard(wordId: 'w$i', text: '$_longWord$i', isWord: true),
            WordMatchCard(
                wordId: 'w$i', text: '$_longMeaning $i', isWord: false),
          ],
        ];
        await openSheet(
            tester,
            WordMatchSheet(
                title: '카드 짝 맞추기', cards: cards, onWrongAnswer: (_) {}));

        // 한 번 틀린다.
        await tapKey(tester, 'word-match-card-0');
        await tapKey(tester, 'word-match-card-3');
        await tester.pump(wordMatchWrongFlash);
        // 다 맞춘다.
        for (var i = 0; i < cards.length; i += 2) {
          await tapKey(tester, 'word-match-card-$i');
          await tapKey(tester, 'word-match-card-${i + 1}');
        }
        expect(find.byKey(const ValueKey('word-game-result-title')),
            findsOneWidget);
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
      });

      group('고르기 시트', () {
        setUp(() => SharedPreferences.setMockInitialValues({}));

        final words = [
          for (var i = 0; i < 10; i++)
            MyWord(id: 'w$i', language: '영어', word: 'word$i', meaning: '뜻$i'),
        ];

        testWidgets('톱니바퀴를 펼치고 등급 칩이 일곱 개여도 넘치지 않는다', (tester) async {
          // 단어마다 등급이 달라 칩이 Lv.1부터 Lv.7까지 다 나온다.
          final reviews = {
            for (var i = 0; i < 7; i++) 'w$i': WordReview(step: i),
          };
          await openSheet(
              tester,
              WordGamePickerSheet(
                  words: words, reviews: reviews, language: '영어'));
          await tester.runAsync(() => Future<void>.delayed(Duration.zero));
          await tapKey(tester, 'word-game-settings');
          for (var level = 1; level <= 7; level++) {
            expect(find.byKey(ValueKey('word-game-filter-level-$level')),
                findsOneWidget);
          }
          await tapKey(tester, 'word-game-filter-due');
          await tapKey(tester, 'word-game-filter-level-7');
          await tester.pumpAndSettle();
          expect(tester.takeException(), isNull);
        });

        testWidgets('단어가 모자랄 때의 안내도 넘치지 않는다', (tester) async {
          await openSheet(
              tester,
              WordGamePickerSheet(
                  words: words.sublist(0, 3),
                  reviews: const {},
                  language: '영어'));
          expect(
              find.byKey(const ValueKey('word-game-locked')), findsOneWidget);
        });
      });

      testWidgets('그만할까요 창', (tester) async {
        await openSheet(
            tester,
            const WordGamePlaySheet(title: '뜻 고르기', questions: [
              WordGameQuestion(
                  wordId: 'a',
                  prompt: 'nervous',
                  choices: ['긴장한', '일정'],
                  answerIndex: 0),
              WordGameQuestion(
                  wordId: 'b',
                  prompt: 'schedule',
                  choices: ['긴장한', '일정'],
                  answerIndex: 1),
            ]));
        await tapKey(tester, 'word-game-choice-0');
        await tapKey(tester, 'close-word-game');
        await tester.pumpAndSettle();
        expect(find.text('게임을 그만할까요?'), findsOneWidget);
        expect(tester.takeException(), isNull);
        expect(confirmLeaveWordGame, isNotNull);
      });
    });
  }
}
