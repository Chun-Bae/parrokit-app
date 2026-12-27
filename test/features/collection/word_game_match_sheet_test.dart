// 카드 짝 맞추기 한 판(2026-12-10, 사용자 요청).
//
// 카드는 모두 앞면이다. 단어 카드와 그 뜻 카드를 차례로 누르면 짝이 되고,
// 짝이 아니면 실수로 세며 잠깐 빨갛게 보인다. 같은 쪽을 이어 누르면 고른
// 카드만 바뀐다. 다 맞추면 실수한 횟수와 걸린 시간을 적는다.
//
// 실행: flutter test test/features/collection/word_game_match_sheet_test.dart
import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:parrokit/core/content/word_game.dart';
import 'package:parrokit/core/shared/theme/app_theme.dart';
import 'package:parrokit/core/shared/theme/app_tokens.dart';
import 'package:parrokit/features/collection/shell/presentation/widgets/word_game_match_sheet.dart';

// 자리: 0 nervous, 1 일정, 2 schedule, 3 긴장한
const _cards = [
  WordMatchCard(wordId: 'a', text: 'nervous', isWord: true),
  WordMatchCard(wordId: 'b', text: '일정', isWord: false),
  WordMatchCard(wordId: 'b', text: 'schedule', isWord: true),
  WordMatchCard(wordId: 'a', text: '긴장한', isWord: false),
];

