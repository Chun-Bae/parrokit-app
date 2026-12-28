import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:parrokit/core/content/shared_sentence_repository.dart';

import '../../support/sentence_seed.dart';

void main() {
  late FakeFirebaseFirestore firestore;
  late FirestoreSharedSentenceRepository repo;

  setUp(() {
    firestore = FakeFirebaseFirestore();
    repo = FirestoreSharedSentenceRepository(firestore: firestore);
  });

  test('공개된 문장만 작성자와 함께 목록에 나오고 언어별로 나뉜다', () async {
    await seedSentence(firestore, 'my-1', visibility: 'public');
    await seedSentence(firestore, 'my-2',
        text: 'ありがとう', language: '일본어', visibility: 'public');
    await seedSentence(firestore, 'my-3', text: 'Only me');
    final english = await repo.list(language: '영어', viewerId: 'v');
    expect(english, hasLength(1));
    expect(english.single.id, 'my-1');
    expect(english.single.text, 'Hello there');
    expect(english.single.authorId, 'u1');
    expect(english.single.authorName, '앵무');
    expect(english.single.likeCount, 0);
    expect(english.single.liked, isFalse);
  });

  // 좋아요·가져간 수 칸이 생기기 전에 공개한 문서(정리 잡 반복 841). 위
  // 테스트는 씨앗이 늘 0을 적어 둬서, 빈 칸의 기본값 `?? 0`을 `?? 1`로 바꿔도
  // 통과했다 - 그러면 옛 공개 문장마다 좋아요 1·가져간 수 1이 붙는다.
  test('좋아요·가져간 수 칸이 없는 옛 공개 문장은 둘 다 0으로 읽는다', () async {
    await seedSentence(firestore, 'old', visibility: 'public');
    await firestore.collection('sentences').doc('old').update({
      'likeCount': FieldValue.delete(),
      'importCount': FieldValue.delete(),
    });
    final list = await repo.list(language: '영어', viewerId: 'v');
    expect(list.single.id, 'old');
    expect(list.single.likeCount, 0);
    expect(list.single.importCount, 0);
  });

  // 글·작성자 칸이 빠진 옛 공개 문서(정리 잡 반복 846). 씨앗(`seedSentence`)이
  // 모든 칸을 채워 두어 빈 칸의 `?? ''`을 `?? 'x'`로 바꿔도 통과했다 - 그러면
  // 옛 공개 문장 카드에 엉뚱한 글·뜻·발음·작성자 이름이 붙는다. 언어 칸은
  // 목록이 그 칸으로 고르므로 늘 있다(빠진 문서는 목록에 오지 않는다).
  test('글·작성자 칸이 없는 옛 공개 문장은 빈 글로 읽는다', () async {
    await firestore.collection('sentences').doc('bare').set({
      'ownerId': 'u1',
      'visibility': 'public',
      'language': '영어',
    });
    final bare = (await repo.list(language: '영어', viewerId: 'v')).single;
    expect(bare.id, 'bare');
    expect(bare.language, '영어');
    expect(bare.text, '');
    expect(bare.translation, '');
    expect(bare.pronunciation, '');
    expect(bare.topic, '내 문장');
    expect(bare.authorId, '');
    expect(bare.authorName, '');
  });

  test('공개하면 같은 문서가 둘러보기에 나오고 좋아요와 공개 취소 뒤에도 유지된다', () async {
    await seedSentence(firestore, 'my-1');
    expect(await repo.isPublished(sentenceId: 'my-1'), isFalse);
    expect(await repo.list(language: '영어', viewerId: 'v'), isEmpty);

    await repo.publish(sentenceId: 'my-1', authorName: '새 닉네임');
    expect(await repo.isPublished(sentenceId: 'my-1'), isTrue);
    await repo.setLiked(sharedId: 'my-1', viewerId: 'v', liked: true);
    var list = await repo.list(language: '영어', viewerId: 'v');
    expect(list, hasLength(1));
    expect(list.single.authorName, '새 닉네임');
    expect(list.single.likeCount, 1);

    // 공개를 취소해도 문서와 좋아요 수는 남고, 다시 공개하면 그대로 이어진다.
    await repo.unpublish(sentenceId: 'my-1');
    expect(await repo.isPublished(sentenceId: 'my-1'), isFalse);
    expect(await repo.list(language: '영어', viewerId: 'v'), isEmpty);
    expect((await firestore.collection('sentences').doc('my-1').get()).exists,
        isTrue);
    await repo.publish(sentenceId: 'my-1', authorName: '새 닉네임');
    list = await repo.list(language: '영어', viewerId: 'v');
    expect(list.single.likeCount, 1);
  });

  test('좋아요는 사람마다 한 번만 올라가고 취소하면 내려간다', () async {
    await seedSentence(firestore, 'my-1', visibility: 'public');
    await repo.setLiked(sharedId: 'my-1', viewerId: 'a', liked: true);
    await repo.setLiked(sharedId: 'my-1', viewerId: 'a', liked: true);
    await repo.setLiked(sharedId: 'my-1', viewerId: 'b', liked: true);
    var list = await repo.list(language: '영어', viewerId: 'a');
    expect(list.single.likeCount, 2);
    expect(list.single.liked, isTrue);
    expect(
        (await repo.list(language: '영어', viewerId: 'c')).single.liked, isFalse);
    await repo.setLiked(sharedId: 'my-1', viewerId: 'a', liked: false);
    await repo.setLiked(sharedId: 'my-1', viewerId: 'a', liked: false);
    list = await repo.list(language: '영어', viewerId: 'a');
    expect(list.single.likeCount, 1);
    expect(list.single.liked, isFalse);
  });

  test('하루에 10개까지만 새로 공개할 수 있고 이미 공개한 문장 갱신은 한도를 쓰지 않는다', () async {
    for (var i = 0; i < 11; i++) {
      await seedSentence(firestore, 'my-$i', text: 'Sentence $i');
    }
    for (var i = 0; i < 10; i++) {
      await repo.publish(sentenceId: 'my-$i', authorName: '앵무');
    }
    await expectLater(repo.publish(sentenceId: 'my-10', authorName: '앵무'),
        throwsA(isA<ShareLimitReachedException>()));
    expect(await repo.isPublished(sentenceId: 'my-10'), isFalse);

    // 이미 공개한 문장의 닉네임 갱신은 한도와 상관없이 된다.
    await repo.publish(sentenceId: 'my-0', authorName: '바뀐 닉네임');
    final list = await repo.list(language: '영어', viewerId: 'v');
    expect(list.firstWhere((s) => s.id == 'my-0').authorName, '바뀐 닉네임');

    // 취소했다가 다시 공개해도 한도를 다시 쓴다.
    await repo.unpublish(sentenceId: 'my-0');
    await expectLater(repo.publish(sentenceId: 'my-0', authorName: '앵무'),
        throwsA(isA<ShareLimitReachedException>()));
  });

  test('공개와 공개 취소는 목록 갱신 신호를 올린다', () async {
    await seedSentence(firestore, 'my-1');
    final before = SharedSentenceRepository.revision.value;
    await repo.publish(sentenceId: 'my-1', authorName: '앵무');
    expect(SharedSentenceRepository.revision.value, before + 1);
    await repo.unpublish(sentenceId: 'my-1');
    expect(SharedSentenceRepository.revision.value, before + 2);
  });

  // 커뮤니티는 차단한 사람의 글과 댓글을 거르는데 둘러보기는 거르지 않아서,
  // 차단해도 그 사람이 공유한 문장이 그대로 보였다(6차 반복 63).
  // 차단이 한 화면에서만 들으면 반쪽이다.
  group('차단한 사람의 문장', () {
    Future<void> blockFor(String viewerId, List<String> ids) =>
        firestore.collection('users').doc(viewerId).set({
          'blockedUserIds': ids,
        });

    test('차단한 사람의 공유 문장은 목록에서 빠진다', () async {
      await seedSentence(firestore, 'mine',
          ownerId: 'u1', visibility: 'public');
      await seedSentence(firestore, 'theirs',
          ownerId: 'bad', text: 'Blocked one', visibility: 'public');
      await blockFor('v', ['bad']);

      final list = await repo.list(language: '영어', viewerId: 'v');

      expect(list.map((s) => s.id), ['mine']);
    });

    test('차단하지 않았으면 그대로 보인다', () async {
      await seedSentence(firestore, 'theirs',
          ownerId: 'bad', visibility: 'public');
      await blockFor('v', ['someone-else']);

      final list = await repo.list(language: '영어', viewerId: 'v');

      expect(list.map((s) => s.id), ['theirs']);
    });

    // 로그인하지 않은 사람에게는 차단 목록이 없다. 목록이 비면 안 된다.
    test('게스트는 그대로 다 본다', () async {
      await seedSentence(firestore, 'theirs',
          ownerId: 'bad', visibility: 'public');

      final list = await repo.list(language: '영어', viewerId: '');

      expect(list.map((s) => s.id), ['theirs']);
    });

    // 차단 목록이 이상한 값이어도 목록을 비우지 않는다.
    test('차단 목록이 이상하면 그대로 다 본다', () async {
      await seedSentence(firestore, 'theirs',
          ownerId: 'bad', visibility: 'public');
      await firestore.collection('users').doc('v').set({
        'blockedUserIds': '글',
      });

      final list = await repo.list(language: '영어', viewerId: 'v');

      expect(list.map((s) => s.id), ['theirs']);
    });
  });
}
