import 'package:flutter/material.dart';
import 'package:parrokit/core/shared/widgets/leave_confirm_sheet.dart';

/// 새 클립·음성 만들기에서 나갈지 묻는 바텀시트.
///
/// 전에는 화면 어디에도 없는 이름인 '콘텐츠 제작'에서 나갈지 묻고, 무엇이
/// 사라지는지는 아래 설명에 따로 적었다(12-29).
///
/// 시트 모양은 `showLeaveConfirmSheet` 한 곳에 있다(반복 106).
Future<bool?> showContentStudioExitConfirmSheet(BuildContext context) {
  return showLeaveConfirmSheet(
    context,
    title: '만들던 것을 버리고 나갈까요?',
    stayLabel: '계속 만들기',
  );
}
