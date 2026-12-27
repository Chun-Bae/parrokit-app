import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:parrokit/core/content/my_word_store.dart';
import 'package:parrokit/core/content/word_cloud_store.dart';

MyWord _word(String word,
        {String language = 'en',
        String meaning = '',
        String example = '',
        String sourceSentenceId = '',
        String topic = '내 단어'}) =>
    MyWord(
      id: 'local-$word',
      language: language,
      word: word,
      meaning: meaning,
      example: example,
      sourceSentenceId: sourceSentenceId,
      topic: topic,
    );

void main() {
  late FakeFirebaseFirestore firestore;
  late FirestoreWordCloud cloud;

  setUp(() {
    firestore = FakeFirebaseFirestore();
    cloud = FirestoreWordCloud(firestore: firestore);
  });

  test('저장한 단어를 같은 주인으로 다시 읽는다', () async {
    final added = await cloud.add(
        'u1',
        _word('figure out',
            meaning: '알아내다',
            example: 'I will figure it out.',
            sourceSentenceId: 's1',
            topic: '일상'));
    expect(added, isTrue);

    final words = await cloud.load('u1');
    expect(words, hasLength(1));
    final w = words.single;
    expect(w.word, 'figure out');
    expect(w.language, 'en');
    expect(w.meaning, '알아내다');
    expect(w.example, 'I will figure it out.');
    expect(w.sourceSentenceId, 's1');
    expect(w.topic, '일상');
    // id는 Firestore 문서 id다(지울 때 이 id를 쓴다).
    expect(w.id, isNot('local-figure out'));
    expect(w.addedAt, isNotNull);
  });

  test('같은 언어에 대소문자·공백만 다른 단어는 다시 넣지 않는다', () async {
    expect(await cloud.add('u1', _word('Hello')), isTrue);
    expect(await cloud.add('u1', _word(' hello ')), isFalse);
    expect(await cloud.load('u1'), hasLength(1));
  });

  test('언어가 다르거나 주인이 다르면 같은 단어도 넣는다', () async {
    expect(await cloud.add('u1', _word('pan', language: 'en')), isTrue);
    expect(await cloud.add('u1', _word('pan', language: 'es')), isTrue);
    expect(await cloud.add('u2', _word('pan', language: 'en')), isTrue);
    expect(await cloud.load('u1'), hasLength(2));
    expect(await cloud.load('u2'), hasLength(1));
  });

  test('다른 사람의 단어는 읽지 않는다', () async {
    await cloud.add('u2', _word('secret'));
    expect(await cloud.load('u1'), isEmpty);
  });

  test('지우면 다시 읽을 때 없다', () async {
    await cloud.add('u1', _word('keep'));
    await cloud.add('u1', _word('drop'));
    final drop = (await cloud.load('u1')).firstWhere((w) => w.word == 'drop');
    await cloud.remove(drop.id);
    final left = await cloud.load('u1');
    expect(left.map((w) => w.word), ['keep']);
  });

  test('저장한 문서는 firestore.rules validWord가 검사하는 필드와 createdAt을 갖는다', () async {
    await cloud.add('u1', _word('word', meaning: '뜻'));
    final docs =
        (await firestore.collection(FirestoreWordCloud.collection).get()).docs;
    expect(docs, hasLength(1));
    expect(
      docs.single.data().keys.toSet(),
      {
        'ownerId',
        'language',
        'word',
        'meaning',
        // validWord는 처음부터 이 칸을 받았는데 올리지 않았다. 이 시험이
        // **빠진 그대로를 적어 두고 있어서** 못 잡았다(6차 반복 70).
        'pronunciation',
        'example',
        'exampleTranslation',
        'sourceSentenceId',
        'examples',
        'synonyms',
        'topic',
        'createdAt',
      },
    );
    expect(docs.single.data()['ownerId'], 'u1');
  });

  test('예전 문서에 빠진 필드가 있어도 기본값으로 읽는다', () async {
    await firestore
        .collection(FirestoreWordCloud.collection)
        .add({'ownerId': 'u1', 'word': 'old'});
    final w = (await cloud.load('u1')).single;
    expect(w.word, 'old');
    expect(w.language, '');
    expect(w.meaning, '');
    expect(w.topic, '내 단어');
    expect(w.addedAt, isNotNull);
  });

  // 위 테스트는 단어 칸이 있고 예문 칸이 하나도 없는 문서만 봤다(정리 잡 반복 849).
  // 그래서 단어·옛 예문 칸의 `?? ''`을 `?? 'x'`로 바꿔도 통과했다 - 그러면 단어 없는
  // 옛 문서가 'x'로 읽히고, 예문 없는 단어에 'x' 예문이 생기고, 'x'라는 단어는
  // 중복이라며 안 들어간다.
  test('단어·옛 예문 칸이 빠진 문서는 빈 글로 읽고 예문을 지어내지 않는다', () async {
    final words = firestore.collection(FirestoreWordCloud.collection);
    await words.doc('bare').set({'ownerId': 'u1', 'language': 'en'});
    await words.doc('legacy').set({
      'ownerId': 'u1',
      'language': 'en',
      'word': 'old',
      'example': 'An old example',
    });

    final loaded = {for (final w in await cloud.load('u1')) w.id: w};
    expect(loaded['bare']!.word, '');
    expect(loaded['bare']!.pronunciation, '');
    expect(loaded['bare']!.examples, isEmpty);
    final legacy = loaded['legacy']!.examples.single;
    expect(legacy.text, 'An old example');
    expect(legacy.translation, '');
    expect(legacy.sourceSentenceId, '');

    // 단어 칸이 없는 옛 문서가 있어도 'x'는 새 단어다.
    expect(await cloud.add('u1', _word('x')), isTrue);
  });

  // 서버에 공백 붙은 채 남은 옛 단어도 같은 단어로 본다(정리 잡 반복 578).
  // 빼도 다 통과했다. 빠지면 같은 단어가 서버에 둘 생긴다.
  test('서버에 공백 붙은 옛 단어가 있으면 또 넣지 않는다', () async {
    await firestore.collection('words').doc('old').set({
      'ownerId': 'u1',
      'language': 'en',
      'word': ' Apple ',
    });
    expect(await cloud.add('u1', _word('apple')), isFalse);
    expect((await firestore.collection('words').get()).docs, hasLength(1));
  });

  // 대소문자도 같은 단어로 본다(정리 잡 반복 581). 넣는 쪽 `.toLowerCase()`를
  // 빼도 다 통과했다 - 서버 쪽 글만 소문자로 바꾸면 'Apple'을 넣을 때
  // 'apple'과 다르게 보여 같은 단어가 서버에 둘 생긴다.
  test('대문자로 넣어도 서버의 소문자 단어와 같다고 본다', () async {
    expect(await cloud.add('u1', _word('apple')), isTrue);
    expect(await cloud.add('u1', _word('Apple')), isFalse);
    expect(await cloud.add('u1', _word('APPLE')), isFalse);
    expect((await firestore.collection('words').get()).docs, hasLength(1));
  });

  test('한꺼번에 올려도 넣은 때가 그대로 남는다(차례가 안 섞인다)', () async {
    final firestore = FakeFirebaseFirestore();
    final cloud = FirestoreWordCloud(firestore: firestore);
    final base = DateTime(2026, 12, 24, 2);

    await cloud.addAll('me', [
      for (var i = 0; i < 450; i++)
        MyWord(
          id: 'w$i',
          language: '영어',
          word: 'word$i',
          addedAt: base.add(Duration(microseconds: i)),
        ),
    ]);

    final words = await cloud.load('me')
      ..sort((a, b) => a.addedAt!.compareTo(b.addedAt!));
    expect([for (final w in words) w.word],
        [for (var i = 0; i < 450; i++) 'word$i']);
  });

  // 파일·백업 불러오기가 쓴다(손님 눈 목록 3 '더', 12-24).
  test('한꺼번에 올리면 하나씩 올린 것과 같은 문서가 생기고 거절된 것은 없다', () async {
    final firestore = FakeFirebaseFirestore();
    final cloud = FirestoreWordCloud(firestore: firestore);

    final rejected = await cloud.addAll('me', [
      MyWord(id: 'a', language: '영어', word: 'first', meaning: '첫째'),
      MyWord(id: 'b', language: '영어', word: 'second', pronunciation: '세컨드'),
    ]);

    expect(rejected, isEmpty);
    final words = await cloud.load('me');
    expect({for (final w in words) w.word}, {'first', 'second'});
    expect(words.firstWhere((w) => w.word == 'first').meaning, '첫째');
    expect(words.firstWhere((w) => w.word == 'second').pronunciation, '세컨드');
    final raw = (await firestore.collection('words').get()).docs.first.data();
    expect(raw['ownerId'], 'me');
    expect(raw['createdAt'], isNotNull);
  });
}
