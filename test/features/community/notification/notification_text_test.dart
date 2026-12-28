import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:parrokit/features/community/notification/presentation/utils/notification_text.dart';

void main() {
  _voteEndPrefTests();
  test("예전 알림의 '일반'을 게시판 글에서만 '게시판'으로 보여준다", () {
    expect(displayNotificationTitle('일반에 새 댓글이 달렸어요.', 'board'),
        '게시판에 새 댓글이 달렸어요.');
    expect(displayNotificationBody('봄배님이 일반에 댓글을 남겼어요.', 'board'),
        '봄배님이 게시판에 댓글을 남겼어요.');
    expect(displayNotificationBody('봄배님이 일반의 댓글에 답글을 남겼어요.', 'board'),
        '봄배님이 게시판의 댓글에 답글을 남겼어요.');
  });

  test('다른 게시판·새 문구·닉네임 속 일반은 그대로', () {
    expect(displayNotificationTitle('질문에 새 댓글이 달렸어요.', 'question'),
        '질문에 새 댓글이 달렸어요.');
    expect(displayNotificationTitle('게시판에 새 댓글이 달렸어요.', 'board'),
        '게시판에 새 댓글이 달렸어요.');
    expect(displayNotificationBody('일반인님이 게시판에 댓글을 남겼어요.', 'board'),
        '일반인님이 게시판에 댓글을 남겼어요.');
  });

  group('예전 투표 마감 알림', () {
    test("'종료'라 적힌 제목을 앱과 같이 '마감'으로 보여준다", () {
      expect(displayNotificationTitle('투표가 종료되었어요.', 'vote'), '투표가 마감됐어요.');
      expect(displayNotificationTitle('투표가 마감됐어요.', 'vote'), '투표가 마감됐어요.');
    });

    test('투표가 아닌 알림의 같은 문장은 건드리지 않는다', () {
      expect(displayNotificationTitle('투표가 종료되었어요.', 'board'), '투표가 종료되었어요.');
    });

    test('본문에 이어 붙은 글 제목을 따옴표로 묶어 보여준다', () {
      expect(displayNotificationBody('오늘 뭐 먹지 결과를 확인해 보세요.', 'vote'),
          "'오늘 뭐 먹지' 결과를 확인해 보세요.");
    });

    test('이미 묶여 있거나 제목이 없으면 그대로', () {
      expect(displayNotificationBody("'오늘 뭐 먹지' 결과를 확인해 보세요.", 'vote'),
          "'오늘 뭐 먹지' 결과를 확인해 보세요.");
      expect(displayNotificationBody('결과를 확인해 보세요.', 'vote'), '결과를 확인해 보세요.');
    });

    test('투표가 아닌 알림의 본문은 묶지 않는다', () {
      expect(displayNotificationBody('오늘 뭐 먹지 결과를 확인해 보세요.', 'board'),
          '오늘 뭐 먹지 결과를 확인해 보세요.');
    });
  });
}

// 알림 설정 줄도 '마감'이라 부른다(5차 479).
//
// 앱은 투표가 끝난 것을 거르개·카드·알림 제목에서 모두 '마감'이라 부르는데,
// 설정의 '참여한 투표 종료'만 옛 이름으로 남아 다른 일처럼 보였다.
void _voteEndPrefTests() {
  group('알림 설정의 투표 마감 줄', () {
    test("'종료'라 부르지 않는다", () {
      expect(voteEndPrefTitle, contains('마감'));
      expect(voteEndPrefTitle.contains('종료'), isFalse);
    });

    test('화면이 이 글귀를 꺼내 쓴다', () {
      final src = File(
              'lib/features/community/notification/presentation/notification_settings_screen.dart')
          .readAsStringSync()
          .split('\n')
          .where((line) => !line.trimLeft().startsWith('//'))
          .join('\n');
      expect(src.contains('voteEndPrefTitle'), isTrue);
      // 줄마다 제목을 풀어 쓴 설명은 12-28에 뺐다.
      expect(src.contains('subtitle'), isFalse);
      expect(src.contains("'참여한 투표 종료'"), isFalse);
    });
  });

  // 이미 묶인 것은 따옴표로 시작하고 끝나는 제목뿐이다. 끝만 따옴표인 제목은
  // 묶는다. `startsWith && endsWith`를 `||`로 바꿔도 통과했다(정리 잡 반복 670) -
  // 그러면 끝에 따옴표가 있는 제목은 안 묶여 어디까지가 제목인지 모른다.
  test('끝만 따옴표인 제목은 묶인 것으로 보지 않는다', () {
    expect(displayNotificationBody("오늘의 '추천' 결과를 확인해 보세요.", 'vote'),
        "'오늘의 '추천'' 결과를 확인해 보세요.");
  });
}
