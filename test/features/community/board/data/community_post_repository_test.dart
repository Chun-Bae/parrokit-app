// 게시글 저장소: 한 글 읽기·쓰기·지우기·고치기 기록·쪽 나눠 읽기(정리 잡 반복 276).
//
// `community_repository_post.dart`(52줄 중 18줄 안 돎)는 Provider 테스트가 저장소를 가짜로 바꿔
// Firestore 모양을 안 봤다. 틀리면 고친 글에 '(수정됨)'이 안 붙거나, 다음 쪽이 첫 쪽을 또 읽는다.
//
// 가짜 Firestore 위의 진짜 `CommunityRepository`로 돈다.
//
// - 한 글: 있으면 읽고, 없거나 못 읽으면 null
// - 쓰기: id가 비면 새 id, 있으면 그 id로. 쓴 때·고친 때를 적는다
// - 고치기: 받은 칸과 고친 때를 쓰고, 고친 때를 기록(editHistory)에 쌓는다
// - 지우기: 문서를 지운다
// - 쪽: 고른 종류만 새 것부터, 닉네임은 사람 문서로 덮고, 꽉 차면 더 있음, 마지막 문서가 다음 쪽 커서
//   (둘째 쪽 읽기는 가짜 Firestore 한계로 못 묶었다)
// - 못 하면 사람 말을 담은 Exception
//
// 실행: flutter test test/features/community/board/data/community_post_repository_test.dart
import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:fake_async/fake_async.dart';
import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:parrokit/core/shared/utils/network_error.dart';
import 'package:parrokit/core/shared/utils/remote_call_timeout.dart';
import 'package:parrokit/data/models/comment.dart';
import 'package:parrokit/data/models/post.dart';
import 'package:parrokit/features/community/shell/data/repositories/community_repository.dart';

class _Broken extends Fake implements FirebaseFirestore {
  @override
  CollectionReference<Map<String, dynamic>> collection(String path) =>
      throw StateError('offline');
}

/// 인터넷이 없을 때처럼 답이 오지 않는다.
class _Silent extends FakeFirebaseFirestore {
  @override
  Future<T> runTransaction<T>(
    TransactionHandler<T> transactionHandler, {
    Duration timeout = const Duration(seconds: 30),
    int maxAttempts = 5,
  }) =>
      Completer<T>().future;
}

Post _post(String id, {String type = 'board', String author = 'a1'}) => Post(
      id: id,
      postType: type,
      category: '자유',
      title: '글 $id',
      content: '내용',
      authorId: author,
      authorNickname: '옛이름',
      snippet: '내용',
    );

