import 'package:flutter/widgets.dart';

/// 아래 탭 위로 창(시트·대화상자)이 떠 있는지 탭 안쪽 화면에 알린다.
///
/// 시트와 대화상자는 바깥 내비게이터에 뜬다. 탭 화면은 안쪽 내비게이터에
/// 있어서 `ModalRoute.of(context).isCurrent`가 그대로 참이라, 창이 자기를
/// 가렸는지 스스로 알 길이 없다. 그래서 홈 카드에서 연 복습 창 뒤에서
/// 앵무새가 계속 말했다(안드로이드 점검 12-23).
class ShellCover extends InheritedWidget {
  const ShellCover({super.key, required this.covered, required super.child});

  final bool covered;

  /// 껍데기 밖(테스트·따로 띄운 화면)에서는 가려지지 않은 것으로 본다.
  static bool of(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<ShellCover>()?.covered ??
      false;

  @override
  bool updateShouldNotify(ShellCover oldWidget) => covered != oldWidget.covered;
}
