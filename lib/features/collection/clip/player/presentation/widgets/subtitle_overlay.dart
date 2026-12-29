import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:parrokit/core/shared/theme/video_subtitle_style.dart';

class SubtitleOverlay extends StatelessWidget {
  const SubtitleOverlay({
    super.key,
    required this.ja,
    required this.pron,
    required this.ko,
    this.bottomInset = 0,
    this.videoAspect,
  });

  final String ja;
  final String pron;
  final String ko;

  /// 자막 아래에 더 띄울 여백. 전체 화면은 화면 끝까지 그려서, 가로에서
  /// 마지막 줄이 제스처 막대에 걸렸다(안드로이드 점검 105번, 12-21).
  final double bottomInset;

  /// 이 자리 가운데에 통째로 그린 영상의 비율. 주면 자막이 화면 바닥이 아니라
  /// 영상을 따라간다. 전에는 위아래가 검게 남는 전체 화면에서 자막이 영상
  /// 가장자리에 반쯤 걸치거나 영상과 멀리 떨어져 있었다. null이면 자리를 다
  /// 채운 영상으로 본다.
  final double? videoAspect;

  @override
  Widget build(BuildContext context) {
    // 그림자와 발음 색은 쇼츠 자막과 같은 값을 쓴다(5차). 예전에는 한 겹
    // 그림자에 발음이 white70이라 밝은 영상 위에서 거의 안 보였다.
    TextStyle base(double size, double scale,
            {FontWeight w = FontWeight.w600, Color c = Colors.white}) =>
        TextStyle(
          fontSize: size * scale,
          fontWeight: w,
          color: c,
          height: 1.25,
          shadows: videoSubtitleShadows,
        );

    return Positioned.fill(
      child: IgnorePointer(
        child: LayoutBuilder(builder: (context, box) {
          final scale = subtitleScale(
              screen: MediaQuery.sizeOf(context), width: box.maxWidth);
          return CustomSingleChildLayout(
            delegate: _BelowVideo(
                bottomInset: bottomInset,
                videoAspect: videoAspect,
                scale: scale),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (ja.isNotEmpty)
                    Text(ja,
                        textAlign: TextAlign.center, style: base(18, scale)),
                  // 빈 줄에도 사이를 띄워 자막이 위로 떠 보이던 것을 막는다.
                  if (pron.isNotEmpty)
                    Padding(
                      padding: const EdgeInsets.only(top: 4),
                      child: Text(
                        pron,
                        textAlign: TextAlign.center,
                        style: base(14, scale,
                            w: FontWeight.w500, c: videoSubtitlePronColor),
                      ),
                    ),
                  if (ko.isNotEmpty)
                    Padding(
                      padding: const EdgeInsets.only(top: 4),
                      child: Text(ko,
                          textAlign: TextAlign.center, style: base(16, scale)),
                    ),
                ],
              ),
            ),
          );
        }),
      ),
    );
  }
}

/// 영상 아래 검은 자리가 넉넉하면 그 자리(그림을 안 가린다), 아니면 영상 안의
/// 아래쪽. 자막 줄 수가 아니라 자리의 크기로 정해서, 문장이 바뀔 때 자막이
/// 위아래로 뛰지 않는다.
class _BelowVideo extends SingleChildLayoutDelegate {
  const _BelowVideo(
      {required this.bottomInset,
      required this.videoAspect,
      required this.scale});

  final double bottomInset;
  final double? videoAspect;
  final double scale;

  @override
  BoxConstraints getConstraintsForChild(BoxConstraints constraints) =>
      constraints.loosen();

  @override
  Offset getPositionForChild(Size size, Size childSize) {
    final floor = size.height - bottomInset;
    final aspect = videoAspect ?? 0;
    final videoBottom = aspect <= 0
        ? size.height
        : (size.height + math.min(size.height, size.width / aspect)) / 2;
    final y = floor - videoBottom >= 110 * scale
        ? math.min(videoBottom + 8, floor - childSize.height)
        : math.min(videoBottom, floor) - 18 - childSize.height;
    return Offset((size.width - childSize.width) / 2, math.max(0, y));
  }

  @override
  bool shouldRelayout(_BelowVideo old) =>
      old.bottomInset != bottomInset ||
      old.videoAspect != videoAspect ||
      old.scale != scale;
}