void main() {
  Future<void> pumpGame(
    WidgetTester tester, {
    void Function(String wordId)? onWrongAnswer,
    void Function(String wordId)? onPlayed,
  }) =>
      tester.pumpWidget(MaterialApp(
        theme: AppTheme.light,
        home: Scaffold(
          body: WordMatchSheet(
            title: '카드 짝 맞추기',
            cards: _cards,
            onPlayed: onPlayed,
            onWrongAnswer: onWrongAnswer,
          ),
        ),
      ));

  Future<void> tapCard(WidgetTester tester, String text) async {
    await tester.tap(find.text(text));
    await tester.pump();
  }

  String textOf(String key) =>
      (find.byKey(ValueKey(key)).evaluate().single.widget as Text).data!;

  testWidgets('카드를 모두 앞면으로 놓고 짝 수를 센다', (tester) async {
    await pumpGame(tester);
    expect(textOf('word-game-title'), '카드 짝 맞추기');
    expect(textOf('word-game-progress'), '0 / 2');
    for (final card in _cards) {
      expect(find.text(card.text), findsOneWidget);
    }
  });

  // 사용자 결정(2026-12-14): 판 위의 안내 줄을 뺐다(설명 글을 늘리지 않는다).
  testWidgets('판 위에 안내 줄이 없다', (tester) async {
    await pumpGame(tester);
    expect(find.textContaining('차례로 눌러'), findsNothing);
    expect(find.byKey(const ValueKey('word-match-grid')), findsOneWidget);
  });

  testWidgets('단어와 그 뜻을 차례로 누르면 짝이 된다(뜻부터 눌러도 된다)', (tester) async {
    final wrongIds = <String>[];
    await pumpGame(tester, onWrongAnswer: wrongIds.add);
    await tapCard(tester, 'nervous');
    // 고르기만 한 카드에는 X가 없다.
    expect(find.byKey(const ValueKey('word-match-wrong-mark')), findsNothing);
    await tapCard(tester, '긴장한');
    expect(textOf('word-game-progress'), '1 / 2');
    expect(find.byKey(const ValueKey('word-match-wrong-mark')), findsNothing);

    await tapCard(tester, '일정');
    await tapCard(tester, 'schedule');
    expect(wrongIds, isEmpty);
    expect(textOf('word-game-result-title'), '2쌍을 모두 맞췄어요');
    expect(textOf('word-game-result-note'), startsWith('실수 없이 '));
  });

  testWidgets('짝이 아니면 실수로 세고 두 단어를 알린다. 빨간 표시는 잠깐 뒤 걷힌다', (tester) async {
    final wrongIds = <String>[];
    await pumpGame(tester, onWrongAnswer: wrongIds.add);
    await tapCard(tester, 'nervous');
    await tapCard(tester, '일정');
    expect(textOf('word-game-progress'), '0 / 2', reason: '짝이 되지 않는다');
    expect(wrongIds, ['a', 'b']);
    // 틀린 두 카드에 X 그림이 뜬다 - 테두리 색만으로는 흑백 화면에서 고른
    // 카드와 같아 보였다(손님 눈 목록 10 '후', 12-24).
    const mark = ValueKey('word-match-wrong-mark');
    expect(find.byKey(mark), findsNWidgets(2));

    await tester.pump(wordMatchWrongFlash + const Duration(milliseconds: 50));
    expect(find.byKey(mark), findsNothing, reason: '표시는 잠깐 뒤 걷힌다');

    await tapCard(tester, 'nervous');
    await tapCard(tester, '긴장한');
    await tapCard(tester, 'schedule');
    await tapCard(tester, '일정');
    expect(textOf('word-game-result-note'),
        allOf(startsWith('실수 1번(+1초) · '), contains('오늘 복습에 올려')));
  });

  // 게임별 푼 횟수(2026-12-10, 사용자 요청): 한 판에 단어마다 한 번.
  testWidgets('짝을 지을 때만 풀었다고 알린다. 잘못 지은 것은 세지 않는다', (tester) async {
    final played = <String>[];
    await pumpGame(tester, onPlayed: played.add);
    await tapCard(tester, 'nervous');
    await tapCard(tester, '일정'); // 잘못 지음
    expect(played, isEmpty);
    await tester.pump(wordMatchWrongFlash + const Duration(milliseconds: 50));

    await tapCard(tester, '긴장한');
    await tapCard(tester, 'nervous');
    expect(played, ['a']);
    await tapCard(tester, 'schedule');
    await tapCard(tester, '일정');
    expect(played, ['a', 'b']);
  });

  testWidgets('같은 쪽을 이어 누르면 고른 카드만 바뀌고 실수가 아니다', (tester) async {
    final wrongIds = <String>[];
    await pumpGame(tester, onWrongAnswer: wrongIds.add);
    await tapCard(tester, 'nervous');
    await tapCard(tester, 'schedule'); // 단어 → 단어: 고른 것만 바뀐다
    expect(wrongIds, isEmpty);
    await tapCard(tester, '일정'); // schedule의 짝
    expect(textOf('word-game-progress'), '1 / 2');
    expect(wrongIds, isEmpty);
  });

  testWidgets('고른 카드를 또 누르면 고르기가 풀린다', (tester) async {
    await pumpGame(tester);
    await tapCard(tester, 'nervous');
    await tapCard(tester, 'nervous'); // 풀림
    await tapCard(tester, '긴장한'); // 이제 이것이 첫 카드다
    expect(textOf('word-game-progress'), '0 / 2');
    await tapCard(tester, 'nervous');
    expect(textOf('word-game-progress'), '1 / 2');
  });

  // 빠르게 누르면 화면이 다시 그려지기 전에 다음 손가락이 닿는다. 그때는 아직
  // 예전 카드가 눌린다 - 짝지은 카드가 '눌리지 않는 카드'로 바뀌기 전이다.
  testWidgets('막 짝지은 카드를 화면이 바뀌기 전에 또 눌러도 고른 것으로 치지 않는다', (tester) async {
    final played = <String>[];
    final wrong = <String>[];
    await pumpGame(tester, onPlayed: played.add, onWrongAnswer: wrong.add);

    // nervous와 긴장한을 짝짓고, 다시 그리기 전에 긴장한을 한 번 더 누른다.
    await tester.tap(find.text('nervous'));
    await tester.tap(find.text('긴장한'));
    await tester.tap(find.text('긴장한'));
    await tester.pump();
    expect(played, ['a']);
    expect(textOf('word-game-progress'), '1 / 2');

    // 짝지은 카드가 고른 것으로 남았다면, 다음에 누르는 단어 카드가 그것과
    // 견주어져 틀린 짝이 된다.
    await tapCard(tester, 'schedule');
    expect(wrong, isEmpty, reason: '이미 짝지은 카드와 견주지 않는다');
    await tapCard(tester, '일정');
    expect(played, ['a', 'b']);
    expect(wrong, isEmpty);
    expect(textOf('word-game-progress'), '2 / 2');
  });

  testWidgets('한 화면에서 카드 셋을 잇달아 눌러도 짝은 한 번만 센다', (tester) async {
    final played = <String>[];
    final wrong = <String>[];
    await pumpGame(tester, onPlayed: played.add, onWrongAnswer: wrong.add);

    await tester.tap(find.text('nervous'));
    await tester.tap(find.text('긴장한'));
    await tester.tap(find.text('schedule'));
    await tester.pump();
    expect(played, ['a']);
    expect(wrong, isEmpty);
    // 셋째로 누른 카드는 새로 고른 카드다: 그 짝을 누르면 끝난다.
    await tapCard(tester, '일정');
    expect(played, ['a', 'b']);
    expect(wrong, isEmpty);
  });

  testWidgets('다시 하기는 같은 카드로 처음부터 한다', (tester) async {
    await pumpGame(tester);
    await tapCard(tester, 'nervous');
    await tapCard(tester, '긴장한');
    await tapCard(tester, 'schedule');
    await tapCard(tester, '일정');
    await tester.tap(find.byKey(const ValueKey('word-game-retry-wrong')));
    await tester.pump();
    expect(textOf('word-game-progress'), '0 / 2');
    for (final card in _cards) {
      expect(find.text(card.text), findsOneWidget);
    }
  });

  // ── 카드가 어떻게 보이는지(2026-12-11) ──────────────────────────────────
  // 갈림길을 하나씩 망가뜨려 보니 카드의 생김새(고름·틀림·지음)를 묶는
  // 테스트가 없었다.
  group('카드의 생김새', () {
    Finder card(int i) => find.byKey(ValueKey('word-match-card-$i'));
    Color borderOf(WidgetTester tester, int i) {
      final box = tester.widget<Container>(
          find.descendant(of: card(i), matching: find.byType(Container)).first);
      return ((box.decoration! as BoxDecoration).border! as Border).top.color;
    }

    double opacityOf(WidgetTester tester, int i) => tester
        .widget<Opacity>(
            find.descendant(of: card(i), matching: find.byType(Opacity)).first)
        .opacity;
    Future<void> tapAt(WidgetTester tester, int i) async {
      await tester.tap(card(i), warnIfMissed: false);
      await tester.pump();
    }

    late Color idle, selected, wrong, done;
    Future<void> start(WidgetTester tester,
        {void Function(String)? onWrongAnswer}) async {
      await pumpGame(tester, onWrongAnswer: onWrongAnswer);
      final context = tester.element(card(0));
      idle = context.tokens.divider;
      selected = Theme.of(context).colorScheme.primary;
      wrong = context.tokens.danger;
      done = context.tokens.success;
    }

    testWidgets('고른 카드만 테두리가 바뀐다', (tester) async {
      await start(tester);
      expect([for (var i = 0; i < 4; i++) borderOf(tester, i)],
          everyElement(idle));
      await tapAt(tester, 0);
      expect(borderOf(tester, 0), selected);
      expect(borderOf(tester, 1), idle);
    });

    testWidgets('틀린 두 장은 빨갛게 보였다가 걷힌다', (tester) async {
      await start(tester);
      await tapAt(tester, 0); // nervous
      await tapAt(tester, 1); // 일정
      expect(borderOf(tester, 0), wrong);
      expect(borderOf(tester, 1), wrong);
      expect(borderOf(tester, 2), idle);

      await tester.pump(wordMatchWrongFlash);
      expect(borderOf(tester, 0), idle);
      expect(borderOf(tester, 1), idle);
    });

    testWidgets('틀린 뒤 곧바로 다른 카드를 고르면 빨간 표시가 걷힌다', (tester) async {
      await start(tester);
      await tapAt(tester, 0);
      await tapAt(tester, 1);
      await tapAt(tester, 2);
      expect(borderOf(tester, 0), idle);
      expect(borderOf(tester, 1), idle);
      expect(borderOf(tester, 2), selected);
      await tester.pump(wordMatchWrongFlash);
    });

    testWidgets('연달아 틀려도 뒤의 빨간 표시가 제 시간만큼 보인다', (tester) async {
      await start(tester);
      await tapAt(tester, 0);
      await tapAt(tester, 1); // 첫 실수
      await tester.pump(const Duration(milliseconds: 500));
      await tapAt(tester, 2); // schedule
      await tapAt(tester, 3); // 긴장한: 둘째 실수
      // 첫 실수의 타이머가 살아 있었다면 여기서(첫 실수 뒤 800ms) 걷힌다.
      await tester.pump(const Duration(milliseconds: 300));
      expect(borderOf(tester, 2), wrong);
      expect(borderOf(tester, 3), wrong);
      await tester.pump(wordMatchWrongFlash);
      expect(borderOf(tester, 2), idle);
    });

    testWidgets('짝을 지은 카드는 흐려지고 다시 눌리지 않는다', (tester) async {
      final wrongIds = <String>[];
      await start(tester, onWrongAnswer: wrongIds.add);
      await tapAt(tester, 0); // nervous
      await tapAt(tester, 3); // 긴장한: 짝
      expect(borderOf(tester, 0), done);
      expect(opacityOf(tester, 0), lessThan(1));
      expect(opacityOf(tester, 3), lessThan(1));
      expect(opacityOf(tester, 1), 1);

      // 지은 카드를 누르고 다른 카드를 눌러도 고른 것은 뒤의 카드 하나뿐이다.
      await tapAt(tester, 0);
      await tapAt(tester, 1);
      expect(wrongIds, isEmpty, reason: '지은 카드와 짝지으려다 틀린 것으로 세지 않는다');
      expect(borderOf(tester, 1), selected);
      expect(borderOf(tester, 0), done);
    });
  });

  // ── 한 판의 끝과 다시 하기(2026-12-11) ─────────────────────────────────
  group('끝과 다시 하기', () {
    Future<void> finish(WidgetTester tester, {bool withMistake = false}) async {
      if (withMistake) {
        await tapCard(tester, 'nervous');
        await tapCard(tester, '일정');
        await tester.pump(wordMatchWrongFlash);
      }
      await tapCard(tester, 'nervous');
      await tapCard(tester, '긴장한');
      await tapCard(tester, 'schedule');
      await tapCard(tester, '일정');
    }

    Future<void> pumpTimed(
      WidgetTester tester, {
      required DateTime Function() now,
      void Function(String)? onWrongAnswer,
      Random? random,
      int? bestSeconds,
      void Function(int)? onBest,
    }) =>
        tester.pumpWidget(MaterialApp(
          theme: AppTheme.light,
          home: Scaffold(
            body: WordMatchSheet(
              title: '카드 짝 맞추기',
              cards: _cards,
              onWrongAnswer: onWrongAnswer,
              now: now,
              random: random,
              bestSeconds: bestSeconds,
              onBest: onBest,
            ),
          ),
        ));

    IconData resultIcon(WidgetTester tester) => tester
        .widget<Icon>(find.byKey(const ValueKey('word-game-result-icon')))
        .icon!;

    testWidgets('걸린 시간은 시작부터 마지막 짝까지다', (tester) async {
      var clock = DateTime(2026, 12, 11, 9);
      await pumpTimed(tester, now: () => clock);
      clock = clock.add(const Duration(seconds: 42));
      await finish(tester);
      expect(textOf('word-game-result-note'), '실수 없이 42초');
      expect(resultIcon(tester), Icons.emoji_events_rounded);
    });

    // 손님 눈 목록 24 '더2'(12-25)
    testWidgets('앱을 나가 있던 동안은 걸린 시간에 넣지 않는다', (tester) async {
      var clock = DateTime(2026, 12, 11, 9);
      await pumpTimed(tester, now: () => clock);
      clock = clock.add(const Duration(seconds: 10));
      tester.binding
        ..handleAppLifecycleStateChanged(AppLifecycleState.inactive)
        ..handleAppLifecycleStateChanged(AppLifecycleState.hidden)
        ..handleAppLifecycleStateChanged(AppLifecycleState.paused);
      clock = clock.add(const Duration(minutes: 5));
      tester.binding
        ..handleAppLifecycleStateChanged(AppLifecycleState.hidden)
        ..handleAppLifecycleStateChanged(AppLifecycleState.inactive)
        ..handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      clock = clock.add(const Duration(seconds: 5));
      await finish(tester);
      expect(textOf('word-game-result-note'), '실수 없이 15초');
    });

    testWidgets('실수가 있으면 트로피가 아니고, 복습에 올렸다는 말은 올릴 때만 한다', (tester) async {
      var clock = DateTime(2026, 12, 11, 9);
      await pumpTimed(tester, now: () => clock);
      clock = clock.add(const Duration(seconds: 7));
      await finish(tester, withMistake: true);
      expect(textOf('word-game-result-note'), '실수 1번(+1초) · 8초',
          reason: '틀린 단어를 받는 곳이 없으면 복습 이야기를 하지 않는다');
      expect(resultIcon(tester), Icons.check_circle_rounded);

      await pumpTimed(tester, now: () => clock, onWrongAnswer: (_) {});
      await tester.pumpWidget(const SizedBox());
      await pumpTimed(tester, now: () => clock, onWrongAnswer: (_) {});
      await finish(tester, withMistake: true);
      expect(textOf('word-game-result-note'), contains('오늘 복습에 올려 두었어요'));
    });

    testWidgets('다시 하기: 실수와 걸린 시간을 처음부터 다시 센다', (tester) async {
      var clock = DateTime(2026, 12, 11, 9);
      await pumpTimed(tester, now: () => clock);
      clock = clock.add(const Duration(seconds: 30));
      await finish(tester, withMistake: true);
      expect(textOf('word-game-result-note'), '실수 1번(+1초) · 31초');

      clock = clock.add(const Duration(minutes: 5)); // 결과를 한참 보다가
      await tester.tap(find.byKey(const ValueKey('word-game-retry-wrong')));
      await tester.pump();
      clock = clock.add(const Duration(seconds: 5));
      await finish(tester);
      // 결과를 보던 5분은 세지 않는다. 앞 판(30초)보다 빨라 최고 기록이다.
      expect(textOf('word-game-result-note'), '실수 없이 5초 · 최고 기록');
    });

    // 지난 가장 빠른 기록과 견준다(2026-12-11).
    group('최고 기록', () {
      testWidgets('처음 판은 견줄 것이 없어 기록 말이 없다. 그래도 적어 두라고 알린다', (tester) async {
        var clock = DateTime(2026, 12, 11, 9);
        final records = <int>[];
        await pumpTimed(tester, now: () => clock, onBest: records.add);
        clock = clock.add(const Duration(seconds: 42));
        await finish(tester);
        expect(textOf('word-game-result-note'), '실수 없이 42초');
        expect(records, [42]);
      });

      testWidgets('지난 기록보다 빠르면 최고 기록이라 하고 알린다', (tester) async {
        var clock = DateTime(2026, 12, 11, 9);
        final records = <int>[];
        await pumpTimed(tester,
            now: () => clock, bestSeconds: 50, onBest: records.add);
        expect(records, isEmpty, reason: '끝나기 전에는 알리지 않는다');
        clock = clock.add(const Duration(seconds: 42));
        await finish(tester);
        expect(textOf('word-game-result-note'), '실수 없이 42초 · 최고 기록');
        expect(records, [42]);
      });

      // 사용자 결정(2026-12-14): 실수 한 번에 1초를 더해 견준다. 전에는 실수가
      // 있어도 빠르면 최고 기록이었다.
      testWidgets('빨라도 실수로 더한 초 때문에 늦으면 최고 기록이 아니다', (tester) async {
        var clock = DateTime(2026, 12, 11, 9);
        final records = <int>[];
        await pumpTimed(tester,
            now: () => clock, bestSeconds: 42, onBest: records.add);
        clock = clock.add(const Duration(seconds: 41));
        await finish(tester, withMistake: true);
        expect(textOf('word-game-result-note'), '실수 1번(+1초) · 42초 · 최고 42초');
        expect(records, isEmpty);
      });

      testWidgets('실수가 있어도 더한 기록이 더 빠르면 최고 기록이고 그 값을 적는다', (tester) async {
        var clock = DateTime(2026, 12, 11, 9);
        final records = <int>[];
        await pumpTimed(tester,
            now: () => clock, bestSeconds: 50, onBest: records.add);
        clock = clock.add(const Duration(seconds: 40));
        await finish(tester, withMistake: true);
        expect(textOf('word-game-result-note'), '실수 1번(+1초) · 41초 · 최고 기록');
        expect(records, [41]);
      });

      testWidgets('느리면 지난 기록을 보여 주고 알리지 않는다. 같아도 그렇다', (tester) async {
        for (final best in [30, 42]) {
          var clock = DateTime(2026, 12, 11, 9);
          final records = <int>[];
          await tester.pumpWidget(const SizedBox());
          await pumpTimed(tester,
              now: () => clock, bestSeconds: best, onBest: records.add);
          clock = clock.add(const Duration(seconds: 42));
          await finish(tester, withMistake: true);
          expect(
              textOf('word-game-result-note'), '실수 1번(+1초) · 43초 · 최고 $best초');
          expect(records, isEmpty);
        }
      });

      testWidgets('다시 하기는 방금 세운 기록과 견준다', (tester) async {
        var clock = DateTime(2026, 12, 11, 9);
        final records = <int>[];
        Future<void> again() async {
          await tester.tap(find.byKey(const ValueKey('word-game-retry-wrong')));
          await tester.pump();
        }

        await pumpTimed(tester, now: () => clock, onBest: records.add);
        clock = clock.add(const Duration(seconds: 30));
        await finish(tester);
        expect(textOf('word-game-result-note'), '실수 없이 30초');

        await again();
        clock = clock.add(const Duration(seconds: 40));
        await finish(tester);
        expect(textOf('word-game-result-note'), '실수 없이 40초 · 최고 30초');

        await again();
        clock = clock.add(const Duration(seconds: 20));
        await finish(tester);
        expect(textOf('word-game-result-note'), '실수 없이 20초 · 최고 기록');

        await again();
        clock = clock.add(const Duration(seconds: 25));
        await finish(tester);
        expect(textOf('word-game-result-note'), '실수 없이 25초 · 최고 20초');
        expect(records, [30, 20]);
      });
    });

    testWidgets('다시 하기: 카드를 다시 섞는다', (tester) async {
      List<String> order() => [
            for (var i = 0; i < _cards.length; i++)
              tester
                  .widget<Text>(find.descendant(
                      of: find.byKey(ValueKey('word-match-card-$i')),
                      matching: find.byType(Text)))
                  .data!,
          ];
      // 이 씨앗은 네 장의 차례를 바꾼다(아래에서 확인한다).
      final shuffled = List.of(_cards)..shuffle(Random(7));
      expect([for (final c in shuffled) c.text],
          isNot([for (final c in _cards) c.text]));

      await pumpTimed(tester, now: DateTime.now, random: Random(7));
      final before = order();
      await finish(tester);
      await tester.tap(find.byKey(const ValueKey('word-game-retry-wrong')));
      await tester.pump();
      expect(order(), [for (final c in shuffled) c.text]);
      expect(order(), isNot(before));
    });

    testWidgets('카드가 없으면 끝났다고 하지 않고, 화면이 깨지지도 않는다', (tester) async {
      await tester.pumpWidget(MaterialApp(
        theme: AppTheme.light,
        home: const Scaffold(
          body: WordMatchSheet(title: '카드 짝 맞추기', cards: []),
        ),
      ));
      expect(tester.takeException(), isNull);
      expect(textOf('word-game-progress'), '0 / 0');
      expect(
          find.byKey(const ValueKey('word-game-result-title')), findsNothing);
      final bar = tester.widget<LinearProgressIndicator>(
          find.byType(LinearProgressIndicator));
      expect(bar.value, 0);
    });
  });

  test('끝난 뒤에 적는 말', () {
    expect(
        wordMatchResultNote(mistakes: 0, seconds: 12, wrongGoesToReview: true),
        '실수 없이 12초');
    expect(
        wordMatchResultNote(mistakes: 3, seconds: 40, wrongGoesToReview: false),
        '실수 3번(+3초) · 43초');
    expect(
        wordMatchResultNote(mistakes: 3, seconds: 40, wrongGoesToReview: true),
        '실수 3번(+3초) · 43초\n헷갈린 단어는 오늘 복습에 올려 두었어요.');
    // 지난 최고 기록이 있으면 견준 것을 시간 뒤에 붙인다.
    expect(
        wordMatchResultNote(
            mistakes: 0, seconds: 12, wrongGoesToReview: true, best: 15),
        '실수 없이 12초 · 최고 기록');
    expect(
        wordMatchResultNote(
            mistakes: 3, seconds: 40, wrongGoesToReview: true, best: 15),
        '실수 3번(+3초) · 43초 · 최고 15초\n헷갈린 단어는 오늘 복습에 올려 두었어요.');
  });

  test('기록은 걸린 초에 실수마다 1초를 더한 것', () {
    expect(wordMatchScore(40, mistakes: 0), 40);
    expect(wordMatchScore(40, mistakes: 3), 43);
  });

  test('새 기록인지: 지난 기록이 없거나 그보다 빠를 때만', () {
    expect(wordMatchIsRecord(12, best: null), isTrue);
    expect(wordMatchIsRecord(12, best: 13), isTrue);
    expect(wordMatchIsRecord(12, best: 12), isFalse);
    expect(wordMatchIsRecord(12, best: 11), isFalse);
    expect(wordMatchIsRecord(0, best: null), isTrue);
  });

  // 화면이 틀에 넘기는 값(2026-12-12). 값을 바꿔 망가뜨려 보니 진행 막대의
  // 찬 정도, 알림 줄의 색, 다시 단추에 적는 수를 테스트가 못 잡았다.
  double barValue(WidgetTester tester) => tester
      .widget<LinearProgressIndicator>(find.byType(LinearProgressIndicator))
      .value!;

  testWidgets('진행 막대는 지은 짝만큼 찬다(카드 수가 아니다)', (tester) async {
    await pumpGame(tester);
    expect(barValue(tester), 0);
    await tapCard(tester, 'nervous');
    expect(barValue(tester), 0, reason: '카드 하나만 골랐다');
    await tapCard(tester, '긴장한');
    expect(barValue(tester), 0.5);
    await tapCard(tester, '일정');
    await tapCard(tester, 'schedule');
    expect(barValue(tester), 1);
  });
}
