import 'package:flutter/material.dart';

/// 아직 이메일을 인증하지 않은 사람에게 보이는 한 줄: 메일이 간 주소와 다시 보내기.
///
/// 인증했는지는 더보기를 열 때와 앱으로 돌아올 때 저절로 살핀다. 그래서 '인증 여부
/// 확인' 단추와, 위의 '이메일 미인증' 표시와 같은 말이던 제목을 뺐다(군더더기
/// 덜기, 12-29).
class EmailVerificationSection extends StatelessWidget {
  const EmailVerificationSection({
    super.key,
    required this.email,
    required this.isLoading,
    required this.onResendEmail,
  });

  /// 인증 메일이 간 이메일. 잘못 적고 가입했는지 여기서 알아본다.
  final String email;

  /// 보내는 중에는 단추를 막는다.
  final bool isLoading;

  final VoidCallback onResendEmail;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Row(children: [
      Expanded(
        // 잘못 적은 곳은 @ 뒤인 때가 많아, 길면 자르지 않고 두 줄로 보인다.
        child: Text(
          email,
          style: theme.textTheme.bodySmall
              ?.copyWith(color: theme.colorScheme.onSurfaceVariant),
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
        ),
      ),
      const SizedBox(width: 8),
      OutlinedButton(
        onPressed: isLoading ? null : onResendEmail,
        child: const Text('인증 메일 재전송', maxLines: 1),
      ),
    ]);
  }
}
