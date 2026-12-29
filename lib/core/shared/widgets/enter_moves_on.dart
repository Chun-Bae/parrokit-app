import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

/// 여러 줄로 보이는 칸(문장·뜻)에서 자판의 Enter를 '다음 칸으로'로 쓴다.
///
/// 이 칸들은 긴 글이 여러 줄로 보이게 여러 줄 칸으로 두었지만 줄바꿈은 받지
/// 않는다(들어오면 띄어쓰기로 잇는다). 화면 자판은 '다음' 단추를 보여 주는데,
/// 연결한 자판의 Enter는 줄바꿈으로 들어와 **띄어쓰기 하나가 찍히고** 초점은
/// 그대로였다(손님 눈 목록 10 '그', 12-24 에뮬레이터). 화면 자판의 '다음'과 같은
/// 일을 하게 한다.
///
/// 마지막 칸에는 [last]를 준다. 그 칸의 Enter는 다음으로 넘기지 않고 입력을
/// 끝낸다 - 넘기면 초점이 그 아래 단추로 간다. 문장 고치기에서 '뜻' 칸의 Enter가
/// '뜻·발음·원문 생성' 단추로 넘어가, 한 번 더 누르면 생성이 돌았다(손님 눈 목록
/// 13 '프', 12-24 에뮬레이터 - 초점이 단추로 간 데서 멈추고 확인함).
///
/// 아이폰·아이패드에서는 가로채지 않는다. iOS는 연결한 자판의 Enter도 화면 자판의
/// '다음'·'완료'처럼, 앞서 친 글자를 다 넣은 뒤에 넘겨준다. 여기서 먼저 받으면 아직
/// 들어오지 않은 글자를 잃는다 - 'aa'를 치고 바로 Enter를 누르면 'a'만 남았다
/// (12-29 아이패드 시뮬레이터). 그래서 안쪽 칸에는 늘 [TextInputAction.next]나
/// [TextInputAction.done]을 준다.
class EnterMovesOn extends StatelessWidget {
  const EnterMovesOn({super.key, required this.child, this.last = false});

  final Widget child;

  /// 마지막 글 칸이면 true. Enter가 다음 칸으로 가지 않고 초점을 놓는다.
  final bool last;

  static void _next() => FocusManager.instance.primaryFocus?.nextFocus();
  static void _done() => FocusManager.instance.primaryFocus?.unfocus();

  @override
  Widget build(BuildContext context) {
    if (defaultTargetPlatform == TargetPlatform.iOS) return child;
    return CallbackShortcuts(
      bindings: {
        const SingleActivator(LogicalKeyboardKey.enter): last ? _done : _next,
        const SingleActivator(LogicalKeyboardKey.numpadEnter):
            last ? _done : _next,
      },
      child: child,
    );
  }
}
