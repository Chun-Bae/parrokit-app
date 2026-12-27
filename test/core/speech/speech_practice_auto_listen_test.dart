// 따라 말하기 화면: 내 차례면 스스로 듣는 쪽의 조건(정리 잡 반복 651).
//
// 스스로 듣기(`autoListen`)를 켜고 끄는 길을 테스트가 안 봐서 둘이 `&&`↔`||`를
// 바꿔도 통과했다.
// - 듣기 예약이 걸린 뒤 내 차례가 끝나면(`autoListen`이 꺼지면) 그 예약은 듣지 않는다
// - 통과하고 다음 문장으로 넘어가기 전에 내 차례가 끝나면 넘기지 않는다
//
// 실행: flutter test test/core/speech/speech_practice_auto_listen_test.dart
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:parrokit/core/speech/phrase_recognizer.dart';
import 'package:parrokit/core/speech/presentation/speech_practice_view.dart';

class _Recognizer implements PhraseRecognizer {
  int starts = 0;
  int stops = 0;
  void Function(String)? onResult;
  void Function(String?)? onDone;

  @override
  Future<bool> start({
    required String localeId,
    required void Function(String text) onResult,
    required void Function(String? error) onDone,
    void Function(double level)? onLevel,
  }) async {
    starts++;
    this.onResult = onResult;
    this.onDone = onDone;
    return true;
  }

  @override
  Future<void> stop() async => stops++;
}

