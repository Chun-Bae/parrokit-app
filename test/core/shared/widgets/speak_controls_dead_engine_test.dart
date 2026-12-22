// 읽는 중에 TTS 엔진이 죽었을 때 듣기 단추(안드로이드 점검 130).
//
// 안드로이드 TTS 엔진은 따로 도는 앱이라, 읽기 시작 뒤 죽으면 끝·멈춤·오류
// 어느 신호도 오지 않는다. 전에는 '읽는 중'(파형 아이콘)이 남아서 단추를
// 누르면 멈추기만 하고 다시는 읽지 않았다(멈춤 신호도 안 오므로). 멈출 때는
// 신호를 기다리지 않고 바로 내리고, 끝 신호가 끝내 안 오면 시간이 지나 푼다.
//
// 실행: flutter test test/core/shared/widgets/speak_controls_dead_engine_test.dart
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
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
  late List<String> calls;

  setUp(() {
    calls = [];
    // 죽은 엔진처럼: 부르면 받기는 하지만 어떤 신호도 돌려보내지 않는다.
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(_channel, (call) async {
      if (call.method == 'isLanguageAvailable') return true;
      if (call.method == 'speak' || call.method == 'stop') {
        calls.add(call.method);
      }
      return 1;
    });
  });

  tearDown(() => TestDefaultBinaryMessengerBinding
      .instance.defaultBinaryMessenger
      .setMockMethodCallHandler(_channel, null));

  Future<void> pump(WidgetTester tester,
      {ValueChanged<int>? onListened}) async {
    var listened = 0;
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: SpeakControls(
          text: 'Where were we?',
          language: '영어',
          onListened: () => onListened?.call(++listened),
        ),
      ),
    ));
    await tester.pumpAndSettle();
  }

  Future<void> startReading(WidgetTester tester) async {
    await tester.tap(find.byKey(const ValueKey('speak-text')));
    await tester.pumpAndSettle();
    await _event('speak.onStart');
    await tester.pump();
    expect(find.byTooltip('듣기 멈추기'), findsOneWidget);
  }

  testWidgets('읽는 중에 멈추기를 누르면 멈춤 신호 없이도 단추가 돌아오고 다시 읽는다', (tester) async {
    await pump(tester);
    await startReading(tester);

    // 멈추기. 엔진이 죽어 멈춤 신호는 오지 않는다.
    await tester.tap(find.byKey(const ValueKey('speak-text')));
    await tester.pumpAndSettle();
    expect(find.byTooltip('듣기'), findsOneWidget);

    // 다시 누르면 멈추기가 아니라 읽기다.
    calls.clear();
    await tester.tap(find.byKey(const ValueKey('speak-text')));
    await tester.pumpAndSettle();
    expect(calls, contains('speak'));
  });

  testWidgets('시작 뒤 끝 신호가 끝내 안 오면 시간이 지나 읽는 중을 풀고 세지 않는다', (tester) async {
    var listened = 0;
    await pump(tester, onListened: (n) => listened = n);
    await startReading(tester);

    await tester.pump(const Duration(seconds: 30));
    expect(find.byTooltip('듣기'), findsOneWidget);
    expect(listened, 0, reason: '끝까지 들은 것이 아니다');
  });

  // 안드로이드 점검 검토: iOS는 stop() 뒤에도 '다 읽었다'를 보내 온다. 읽는
  // 중에 시트를 닫으면(dispose가 stop) 끝까지 듣지 않았는데 횟수가 올랐다.
  testWidgets('읽는 중에 닫으면 늦게 온 끝 신호를 세지 않는다', (tester) async {
    var listened = 0;
    await pump(tester, onListened: (n) => listened = n);
    await startReading(tester);

    await tester.pumpWidget(const SizedBox.shrink());
    await _event('speak.onComplete');
    await tester.pump();
    expect(listened, 0);
  });

  testWidgets('제때 끝 신호가 오면 시계는 아무것도 하지 않는다', (tester) async {
    var listened = 0;
    await pump(tester, onListened: (n) => listened = n);
    await startReading(tester);

    await _event('speak.onComplete');
    await tester.pump();
    expect(listened, 1);
    await tester.pump(const Duration(seconds: 30));
    expect(listened, 1);
    expect(find.byTooltip('듣기'), findsOneWidget);
  });
}
