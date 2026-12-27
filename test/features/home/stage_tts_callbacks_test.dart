// 홈 무대 '듣기' 모드가 읽기 신호를 받는다(안드로이드 점검 126, 양쪽 같음).
//
// flutter_tts는 `FlutterTts()`를 만들 때마다 새 것이 채널 신호를 가져간다.
// 무대는 앱이 켜질 때 만들어지고 문장·단어 상세의 듣기 단추는 열 때마다
// 만들어져서, 상세를 한 번 열고 나면 무대가 '다 읽었다'를 못 받아 빈
// 말풍선으로 멈췄다(에뮬레이터에서 상세를 연 뒤 홈 듣기 모드로 봄). 무대도
// 읽기 직전에 신호를 가져온다.
//
// 실행: flutter test test/features/home/stage_tts_callbacks_test.dart
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_tts/flutter_tts.dart';
import 'package:parrokit/core/content/my_sentence_store.dart';
import 'package:parrokit/core/content/sentence_activity_store.dart';
import 'package:parrokit/core/shared/utils/show_toast.dart';
import 'package:parrokit/features/home/dashboard/presentation/stage_preview_screen.dart';
import 'package:shared_preferences/shared_preferences.dart';

Future<void> _ttsEvent(String name) =>
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .handlePlatformMessage(
      'flutter_tts',
      const StandardMethodCodec().encodeMethodCall(MethodCall(name)),
      (_) {},
    );

void main() {
  late List<String> spoken;

  setUp(() async {
    StageMemory.forgetAll();
    spoken = [];
    SharedPreferences.setMockInitialValues(
        {'parrokit.speaking.auto_listen.v1.guest': false});
    MySentenceStore.cloud = null;
    await MySentenceStore.add('guest',
        language: '영어', text: 'Hello there!', translation: '안녕하세요!');
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(const MethodChannel('flutter_tts'),
            (call) async {
      if (call.method == 'isLanguageAvailable') return true;
      if (call.method == 'speak') spoken.add('${call.arguments}');
      return 1;
    });
  });

  tearDown(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(const MethodChannel('flutter_tts'), null);
  });

  testWidgets('상세 화면의 FlutterTts가 뒤에 생겨도 무대가 끝 신호를 가져온다', (tester) async {
    await tester.pumpWidget(MaterialApp(
      scaffoldMessengerKey: scaffoldMessengerKey,
      home: const MediaQuery(
        data: MediaQueryData(disableAnimations: true),
        child: Scaffold(
          body:
              SingleChildScrollView(child: StagePreviewScreen(embedded: true)),
        ),
      ),
    ));
    await tester.pump();
    await tester.pump();

    // 문장 상세를 열었다 닫은 것처럼, 무대 뒤에 FlutterTts가 하나 더 생긴다.
    var sheetDone = 0;
    FlutterTts().setCompletionHandler(() => sheetDone++);

    await tester.ensureVisible(find.byTooltip('듣기 모드 켜기'));
    await tester.tap(find.byTooltip('듣기 모드 켜기'));
    await tester.pump();
    await tester.pump();
    expect(spoken, isNotEmpty, reason: '듣기 모드를 켜면 무대가 읽는다');

    await _ttsEvent('speak.onStart');
    await _ttsEvent('speak.onComplete');
    await tester.pump();
    expect(sheetDone, 0, reason: '무대가 읽은 끝 신호가 닫힌 상세로 가면 안 된다');

    await tester.pumpWidget(const SizedBox.shrink());
  });

  // 읽는 중에 엔진이 죽으면 어떤 신호도 오지 않는다(안드로이드 점검 128,
  // 에뮬레이터의 구글 TTS는 읽을 때마다 죽었다). 전에는 끝 신호를 기다리며
  // 빈 말풍선으로 영영 멈췄다.
  testWidgets('끝 신호가 끝내 안 오면 시간이 지난 뒤 다음으로 넘어가 다시 읽는다', (tester) async {
    await tester.pumpWidget(MaterialApp(
      scaffoldMessengerKey: scaffoldMessengerKey,
      home: const MediaQuery(
        data: MediaQueryData(disableAnimations: true),
        child: Scaffold(
          body:
              SingleChildScrollView(child: StagePreviewScreen(embedded: true)),
        ),
      ),
    ));
    await tester.pump();
    await tester.pump();

    await tester.ensureVisible(find.byTooltip('듣기 모드 켜기'));
    await tester.tap(find.byTooltip('듣기 모드 켜기'));
    await tester.pump();
    await tester.pump();
    expect(spoken, hasLength(1));

    // 신호를 하나도 보내지 않고 시간만 흘린다.
    for (var i = 0; i < 60; i++) {
      await tester.pump(const Duration(seconds: 1));
    }
    expect(spoken.length, greaterThan(1), reason: '멈추지 않고 다음 문장을 읽으려 든다');

    await tester.pumpWidget(const SizedBox.shrink());
  });

  // iOS는 멈춘 뒤에도 옛 문장의 '다 읽었다'를 늦게 보낸다(5차 344). 읽는 중에
  // '다음 문장'을 누르면 그 신호가 새 문장의 끝으로 잡혀, 다 듣지 않은 새 문장의
  // 듣기 횟수가 오르고 말풍선이 끝날 때 목소리를 끊고 넘어갔다(점검 161).
  testWidgets('멈춘 뒤 늦게 온 옛 문장의 끝 신호를 새 문장의 끝으로 받지 않는다', (tester) async {
    await MySentenceStore.add('guest',
        language: '영어', text: 'Good morning!', translation: '좋은 아침!');
    Future<int> listens() async =>
        (await SentenceActivityStore.loadAll('guest'))
            .values
            .fold<int>(0, (sum, activity) => sum + activity.listenCount);

    await tester.pumpWidget(MaterialApp(
      scaffoldMessengerKey: scaffoldMessengerKey,
      home: const MediaQuery(
        data: MediaQueryData(disableAnimations: true),
        child: Scaffold(
          body:
              SingleChildScrollView(child: StagePreviewScreen(embedded: true)),
        ),
      ),
    ));
    await tester.pump();
    await tester.pump();

    await tester.ensureVisible(find.byTooltip('듣기 모드 켜기'));
    await tester.tap(find.byTooltip('듣기 모드 켜기'));
    await tester.pump();
    await tester.pump();
    expect(spoken, hasLength(1));
    await _ttsEvent('speak.onStart');

    await tester.ensureVisible(find.byTooltip('다음 문장'));
    await tester.tap(find.byTooltip('다음 문장'));
    await tester.pump();
    await tester.pump();
    expect(spoken, hasLength(2));

    // 옛 문장의 늦은 끝 신호. 새 문장은 아직 시작 신호도 오지 않았다.
    await _ttsEvent('speak.onComplete');
    for (var i = 0; i < 5; i++) {
      await tester.pump(const Duration(seconds: 1));
    }
    expect(await listens(), 0, reason: '새 문장을 다 듣지 않았는데 세면 안 된다');
    expect(spoken, hasLength(2), reason: '말풍선이 끝나도 새 문장을 끝까지 기다린다');

    await _ttsEvent('speak.onStart');
    await _ttsEvent('speak.onComplete');
    for (var i = 0; i < 3; i++) {
      await tester.pump(const Duration(seconds: 1));
    }
    expect(await listens(), 1);
    expect(spoken, hasLength(3), reason: '새 문장이 끝나면 다음으로 넘어간다');

    await tester.pumpWidget(const SizedBox.shrink());
  });
}
