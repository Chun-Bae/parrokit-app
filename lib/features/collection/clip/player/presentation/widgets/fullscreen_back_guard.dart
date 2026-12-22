// 전체 화면에서 뒤로는 전체 화면만 닫는다.
//
// 전에는 안드로이드 뒤로가 플레이어까지 닫아 보관함으로 나갔다(안드로이드
// 점검 44번, 12-21). 테스트가 볼 수 있게 화면에서 떼어 둔다(79번).

import 'package:flutter/widgets.dart';

class FullscreenBackGuard extends StatelessWidget {
  const FullscreenBackGuard({
    super.key,
    required this.fullscreen,
    required this.onExitFullscreen,
    required this.child,
  });

  /// 지금 전체 화면인지. 아니면 뒤로는 평소대로 화면을 닫는다.
  final bool fullscreen;

  /// 전체 화면에서 뒤로를 눌렀을 때.
  final VoidCallback onExitFullscreen;

  final Widget child;

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: !fullscreen,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop && fullscreen) onExitFullscreen();
      },
      child: child,
    );
  }
}
