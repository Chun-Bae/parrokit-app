// 게임 화면이 사라진 뒤의 일(2026-12-12).
//
// 비동기 작업 뒤에 화면을 쓸 때의 검사와, 떠날 때 타이머를 끄는 자리를 본다.
// 평소에는 멀쩡하다가 게임을 열자마자 닫거나, 틀린 짝이 빨갛게 깜빡이는 0.7초
// 사이에 닫을 때만 오류가 나는 종류다. 그 자리 17곳을 빼 보니 13곳을 테스트가
// 못 잡았다. 겹으로 막아 둔 곳은 하나를 빼도 결과가 같다 - 여기서는 그 상황
// 자체를 묶는다(둘을 다 빼면 깨진다).
//
// 타이머가 남았는지는 테스트 틀이 본다: 테스트가 끝날 때 아직 도는 타이머가
// 있으면 그 테스트가 깨진다.
//
// 실행: flutter test test/features/collection/word_game_lifecycle_test.dart
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:parrokit/core/content/my_word_store.dart';
import 'package:parrokit/core/content/word_game.dart';
import 'package:parrokit/core/content/word_game_filter.dart';
import 'package:parrokit/core/shared/theme/app_theme.dart';
import 'package:parrokit/core/shared/widgets/speak_controls.dart';
import 'package:parrokit/features/collection/shell/presentation/widgets/word_game_frame.dart';
import 'package:parrokit/features/collection/shell/presentation/widgets/word_game_match_sheet.dart';
import 'package:parrokit/features/collection/shell/presentation/widgets/word_game_picker_sheet.dart';
import 'package:parrokit/features/collection/shell/presentation/widgets/word_game_play_sheet.dart';
import 'package:parrokit/features/collection/shell/presentation/widgets/word_game_typing_sheet.dart';
import 'package:shared_preferences/shared_preferences.dart';
// ignore: depend_on_referenced_packages
import 'package:shared_preferences_platform_interface/shared_preferences_platform_interface.dart';
// ignore: depend_on_referenced_packages
import 'package:shared_preferences_platform_interface/types.dart';

const _choice = [
  WordGameQuestion(
      wordId: 'a',
      prompt: 'nervous',
      choices: ['긴장한', '일정'],
      answerIndex: 0,
      say: 'nervous'),
  WordGameQuestion(
      wordId: 'b', prompt: 'schedule', choices: ['일정', '긴장한'], answerIndex: 0),
];

const _listen = [
  WordGameQuestion(
      wordId: 'a',
      prompt: '',
      speak: 'nervous',
      reveal: 'nervous',
      choices: ['긴장한', '일정'],
      answerIndex: 0),
];

const _typing = [
  WordTypingQuestion(
      wordId: 'a', prompt: '긴장한', answer: 'nervous', say: 'nervous'),
];

const _cards = [
  WordMatchCard(wordId: 'a', text: 'nervous', isWord: true),
  WordMatchCard(wordId: 'b', text: '일정', isWord: false),
  WordMatchCard(wordId: 'b', text: 'schedule', isWord: true),
  WordMatchCard(wordId: 'a', text: '긴장한', isWord: false),
];

final _words = [
  for (var i = 0; i < 10; i++)
    MyWord(id: 'w$i', language: '영어', word: 'word$i', meaning: '뜻$i'),
];

/// 읽기를 [gate]가 열릴 때까지 붙잡아 두는 저장소. 적어 둔 것을 읽는 사이에
/// 화면이 사라지는 상황을 만든다.
class _SlowReads extends SharedPreferencesStorePlatform {
  _SlowReads(this.inner, this.gate);

  final SharedPreferencesStorePlatform inner;
  final Completer<void> gate;

  @override
  Future<bool> clear() => inner.clear();

  @override
  Future<Map<String, Object>> getAll() async {
    await gate.future;
    return inner.getAll();
  }

  @override
  Future<Map<String, Object>> getAllWithParameters(
      GetAllParameters parameters) async {
    await gate.future;
    return inner.getAllWithParameters(parameters);
  }

  @override
  Future<bool> remove(String key) => inner.remove(key);

  @override
  Future<bool> setValue(String valueType, String key, Object value) =>
      inner.setValue(valueType, key, value);
}

