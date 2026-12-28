// 상세 창의 큰 글과 듣기 단추가 놓이는 자리(손님 눈 목록 46 '두3', 12-27).
//
// 그때 함께 넣은 '천천히' 단추는 뺐다(사용자 요청 12-28). 늦춰 듣는 것은 홈 말하기
// 설정의 '천천히 말하기'에 있다.
//
// 실행: flutter test test/core/shared/widgets/speakable_title_test.dart
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:parrokit/core/shared/theme/app_theme.dart';
import 'package:parrokit/core/shared/widgets/speak_controls.dart';

const _channel = MethodChannel('flutter_tts');

void main() {
  setUp(() => TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
      .setMockMethodCallHandler(_channel, (_) async => 1));
  tearDown(() => TestDefaultBinaryMessengerBinding
      .instance.defaultBinaryMessenger
      .setMockMethodCallHandler(_channel, null));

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
        for (final key in ['speak-text', 'repeat-text']) {
          expect(tester.getSize(find.byKey(ValueKey(key))).height,
              greaterThanOrEqualTo(48));
        }
      });
    }
  });
}
