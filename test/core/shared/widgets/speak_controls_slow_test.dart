// 소리가 빨라 못 알아듣는 사람이 그 자리에서 천천히 다시 듣는다(손님 눈 목록 46
// '두3', 12-27).
//
// 실행: flutter test test/core/shared/widgets/speak_controls_slow_test.dart
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:parrokit/core/shared/theme/app_theme.dart';
import 'package:parrokit/core/shared/widgets/speak_controls.dart';

const _channel = MethodChannel('flutter_tts');

Future<void> _event(String name) =>
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .handlePlatformMessage(
      'flutter_tts',
      const StandardMethodCodec().encodeMethodCall(MethodCall(name)),
      (_) {},
    );

void main() {
  /// 읽은 차례대로의 빠르기. 엔진이 들고 있던 값을 적는다.
  late List<double> spoken;
  late double rate;
  late int stops;
  late int listened;

  setUp(() {
    spoken = [];
    rate = normalSpeechRate;
    stops = listened = 0;
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(_channel, (call) async {
      switch (call.method) {
        case 'isLanguageAvailable':
          return true;
        case 'setSpeechRate':
          rate = call.arguments as double;
        case 'speak':
          spoken.add(rate);
        case 'stop':
          stops++;
      }
      return 1;
    });
  });

  tearDown(() => TestDefaultBinaryMessengerBinding
      .instance.defaultBinaryMessenger
      .setMockMethodCallHandler(_channel, null));

  Future<void> pump(WidgetTester tester) async {
    await tester.pumpWidget(MaterialApp(
        home: Scaffold(
            body: SpeakControls(
                text: 'Where were we?',
                language: '영어',
                onListened: () => listened++))));
    await tester.pumpAndSettle();
  }

  Finder button(String key) => find.byKey(ValueKey(key));
  bool on(WidgetTester tester, String key) =>
      tester.widget<IconButton>(button(key)).isSelected!;

  Future<void> tap(WidgetTester tester, String key) async {
    await tester.tap(button(key));
    await tester.pump();
    await tester.pump();
  }

  Future<void> started(WidgetTester tester) async {
    await _event('speak.onStart');
    await tester.pump();
  }

  const normal = normalSpeechRate;
  final slow = slowSpeechRate;

  testWidgets('한 번 누르면 천천히 읽고, 다시 듣기를 누르면 보통이다', (tester) async {
    await pump(tester);
    expect(find.byTooltip('천천히 듣기'), findsOneWidget);
    await tap(tester, 'speak-slow');
    await started(tester);
    expect(spoken, [slow]);
    expect((on(tester, 'speak-slow'), on(tester, 'speak-text')), (true, false));
    await _event('speak.onComplete');
    await tester.pump();
    expect(on(tester, 'speak-slow'), isFalse);
    expect(listened, 1, reason: '천천히 끝까지 들은 것도 들은 것이다');

    await tap(tester, 'speak-text');
    expect(spoken, [slow, normal]);
  });

  testWidgets('보통으로 읽는 중에 누르면 멈추고 처음부터 천천히 읽는다', (tester) async {
    await pump(tester);
    await tap(tester, 'speak-text');
    await started(tester);
    await tap(tester, 'speak-slow');
    // iOS는 멈춘 앞 읽기에도 '다 읽었다'를 보낸다. 들은 것으로 세지 않는다.
    await _event('speak.onComplete');
    await started(tester);
    expect(spoken, [normal, slow]);
    expect(listened, 0);
    expect(on(tester, 'speak-slow'), isTrue);

    // 읽는 중에 또 누르면 멈춘다.
    final before = stops;
    await tap(tester, 'speak-slow');
    expect(stops, greaterThan(before));
    expect(on(tester, 'speak-slow'), isFalse);
    expect(spoken, hasLength(2));
  });

  testWidgets('반복 중에는 반복을 두고 빠르기만 바꾼다', (tester) async {
    await pump(tester);
    await tap(tester, 'repeat-text');
    await started(tester);
    await tap(tester, 'speak-slow');
    await _event('speak.onComplete'); // iOS: 멈춘 앞 읽기의 신호
    await started(tester);
    await tester.pump(speakRepeatGap * 2);
    expect(spoken, [normal, slow], reason: '앞 읽기의 신호로 겹쳐 읽지 않는다');

    await _event('speak.onComplete');
    await tester.pump(speakRepeatGap);
    await tester.pump();
    await started(tester);
    expect(spoken, [normal, slow, slow], reason: '되풀이도 천천히');
    expect(on(tester, 'repeat-text'), isTrue);

    await tap(tester, 'speak-slow');
    await started(tester);
    expect(spoken.last, normal);
    expect(on(tester, 'repeat-text'), isTrue);

    await tap(tester, 'repeat-text');
    await tester.pump(speakRepeatGap * 2);
    expect(spoken, hasLength(4));
  });

  testWidgets('천천히 듣던 중에 반복을 켜면 천천히 되풀이하고, 다 듣고 켜면 보통이다', (tester) async {
    await pump(tester);
    await tap(tester, 'speak-slow');
    await started(tester);
    await tap(tester, 'repeat-text');
    expect(spoken, [slow, slow]);
    await tap(tester, 'repeat-text');

    await tap(tester, 'speak-slow');
    await started(tester);
    await _event('speak.onComplete');
    await tester.pump();
    await tap(tester, 'repeat-text');
    expect(spoken.last, normal);
    await tap(tester, 'repeat-text');
  });

  group('SpeakableTitle', () {
    for (final (name, text, width, scale, below) in [
      ('짧은 글은 옆에', 'subway', 411.0, 1.0, false),
      ('긴 글은 아래에', 'Where were we when it all began?', 411.0, 1.0, true),
      ('작은 폰·큰 글씨는 아래에', 'subway station', 320.0, 1.6, true),
    ]) {
      testWidgets('단추는 $name 놓인다', (tester) async {
        tester.view.physicalSize = Size(width, 800);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.reset);
        await tester.pumpWidget(MaterialApp(
          theme: AppTheme.light,
          home: Scaffold(
            body: MediaQuery(
              data: MediaQueryData(
                  size: Size(width, 800), textScaler: TextScaler.linear(scale)),
              child: Padding(
                padding: const EdgeInsets.all(20),
                child: SpeakableTitle(
                    title: Text(text, style: const TextStyle(fontSize: 24)),
                    controls: SpeakControls(text: text, language: '영어')),
              ),
            ),
          ),
        ));
        await tester.pumpAndSettle();
        final title = tester.getRect(find.text(text));
        final controls = tester.getRect(find.byType(SpeakControls));
        expect(controls.top >= title.bottom, below);
        if (!below) expect(controls.right, width - 20, reason: '오른쪽 끝');
        expect(controls.right, lessThanOrEqualTo(width - 20));
        expect(tester.takeException(), isNull);
        for (final key in ['speak-text', 'speak-slow', 'repeat-text']) {
          expect(tester.getSize(button(key)).height, greaterThanOrEqualTo(48));
        }
      });
    }
  });
}
