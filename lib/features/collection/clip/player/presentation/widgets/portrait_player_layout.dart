// 플레이어 세로 배치: 위(영상·타임라인·조작 줄) + 아래(구간 목록).
//
// 안드로이드 분할 화면처럼 세로로 짧은 창에선 위쪽만으로 높이가 찼다. 구간
// 목록 칸이 0이 되고 조작 줄 아래가 잘렸는데 밀 수도 없었다(안드로이드 점검
// 66번, 12-21). 짧으면 화면 전체를 밀게 하고 목록은 정한 높이로 둔다. 보통 폰
// 세로 화면은 그대로다. 테스트가 두 길을 보게 화면에서 떼어 둔다(79번).

import 'package:flutter/widgets.dart';

/// 세로 배치가 그대로 들어가는 가장 짧은 본문 높이. 이보다 짧으면
/// (분할 화면 등) 화면 전체를 밀게 한다.
const double portraitPlayerMinHeight = 520;

/// 짧은 창에서 구간 목록에 주는 높이.
const double portraitPlayerShortListHeight = 280;

class PortraitPlayerLayout extends StatelessWidget {
  const PortraitPlayerLayout({
    super.key,
    required this.top,
    required this.list,
  });

  /// 영상·타임라인·조작 줄처럼 늘 다 보여야 하는 것.
  final List<Widget> top;

  /// 구간 목록. 보통은 남은 높이를 다 쓴다.
  final Widget list;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(builder: (context, box) {
      if (box.maxHeight < portraitPlayerMinHeight) {
        return SingleChildScrollView(
          child: Column(children: [
            ...top,
            SizedBox(height: portraitPlayerShortListHeight, child: list),
          ]),
        );
      }
      return Column(children: [...top, Expanded(child: list)]);
    });
  }
}