void main() {
  late _Recognizer recognizer;
  late ValueNotifier<bool> autoListen;
  late ValueNotifier<bool> here;
  late List<PracticeAttemptResult> attempts;
  late List<double?> completes;

  Future<void> show(WidgetTester tester, {bool auto = true}) async {
    recognizer = _Recognizer();
    autoListen = ValueNotifier(auto);
    completes = [];
    here = ValueNotifier(true);
    attempts = [];
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: AnimatedBuilder(
          animation: Listenable.merge([autoListen, here]),
          builder: (_, __) => SpeechPracticeView(
            phrase: 'Hello there!',
            localeId: 'en_US',
            recognizer: recognizer,
            enabled: true,
            reduceMotion: true,
            autoListen: autoListen.value,
            here: here.value,
            onAttempt: attempts.add,
            onBeforeStart: () {},
            onComplete: completes.add,
          ),
        ),
      ),
    ));
  }

  testWidgets('내 차례면 잠깐 뒤 스스로 듣는다', (tester) async {
    await show(tester);
    expect(recognizer.starts, 0);
    await tester.pump(const Duration(milliseconds: 600));
    expect(recognizer.starts, 1);
  });

  // 스스로 듣는 동안에는 마이크 단추가 없어서(다시 하기 단추만 있다) 손으로
  // 멈추기는 내 차례가 아닐 때만 된다. 그 뒤 내 차례가 되면 다시 스스로 듣는다.
  testWidgets('내 차례가 아닐 때 손으로 멈췄어도 내 차례가 되면 스스로 듣는다', (tester) async {
    await show(tester, auto: false);
    await tester.tap(find.byKey(const ValueKey('preview-microphone')));
    await tester.pump();
    await tester.tap(find.byKey(const ValueKey('preview-microphone')));
    await tester.pump();
    expect(recognizer.starts, 1);

    autoListen.value = true;
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 600));
    expect(recognizer.starts, 2);
  });

  testWidgets('듣기 예약 뒤 내 차례가 끝나면 그 예약은 듣지 않는다', (tester) async {
    await show(tester);
    await tester.pump(const Duration(milliseconds: 100));
    autoListen.value = false;
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    expect(recognizer.starts, 0);
  });

  testWidgets('통과 뒤 넘어가기 전에 내 차례가 끝나면 넘기지 않는다', (tester) async {
    await show(tester);
    await tester.pump(const Duration(milliseconds: 600));
    recognizer.onResult!('hello there');
    await tester.pump();

    autoListen.value = false;
    await tester.pump();
    await tester.pump(const Duration(seconds: 2));
    expect(completes, isEmpty);
  });

  testWidgets('통과하면 잠깐 뒤 다음 문장으로 넘긴다', (tester) async {
    await show(tester);
    await tester.pump(const Duration(milliseconds: 600));
    recognizer.onResult!('hello there');
    await tester.pump();
    await tester.pump(const Duration(seconds: 2));
    expect(completes, [1.0]);
  });

  // 휴대폰이 말이 끝난 것을 먼저 알아채면 마지막 말과 끝 소식이 붙어서 온다.
  // 전에는 '다음 문장으로 넘어가요'라고만 하고 멈춰 있었다(12-27).
  testWidgets('다 맞지는 않아도 통과한 채 듣기가 끝나면 넘긴다', (tester) async {
    await show(tester);
    await tester.pump(const Duration(milliseconds: 600));
    recognizer.onResult!('hello the');
    recognizer.onDone!(null);
    await tester.pump();
    expect(find.text('잘했어요! 다음 문장으로 넘어가요.'), findsOneWidget);
    await tester.pump(const Duration(seconds: 2));
    expect(completes, [0.8]);
    expect(attempts, hasLength(1));
  });

  // 손님 눈 목록 23 '거2'(12-25): 홈으로 나가도 마이크가 켜져 있었다.
  group('자리를 뜨면', () {
    void leave(WidgetTester tester) => tester.binding
      ..handleAppLifecycleStateChanged(AppLifecycleState.inactive)
      ..handleAppLifecycleStateChanged(AppLifecycleState.hidden)
      ..handleAppLifecycleStateChanged(AppLifecycleState.paused);
    void comeBack(WidgetTester tester) => tester.binding
      ..handleAppLifecycleStateChanged(AppLifecycleState.hidden)
      ..handleAppLifecycleStateChanged(AppLifecycleState.inactive)
      ..handleAppLifecycleStateChanged(AppLifecycleState.resumed);

    testWidgets('앱을 나가면 마이크를 끄고, 돌아오면 이어서 듣는다', (tester) async {
      await show(tester);
      await tester.pump(const Duration(milliseconds: 600));
      expect((recognizer.starts, recognizer.stops), (1, 0));

      leave(tester);
      await tester.pump(const Duration(seconds: 20));
      expect((recognizer.starts, recognizer.stops), (1, 1));
      expect(attempts, isEmpty, reason: '말할 틈이 없었으니 못 맞힌 것으로 적지 않는다');

      comeBack(tester);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 600));
      expect(recognizer.starts, 2);
    });

    testWidgets('들으려던 참에 나가도 밖에서 켜지 않는다', (tester) async {
      await show(tester);
      leave(tester);
      await tester.pump(const Duration(seconds: 5));
      expect(recognizer.starts, 0);
      comeBack(tester);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 600));
      expect(recognizer.starts, 1);
    });

    testWidgets('권한을 묻는 창처럼 잠깐 가려진 것으로는 끄지 않는다', (tester) async {
      await show(tester);
      await tester.pump(const Duration(milliseconds: 600));
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
      await tester.pump();
      expect(recognizer.stops, 0);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    });

    testWidgets('위에 창이 뜨면 끄고, 닫히면 이어서 듣는다', (tester) async {
      await show(tester);
      await tester.pump(const Duration(milliseconds: 600));
      here.value = false;
      await tester.pump();
      await tester.pump(const Duration(seconds: 5));
      expect((recognizer.starts, recognizer.stops), (1, 1));
      here.value = true;
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 600));
      expect(recognizer.starts, 2);
    });

    testWidgets('이미 맞춘 뒤에 나가면 통과로 끝낸다', (tester) async {
      await show(tester);
      await tester.pump(const Duration(milliseconds: 600));
      recognizer.onResult!('hello ther');
      await tester.pump();
      expect(attempts, isEmpty);
      leave(tester);
      await tester.pump(const Duration(seconds: 2));
      expect(attempts.single.success, isTrue);
      expect(completes, hasLength(1));
      comeBack(tester);
    });
  });
}
