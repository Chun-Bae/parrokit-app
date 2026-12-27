import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:parrokit/core/infrastructure/services/firebase/firebase_user_service.dart';
import 'package:parrokit/features/community/shell/data/debug_fake_community.dart';
import 'package:parrokit/features/community/shell/data/repositories/community_repository.dart';
import 'package:parrokit/features/community/shell/presentation/providers/community_provider.dart';

void main() {
  test('테스트 실행에서는 가짜 커뮤니티가 꺼져 있다', () {
    // --dart-define을 주지 않으면 꺼진다. 출시 빌드는 kDebugMode가 false라 항상 꺼진다.
    expect(kFakeCommunity, isFalse);
  });

  test('가짜 글은 모두 가짜 표시 id를 쓴다', () {
    for (final type in ['board', 'question', 'vote']) {
      final posts = fakeCommunityPosts(type, now: DateTime(2026, 11, 13));
      expect(posts, isNotEmpty, reason: type);
      expect(posts.every((p) => isFakePost(p.id) && p.postType == type), isTrue,
          reason: type);
    }
    expect(fakeCommunityPosts('question').map((p) => p.questionStatus).toSet(),
        containsAll(['waiting', 'resolved']));
    // 종류 값만 보면 투표 갈래가 게시판 갈래로 떨어져도 통과한다(글의 종류는
    // 넘긴 값을 그대로 쓰므로). 투표 가짜 글은 **보기**가 있어야 투표 화면을
    // 확인할 수 있다(정리 잡 반복 155에서 변이가 살아남아 알았다).
    expect(
        fakeCommunityPosts('vote')
            .every((p) => (p.voteOptions?.length ?? 0) >= 2),
        isTrue);
  });

  test('가짜 글에 공감·스크랩·투표·댓글·조회수를 눌러도 서버에 아무것도 쓰지 않는다', () async {
    final firestore = FakeFirebaseFirestore();
    final provider = CommunityProvider(
      repository: CommunityRepository(firestore: firestore),
      userService: FirebaseUserService(firestore: firestore),
    );
    final id = fakeCommunityPosts('vote').first.id;
    final before = firestore.dump();

    await provider.incrementViewCount(id, userId: 'u1');
    await provider.toggleLike(id, 'u1');
    await provider.toggleScrap(id, 'u1');
    // 투표는 앱 안에서만 반영해 결과 화면을 볼 수 있다(서버에는 쓰지 않는다).
    expect(await provider.votePost(id, 0, 'u1'), isTrue);
    expect(provider.myVotes[id], 0);
    expect(
        await provider.addComment(id, 'hi',
            authorId: 'u1', authorNickname: 'n'),
        isFalse);
    expect(await provider.deletePost(id), isFalse);

    expect(firestore.dump(), before);
  });

  test('로그인하지 않은 공감·스크랩은 서버에 쓰지 않는다', () async {
    final firestore = FakeFirebaseFirestore();
    await firestore.collection('posts').doc('q1').set({'likeCount': 0});
    final provider = CommunityProvider(
      repository: CommunityRepository(firestore: firestore),
      userService: FirebaseUserService(firestore: firestore),
    );
    final before = firestore.dump();
    await provider.toggleLike('q1', '');
    await provider.toggleScrap('q1', '');
    expect(firestore.dump(), before);
  });

  test('가짜 글의 댓글은 서버를 부르지 않고 답글과 채택 답변을 섞어 준다', () async {
    final firestore = FakeFirebaseFirestore();
    final provider = CommunityProvider(
      repository: CommunityRepository(firestore: firestore),
      userService: FirebaseUserService(firestore: firestore),
    );
    final questions = fakeCommunityPosts('question');
    // 채택 답변은 해결된 질문에만 있다(목록의 '답변 대기중'과 맞춘다).
    final waiting = questions.firstWhere((p) => p.questionStatus == 'waiting');
    await provider.fetchComments(waiting.id, currentUserId: 'u1');
    expect(provider.commentsOf(waiting.id).where((c) => c.isAccepted), isEmpty);
    final q = questions.firstWhere((p) => p.questionStatus == 'resolved').id;
    await provider.fetchComments(q, currentUserId: 'u1');
    // 405에서 지운 댓글을 하나 더 넣었다(지운 댓글 표시 확인용).
    expect(provider.commentsOf(q), hasLength(4));
    expect(provider.commentsOf(q).where((c) => c.isAccepted), hasLength(1));
    expect(
        provider.commentsOf(q).where((c) => c.parentId != null), hasLength(1));
    expect(fakeCommunityComments('real-post'), isEmpty);
    expect(firestore.dump(), FakeFirebaseFirestore().dump());
  });

  test('가짜 질문의 답은 그 질문에 맞는다', () {
    String firstAnswer(String id) =>
        fakeCommunityComments('$fakePostPrefix$id').first.content;
    expect(firstAnswer('question-2'), contains('out'));
    expect(firstAnswer('question-1'), contains('I’m good'));
  });

  test('지운 댓글이 하나 섞여 있다(5차 405)', () {
    final comments = fakeCommunityComments('${fakePostPrefix}question-1');
    final deleted = comments.where((c) => c.status == 'deleted');
    expect(deleted, hasLength(1));
    // 서버가 예전에 넣어 둔 글이 그대로 들어 있는 모습까지 흉내 낸다.
    expect(deleted.first.content, '이 댓글은 삭제된 댓글입니다.');
  });
}
