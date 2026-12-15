// 단어 게임은 판을 하는 동안 '바뀌었다'고 알리지 않고, 판을 닫을 때 한 번
// 알린다(2026-12-12).
//
// 알림(`MyWordStore.revision`)이 가면 단어 탭과 홈이 단어와 복습 기록을 전부
// 다시 읽는다. 로그인 계정은 서버에서 단어 전체를 다시 받는다. 게임은 답
// 하나마다 푼 횟수를 적고, 틀리면 기한도 당긴다 - 알림을 그때마다 보내면 열
// 문제짜리 한 판에 열 번에서 스무 번을 다시 읽었다(다 틀리면 19번, 스펠링
// 쓰기는 20번, 짝 맞추기는 6번).
//
// 실행: flutter test test/features/collection/word_game_notify_test.dart
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:parrokit/core/content/my_word_store.dart';
import 'package:parrokit/core/content/word_review_store.dart';
import 'package:parrokit/core/shared/theme/app_theme.dart';
import 'package:parrokit/features/collection/shell/presentation/widgets/word_collection_preview.dart';
import 'package:parrokit/features/collection/shell/presentation/widgets/word_game_match_sheet.dart';
import 'package:parrokit/features/collection/shell/presentation/widgets/word_game_picker_sheet.dart';
import 'package:parrokit/features/collection/shell/presentation/widgets/word_game_play_sheet.dart';
import 'package:parrokit/features/collection/shell/presentation/widgets/word_game_typing_sheet.dart';
import 'package:shared_preferences/shared_preferences.dart';
// 쓰기가 늦게 끝나는 상황을 만들려고 저장소 자리를 바꿔 끼운다.
// ignore: depend_on_referenced_packages
import 'package:shared_preferences_platform_interface/shared_preferences_platform_interface.dart';
// ignore: depend_on_referenced_packages
import 'package:shared_preferences_platform_interface/types.dart';

/// 쓰기가 [gate]가 열릴 때까지 끝나지 않는 저장소(느린 기기처럼).
class _SlowWrites extends SharedPreferencesStorePlatform {
  _SlowWrites(this.inner, this.gate);

  final SharedPreferencesStorePlatform inner;
  final Completer<void> gate;

  @override
  Future<bool> clear() => inner.clear();

  @override
  Future<Map<String, Object>> getAll() => inner.getAll();

  @override
  Future<Map<String, Object>> getAllWithParameters(
          GetAllParameters parameters) =>
      inner.getAllWithParameters(parameters);

  @override
  Future<bool> remove(String key) => inner.remove(key);

  @override
  Future<bool> setValue(String valueType, String key, Object value) async {
    await gate.future;
    return inner.setValue(valueType, key, value);
  }
}