void main() {
  const tts = MethodChannel('flutter_tts');
  final notice = find.byKey(const ValueKey('word-game-sound-notice'));

  // 그 언어의 음성이 기기에 없다고 답하게 한다 - 듣기 단추를 누르면 알림이 뜬다.
  void noVoice() =>
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(tts, (call) async {
        if (call.method == 'isLanguageAvailable') return false;
        return 1;
      });

  tearDown(() => TestDefaultBinaryMessengerBinding
      .instance.defaultBinaryMessenger
      .setMockMethodCallHandler(tts, null));

  Future<void> pump(WidgetTester tester, Widget sheet) => tester.pumpWidget(
      MaterialApp(theme: AppTheme.light, home: Scaffold(body: sheet)));

  /// 화면을 통째로 치운다.
  Future<void> leave(WidgetTester tester) =>
      tester.pumpWidget(const SizedBox());

  group('떠날 때 타이머를 끈다', () {
    testWidgets('고르는 게임: 소리 알림이 떠 있을 때 사라져도 타이머가 남지 않는다', (tester) async {
      noVoice();
      await pump(
          tester,
          const WordGamePlaySheet(
              title: '듣고 고르기', questions: _listen, language: '일본어'));
      await tester.pumpAndSettle();
      expect(tester.widget<Text>(notice).data, ttsNoVoiceHint);
      await leave(tester);
    });

    testWidgets('쓰는 게임: 소리 알림이 떠 있을 때 사라져도 타이머가 남지 않는다', (tester) async {
      noVoice();
      await pump(
          tester,
          const WordTypingSheet(
              title: '스펠링 쓰기', questions: _typing, language: '일본어'));
      await tester.tap(find.byKey(const ValueKey('word-game-give-up')));
      await tester.pump();
      await tester.tap(find.byKey(const ValueKey('word-game-say')));
      await tester.pumpAndSettle();
      expect(tester.widget<Text>(notice).data, ttsNoVoiceHint);
      await leave(tester);
    });

    testWidgets('짝 맞추기: 틀린 짝이 빨갛게 보이는 사이에 사라져도 타이머가 남지 않는다', (tester) async {
      await pump(
          tester, const WordMatchSheet(title: '카드 짝 맞추기', cards: _cards));
      await tester.tap(find.text('nervous'));
      await tester.pump();
      await tester.tap(find.text('일정'));
      await tester.pump();
      await leave(tester);
    });
  });

  group('사라진 화면을 건드리지 않는다', () {
    testWidgets('게임을 고르는 사이에 여는 화면이 사라지면 게임을 열지 않는다', (tester) async {
      SharedPreferences.setMockInitialValues({});
      final shown = ValueNotifier(true);
      addTearDown(shown.dispose);
      await tester.pumpWidget(MaterialApp(
        theme: AppTheme.light,
        home: Scaffold(
          body: ValueListenableBuilder<bool>(
            valueListenable: shown,
            builder: (context, show, _) => !show
                ? const SizedBox()
                : Builder(
                    builder: (context) => TextButton(
                      onPressed: () => openWordGames(context,
                          accountId: 'me',
                          words: _words,
                          reviews: const {},
                          language: '영어'),
                      child: const Text('열기'),
                    ),
                  ),
          ),
        ),
      ));
      await tester.tap(find.text('열기'));
      await tester.pumpAndSettle();

      // 고르기 시트는 그대로 떠 있고, 연 단추만 사라진다.
      shown.value = false;
      await tester.pump();
      expect(find.text('열기'), findsNothing);

      await tester.tap(
          find.byKey(ValueKey('word-game-${WordGame.meaningChoice.name}')));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(find.byKey(const ValueKey('word-game-prompt')), findsNothing,
          reason: '게임을 열 자리가 없다');
    });

    testWidgets('고르기 시트: 적어 둔 조건을 읽는 사이에 닫혀도 오류가 없다', (tester) async {
      SharedPreferences.setMockInitialValues({
        WordGameFilterStore.key: const WordGameFilter(dueOnly: true).encode(),
      });
      final gate = Completer<void>();
      SharedPreferencesStorePlatform.instance =
          _SlowReads(SharedPreferencesStorePlatform.instance, gate);

      await pump(
          tester,
          WordGamePickerSheet(
              words: _words, reviews: const {}, language: '영어'));
      await leave(tester);

      // 이제 읽기가 끝난다. 시트는 이미 없다.
      gate.complete();
      await tester.runAsync(() => Future<void>.delayed(Duration.zero));
      await tester.pump();
      expect(tester.takeException(), isNull);
      // 읽기는 정말 됐다(붙잡아 둔 것이 풀렸다).
      expect(
          (await tester.runAsync(WordGameFilterStore.load))!.dueOnly, isTrue);
    });

    testWidgets('소리 알림: 화면이 사라진 뒤에 알릴 일이 생겨도 오류가 없다', (tester) async {
      await pump(
          tester,
          const WordGamePlaySheet(
              title: '뜻 고르기', questions: _choice, language: '영어'));
      await tester.tap(find.byKey(const ValueKey('word-game-choice-0')));
      await tester.pump();
      // 듣기 단추가 소리를 못 낼 때 부르는 것. 읽는 기능은 늦게 답할 수 있다.
      final onNotice = tester
          .widget<WordGameFeedback>(find.byType(WordGameFeedback))
          .onNotice!;
      await leave(tester);
      onNotice('소리를 낼 수 없어요');
      await tester.pump();
      expect(tester.takeException(), isNull);
    });

    testWidgets('답하자마자 같은 화면 그리기 안에서 사라져도 오류가 없다', (tester) async {
      await pump(
          tester,
          const WordGamePlaySheet(
              title: '뜻 고르기', questions: _choice, language: '영어'));
      // 누르고 화면을 다시 그리기 전에 치운다. 답한 뒤 알림 줄로 미는 일이
      // 그리기 끝에 예약되어 있다.
      await tester.tap(find.byKey(const ValueKey('word-game-choice-0')));
      await leave(tester);
      expect(tester.takeException(), isNull);
    });
  });

  testWidgets('소리 알림을 이어서 띄우면 뒤의 것이 제 시간만큼 떠 있는다', (tester) async {
    await pump(
        tester,
        const WordGamePlaySheet(
            title: '뜻 고르기', questions: _choice, language: '영어'));
    await tester.tap(find.byKey(const ValueKey('word-game-choice-0')));
    await tester.pump();
    final onNotice = tester
        .widget<WordGameFeedback>(find.byType(WordGameFeedback))
        .onNotice!;

    onNotice('첫 알림');
    await tester.pump(const Duration(seconds: 3));
    onNotice('둘째 알림');
    await tester.pump();
    // 첫 알림을 띄운 지 5초. 첫 타이머를 안 껐으면 4초에 둘째 알림까지 지운다.
    await tester.pump(const Duration(seconds: 2));
    expect(tester.widget<Text>(notice).data, '둘째 알림');
    await tester.pump(const Duration(seconds: 3));
    expect(notice, findsNothing);
  });
}
