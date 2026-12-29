// 전체 화면 자막이 화면 아래 여백만큼 올라가는지(안드로이드 점검 105번, 12-21).
//
// 가로 전체 화면에서 자막 마지막 줄이 제스처 막대에 걸렸다. 플레이어는
// 돌린 판 기준 아래 여백(`fullscreenRotatedInsets(...).bottom`)을 넘긴다.
//
// 실행: flutter test test/features/player/subtitle_overlay_inset_test.dart
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:parrokit/core/shared/theme/video_subtitle_style.dart';
import 'package:parrokit/features/collection/clip/player/presentation/widgets/subtitle_overlay.dart';

void main() {
  Future<double> bottomGap(WidgetTester tester, double inset) async {
    await tester.pumpWidget(MaterialApp(
      home: SizedBox(
        width: 400,
        height: 300,
        child: Stack(children: [
          SubtitleOverlay(
              ja: 'Hello', pron: 'helo', ko: '안녕', bottomInset: inset),
        ]),
      ),
    ));
    final text = tester.getBottomLeft(find.text('안녕'));
    return 300 - text.dy;
  }

  testWidgets('아래 여백만큼 자막이 올라간다', (tester) async {
    final plain = await bottomGap(tester, 0);
    final lifted = await bottomGap(tester, 24);
    expect(lifted - plain, closeTo(24, 0.01));
  });

  // 전체 화면에서 영상 위아래가 검게 남을 때(12-29 아이패드). 전에는 자막이 화면
  // 바닥에 붙어, 영상 가장자리에 반쯤 걸치거나 영상과 멀리 떨어졌다.
  group('영상을 따라간다', () {
    Future<Rect> caption(WidgetTester tester, Size screen, double aspect,
        {String ko = '안녕', double inset = 20}) async {
      tester.view.physicalSize = screen;
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(MaterialApp(
        home: Stack(children: [
          SubtitleOverlay(
              ja: 'Hello',
              pron: '',
              ko: ko,
              bottomInset: inset,
              videoAspect: aspect),
        ]),
      ));
      return tester.getRect(find.byType(Column));
    }

    double videoBottom(Size screen, double aspect) =>
        (screen.height + screen.width / aspect) / 2;

    testWidgets('아래가 넉넉히 비면 영상 바로 밑', (tester) async {
      const screen = Size(820, 1180);
      final rect = await caption(tester, screen, 16 / 9);
      expect(rect.top, closeTo(videoBottom(screen, 16 / 9) + 8, .01));
    });

    testWidgets('조금만 비면 영상 안이고, 자막이 짧아도 자리가 안 뛴다', (tester) async {
      const screen = Size(1180, 820);
      final bottom = videoBottom(screen, 16 / 9) - 18;
      expect(
          (await caption(tester, screen, 16 / 9)).bottom, closeTo(bottom, .01));
      expect((await caption(tester, screen, 16 / 9, ko: '')).bottom,
          closeTo(bottom, .01));
    });

    testWidgets('눕힌 폰은 전과 같다', (tester) async {
      final rect = await caption(tester, const Size(956, 440), 16 / 9);
      expect(rect.bottom, closeTo(440 - 20 - 18, .01));
    });
  });

  test('자막 글자는 아이패드에서만 영상 폭을 따라 커진다', () {
    const pad = Size(1180, 820);
    expect(subtitleScale(screen: pad, width: 1180), 1.6);
    expect(subtitleScale(screen: pad, width: 820), closeTo(1.37, .01));
    expect(subtitleScale(screen: pad, width: 300), 1);
    expect(subtitleScale(screen: const Size(956, 440), width: 956), 1);
    expect(subtitleScale(screen: const Size(440, 956), width: 440), 1);
  });
}
