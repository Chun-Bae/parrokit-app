// 커뮤니티 댓글이 **지금** 이름과 사진을 보여 주는지(6차 반복 80).
//
// 댓글 문서에는 쓸 때의 닉네임과 프사 주소가 박혀 있다
// (`authorNickname`, `authorAvatarUrl`). 게시판과 질문은 지금 값을 먼저 보고
// 박힌 값을 폴백으로 쓰는데, **투표만 박힌 값을 그대로 썼다.** 그래서 이름이나
// 사진을 바꿔도 투표 댓글에는 옛 것이 남았다.
//
// 더 나쁜 것은 프사다. 프사를 바꾸면 **옛 파일을 지운다**
// (profile_edit_screen의 3단계). 그러면 박힌 주소는 404가 되고, 그 자리는
// 아이콘도 아니고 **빈 원**이 된다 - 아이콘은 주소가 null이거나 빈 문자열일
// 때만 뜬다.
//
// 실행: flutter test test/features/community/comment_author_live_test.dart
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

void main() {
  String squish(String path) =>
      File(path).readAsStringSync().replaceAll(RegExp(r'\s+'), ' ');

  // 셋 다 같은 결이어야 한다. 하나만 빠뜨리면 그 화면에서만 옛 이름이 남는다
  // (지우기 확인이 게시판에만 있던 것이 5차 399·400이다).
  test('게시판·질문·투표 셋 다 지금 값을 먼저 본다', () {
    for (final path in [
      'lib/features/community/board/presentation/widgets/board_comment_item.dart',
      'lib/features/community/question/presentation/question_view_screen.dart',
      'lib/features/community/vote/presentation/vote_view_screen.dart',
    ]) {
      final source = squish(path);
      expect(source, contains('photoUrl'), reason: path);
      // 박힌 값만 쓰면 안 된다 - 지금 값을 보는 길이 있어야 한다.
      // 반복 402부터 게시판 댓글은 공용 liveCommunityAuthor로 고른다.
      final live = source.contains('getCachedUser(') ||
          source.contains('cachedUser?.photoUrl') ||
          source.contains('liveCommunityAuthor(');
      expect(live, isTrue, reason: '$path가 지금 값을 보지 않는다');
    }
  });

  group('투표 댓글', () {
    late String body;

    setUp(() {
      final source = squish(
          'lib/features/community/vote/presentation/vote_view_screen.dart');
      final at = source.indexOf('Widget _buildCommentItem(');
      expect(at, greaterThan(0));
      // 그 함수 안만 본다. 파일 전체에서 찾으면 글쓰기 줄의 내 프사가 걸린다
      // (6차 반복 70·71·75·77·78에서 다섯 번 겪었다).
      final end = source.indexOf('photoUrl: currentUser?.photoUrl', at);
      expect(end, greaterThan(at));
      body = source.substring(at, end);
    });

    test('지금 사진을 먼저 보고 박힌 주소는 폴백으로 쓴다', () {
      // 고르는 식은 공용 liveCommunityAuthor에 있다(live_community_author_test).
      expect(body, contains('liveCommunityAuthor('));
      expect(body, contains('cached: cached,'));
      expect(body, contains('storedPhotoUrl: comment.authorAvatarUrl'));
      // 그림에 넘기는 값이 박힌 주소가 아니어야 한다.
      expect(body, contains('photoUrl: isDeleted ? null : authorPhotoUrl'));
      expect(body, isNot(contains('photoUrl: comment.authorAvatarUrl')));
    });

    test('지금 이름을 먼저 보고 박힌 이름은 폴백으로 쓴다', () {
      expect(body, contains('storedName: comment.authorNickname'));
      expect(body, contains('Text( authorNickname,'));
    });

    test('차단한 사람은 그대로 가린다', () {
      // 지금 값을 보게 되면서 차단 가리기가 풀리면 안 된다.
      expect(body, contains('isBlocked ? null'));
      expect(body, contains('isBlocked ? blockedAuthorName'));
    });
  });
}
