// 단어 게임에서 소리를 낼 수 없을 때는 시트 안에 알린다(2026-12-11).
//
// 듣기 단추는 그 언어의 음성이 기기에 없거나 읽는 기능을 준비하지 못하면
// 알림을 띄운다. 전에는 토스트로 띄웠는데, 토스트는 바닥 시트 뒤에 깔려
// 게임 중에는 보이지 않았다 - 눌러도 아무 일도 없는 것처럼 보였다.
//
// 실행: flutter test test/features/collection/word_game_sound_notice_test.dart
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:parrokit/core/content/word_game.dart';
import 'package:parrokit/core/shared/theme/app_theme.dart';
import 'package:parrokit/core/shared/utils/undo_toast.dart';
import 'package:parrokit/core/shared/widgets/speak_controls.dart';
import 'package:parrokit/features/collection/shell/presentation/widgets/word_game_play_sheet.dart';
import 'package:parrokit/features/collection/shell/presentation/widgets/word_game_typing_sheet.dart';

const _listen = [
  WordGameQuestion(
      wordId: 'a',
      prompt: '',
      speak: 'nervous',
      reveal: 'nervous',
      choices: ['긴장한', '일정'],
      answerIndex: 0),
];

const _choice = [
  WordGameQuestion(
      wordId: 'a',
      prompt: 'nervous',
      choices: ['긴장한', '일정'],
      answerIndex: 0,
      say: 'nervous'),
];

const _typing = [
  WordTypingQuestion(
      wordId: 'a', prompt: '긴장한', answer: 'nervous', say: 'nervous'),
];

void main() {
  const channel = MethodChannel('flutter_tts');
  final notice = find.byKey(const ValueKey('word-game-sound-notice'));
  final say = find.byKey(const ValueKey('word-game-say'));

  /// 음성 쪽이 어떻게 답할지 정한다.
  void mockTts({bool hasVoice = true, bool ready = true}) {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, (call) async {
      if (!ready && call.method == 'setSpeechRate') {
        throw PlatformException(code: 'unavailable');
      }
      if (call.method == 'isLanguageAvailable') return hasVoice;
      return 1;
    });
  }

  tearDown(() => TestDefaultBinaryMessengerBinding
      .instance.defaultBinaryMessenger
      .setMockMethodCallHandler(channel, null));

  Future<void> pump(WidgetTester tester, Widget sheet) => tester.pumpWidget(
      MaterialApp(theme: AppTheme.light, home: Scaffold(body: sheet)));
  String noticeText(WidgetTester tester) => tester.widget<Text>(notice).data!;

  group('그 언어의 음성이 기기에 없을 때', () {
    setUp(() => mockTts(hasVoice: false));

    testWidgets('듣고 고르기: 문제가 뜨자마자 시트 안에 알리고, 잠시 뒤 사라진다', (tester) async {
      await pump(
          tester,
          const WordGamePlaySheet(
              title: '듣고 고르기', questions: _listen, language: '일본어'));
      await tester.pumpAndSettle();
      expect(noticeText(tester), ttsNoVoiceHint);

      await tester.pump(undoToastDuration);
      expect(notice, findsNothing);
    });

    testWidgets('답한 뒤 듣기 단추를 눌러도 시트 안에 알린다', (tester) async {
      await pump(
          tester,
          const WordGamePlaySheet(
              title: '뜻 고르기', questions: _choice, language: '영어'));
      await tester.pumpAndSettle();
      expect(notice, findsNothing, reason: '누르기 전에는 알릴 것이 없다');

      await tester.tap(find.byKey(const ValueKey('word-game-choice-0')));
      await tester.pump();
      await tester.tap(say);
      await tester.pumpAndSettle();
      expect(noticeText(tester), ttsNoVoiceHint);
      await tester.pump(undoToastDuration);
    });

    testWidgets('쓰는 게임도 같다', (tester) async {
      await pump(
          tester,
          const WordTypingSheet(
              title: '스펠링 쓰기',
              questions: _typing,
              inputHint: '단어를 적어요',
              spelling: true,
              language: '영어'));
      await tester.tap(find.byKey(const ValueKey('word-game-give-up')));
      await tester.pump();
      await tester.tap(say);
      await tester.pumpAndSettle();
      expect(noticeText(tester), ttsNoVoiceHint);
      await tester.pump(undoToastDuration);
    });
  });

  group('읽는 기능을 준비하지 못했을 때', () {
    setUp(() => mockTts(ready: false));

    testWidgets('듣고 고르기: 스스로 읽어 주기로 한 자리라 누르지 않아도 알린다', (tester) async {
      await pump(
          tester,
          const WordGamePlaySheet(
              title: '듣고 고르기', questions: _listen, language: '영어'));
      await tester.pumpAndSettle();
      expect(noticeText(tester), ttsNotReadyHint);
      await tester.pump(undoToastDuration);
    });

    testWidgets('답한 뒤 듣기 단추: 처음 누를 때 바로 알린다', (tester) async {
      await pump(
          tester,
          const WordGamePlaySheet(
              title: '뜻 고르기', questions: _choice, language: '영어'));
      await tester.tap(find.byKey(const ValueKey('word-game-choice-0')));
      await tester.pump();
      await tester.tap(say);
      await tester.pumpAndSettle();
      expect(noticeText(tester), ttsNotReadyHint);
      await tester.pump(undoToastDuration);
    });
  });

  testWidgets('소리가 잘 나면 알림이 없다', (tester) async {
    mockTts();
    await pump(
        tester,
        const WordGamePlaySheet(
            title: '듣고 고르기', questions: _listen, language: '영어'));
    await tester.pumpAndSettle();
    expect(notice, findsNothing);
  });

  group('시트 밖에서 쓰는 듣기 단추', () {
    testWidgets('알릴 곳을 주면 그리로 알린다', (tester) async {
      mockTts(hasVoice: false);
      final notices = <String>[];
      await tester.pumpWidget(MaterialApp(
        home: Scaffold(
          body: SpeakControls(
              text: 'nervous', language: '영어', onNotice: notices.add),
        ),
      ));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('speak-text')));
      await tester.pumpAndSettle();
      expect(notices, [ttsNoVoiceHint]);
    });

    testWidgets('스스로 읽지 않는 자리는 준비를 못 해도 누르기 전에는 알리지 않는다', (tester) async {
      mockTts(ready: false);
      final notices = <String>[];
      await tester.pumpWidget(MaterialApp(
        home: Scaffold(
          body: SpeakControls(
              text: 'nervous', language: '영어', onNotice: notices.add),
        ),
      ));
      await tester.pumpAndSettle();
      expect(notices, isEmpty);
      await tester.tap(find.byKey(const ValueKey('speak-text')));
      await tester.pumpAndSettle();
      expect(notices, [ttsNotReadyHint]);
    });

    // 게임은 되풀이 단추를 두지 않지만, 문장·단어 상세는 둔다. 알리는 길을
    // 바꾸면서 이 단추만 빠뜨리지 않았는지 본다(2026-12-11).
    testWidgets('되풀이 단추도 준비를 못 했으면 누를 때 알린다', (tester) async {
      mockTts(ready: false);
      final notices = <String>[];
      await tester.pumpWidget(MaterialApp(
        home: Scaffold(
          body: SpeakControls(
              text: 'nervous', language: '영어', onNotice: notices.add),
        ),
      ));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('repeat-text')));
      await tester.pumpAndSettle();
      expect(notices, [ttsNotReadyHint]);
    });
  });
}
