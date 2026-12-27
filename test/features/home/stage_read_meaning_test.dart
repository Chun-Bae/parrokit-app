// 걸으면서 화면을 안 보고 듣는 사람(12-27, 손님 눈 목록 47 '푸3').
//
// 앵무새는 문장만 읽었다. 말풍선을 안 보면 무슨 말이었는지 알 수 없었다.
//
// 실행: flutter test test/features/home/stage_read_meaning_test.dart
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:parrokit/core/content/my_sentence_store.dart';
import 'package:parrokit/core/content/sentence_activity_store.dart';
import 'package:parrokit/core/shared/utils/show_toast.dart';
import 'package:parrokit/core/shared/widgets/speak_controls.dart';
import 'package:parrokit/features/home/dashboard/presentation/stage_preview_screen.dart';
import 'package:shared_preferences/shared_preferences.dart';

Finder key(String value) => find.byKey(ValueKey(value));

void main() {
  const channel = MethodChannel('flutter_tts');
  final messenger =
      TestWidgetsFlutterBinding.ensureInitialized().defaultBinaryMessenger;

  /// 읽은 글과 그때의 언어·빠르기.
  late List<(String, String, double)> spoken;
  late Set<String> voices;

  setUp(() async {
    StageMemory.forgetAll();
    spoken = [];
    voices = {'en-US', 'ko-KR'};
    MySentenceStore.cloud = null;
    var language = '';
    var rate = 0.0;
    messenger.setMockMethodCallHandler(channel, (call) async {
      switch (call.method) {
        case 'isLanguageAvailable':
          return voices.contains(call.arguments);
        case 'setLanguage':
          language = call.arguments as String;
        case 'setSpeechRate':
          rate = call.arguments as double;
        case 'speak':
          spoken.add(('${call.arguments}', language, rate));
      }
      return 1;
    });
  });
  tearDown(() => messenger.setMockMethodCallHandler(channel, null));

  Future<void> event(WidgetTester tester, String name) async {
    await messenger.handlePlatformMessage(
      'flutter_tts',
      const StandardMethodCodec().encodeMethodCall(MethodCall(name)),
      (_) {},
    );
    await tester.pump();
  }

  /// 엔진이 읽기 시작해서 끝까지 읽었다.
  Future<void> heard(WidgetTester tester) async {
    await event(tester, 'speak.onStart');
    await event(tester, 'speak.onComplete');
  }

  Future<void> wait(WidgetTester tester, int milliseconds) async {
    for (var t = 0; t < milliseconds; t += 100) {
      await tester.pump(const Duration(milliseconds: 100));
    }
  }

  Future<void> open(
    WidgetTester tester, {
    bool readMeaning = true,
    bool slow = false,
    String meaning = '안녕하세요!',
  }) async {
    SharedPreferences.setMockInitialValues({
      'parrokit.speaking.auto_listen.v1.guest': false,
      'parrokit.speaking.read_meaning.v1.guest': readMeaning,
      'parrokit.speaking.slow.v1.guest': slow,
    });
    // 나중에 담은 문장이 먼저 나온다.
    await MySentenceStore.add('guest',
        language: '영어', text: 'See you!', translation: '또 봐요!');
    await MySentenceStore.add('guest',
        language: '영어', text: 'Hello there!', translation: meaning);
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
  }

  Future<void> tap(WidgetTester tester, String tooltip) async {
    await tester.ensureVisible(find.byTooltip(tooltip));
    await tester.tap(find.byTooltip(tooltip));
    await tester.pump();
    await tester.pump();
  }

  Future<int> listens() async => [
        for (final a in (await SentenceActivityStore.loadAll('guest')).values)
          a.listenCount
      ].fold<int>(0, (sum, n) => sum + n);

  List<String> texts() => [for (final s in spoken) s.$1];

  testWidgets('문장 뒤에 뜻을 우리말로 읽고 다음 문장으로 넘어간다', (tester) async {
    await open(tester, slow: true);
    await tap(tester, '듣기 모드 켜기');
    final first = texts().single;
    expect(spoken.single.$2, 'en-US');
    expect(spoken.single.$3, slowSpeechRate);

    await heard(tester);
    await wait(tester, 700);
    expect(texts(), hasLength(2));
    // 뜻은 천천히 안 읽는다.
    expect(spoken.last.$2, 'ko-KR');
    expect(spoken.last.$3, normalSpeechRate);
    final meanings = {'Hello there!': '안녕하세요!', 'See you!': '또 봐요!'};
    expect(spoken.last.$1, meanings[first]);

    // 뜻을 다 읽기 전에는 말풍선 시간이 끝나도 안 넘어간다.
    await wait(tester, 5000);
    expect(texts(), hasLength(2));
    await heard(tester);
    await wait(tester, 5000);
    expect(texts(), hasLength(3));
    expect(texts().last, isNot(first));
    expect(spoken.last.$2, 'en-US');
    expect(spoken.last.$3, slowSpeechRate);
    expect(await listens(), 1, reason: '뜻은 듣기 횟수로 안 센다');
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('처음에는 꺼져 있고, 켜서 저장하면 남는다', (tester) async {
    await open(tester, readMeaning: false);
    await tap(tester, '듣기 모드 켜기');
    await heard(tester);
    await wait(tester, 700);
    expect(texts(), hasLength(1));

    await tap(tester, '말하기 설정');
    await tester.pump(const Duration(milliseconds: 400));
    expect(tester.widget<SwitchListTile>(key('read-meaning-switch')).value,
        isFalse);
    await tester.tap(key('read-meaning-switch'));
    await tester.pump();
    await tester.tap(find.text('저장'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    expect(
        (await SharedPreferences.getInstance())
            .getBool('parrokit.speaking.read_meaning.v1.guest'),
        isTrue);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('뜻을 읽기 전에 다음으로 넘기거나 멈추면 그 뜻은 안 읽는다', (tester) async {
    await open(tester);
    await tap(tester, '듣기 모드 켜기');
    final first = texts().single;
    await heard(tester);
    await wait(tester, 200);
    await tap(tester, '다음 문장');
    await wait(tester, 1500);
    expect(texts(), hasLength(2));
    expect(texts().last, isNot(first));
    expect(spoken.last.$2, 'en-US');

    await heard(tester);
    await wait(tester, 200);
    await tap(tester, '말하기 일시 정지');
    await wait(tester, 5000);
    expect(texts(), hasLength(2));
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('뜻이 없는 문장은 바로 다음으로 넘어간다', (tester) async {
    await open(tester, meaning: '');
    await tap(tester, '듣기 모드 켜기');
    for (var i = 0; i < 4; i++) {
      await heard(tester);
      await wait(tester, 5000);
    }
    expect(texts(), containsAll(['Hello there!', 'See you!', '또 봐요!']));
    final at = texts().indexOf('Hello there!');
    expect(spoken[at + 1].$2, 'en-US');
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('우리말 음성이 없으면 한 번 알리고 문장만 읽는다', (tester) async {
    voices.remove('ko-KR');
    await open(tester);
    await tap(tester, '듣기 모드 켜기');
    await heard(tester);
    await wait(tester, 800);
    expect(find.text(ttsNoVoiceHint), findsOneWidget);
    await wait(tester, 5000);
    await heard(tester);
    await wait(tester, 5000);
    expect({for (final s in spoken) s.$2}, {'en-US'});
    expect(texts().length, greaterThanOrEqualTo(2));
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('따라 말하기에서는 뜻 없이 바로 내 차례다', (tester) async {
    await open(tester);
    await tap(tester, '따라 말하기 모드 켜기');
    await tap(tester, '듣기 모드 켜기');
    await heard(tester);
    await wait(tester, 1500);
    expect({for (final s in spoken) s.$2}, {'en-US'});
    await tester.pumpWidget(const SizedBox.shrink());
  });
}
