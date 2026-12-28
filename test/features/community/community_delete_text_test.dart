// 지우기 안내는 한 곳에서 오고 조사도 맞춘다(5차 327).

import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:parrokit/features/community/shared/presentation/community_delete_text.dart';

const screens = [
  'lib/features/community/vote/presentation/vote_view_screen.dart',
  'lib/features/community/question/presentation/question_view_screen.dart',
];

void main() {
  test('받침에 맞춰 조사를 고른다', () {
    expect(postDeletedMessage('글'), '글을 지웠어요.');
    expect(postDeletedMessage('질문'), '질문을 지웠어요.');
    expect(postDeletedMessage('투표'), '투표를 지웠어요.');
  });

  test('말투는 앱의 다른 곳과 같다', () {
    expect(deleteFailedMessage, contains('지우지 못했어요'));
    for (final message in [commentEditFailedMessage, deleteFailedMessage]) {
      expect(message.contains('습니다'), isFalse, reason: message);
    }
  });

  // 6차 반복 92에서 댓글 옵션 시트를 **한 곳으로 모았다**. 그래서 댓글
  // 지우기 글귀도 거기서 한 번만 꺼낸다. 화면 셋에 또 적히지 않는지는
  // 아래에서 본다.
  test('댓글 지우기 글귀를 공용 시트가 한 번만 꺼낸다', () {
    final sheet = File(
            'lib/features/community/shared/presentation/widgets/comment_options_sheet.dart')
        .readAsStringSync();
    expect(sheet, contains('deleteFailedMessage'));
  });

  test('세 화면이 글귀를 손으로 다시 적지 않는다', () {
    for (final path in screens) {
      final code = File(path).readAsStringSync();
      expect(code.contains("'삭제에 실패했습니다.'"), isFalse, reason: path);
      expect(code.contains("'댓글이 삭제되었습니다.'"), isFalse, reason: path);
      expect(code.contains("'댓글을 지웠어요.'"), isFalse, reason: path);
    }
  });
}