void main() {
  const tts = MethodChannel('flutter_tts');
  var bumps = 0;
  void count() => bumps++;

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    MyWordStore.cloud = null;
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(tts, (call) async {
      if (call.method == 'isLanguageAvailable') return true;
      return 1;
    });
  });
  tearDown(() {
    MyWordStore.revision.removeListener(count);
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(tts, null);
  });

  Finder key(String k) => find.byKey(ValueKey(k));

  /// 단어 열둘을 넣고(모두 복습해 기한이 남아 있다) 단어 탭을 띄운 뒤, 그
  /// 뒤로 오는 알림을 센다.
  Future<List<MyWord>> pumpTab(WidgetTester tester) async {
    tester.view.physicalSize = const Size(440, 956);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    for (var i = 0; i < 12; i++) {
      await MyWordStore.add('guest',
          language: '영어', word: 'word$i', meaning: '뜻$i');
    }
    final words = await MyWordStore.load('guest');
    for (final word in words) {
      await WordReviewStore.record('guest', word.id, rating: ReviewRating.easy);
    }
    await tester.pumpWidget(MaterialApp(
      theme: AppTheme.light,
      home: const Scaffold(body: WordCollectionPreview()),
    ));
    await tester.pumpAndSettle();
    expect(find.text('D-day'), findsNothing, reason: '기한이 된 단어가 없이 시작한다');
    bumps = 0;
    MyWordStore.revision.addListener(count);
    return words;
  }

  Future<void> tap(WidgetTester tester, String k) async {
    await tester.ensureVisible(key(k));
    await tester.tap(key(k));
    await tester.pumpAndSettle(const Duration(milliseconds: 100));
  }

  Future<void> open(WidgetTester tester, WordGame game) async {
    await tap(tester, 'word-game-picker');
    await tap(tester, 'word-game-${game.name}');
  }

  /// 고르기 게임을 끝까지 푼다. [wrong]이면 문제마다 틀린 보기를 누른다.
  /// 푼 문제의 단어 id들을 돌려준다.
  Future<List<String>> playChoices(WidgetTester tester,
      {required bool wrong, int? only}) async {
    final questions = tester
        .widget<WordGamePlaySheet>(find.byType(WordGamePlaySheet))
        .questions;
    final asked = questions.take(only ?? questions.length).toList();
    for (final question in asked) {
      final right = question.answerIndex;
      await tap(
          tester, 'word-game-choice-${wrong ? (right == 0 ? 1 : 0) : right}');
      await tap(tester, 'word-game-next');
    }
    return [for (final question in asked) question.wordId];
  }

  testWidgets('고르기 게임: 답하는 동안에는 알리지 않고, 판을 닫을 때 한 번 알린다', (tester) async {
    await pumpTab(tester);
    await open(tester, WordGame.meaningChoice);
    final wrongIds = await playChoices(tester, wrong: true);
    expect(wrongIds, hasLength(10));
    await tester.pumpAndSettle(const Duration(seconds: 1));
    expect(bumps, 0, reason: '열 문제를 다 틀렸다 - 적기는 하되 알리지는 않는다');

    // 알리지 않았어도 적혀 있다: 기한이 당겨지고 푼 횟수가 올랐다.
    final now = DateTime.now();
    final written = await WordReviewStore.loadAll('guest');
    for (final id in wrongIds) {
      expect(written[id]!.dueAt!.isAfter(now), isFalse, reason: id);
      expect(written[id]!.gamePlayCount(WordGame.meaningChoice.name), 1,
          reason: id);
    }

    await tap(tester, 'word-game-done');
    expect(find.byType(WordGamePlaySheet), findsNothing);
    expect(bumps, 1, reason: '판을 닫을 때 한 번');
    // 그 알림으로 단어 탭이 다시 읽었다: 틀린 단어가 오늘 복습할 것으로 보인다.
    expect(find.text('D-day'), findsWidgets);
  });

  testWidgets('다 맞혀도(푼 횟수만 적혀도) 닫을 때 한 번 알린다', (tester) async {
    await pumpTab(tester);
    await open(tester, WordGame.meaningChoice);
    final ids = await playChoices(tester, wrong: false);
    expect(bumps, 0);
    await tap(tester, 'word-game-done');
    expect(bumps, 1);
    expect(find.text('D-day'), findsNothing, reason: '맞힌 단어의 기한은 그대로다');
    final written = await WordReviewStore.loadAll('guest');
    expect(written[ids.first]!.gamePlayCount(WordGame.meaningChoice.name), 1);
  });

  testWidgets('아무것도 풀지 않고 닫으면 알리지 않는다', (tester) async {
    await pumpTab(tester);
    await open(tester, WordGame.meaningChoice);
    await tap(tester, 'close-word-game');
    // 아직 답한 것이 없으면 묻지 않고 닫힌다. 물으면 그만한다고 답한다.
    if (key('word-game-leave-confirm').evaluate().isNotEmpty) {
      await tap(tester, 'word-game-leave-confirm');
    }
    expect(find.byType(WordGamePlaySheet), findsNothing);
    expect(bumps, 0);
  });

  testWidgets('하다가 그만둬도 그때까지 적은 것을 한 번 알린다', (tester) async {
    await pumpTab(tester);
    await open(tester, WordGame.meaningChoice);
    await playChoices(tester, wrong: true, only: 3);
    expect(bumps, 0);
    await tap(tester, 'close-word-game');
    await tap(tester, 'word-game-leave-confirm');
    expect(find.byType(WordGamePlaySheet), findsNothing);
    expect(bumps, 1);
    expect(find.text('D-day'), findsNWidgets(3));
  });

  testWidgets('적던 것이 다 적힌 뒤에 알린다(느린 기기에서 판을 바로 닫아도)', (tester) async {
    await pumpTab(tester);
    final gate = Completer<void>();
    SharedPreferencesStorePlatform.instance =
        _SlowWrites(SharedPreferencesStorePlatform.instance, gate);

    await open(tester, WordGame.meaningChoice);
    await playChoices(tester, wrong: true, only: 2);
    await tap(tester, 'close-word-game');
    await tap(tester, 'word-game-leave-confirm');
    expect(find.byType(WordGamePlaySheet), findsNothing);
    await tester.pumpAndSettle(const Duration(seconds: 1));
    expect(bumps, 0, reason: '아직 적는 중이다 - 지금 알리면 듣는 쪽이 적기 전 것을 읽는다');

    gate.complete();
    await tester.pumpAndSettle(const Duration(milliseconds: 100));
    expect(bumps, 1);
    expect(find.text('D-day'), findsNWidgets(2));
  });

  testWidgets('쓰기 게임: 답하는 동안에는 알리지 않고, 닫을 때 한 번 알린다', (tester) async {
    await pumpTab(tester);
    await open(tester, WordGame.typeSpelling);
    final questions =
        tester.widget<WordTypingSheet>(find.byType(WordTypingSheet)).questions;
    for (var i = 0; i < questions.length; i++) {
      await tester.enterText(key('word-game-input'), 'zzzz');
      await tester.pump();
      await tap(tester, 'word-game-next'); // 확인
      await tap(tester, 'word-game-next'); // 다음
    }
    await tester.pumpAndSettle(const Duration(seconds: 1));
    expect(bumps, 0);
    await tap(tester, 'word-game-done');
    expect(find.byType(WordTypingSheet), findsNothing);
    expect(bumps, 1);
    expect(find.text('D-day'), findsWidgets);
  });

  testWidgets('짝 맞추기: 짝을 짓는 동안에는 알리지 않고, 닫을 때 한 번 알린다', (tester) async {
    await pumpTab(tester);
    await open(tester, WordGame.matchCards);
    final cards =
        tester.widget<WordMatchSheet>(find.byType(WordMatchSheet)).cards;
    for (var i = 0; i < cards.length; i++) {
      if (!cards[i].isWord) continue;
      final pair = cards
          .indexWhere((card) => !card.isWord && card.wordId == cards[i].wordId);
      await tester.tap(key('word-match-card-$i'));
      await tester.pump(const Duration(milliseconds: 50));
      await tester.tap(key('word-match-card-$pair'));
      await tester.pumpAndSettle(const Duration(milliseconds: 100));
    }
    await tester.pumpAndSettle(const Duration(seconds: 1));
    expect(bumps, 0);
    await tap(tester, 'word-game-done');
    expect(find.byType(WordMatchSheet), findsNothing);
    expect(bumps, 1);
  });
}
