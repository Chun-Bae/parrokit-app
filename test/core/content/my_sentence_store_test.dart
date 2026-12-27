import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:parrokit/core/content/cloud_write.dart';
import 'package:parrokit/core/content/default_conversation_sentences.dart';
import 'package:parrokit/core/content/my_sentence_store.dart';
import 'package:parrokit/core/content/sentence_activity_store.dart';
import 'package:parrokit/core/content/sentence_cloud_store.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  test('adds, dedupes, filters by language and removes', () async {
    expect(
      await MySentenceStore.add('a',
          language: '영어', text: ' Nice to meet you '),
      isTrue,
    );
    expect(
      await MySentenceStore.add('a', language: '영어', text: 'Nice to meet you'),
      isFalse,
    );
    await MySentenceStore.add('a', language: '일본어', text: 'ありがとう');

    final english = await MySentenceStore.loadFor('a', '영어');
    expect(english.map((s) => s.text), ['Nice to meet you']);
    expect(english.single.addedAt, isNotNull);
    expect(await MySentenceStore.load('b'), isEmpty);

    await MySentenceStore.remove('a', english.single.id);
    expect(await MySentenceStore.loadFor('a', '영어'), isEmpty);
  });

  test('add bumps revision so the parrot reloads', () async {
    final before = SentenceActivityStore.revision.value;
    await MySentenceStore.add('a', language: '영어', text: 'See you soon');
    expect(SentenceActivityStore.revision.value, before + 1);
  });

  test('ignores empty text and corrupt data', () async {
    expect(await MySentenceStore.add('a', language: '영어', text: '  '), isFalse);
    SharedPreferences.setMockInitialValues(
        {'parrokit.my_sentences.v1.a': 'not json'});
    expect(await MySentenceStore.load('a'), isEmpty);
  });

  // 뜻·발음 칸이 없는 옛 기기 기록(정리 잡 반복 847). 다른 테스트는 `add`로
  // 넣어 두 칸이 늘 적혀 있어서, 빈 칸의 `?? ''`을 `?? 'x'`로 바꿔도
  // 통과했다 - 그러면 옛 문장마다 뜻·발음 자리에 엉뚱한 글이 보인다.
  test('뜻·발음·주제·작성자 칸이 없는 옛 기록은 빈 글과 기본 주제로 읽는다', () async {
    SharedPreferences.setMockInitialValues({
      'parrokit.my_sentences.v1.a':
          '[{"id":"my-old","language":"영어","text":"Old one"}]',
    });
    final old = (await MySentenceStore.load('a')).single;
    expect(old.id, 'my-old');
    expect(old.text, 'Old one');
    expect(old.translation, '');
    expect(old.pronunciation, '');
    expect(old.topic, '내 문장');
    expect(old.author, '');
    expect(old.addedAt, isNull);
  });

  test('닉네임을 함께 저장하고 없으면 빈 값이다', () async {
    await MySentenceStore.add('a',
        language: '영어', text: 'With author', author: ' 앵무 ');
    await MySentenceStore.add('a', language: '영어', text: 'No author');
    final all = await MySentenceStore.loadFor('a', '영어');
    expect(all.firstWhere((s) => s.text == 'With author').author, '앵무');
    expect(all.firstWhere((s) => s.text == 'No author').author, isEmpty);
  });

  group('로그인한 사용자는 서버에 저장한다', () {
    late FakeFirebaseFirestore firestore;

    setUp(() {
      firestore = FakeFirebaseFirestore();
      MySentenceStore.cloud = SentenceCloudStore(firestore: firestore);
    });
    tearDown(() => MySentenceStore.cloud = null);

    test('추가하면 나만 보는 문서가 생기고 내가 원작자다', () async {
      expect(
        await MySentenceStore.add('u1',
            language: '영어', text: ' Nice to meet you ', author: '앵무'),
        isTrue,
      );
      final docs = (await firestore.collection('sentences').get()).docs;
      expect(docs, hasLength(1));
      final data = docs.single.data();
      expect(docs.single.id, startsWith('my-'));
      expect(data['ownerId'], 'u1');
      expect(data['authorId'], 'u1');
      expect(data['authorName'], '앵무');
      expect(data['visibility'], 'private');
      expect(data['likeCount'], 0);
      expect(data['text'], 'Nice to meet you');
      expect(data.containsKey('sourceSharedId'), isFalse);

      final mine = await MySentenceStore.load('u1');
      expect(mine.single.id, docs.single.id);
      expect(mine.single.authorId, 'u1');
      expect(mine.single.addedAt, isNotNull);
    });

    test('고치면 서버 문서가 바뀌고 id와 공개 여부는 그대로다(5차 331)', () async {
      await MySentenceStore.add('u1',
          language: '영어', text: 'Helo there', translation: '안녕');
      final before = (await MySentenceStore.load('u1')).single;
      await firestore
          .collection('sentences')
          .doc(before.id)
          .update({'visibility': 'public', 'likeCount': 3});

      expect(
        await MySentenceStore.update('u1', before.id,
            text: 'Hello there',
            language: '영어',
            pronunciation: '헬로 데어',
            translation: '안녕하세요'),
        isTrue,
      );

      final data =
          (await firestore.collection('sentences').doc(before.id).get())
              .data()!;
      expect(data['text'], 'Hello there');
      expect(data['pronunciation'], '헬로 데어');
      expect(data['translation'], '안녕하세요');
      // 고치기가 공개 여부나 좋아요를 건드리면 안 된다.
      expect(data['visibility'], 'public');
      expect(data['likeCount'], 3);

      final after = (await MySentenceStore.load('u1')).single;
      expect(after.id, before.id, reason: '연습 기록이 id로 묶여 있다');
    });

    test('같은 문장이 이미 있으면 고치지 않는다(5차 331)', () async {
      await MySentenceStore.add('u1', language: '영어', text: 'One');
      await MySentenceStore.add('u1', language: '영어', text: 'Two');
      final two =
          (await MySentenceStore.load('u1')).firstWhere((s) => s.text == 'Two');

      expect(
          await MySentenceStore.update('u1', two.id,
              text: 'One', language: '영어'),
          isFalse);
      final texts = (await MySentenceStore.load('u1')).map((s) => s.text);
      expect(texts, containsAll(['One', 'Two']));
    });

    test('공유 중인 문장 id만 돌려준다(5차 331)', () async {
      await MySentenceStore.add('u1', language: '영어', text: 'Shared one');
      await MySentenceStore.add('u1', language: '영어', text: 'Private one');
      final shared = (await MySentenceStore.load('u1'))
          .firstWhere((s) => s.text == 'Shared one');
      await firestore
          .collection('sentences')
          .doc(shared.id)
          .update({'visibility': 'public'});

      expect(await MySentenceStore.publishedIds('u1'), {shared.id});
      // 남의 공개 문장은 들어오지 않는다.
      await MySentenceStore.add('u2', language: '영어', text: 'Other');
      final other = (await MySentenceStore.load('u2')).single;
      await firestore
          .collection('sentences')
          .doc(other.id)
          .update({'visibility': 'public'});
      expect(await MySentenceStore.publishedIds('u1'), {shared.id});
    });

    test('같은 언어의 같은 문장은 한 번만 들어가고 다른 계정은 서로 안 보인다', () async {
      await MySentenceStore.add('u1', language: '영어', text: 'See you');
      expect(
        await MySentenceStore.add('u1', language: '영어', text: ' See you '),
        isFalse,
      );
      expect(
        await MySentenceStore.add('u1', language: '일본어', text: 'See you'),
        isTrue,
      );
      expect(await MySentenceStore.add('u2', language: '영어', text: 'See you'),
          isTrue);
      expect(await MySentenceStore.load('u1'), hasLength(2));
      expect(await MySentenceStore.loadFor('u1', '영어'), hasLength(1));
      expect(await MySentenceStore.load('u2'), hasLength(1));
    });

    test('남의 공개 문장을 저장하면 원작자를 남기고 나만 보는 사본이 된다', () async {
      await firestore.collection('sentences').doc('my-원본').set({
        'ownerId': 'mina',
        'authorId': 'mina',
        'authorName': 'Mina',
        'language': '영어',
        'text': 'Could I get this to go?',
        'visibility': 'public',
        'likeCount': 3,
      });
      await MySentenceStore.add('u1',
          language: '영어',
          text: 'Could I get this to go?',
          author: 'Mina',
          authorId: 'mina',
          sourceSharedId: 'my-원본');

      final copy = (await MySentenceStore.load('u1')).single;
      expect(copy.id, isNot('my-원본'));
      expect(copy.author, 'Mina');
      expect(copy.authorId, 'mina');
      expect(copy.sourceSharedId, 'my-원본');
      final data =
          (await firestore.collection('sentences').doc(copy.id).get()).data()!;
      expect(data['ownerId'], 'u1');
      expect(data['visibility'], 'private');
      expect(data['likeCount'], 0);
      // 원본은 그대로다.
      expect(
          (await firestore.collection('sentences').doc('my-원본').get())
              .data()!['likeCount'],
          3);
    });

    test('지우면 문서가 사라지고, 추가와 삭제는 앵무새가 다시 읽도록 신호를 올린다', () async {
      final before = SentenceActivityStore.revision.value;
      await MySentenceStore.add('u1', language: '영어', text: 'Bye');
      final added = await MySentenceStore.findByText('u1', '영어', ' Bye ');
      expect(added, isNotNull);
      expect(await MySentenceStore.findByText('u1', '일본어', 'Bye'), isNull);
      await MySentenceStore.remove('u1', added!.id);
      expect(await MySentenceStore.load('u1'), isEmpty);
      expect((await firestore.collection('sentences').get()).docs, isEmpty);
      expect(SentenceActivityStore.revision.value, before + 2);
    });

    test('게스트는 서버를 쓰지 않고 이 기기에 저장한다', () async {
      await MySentenceStore.add('guest', language: '영어', text: 'Local only');
      expect((await firestore.collection('sentences').get()).docs, isEmpty);
      expect(await MySentenceStore.load('guest'), hasLength(1));
    });
  });

  // 다른 앱에서 붙여 넣은 글(손님 눈 목록 3 '러', 12-24). 줄바꿈이 든 채
  // 저장돼 목록에서 두 줄로 끊겨 보였고, 줄바꿈 하나 차이로 같은 문장이 따로
  // 들어갔다.
  group('붙여 넣은 글 다듬기', () {
    setUp(() {
      SharedPreferences.setMockInitialValues({});
      MySentenceStore.cloud = null;
    });

    test('줄바꿈·이어진 빈칸을 한 줄로 다듬어 넣는다', () async {
      await MySentenceStore.add('guest',
          language: '영어',
          text: 'Line one\n  line two\n',
          translation: '첫 줄\n둘째 줄',
          pronunciation: '라인\t원');

      final saved = (await MySentenceStore.load('guest')).single;
      expect(saved.text, 'Line one line two');
      expect(saved.translation, '첫 줄 둘째 줄');
      expect(saved.pronunciation, '라인 원');
    });

    test('줄바꿈만 다른 같은 문장은 또 넣지 않는다', () async {
      expect(
          await MySentenceStore.add('guest',
              language: '영어', text: 'Line one line two'),
          isTrue);
      expect(
          await MySentenceStore.add('guest',
              language: '영어', text: 'Line one\nline two'),
          isFalse);
    });

    test('고칠 때도 다듬는다', () async {
      await MySentenceStore.add('guest', language: '영어', text: 'Before');
      final id = (await MySentenceStore.load('guest')).single.id;

      await MySentenceStore.update('guest', id,
          text: 'After\nedit', language: '영어', translation: '고친\n뒤');

      final saved = (await MySentenceStore.load('guest')).single;
      expect(saved.text, 'After edit');
      expect(saved.translation, '고친 뒤');
    });

    test('한꺼번에 넣을 때도 다듬고, 다듬으면 같아지는 것은 한 번만 넣는다', () async {
      DefaultConversationSentence item(String text) =>
          DefaultConversationSentence(
            id: '',
            language: '영어',
            text: text,
            translation: '',
            pronunciation: '',
            topic: '내 문장',
          );

      final added = await MySentenceStore.addMany(
          'guest', [item('Same\nline'), item('Same line'), item('Other')]);

      expect(added, 2);
      expect([for (final s in await MySentenceStore.load('guest')) s.text],
          ['Same line', 'Other']);
    });
  });

  // 문장 가져오기는 한 문장마다 내 문장을 서버에서 모두 다시 읽어, 30개에
  // 18초가 걸렸다(12-26, 손님 눈 목록 37 '레2').
  group('파일을 나눠 넣기', () {
    DefaultConversationSentence item(String text, {String language = '영어'}) =>
        DefaultConversationSentence(
          id: '',
          language: language,
          text: text,
          translation: '',
          pronunciation: '',
          topic: '내 문장',
        );

    tearDown(() => MySentenceStore.cloud = null);

    test('내 문장은 처음 한 번만 읽고, 넣은 id를 차례대로 돌려준다', () async {
      final cloud = _CountsReads(FakeFirebaseFirestore());
      MySentenceStore.cloud = cloud;
      await cloud.add('u1', language: '영어', text: 'Here');
      cloud.reads = 0;
      final before = SentenceActivityStore.revision.value;

      final seen = await MySentenceStore.keysNow('u1');
      final first = await MySentenceStore.addPart('u1',
          [item('Here'), item('New\nline'), item('New line'), item(' ')], seen);
      final second = await MySentenceStore.addPart(
          'u1', [item('New line'), item('New line', language: '일본어')], seen);

      expect(cloud.reads, 1);
      expect(SentenceActivityStore.revision.value, before,
          reason: '다 넣고 부르는 쪽이 한 번 올린다');
      final saved = {
        for (final s in await MySentenceStore.load('u1')) s.id: s,
      };
      expect(saved, hasLength(3));
      expect(first, [null, isNotNull, null, null]);
      expect(saved[first[1]]!.text, 'New line');
      expect(second.first, isNull);
      expect(saved[second.last]!.language, '일본어');
    });

    test('서버가 거절한 묶음은 다시 넣을 수 있다', () async {
      final cloud = _CountsReads(FakeFirebaseFirestore())..refuse = true;
      MySentenceStore.cloud = cloud;
      final seen = await MySentenceStore.keysNow('u1');
      await expectLater(MySentenceStore.addPart('u1', [item('Again')], seen),
          throwsA(anything));
      cloud.refuse = false;
      expect(await MySentenceStore.addPart('u1', [item('Again')], seen),
          [isNotNull]);
    });

    test('로그인하지 않아도 넣은 id를 돌려주고, 그 id로 되돌린다', () async {
      final seen = await MySentenceStore.keysNow('guest');
      final ids = await MySentenceStore.addPart(
          'guest', [item('One'), item('One'), item('Two')], seen);
      expect(ids, [isNotNull, null, isNotNull]);
      await MySentenceStore.removeMany('guest', {...ids.nonNulls});
      expect(await MySentenceStore.load('guest'), isEmpty);
    });
  });
}

/// 내 문장을 서버에서 몇 번 읽었는지 센다.
class _CountsReads extends SentenceCloudStore {
  _CountsReads(FakeFirebaseFirestore firestore) : super(firestore: firestore);

  int reads = 0;
  bool refuse = false;

  @override
  Future<List<DefaultConversationSentence>> load(String ownerId) {
    reads++;
    return super.load(ownerId);
  }

  @override
  Future<Set<String>> textsIn(String ownerId, String language,
      {bool cached = false}) {
    reads++;
    return super.textsIn(ownerId, language, cached: cached);
  }

  @override
  Future<List<String>> putAll(
          String ownerId, List<DefaultConversationSentence> items,
          {Duration wait = cloudBulkWriteWait}) async =>
      refuse
          ? throw StateError('denied')
          : super.putAll(ownerId, items, wait: wait);
}
