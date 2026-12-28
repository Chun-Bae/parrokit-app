// 내 활동 화면의 개수 줄이 그 목록에 맞는 말인지 본다. 비었을 때의 설명 줄은
// 12-28에 뺐다.

import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:parrokit/features/community/activity/presentation/activity_empty_text.dart';

void main() {
  group('총 개수 줄(5차 407)', () {
    test('댓글 좋아요는 공감이 아니라 좋아요라고 센다', () {
      // 글·질문은 엄지 '공감', 댓글·답변은 하트 '좋아요'(89d57b67).
      expect(activityCountLabel('board', 'liked', 3), '총 공감 3개');
      expect(activityCountLabel('board', 'liked_comment', 3), '총 좋아요 3개');
    });

    test('게시판·질문·투표의 이름을 따른다', () {
      expect(activityCountLabel('board', 'written', 1), '총 글 1개');
      expect(activityCountLabel('question', 'written', 1), '총 질문 1개');
      expect(activityCountLabel('vote', 'written_posted', 2), '총 투표 2개');
      expect(activityCountLabel('question', 'commented', 2), '총 답변 2개');
      expect(activityCountLabel('board', 'commented', 2), '총 댓글 2개');
      expect(activityCountLabel('board', 'commented_reply', 2), '총 답글 2개');
      expect(activityCountLabel('board', 'scraped', 0), '총 스크랩 0개');
      expect(activityCountLabel('board', 'unknown', 0), '총 활동 0개');
    });

    // 화면 이름과 '아직 …가 없어요.'가 이미 말하므로 그 밑의 설명 한 줄
    // ("…가 여기에 모여요.")은 두지 않는다(12-28).
    test('빈 화면에 설명 줄을 두지 않는다', () {
      final code = File('lib/features/community/activity/presentation/'
              'activity_screen.dart')
          .readAsLinesSync()
          .where((l) => !l.trimLeft().startsWith('//'))
          .join('\n');
      expect(code, isNot(contains('description:')));
      expect(code, isNot(contains('모여요')));
    });

    test('못 불러오면 그 자리에서 다시 시도할 수 있다', () {
      final code = File('lib/features/community/activity/presentation/'
              'activity_screen.dart')
          .readAsLinesSync()
          .where((l) => !l.trimLeft().startsWith('//'))
          .join('\n');
      expect(code, contains("ValueKey('activity-retry')"));
      expect(code, contains('onRetry: provider.refresh'));
      // 닫았다 다시 열라고만 하지 않는다.
      expect(code, isNot(contains('잠시 뒤 다시 열어 주세요')));
    });
  });
}
