// 음성을 만들 엔진 고르기: Google Cloud · ElevenLabs · Gemini
// (정리 잡 반복 385).
//
// 엔진마다 패롯이 다르게 든다. 누른 것과 다른 엔진이 골라지거나, 고른 것과
// 다른 이름이 고른 것처럼 보이면 보여 준 값과 실제로 드는 값이 달라진다.
// 화면 테스트가 없었다.
//
// 실행: flutter test test/features/content_studio/tts_provider_selector_test.dart
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:parrokit/core/shared/theme/app_spacing.dart';
import 'package:parrokit/core/shared/theme/app_theme.dart';
import 'package:parrokit/core/shared/theme/app_tokens.dart';
import 'package:parrokit/features/content-studio/tts/domain/repositories/tts_generation_repository.dart';
import 'package:parrokit/features/content-studio/tts/presentation/sections/tts_provider_selector.dart';

const _names = {
  TtsProviderType.google: 'Google Cloud',
  TtsProviderType.elevenlabs: 'ElevenLabs',
  TtsProviderType.gemini: 'Gemini',
};

void main() {
  const width = 360.0;

  Future<List<TtsProviderType>> open(
      WidgetTester tester, TtsProviderType selected) async {
    final changed = <TtsProviderType>[];
    await tester.pumpWidget(MaterialApp(
      theme: AppTheme.light,
      home: Scaffold(
        body: Center(
          child: SizedBox(
            width: width,
            child: TtsProviderSelector(
              selectedType: selected,
              onTypeChanged: changed.add,
            ),
          ),
        ),
      ),
    ));
    return changed;
  }

  /// 그 이름의 글자색(고른 Gemini는 그라디언트라 따로 본다).
  Color? colorOf(WidgetTester tester, String name) {
    final text = find.text(name);
    final style = tester
        .widget<DefaultTextStyle>(find
            .ancestor(of: text, matching: find.byType(DefaultTextStyle))
            .first)
        .style;
    return tester.widget<Text>(text).style?.color ?? style.color;
  }

  testWidgets('엔진 셋의 이름이 왼쪽부터 Google Cloud · ElevenLabs · Gemini로 보인다',
      (tester) async {
    await open(tester, TtsProviderType.google);

    final xs = [
      for (final name in _names.values) tester.getCenter(find.text(name)).dx
    ];
    expect(xs, orderedEquals([...xs]..sort()));
    expect(xs.toSet(), hasLength(3));
  });

  for (final entry in _names.entries) {
    testWidgets('${entry.value}를 누르면 그 엔진으로 바꾸라고 알린다', (tester) async {
      // 다른 엔진이 골라진 상태에서 누른다.
      final other = TtsProviderType.values.firstWhere((t) => t != entry.key);
      final changed = await open(tester, other);
      await tester.tap(find.text(entry.value));

      expect(changed, [entry.key]);
    });

    testWidgets('${entry.value}를 고르면 흰 칸이 그 이름 아래로 간다', (tester) async {
      await open(tester, entry.key);
      await tester.pumpAndSettle();

      final slot = (width - AppSpacing.xs * 2) / 3;
      final marker =
          tester.widget<AnimatedPositioned>(find.byType(AnimatedPositioned));
      expect(marker.width, slot);
      expect(marker.left, TtsProviderType.values.indexOf(entry.key) * slot);
      // 그 이름이 흰 칸 안에 있다.
      final markerBox = tester.getRect(find.byType(AnimatedPositioned));
      expect(
          markerBox.contains(tester.getCenter(find.text(entry.value))), isTrue);
    });
  }

  test('엔진 순서가 화면의 순서와 같다', () {
    // 흰 칸의 자리를 엔진 번호로 센다.
    expect(TtsProviderType.values, [
      TtsProviderType.google,
      TtsProviderType.elevenlabs,
      TtsProviderType.gemini,
    ]);
  });

  testWidgets('고른 엔진만 제 색으로 보이고 나머지는 흐리다', (tester) async {
    await open(tester, TtsProviderType.google);
    final context = tester.element(find.byType(TtsProviderSelector));
    final dim = context.tokens.textSecondary;
    final primary = Theme.of(context).colorScheme.primary;
    final secondary = context.tokens.secondary;
    expect({primary, secondary, dim}, hasLength(3), reason: '세 색이 서로 달라야 본다');

    expect(colorOf(tester, 'Google Cloud'), primary);
    expect(colorOf(tester, 'ElevenLabs'), dim);
    expect(colorOf(tester, 'Gemini'), dim);
    expect(find.byType(ShaderMask), findsNothing);

    await open(tester, TtsProviderType.elevenlabs);
    await tester.pumpAndSettle();
    expect(colorOf(tester, 'Google Cloud'), dim);
    expect(colorOf(tester, 'ElevenLabs'), secondary);
    expect(colorOf(tester, 'Gemini'), dim);

    // Gemini는 고르면 그라디언트로 칠한다.
    await open(tester, TtsProviderType.gemini);
    await tester.pumpAndSettle();
    expect(colorOf(tester, 'Google Cloud'), dim);
    expect(colorOf(tester, 'ElevenLabs'), dim);
    expect(
        find.ancestor(
            of: find.text('Gemini'), matching: find.byType(ShaderMask)),
        findsOneWidget);
  });

  testWidgets('이미 고른 엔진을 눌러도 알린다(거르는 것은 받는 쪽 몫)', (tester) async {
    final changed = await open(tester, TtsProviderType.elevenlabs);
    await tester.tap(find.text('ElevenLabs'));

    expect(changed, [TtsProviderType.elevenlabs]);
  });

  // 화면·글씨를 가장 크게 한 폰(너비 320dp, 글씨 1.3배)에서 'Google / Cloud',
  // 'ElevenLab / s'로 꺾여 아랫줄이 칸 밖으로 잘렸다(손님 눈 목록 11 '르', 12-24).
  testWidgets('좁고 글씨가 커도 이름은 한 줄이고 칸 안에 있다', (tester) async {
    tester.platformDispatcher.textScaleFactorTestValue = 1.3;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    await tester.pumpWidget(MaterialApp(
      theme: AppTheme.light,
      home: Scaffold(
        body: Center(
          child: SizedBox(
            width: 288, // 320dp 폰에서 양옆 여백을 뺀 너비
            child: TtsProviderSelector(
              selectedType: TtsProviderType.google,
              onTypeChanged: (_) {},
            ),
          ),
        ),
      ),
    ));
    expect(tester.takeException(), isNull);
    final box = tester.getRect(find.byType(TtsProviderSelector));
    final rects = [
      for (final name in _names.values) tester.getRect(find.text(name)),
    ];
    for (final (i, rect) in rects.indexed) {
      final name = _names.values.elementAt(i);
      // 한 줄 - 높이가 칸 높이를 넘지 않는다(두 줄이면 넘는다).
      expect(rect.height, lessThanOrEqualTo(box.height - 8), reason: name);
      expect(rect.top, greaterThanOrEqualTo(box.top), reason: name);
      expect(rect.bottom, lessThanOrEqualTo(box.bottom), reason: name);
    }
    // 옆 칸 글자와 붙지 않는다.
    for (var i = 1; i < rects.length; i++) {
      expect(rects[i].left - rects[i - 1].right, greaterThanOrEqualTo(10));
    }
  });
}
