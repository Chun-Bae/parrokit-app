// 아이폰에서 글을 치다 빈 곳을 누르면 자판이 내려간다.
//
// 안드로이드는 뒤로 단추로 자판을 내린다. 아이폰은 숫자 자판에 '완료'가 없고,
// 여러 줄 칸의 자판에는 줄바꿈만 있어서 내릴 길이 없었다. 환전 수량과 클립 구간의
// 시각을 치고 나면 자판이 그대로였고, 음성 만들기는 글을 쓴 뒤 '음성 만들기'
// 단추가 자판에 가렸다(12-29 시뮬레이터).
//
// 화면마다 넣지 않고 앱 맨 위에 하나만 둔다. 단추나 다른 칸을 누르면 그것이 먼저
// 받으므로 전과 같다. 글을 치고 있지 않을 때는 끼어들지 않는다.

import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/widgets.dart';

class KeyboardAway extends StatelessWidget {
  const KeyboardAway({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    if (defaultTargetPlatform != TargetPlatform.iOS) return child;
    return RawGestureDetector(
      behavior: HitTestBehavior.translucent,
      excludeFromSemantics: true,
      gestures: {
        _TapWhileTyping: GestureRecognizerFactoryWithHandlers<_TapWhileTyping>(
          _TapWhileTyping.new,
          (tap) =>
              tap.onTap = () => FocusManager.instance.primaryFocus?.unfocus(),
        ),
      },
      child: child,
    );
  }
}

/// 글을 치고 있을 때만 듣는다. 늘 들으면 끌기만 받던 곳(소리 막대 등)이 손가락을
/// 조금 움직인 뒤에야 움직이기 시작한다.
class _TapWhileTyping extends TapGestureRecognizer {
  @override
  bool isPointerAllowed(PointerDownEvent event) =>
      FocusManager.instance.primaryFocus?.context
              ?.findAncestorWidgetOfExactType<EditableText>() !=
          null &&
      super.isPointerAllowed(event);
}
