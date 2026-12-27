import 'package:flutter/material.dart';

import 'package:parrokit/core/app/config/app_config.dart';

/// 발음 줄. 더보기의 '발음 보기'를 끄면 자리째 사라지고, 켜면 바로 돌아온다.
///
/// 글자를 읽을 줄 알게 된 사람은 한글 발음에 눈이 먼저 가는데 끄는 길이 없었다
/// (손님 눈 목록 45 '초3', 12-27). 적어 둔 발음은 그대로 있고, 적는 칸에는 쓰지
/// 않는다.
class PronunciationLine extends StatelessWidget {
  const PronunciationLine({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) => ValueListenableBuilder<bool>(
        valueListenable: AppConfig.showPronunciation,
        builder: (_, shown, child) => shown ? child! : const SizedBox.shrink(),
        child: child,
      );
}
