import 'package:flutter/widgets.dart';

/// 전체 화면 영상 위 단추가 피해야 할 여백(안드로이드 점검 81번, 12-21).
///
/// 세로 폰에서는 영상을 시계 방향으로 90° 돌려 그린다(`RotatedBox` 한 번).
/// 그래서 화면의 아래 여백이 돌린 판의 오른쪽, 위 여백이 왼쪽, 오른쪽 여백이
/// 위, 왼쪽 여백이 아래가 된다. 전에는 여백 없이 끝에서 12dp에 단추를 둬서,
/// 세 단추 내비게이션이면 '전체 화면 끝내기'·'닫기'가 단추 줄 안에 그려져
/// 눌리지 않았다. 가로면 돌리지 않으므로 화면 여백 그대로다.
EdgeInsets fullscreenRotatedInsets(EdgeInsets screen,
        {required bool portrait}) =>
    portrait
        ? EdgeInsets.fromLTRB(
            screen.top, screen.right, screen.bottom, screen.left)
        : screen;
