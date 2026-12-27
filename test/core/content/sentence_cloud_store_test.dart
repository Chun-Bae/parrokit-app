// 로그인한 사람의 '내 문장'을 서버에 두는 곳(5차 359).
//
// 내 문장과 공개 문장은 같은 문서이고 visibility로만 갈린다. 그 규칙이 조용히
// 어긋나면 남의 문장이 보이거나 공개가 풀릴 수 있어 테스트로 묶어 둔다.

import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:parrokit/core/content/cloud_owner_field.dart';
import 'package:parrokit/core/content/default_conversation_sentences.dart';
import 'package:parrokit/core/content/my_sentence_store.dart';
import 'package:parrokit/core/content/sentence_cloud_store.dart';

/// 와이파이는 붙었는데 인터넷이 안 되는 폰: 서버에 물으면 답이 안 온다.
class _NoAnswer extends SentenceCloudStore {
  _NoAnswer(FakeFirebaseFirestore firestore) : super(firestore: firestore) {
    addTearDown(() {
      for (final wait in _waiting) {
        wait();
      }
    });
  }

  /// 물은 것들. 끝에 답해 두지 않으면 다음 테스트도 '답이 없다'고 본다.
  final _waiting = <void Function()>[];

  Future<T> _hang<T>(T late) {
    final answer = Completer<T>();
    _waiting.add(() => answer.complete(late));
    return answer.future;
  }

  @override
  Future<Set<String>> textsIn(String ownerId, String language,
          {bool cached = false}) =>
      cached ? super.textsIn(ownerId, language, cached: true) : _hang({});

  @override
  Future<List<DefaultConversationSentence>> load(String ownerId) => _hang([]);
}

