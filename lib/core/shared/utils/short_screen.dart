import 'package:flutter/widgets.dart';

/// 화면이 이보다 낮으면 가로로 눕힌 폰으로 본다. 눕힌 폰은 360~430dp쯤이고,
/// 태블릿은 가로여도 600dp가 넘는다.
const double shortScreenHeight = 480;

/// 가로로 눕힌 폰처럼 낮은 화면인지. 위아래로 쌓으면 들어가지 않는 창을 양옆으로
/// 나눌 때 쓴다. 자판이 올라온 것은 세지 않는다(화면 크기만 본다).
bool isShortScreen(BuildContext context) =>
    MediaQuery.sizeOf(context).height < shortScreenHeight;

/// 양옆으로 나누려면 화면이 이만큼은 넓어야 한다. 눕힌 폰은 좁아도 568dp다.
const double sideBySideMinWidth = 560;

/// 좁은 화면이 이보다도 낮으면, 붙박은 것이 있는 창은 쌓을 수 없다.
const double _stackMinHeight = 400;

/// 낮은 화면에서 창을 양옆으로 나눌지.
///
/// 안드로이드에서 화면을 위아래로 나눠 두 앱을 쓰면 낮으면서 좁다(411×452dp).
/// 높이만 보고 나누면 한쪽이 170dp뿐이라, 목표 창의 '+' 단추가 옆 칸 밑에
/// 깔렸다(손님 눈 목록 22 '바2', 12-25 에뮬레이터). 그때는 위아래로 쌓는다.
///
/// 통째로 구르는 창이면 [scrolls]를 켠다. 아무리 낮아도 쌓을 수 있다.
bool isSideBySide(BuildContext context, {bool scrolls = false}) {
  if (!isShortScreen(context)) return false;
  final size = MediaQuery.sizeOf(context);
  return size.width >= sideBySideMinWidth ||
      (!scrolls && size.height < _stackMinHeight);
}

/// 적는 칸을 보며 적으려면 자판 위에 이만큼은 있어야 한다. 시트의 손잡이·머리·
/// 저장 단추가 200dp쯤을 쓰고, 칸 하나에 100dp는 더 든다.
const double typingRoomMinHeight = 320;

/// 자판을 뺀 높이가 너무 낮아, 머리와 저장 단추를 붙박으면 적는 칸이 안 보이는지.
/// 가로로 눕힌 폰에서 자판을 올리면 200dp쯤만 남는다.
bool isTightForTyping(BuildContext context) =>
    MediaQuery.sizeOf(context).height -
        MediaQuery.viewInsetsOf(context).bottom <
    typingRoomMinHeight;
