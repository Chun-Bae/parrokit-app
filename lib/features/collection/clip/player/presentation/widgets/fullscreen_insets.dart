import 'dart:math' as math;

import 'package:flutter/widgets.dart';
import 'package:parrokit/core/app/navigation/app_bottom_navbar.dart';

/// 세로로 든 화면에서 전체 화면 영상을 옆으로 돌려 그릴지.
///
/// 전에는 폰이 서 있으면 늘 돌렸다. 세로 영상(쇼츠·릴스)은 옆으로 누운 채
/// 가운데 4분의 1만 보였고, 펼친 접는 폰(거의 정사각형)에서는 돌려 봐야 얼마
/// 커지지도 않는데 고개만 꺾게 했다(손님 눈 목록 26 허2, 12-25). 돌렸을 때
/// 그림이 눈에 띄게(1.3배 넘게) 커질 때만 돌린다. 가로로 든 화면은 이미
/// 누워 있으니 돌리지 않는다. 아이패드·태블릿도 돌리지 않는다. 기기를 돌리면
/// 화면이 따라 돌고, 세워 둔 채로도 영상이 충분히 큰데 고개만 꺾게 했다(12-29).
bool shouldRotateFullscreenVideo(
    {required Size screen, required double videoAspect}) {
  if (screen.width >= screen.height) return false;
  if (screen.shortestSide >= tabletShortestSide) return false;
  final aspect = videoAspect <= 0 ? 16 / 9 : videoAspect;
  final uprightWidth = math.min(screen.width, screen.height * aspect);
  final rotatedWidth = math.min(screen.height, screen.width * aspect);
  return rotatedWidth > uprightWidth * 1.3;
}

/// 전체 화면 영상 위 단추가 피해야 할 여백(안드로이드 점검 81번, 12-21).
///
/// 세로 폰에서는 가로 영상을 시계 방향으로 90° 돌려 그린다(`RotatedBox` 한 번).
/// 그래서 화면의 아래 여백이 돌린 판의 오른쪽, 위 여백이 왼쪽, 오른쪽 여백이
/// 위, 왼쪽 여백이 아래가 된다. 전에는 여백 없이 끝에서 12dp에 단추를 둬서,
/// 세 단추 내비게이션이면 '전체 화면 끝내기'·'닫기'가 단추 줄 안에 그려져
/// 눌리지 않았다. 돌리지 않으면([shouldRotateFullscreenVideo]) 화면 여백 그대로다.
EdgeInsets fullscreenRotatedInsets(EdgeInsets screen,
        {required bool rotated}) =>
    rotated
        ? EdgeInsets.fromLTRB(
            screen.top, screen.right, screen.bottom, screen.left)
        : screen;

/// 전체 화면의 영상 판. 비율이 달라도 **자르지 않고** 통째로 보이고 남는 곳은
/// 검다. 전에는 화면을 채우느라 잘라서, 흔한 폰에서도 16:9 영상의 위아래
/// 5분의 1(영상에 박힌 자막 자리)이 안 보였다.
class FullscreenVideoFrame extends StatelessWidget {
  const FullscreenVideoFrame(
      {super.key, required this.videoSize, required this.child});

  final Size videoSize;
  final Widget child;

  @override
  Widget build(BuildContext context) => ColoredBox(
        color: const Color(0xFF000000),
        child: FittedBox(
          child: SizedBox(
              width: videoSize.width, height: videoSize.height, child: child),
        ),
      );
}
