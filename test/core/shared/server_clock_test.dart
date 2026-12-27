// 폰 시계가 하루 빠르거나 느린 사람(손님 눈 목록 32 '즈2', 12-26).
//
// 글·댓글 시각과 공유 한도 문서 이름을 폰 시계로 적어서, 시계가 틀린 사람의
// 글이 모두의 목록 맨 위에 하루 내내 있거나 묻혔고, 문장은 규칙에 막혀 공유가
// 안 됐다. 이제 서버 시각과의 차이를 재서 더한다.
//
// 실행: flutter test test/core/shared/server_clock_test.dart
import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:parrokit/core/content/kst_day.dart';
import 'package:parrokit/core/content/shared_sentence_repository.dart';
import 'package:parrokit/core/shared/utils/new_day_on_resume.dart';
import 'package:parrokit/core/shared/utils/server_clock.dart';
import 'package:parrokit/data/models/comment.dart';
import 'package:parrokit/data/models/post.dart';
import 'package:parrokit/features/community/shell/data/repositories/community_repository.dart';
import 'package:parrokit/features/community/shell/presentation/utils/community_post_ui_utils.dart';

void main() {
  final real = DateTime.utc(2026, 12, 26, 3);
  late DateTime phone;
  late DateTime? server;
  late int asked;

  setUp(() {
    phone = real;
    server = real;
    asked = 0;
    resetServerClock();
    newDayClock = () => phone;
    serverDateLookup = () async {
      asked++;
      return server;
    };
  });
  tearDown(() {
    newDayClock = DateTime.now;
    resetServerClock();
  });

  for (final off in const [Duration(days: 1), Duration(days: -1)]) {
    final name = off.isNegative ? '하루 느린' : '하루 빠른';

    test('$name 폰도 서버 시각을 쓴다', () async {
      phone = real.add(off);
      expect(await syncServerClock(), real);
      phone = phone.add(const Duration(minutes: 5));
      expect(serverNow(), real.add(const Duration(minutes: 5)));
      expect(formatCommunityTimeAgo(real), '5분 전');
    });

    test('$name 폰에서 올린 글과 댓글에도 진짜 시각이 적힌다', () async {
      phone = real.add(off);
      final fs = FakeFirebaseFirestore();
      final repo = CommunityRepository(firestore: fs);
      final post = await repo.addPost(const Post(
          id: 'p1',
          postType: 'board',
          category: '자유',
          title: '글',
          content: '내용',
          authorId: 'a',
          authorNickname: '이름',
          snippet: ''));
      expect(post.createdAt, real);
      final posts = fs.collection('posts').doc('p1');
      expect((await posts.get()).data()!['createdAt'],
          '2026-12-26T12:00:00.000+09:00');

      await repo.addComment(
          'p1',
          const Comment(
              id: '',
              authorId: 'a',
              authorNickname: '이름',
              content: '댓글',
              postId: 'p1'));
      expect((await repo.getComments('p1')).single.createdAt!.toUtc(), real);
    });

    test('$name 폰에서도 오늘 이름의 문서에 공유 횟수를 적는다', () async {
      phone = real.add(off);
      final fs = FakeFirebaseFirestore();
      await fs.collection('sentences').doc('s1').set({
        'ownerId': 'u1',
        'authorId': 'u1',
        'visibility': 'private',
        'language': '영어',
        'text': 'Hi',
      });
      await FirestoreSharedSentenceRepository(firestore: fs)
          .publish(sentenceId: 's1', authorName: '앵무');
      final quota = await fs
          .collection('users')
          .doc('u1')
          .collection('share_quota')
          .get();
      expect(quota.docs.single.id, kstDayKey(real));
    });
  }

  test('조금 어긋난 것은 맞는 시계로 본다', () async {
    server = real.subtract(const Duration(seconds: 40));
    expect(await syncServerClock(), real);
  });

  test('못 재면 폰 시계를 쓰고, 다음에 다시 묻는다', () async {
    server = null;
    expect(await syncServerClock(), real);
    await syncServerClock();
    expect(asked, 2);
  });

  test('10분 안에는 다시 묻지 않지만, 폰 시계를 바꾸면 다시 잰다', () async {
    await syncServerClock();
    phone = real.add(const Duration(minutes: 9));
    await syncServerClock();
    expect(asked, 1);
    for (final moved in const [Duration(days: 1), Duration(days: -1)]) {
      phone = real.add(moved);
      expect(await syncServerClock(), real);
    }
    expect(asked, 3);
  });
}
