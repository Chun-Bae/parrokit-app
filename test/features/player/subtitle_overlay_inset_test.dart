// 전체 화면 자막이 화면 아래 여백만큼 올라가는지(안드로이드 점검 105번, 12-21).
//
// 가로 전체 화면에서 자막 마지막 줄이 제스처 막대에 걸렸다. 플레이어는
// 돌린 판 기준 아래 여백(`fullscreenRotatedInsets(...).bottom`)을 넘긴다.
//
// 실행: flutter test test/features/player/subtitle_overlay_inset_test.dart
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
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
}
