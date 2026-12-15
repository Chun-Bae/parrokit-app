// 글 목록의 글쓴이 이름을 한 번 읽어 두고 다시 쓰기(정리 잡 반복 528).
//
// 글 목록은 글에 적힌 옛 이름 대신 사용자 문서의 지금 이름을 붙인다. 같은
// 사람 이름을 페이지마다 다시 묻지 않으려고 저장소가 들고 있는다. 남은 것:
// - 두 번째부터는 들고 있는 이름을 쓴다(지금 동작: 그 사이 바꾼 이름은 이
//   저장소가 살아 있는 동안 안 보인다)
// - 이름이 빈 사람도 '물어봤음'으로 들고, 글에 적힌 이름을 그대로 둔다
// - 한 번에 열 명씩 나눠 묻는다(Firestore `whereIn` 한도). 열한 명째도 붙는다
//
// 실행: flutter test test/features/community/author_nickname_cache_test.dart
import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:parrokit/data/models/post.dart';
import 'package:parrokit/features/community/shell/data/repositories/community_repository.dart';

void main() {
  late FakeFirebaseFirestore db;
  late CommunityRepository repo;

  setUp(() {
    db = FakeFirebaseFirestore();
    repo = CommunityRepository(firestore: db);
  });

  Future<void> post(String id, String authorId, {DateTime? at}) =>
      db.collection('posts').doc(id).set(Post(
            id: id,
            postType: 'board',
            category: '자유',
            title: '제목 $id',
            content: '내용',
            snippet: '내용',
            authorId: authorId,
            authorNickname: '글에 적힌 이름',
            createdAt: at ?? DateTime(2026, 1, 1),
          ).toJson());

  Future<void> user(String id, String? name) =>
      db.collection('profiles').doc(id).set({'displayName': name});

  Future<Map<String, String>> names() async => {
        for (final p in (await repo.getPosts(limit: 50)).posts)
          p.id: p.authorNickname,
      };

  test('지금 이름을 붙이고, 두 번째부터는 들고 있는 이름을 쓴다', () async {
    await user('u1', '앵무');
    await post('p1', 'u1');
    expect((await names())['p1'], '앵무');

    await user('u1', '새이름');
    expect((await names())['p1'], '앵무',
        reason: '지금 동작: 이 저장소가 살아 있는 동안은 다시 묻지 않는다');

    final fresh = CommunityRepository(firestore: db);
    expect((await fresh.getPosts()).posts.single.authorNickname, '새이름',
        reason: '새 저장소는 새로 묻는다');
  });

  test('이름이 빈 사람은 글에 적힌 이름을 두고, 물어본 것으로 든다', () async {
    await user('u1', '');
    await post('p1', 'u1');
    expect((await names())['p1'], '글에 적힌 이름');

    await user('u1', '나중이름');
    expect((await names())['p1'], '글에 적힌 이름', reason: '빈 이름도 들고 있어 다시 묻지 않는다');
  });

  test('열한 명이어도 모두 지금 이름이 붙는다(열 명씩 나눠 묻기)', () async {
    for (var i = 0; i < 11; i++) {
      await user('u$i', '사람$i');
      await post('p$i', 'u$i', at: DateTime(2026, 1, 1, 0, i));
    }
    final got = await names();
    for (var i = 0; i < 11; i++) {
      expect(got['p$i'], '사람$i', reason: 'p$i');
    }
  });
}
