// 전체 화면 플레이어 단추 여백(안드로이드 점검 81번, 12-21).
//
// 세로 폰에서는 영상을 시계 방향으로 90° 돌려 그린다. '전체 화면 끝내기'·
// '닫기'를 돌린 판의 오른쪽 끝에서 12dp에 두면 화면 아래 끝에 붙는다. 세 단추
// 내비게이션이면 단추 줄(48dp) 안에 그려져 눌리지 않았다. 화면 아래 여백이
// 돌린 판의 오른쪽 여백으로 넘어가는지 본다.
//
// 실행: flutter test test/features/player/fullscreen_insets_test.dart
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:parrokit/features/collection/clip/player/presentation/widgets/fullscreen_insets.dart';

void main() {
  const screen = EdgeInsets.fromLTRB(1, 24, 3, 48); // 왼·위(상태 줄)·오른·아래(단추 줄)

  test('세로면 화면 아래 여백이 돌린 판의 오른쪽이 된다', () {
    final inset = fullscreenRotatedInsets(screen, portrait: true);
    expect(inset.right, 48); // 두 단추가 단추 줄 위로 올라간다
    expect(inset.left, 24);
    expect(inset.top, 3);
    expect(inset.bottom, 1);
  });

  test('가로면 돌리지 않으니 화면 여백 그대로다', () {
    expect(fullscreenRotatedInsets(screen, portrait: false), screen);
  });
}