void main() {
  late FakeFirebaseFirestore firestore;
  late SentenceCloudStore store;

  setUp(() {
    firestore = FakeFirebaseFirestore();
    store = SentenceCloudStore(firestore: firestore);
  });

  Future<Map<String, dynamic>> docOf(String id) async =>
      (await firestore.collection('sentences').doc(id).get()).data()!;

  Future<String> firstId(String ownerId) async =>
      (await store.load(ownerId)).first.id;

  // 고치기 창을 연 채로 다른 기기에서 같은 문장을 고치거나 지운 사람(손님 눈 목록
  // 40 '아3'). 네 칸을 늘 다 적어서, 발음만 고쳐도 옛 뜻으로 되돌아갔다.
  group('다른 기기에서도 고친 문장', () {
    late DefaultConversationSentence opened;

    setUp(() async {
      MySentenceStore.cloud = store;
      addTearDown(() => MySentenceStore.cloud = null);
      await store.add('me',
          language: '영어',
          text: 'Hello',
          translation: '안녕',
          pronunciation: '헬로');
      opened = (await store.load('me')).single;
    });

    Future<bool> save(
            {String? text, String? pronunciation, String? translation}) =>
        MySentenceStore.update('me', opened.id,
            from: opened,
            text: text ?? opened.text,
            language: opened.language,
            pronunciation: pronunciation ?? opened.pronunciation,
            translation: translation ?? opened.translation);

    test('여기서 바꾼 칸만 바뀐다', () async {
      await store.update(opened.id, translation: '안녕하세요', language: '일본어');
      expect(await save(pronunciation: '헐로'), isTrue);
      final got = (await store.load('me')).single;
      expect(got.pronunciation, '헐로');
      expect(got.translation, '안녕하세요');
      expect(got.language, '일본어');
    });

    test('같은 칸이면 나중에 저장한 것이 남는다', () async {
      await store.update(opened.id, translation: '안녕하세요');
      expect(await save(translation: '반가워'), isTrue);
      expect((await store.load('me')).single.translation, '반가워');
    });

    test('다른 기기에서 지웠으면 못 고치고 되살아나지 않는다', () async {
      await store.remove(opened.id);
      expect(await save(text: 'Hi'), isFalse);
      expect(await store.load('me'), isEmpty);
    });
  });

  test('추가한 문장은 내 것이고 비공개로 시작한다', () async {
    expect(
        await store.add('me',
            language: '영어', text: 'Hello there!', translation: '안녕하세요!'),
        isTrue);

    final saved = (await store.load('me')).single;
    expect(saved.text, 'Hello there!');
    expect(saved.id.startsWith('my-'), isTrue, reason: '앱이 내 문장인지 id로 안다');

    final raw = await docOf(saved.id);
    expect(raw['visibility'], SentenceCloudStore.private);
    expect(raw['ownerId'], 'me');
    expect(raw['authorId'], 'me', reason: '내가 만든 문장은 원작자도 나다');
  });

  test('같은 언어에 같은 문장은 또 넣지 않는다. 다른 언어면 넣는다', () async {
    await store.add('me', language: '영어', text: 'Hello there!');

    expect(await store.add('me', language: '영어', text: '  Hello there!  '),
        isFalse);
    expect(
        await store.add('me', language: '일본어', text: 'Hello there!'), isTrue);
    expect((await store.load('me')).length, 2);
  });

  // 손님 눈 목록 23 '카2'(12-25): 앱이 꺼진 채 글을 공유해 바로 추가하면 서버 답을
  // 기다리느라 7초 넘게 아무 말이 없었다.
  group('서버가 답하지 않을 때', () {
    test('조금만 기다리고 넣는다. 이 기기에 있는 같은 문장은 여전히 막는다', () async {
      final offline = _NoAnswer(firestore);
      final clock = Stopwatch()..start();
      expect(await offline.add('me', language: '영어', text: 'On the subway'),
          isTrue);
      expect(clock.elapsed, lessThan(const Duration(seconds: 3)));
      expect((await store.load('me')).single.text, 'On the subway');

      expect(await offline.add('me', language: '영어', text: 'On the subway'),
          isFalse);
    });

    test('고치기도 이 기기에 받아 둔 것으로 보고 고친다', () async {
      await store.add('me', language: '영어', text: 'On the subway');
      await store.add('me', language: '영어', text: 'On the bus');
      final id = await firstId('me');
      MySentenceStore.cloud = _NoAnswer(firestore);
      addTearDown(() => MySentenceStore.cloud = null);

      Future<bool> edit(String text) =>
          MySentenceStore.update('me', id, text: text, language: '영어');
      expect(await edit('On the bus'), isFalse, reason: '같은 문장이 이미 있다');
      expect(await edit('On the train'), isTrue);
      expect((await store.load('me')).map((s) => s.text),
          containsAll(['On the train', 'On the bus']));
    });
  });

  // 파일·백업 불러오기(손님 눈 목록 3 '더', 12-24). 하나씩 넣으면 그때마다 가진
  // 문장을 모두 다시 읽는다.
  group('한꺼번에 넣기', () {
    DefaultConversationSentence item(String text, {String language = '영어'}) =>
        DefaultConversationSentence(
          id: '',
          language: language,
          text: text,
          translation: '뜻',
          pronunciation: '',
          topic: '일상',
        );

    test('이미 있는 것과 파일 안에서 겹치는 것은 건너뛰고 넣은 수를 돌려준다', () async {
      await store.add('me', language: '영어', text: 'Already here');

      final added = await store.addMany('me', [
        item('Already here'),
        item('New one'),
        item('  New one  '),
        item('New one', language: '일본어'),
        item('   '),
      ]);

      expect(added, 2);
      expect((await store.load('me')).length, 3);
    });

    test('하나씩 넣은 것과 같은 문서를 만든다', () async {
      await store.addMany('me', [item('Bulk hello')]);

      final saved = (await store.load('me')).single;
      expect(saved.id.startsWith('my-'), isTrue);
      expect(saved.translation, '뜻');
      expect(saved.topic, '일상');
      final raw = await docOf(saved.id);
      expect(raw['visibility'], SentenceCloudStore.private);
      expect(raw['ownerId'], 'me');
      expect(raw['authorId'], 'me');
      expect(raw['likeCount'], 0);
      expect(raw['createdAt'], isNotNull);
    });

    test('남의 문장은 건드리지 않고, 남이 가진 문장과 겹쳐도 넣는다', () async {
      await store.add('other', language: '영어', text: 'Shared text');

      expect(await store.addMany('me', [item('Shared text')]), 1);
      expect((await store.load('other')).length, 1);
    });

    // 하나씩 따로 보내면 안드로이드가 여러 개를 동시에 보내 차례가 섞였다
    // (12-24 에뮬레이터에서 단어 500개가 섞여 들어감).
    test('파일에 적힌 차례가 그대로 남고, 한 묶음보다 많아도 다 넣는다', () async {
      final texts = [for (var i = 0; i < 450; i++) 'Line number $i'];

      expect(await store.addMany('me', [for (final t in texts) item(t)]), 450);

      expect([for (final s in await store.load('me')) s.text], texts);
    });

    test('넣을 것이 없으면 0', () async {
      expect(await store.addMany('me', const []), 0);
    });
  });

  test('빈 문장은 넣지 않는다', () async {
    expect(await store.add('me', language: '영어', text: '   '), isFalse);
    expect(await store.load('me'), isEmpty);
  });

  test('남의 문장을 저장한 사본은 원작자를 지킨다', () async {
    await store.add('me',
        language: '영어',
        text: 'Where were we?',
        author: '봄배',
        authorId: 'mina',
        sourceSharedId: 'shared-1');

    final raw = await docOf(await firstId('me'));
    expect(raw['ownerId'], 'me');
    expect(raw['authorId'], 'mina');
    expect(raw['authorName'], '봄배');
    expect(raw['sourceSharedId'], 'shared-1');
  });

  test('다른 사람 문장은 내 목록에 오지 않는다', () async {
    await store.add('me', language: '영어', text: '내 것');
    await store.add('other', language: '영어', text: '남의 것');

    expect((await store.load('me')).map((s) => s.text), ['내 것']);
  });

  // 칸이 빠진 옛 문서(정리 잡 반복 845). 위 테스트들은 늘 `add`로 넣어 모든 칸이
  // 차 있어서, 빈 칸의 `?? ''`을 `?? 'x'`로 바꿔도 통과했다 - 그러면 옛 문장마다
  // 뜻·발음·원작자 칸에 엉뚱한 글이 붙고, 'x'라는 문장은 중복이라며 안 들어간다.
  test('칸이 빠진 옛 문서는 빈 글로 읽고, 글 없는 문서를 같은 문장으로 보지 않는다', () async {
    await firestore.collection('sentences').doc('my-old').set({
      ownerIdField: 'me',
      SentenceCloudStore.languageField: '영어',
    });
    await firestore.collection('sentences').doc('my-bare').set({
      ownerIdField: 'me',
    });

    final loaded = {for (final s in await store.load('me')) s.id: s};
    final old = loaded['my-old']!;
    expect(old.language, '영어');
    expect(old.text, '');
    expect(old.translation, '');
    expect(old.pronunciation, '');
    expect(old.topic, '내 문장');
    expect(old.author, '');
    expect(old.authorId, '');
    expect(old.sourceSharedId, '');
    expect(loaded['my-bare']!.language, '');

    // 글 칸이 없는 옛 문서가 있어도 'x'는 새 문장이다.
    expect(await store.add('me', language: '영어', text: 'x'), isTrue);
  });

  test('고치면 글만 바뀌고 공개 여부·좋아요는 그대로다', () async {
    await store.add('me', language: '영어', text: 'Helo', translation: '안녕');
    final id = await firstId('me');
    await firestore.collection('sentences').doc(id).update({
      'visibility': SentenceCloudStore.public,
      'likeCount': 7,
    });

    await store.update(id,
        text: 'Hello',
        language: '영어',
        pronunciation: '헬로',
        translation: '안녕하세요');

    final raw = await docOf(id);
    expect(raw['text'], 'Hello');
    expect(raw['pronunciation'], '헬로');
    expect(raw['translation'], '안녕하세요');
    // 언어도 같이 올린다(6차 반복 71). 규칙은 공개 여부·좋아요·주인만
    // 묶어 두므로 language는 고칠 수 있다.
    expect(raw['language'], '영어');
    expect(raw['visibility'], SentenceCloudStore.public, reason: '공개는 그대로');
    expect(raw['likeCount'], 7);
  });

  test('공개 중인 내 문장 id만 돌려준다', () async {
    await store.add('me', language: '영어', text: '공개할 것');
    await store.add('me', language: '영어', text: '비공개');
    await store.add('other', language: '영어', text: '남의 공개 문장');

    final mine = await store.load('me');
    final openId = mine.firstWhere((s) => s.text == '공개할 것').id;
    await firestore
        .collection('sentences')
        .doc(openId)
        .update({'visibility': SentenceCloudStore.public});
    final othersId = (await store.load('other')).single.id;
    await firestore
        .collection('sentences')
        .doc(othersId)
        .update({'visibility': SentenceCloudStore.public});

    expect(await store.publishedIds('me'), {openId});
  });

  test('지우면 목록에서 사라진다', () async {
    await store.add('me', language: '영어', text: 'Bye');
    await store.remove(await firstId('me'));
    expect(await store.load('me'), isEmpty);
  });

  // 내 문장 목록은 오래된 순이다. 정렬을 거꾸로 뒤집어도 전체 테스트 5080개가
  // 다 통과했다(정리 잡 반복 560). 서버가 돌려주는 차례는 정해져 있지 않아서,
  // 앱이 정렬하지 않으면 내 문장 차례가 열 때마다 바뀔 수 있다.
  test('오래된 순으로 돌려주고 서버 시각이 아직 없는 것은 맨 뒤', () async {
    Future<void> seed(String id, DateTime? at) =>
        firestore.collection('sentences').doc(id).set({
          'ownerId': 'me',
          'language': '영어',
          'text': id,
          if (at != null) 'createdAt': Timestamp.fromDate(at),
        });
    await seed('my-b', DateTime(2026, 12, 2));
    await seed('my-pending', null); // 방금 만들어 서버 시각이 아직 없다
    await seed('my-a', DateTime(2026, 12, 1));
    await seed('my-c', DateTime(2026, 12, 3));

    expect((await store.load('me')).map((s) => s.id),
        ['my-a', 'my-b', 'my-c', 'my-pending']);
  });

  // 서버에 적는 글은 앞뒤 공백을 뗀다. 그 `trim` 일곱 곳을 하나씩 빼도
  // 이 저장소를 부르는 테스트 여덟 파일이 다 통과했다(정리 잡 반복 570).
  // 빠지면 공백 붙은 글이 서버에 남아 둘러보기·같은 문장 찾기가 어긋난다.
  group('적는 글은 앞뒤 공백을 뗀다', () {
    test('넣을 때: 문장·뜻·발음·원작자 이름', () async {
      expect(
          await store.add('me',
              language: '영어',
              text: '  Hello  ',
              translation: ' 안녕 ',
              pronunciation: ' 헬로 ',
              author: ' 앵무 '),
          isTrue);
      final raw = await docOf(await firstId('me'));
      expect([raw['text'], raw['translation'], raw['pronunciation']],
          ['Hello', '안녕', '헬로']);
      expect(raw['authorName'], '앵무');
    });

    test('고칠 때: 문장·뜻·발음', () async {
      await store.add('me', language: '영어', text: 'Hi');
      final id = await firstId('me');
      await store.update(id,
          text: ' Hey ',
          language: '영어',
          pronunciation: ' 헤이 ',
          translation: ' 이봐 ');
      final raw = await docOf(id);
      expect([raw['text'], raw['translation'], raw['pronunciation']],
          ['Hey', '이봐', '헤이']);
    });

    test('같은 문장 찾기는 서버에 공백 붙은 옛 글도 같다고 본다', () async {
      await firestore.collection('sentences').doc('my-old').set({
        'ownerId': 'me',
        'language': '영어',
        'text': ' Hello ',
      });
      expect(await store.add('me', language: '영어', text: 'Hello'), isFalse);
    });
  });
}