void main() {
  late FakeFirebaseFirestore fs;
  late CommunityRepository repo;
  final broken = CommunityRepository(firestore: _Broken());

  setUp(() async {
    fs = FakeFirebaseFirestore();
    repo = CommunityRepository(firestore: fs);
    await fs.collection('profiles').doc('a1').set({'displayName': '새이름'});
  });

  group('한 글', () {
    test('있으면 읽고, 없으면 null', () async {
      await repo.addPost(_post('p1'));
      expect((await repo.getPostById('p1'))?.title, '글 p1');
      expect(await repo.getPostById('none'), isNull);
    });

    // null이면 화면이 '지워졌거나 비공개로 바뀌었어요'라고 한다(손님 눈 목록 28 '포2').
    test('인터넷이 끊겨 못 읽으면 없는 글이 아니라 던진다', () async {
      await expectLater(broken.getPostById('p1'),
          throwsA(predicate((e) => looksOffline(e!))));
    });
  });

  group('쓰기', () {
    test('id가 비면 새 id, 있으면 그 id로, 쓴 때를 적는다', () async {
      final fresh = await repo.addPost(_post(''));
      expect(fresh.id, isNotEmpty);
      expect(fresh.createdAt, isNotNull);
      expect((await fs.collection('posts').doc(fresh.id).get()).exists, isTrue);

      final given = await repo.addPost(_post('mine'));
      expect(given.id, 'mine');
      expect((await fs.collection('posts').doc('mine').get()).exists, isTrue);
    });

    test('못 쓰면 사람 말', () async {
      await expectLater(broken.addPost(_post('x')),
          throwsA(predicate((e) => '$e'.contains('게시글 등록에 실패했습니다'))));
    });
  });

  // Firestore의 set·update·배치는 인터넷이 없으면 끝나지 않는다. 그래서 '글을
  // 올리는 중이에요…' 창이 닫을 길 없이 떠 있었다(손님 눈 목록 30 '푸2').
  group('인터넷이 없으면 기다리다 인터넷을 확인하라고 한다', () {
    final silent = CommunityRepository(firestore: _Silent());
    final comment = Comment(
      id: '',
      content: '댓글',
      authorId: 'a1',
      authorNickname: '앵무',
    );
    final jobs = <String, Future<void> Function()>{
      '글 올리기': () => silent.addPost(_post('p1')),
      '글 고치기': () => silent.updatePost('p1', {'title': 'x'}),
      '글 지우기': () => silent.deletePost('p1'),
      '댓글 올리기': () => silent.addComment('p1', comment),
      '댓글 고치기': () => silent.updateComment('p1', 'c1', 'x'),
      '댓글 지우기': () => silent.deleteComment('p1', 'c1'),
    };
    for (final MapEntry(key: name, value: job) in jobs.entries) {
      test(name, () {
        fakeAsync((async) {
          Object? error;
          unawaited(() async {
            try {
              await job();
            } catch (e) {
              error = e;
            }
          }());
          async.elapse(shortCallTimeout + const Duration(seconds: 1));
          expect(error, isNotNull, reason: '끝나지 않는다');
          expect(looksOffline(error!), isTrue, reason: '$error');
        });
      });
    }
  });

  group('고치기·지우기', () {
    setUp(() => repo.addPost(_post('p1')));

    test('받은 칸과 고친 때를 쓰고, 고친 때를 기록에 쌓는다', () async {
      await repo.updatePost('p1', {'title': '새 제목'});
      await Future<void>.delayed(const Duration(milliseconds: 2));
      await repo.updatePost('p1', {'content': '새 내용'});
      final data = (await fs.collection('posts').doc('p1').get()).data()!;
      expect(data['title'], '새 제목');
      expect(data['content'], '새 내용');
      final history = data['editHistory'] as List;
      expect(history, hasLength(2));
      expect(data['updatedAt'], history.last);
    });

    test('지우기는 문서를 지운다', () async {
      await repo.deletePost('p1');
      expect((await fs.collection('posts').doc('p1').get()).exists, isFalse);
    });

    test('없는 글을 고치거나, 못 지우면 사람 말', () async {
      await expectLater(repo.updatePost('none', {'title': 'x'}),
          throwsA(predicate((e) => '$e'.contains('게시글 수정에 실패했습니다'))));
      await expectLater(broken.deletePost('p1'),
          throwsA(predicate((e) => '$e'.contains('게시글 삭제에 실패했습니다'))));
    });
  });

  group('쪽', () {
    Future<void> seed() async {
      for (var i = 1; i <= 3; i++) {
        await fs.collection('posts').doc('b$i').set({
          ..._post('ignored').toJson(),
          'postType': 'board',
          'title': 'b$i',
          'createdAt': '2026-12-0${i}T00:00:00.000',
        });
      }
      await fs.collection('posts').doc('q1').set({
        ..._post('ignored', type: 'question').toJson(),
        'createdAt': '2026-12-09T00:00:00.000',
      });
    }

    test('고른 종류만 새 것부터, 문서 id로, 닉네임은 사람 문서로 덮는다', () async {
      await seed();
      final page = await repo.getPosts(postType: 'board', limit: 10);
      expect(page.posts.map((p) => p.id), ['b3', 'b2', 'b1']);
      expect(page.posts.first.authorNickname, '새이름');
      expect(page.hasMore, isFalse);
      expect(page.lastDocument?.id, 'b1');
    });

    // 사람 문서가 없으면(탈퇴 등) 글에 적힌 닉네임을 그대로 둔다(정리 잡 반복
    // 805, `&&`·`||` 바꾸기). 사람 문서가 있는 글만 읽어 보는 테스트라
    // `authorId != null && 찾음`을 `||`로 바꿔도 통과했다 - 그러면 찾지 못한
    // 사람의 닉네임을 null로 덮어 글쓴이 이름이 사라진다.
    test('사람 문서가 없는 글쓴이는 글에 적힌 닉네임을 그대로 쓴다', () async {
      await fs.collection('posts').doc('g1').set({
        ..._post('ignored', author: 'gone').toJson(),
        'createdAt': '2026-12-05T00:00:00.000',
      });
      final page = await repo.getPosts(postType: 'board', limit: 10);
      expect(page.posts.single.authorId, 'gone');
      expect(page.posts.single.authorNickname, '옛이름');
    });

    test('꽉 차면 더 있음, 마지막 문서가 다음 쪽 커서', () async {
      await seed();
      final first = await repo.getPosts(postType: 'board', limit: 2);
      expect(first.posts.map((p) => p.id), ['b3', 'b2']);
      expect(first.hasMore, isTrue);
      expect(first.lastDocument?.id, 'b2');
      // 둘째 쪽 읽기는 묶지 못했다: fake_cloud_firestore는 내림차순 startAfterDocument에
      // 빈 결과를 돌려준다(반복 242에서도 본 한계).
    });

    test('비면 커서 없음, 못 읽으면 사람 말', () async {
      final empty = await repo.getPosts(postType: 'vote');
      expect(empty.posts, isEmpty);
      expect(empty.lastDocument, isNull);
      await expectLater(broken.getPosts(),
          throwsA(predicate((e) => '$e'.contains('게시글을 불러오는데 실패했습니다'))));
    });
  });
}
