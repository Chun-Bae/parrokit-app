// 단어 서버 저장소: 칸 하나씩 고치기·지우기(정리 잡 반복 277).
//
// `FirestoreWordCloud`의 읽기·더하기는 `word_cloud_store_test`가 묶었다. 칸 하나씩 고치는 일곱 가지는
// 돌지 않았다. 틀리면 뜻을 고쳤는데 낱말이 바뀌거나, 고친 것이 다시 열면 사라진다.
//
// - 언어·낱말·뜻·발음·유의어·예문을 고치면 **그 칸만** 바뀐다 / 지우기는 문서를 지운다
// - 예문을 모두 지우면 예전 칸(`example`·`exampleTranslation`)도 비고, 다시 읽어도 없다. 예전 칸만
//   남은 문서(고치기 전에 지운 단어)도 되살아나지 않는다
//
// 실행: flutter test test/core/content/word_cloud_store_setters_test.dart
import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:parrokit/core/content/my_word_store.dart';
import 'package:parrokit/core/content/word_cloud_store.dart';

void main() {
  late FakeFirebaseFirestore fs;
  late FirestoreWordCloud cloud;
  late String id;

  setUp(() async {
    fs = FakeFirebaseFirestore();
    cloud = FirestoreWordCloud(firestore: fs);
    await cloud.add(
        'u1',
        MyWord(
          id: '',
          language: '영어',
          word: 'apple',
          meaning: '사과',
          pronunciation: '애플',
          synonyms: const ['fruit'],
          examples: const [
            WordExample(text: 'I like apples.', translation: '사과가 좋다.'),
          ],
          topic: '내 단어',
          addedAt: DateTime(2026, 12, 1),
        ));
    id = (await fs.collection('words').get()).docs.single.id;
  });

  Future<Map<String, dynamic>> doc() async =>
      (await fs.collection('words').doc(id).get()).data()!;
  Future<MyWord> loaded() async => (await cloud.load('u1')).single;

  test('칸 하나씩 고치면 그 칸만 바뀐다', () async {
    final before = await doc();
    await cloud.setLanguage(id, '일본어');
    await cloud.setWord(id, 'apples');
    await cloud.setMeaning(id, '사과들');
    await cloud.setPronunciation(id, '애플즈');
    await cloud.setSynonyms(id, const ['fruit', 'pome']);
    final after = await doc();
    expect(after['language'], '일본어');
    expect(after['word'], 'apples');
    expect(after['meaning'], '사과들');
    expect(after['pronunciation'], '애플즈');
    expect(after['synonyms'], ['fruit', 'pome']);
    for (final key in ['examples', 'example', 'topic', 'createdAt']) {
      expect(after[key], before[key], reason: '$key는 그대로');
    }
    final w = await loaded();
    expect([w.language, w.word, w.meaning, w.pronunciation],
        ['일본어', 'apples', '사과들', '애플즈']);
  });

  test('예문을 바꾸면 목록이 통째로 바뀐다', () async {
    await cloud.setExamples(id, const [
      WordExample(text: 'An apple a day.', translation: '하루 한 사과.'),
      WordExample(text: 'Apples are red.'),
    ]);
    expect((await loaded()).examples.map((e) => e.text),
        ['An apple a day.', 'Apples are red.']);
  });

  test('예문을 모두 지우면 다시 읽어도 되살아나지 않는다', () async {
    await cloud.setExamples(id, const []);
    final data = await doc();
    expect(data['examples'], isEmpty);
    expect(data['example'], '', reason: '예전 칸도 비운다');
    expect(data['exampleTranslation'], '');
    expect((await loaded()).examples, isEmpty);
  });

  test('예전 칸만 남은 단어도 지운 예문이 되살아나지 않는다', () async {
    await fs.collection('words').doc(id).update({'examples': <Object>[]});
    expect((await doc())['example'], 'I like apples.');
    expect((await loaded()).examples, isEmpty);
  });

  test('지우기는 문서를 지운다', () async {
    await cloud.remove(id);
    expect(await cloud.load('u1'), isEmpty);
  });

  test('없는 단어를 고치면 던진다(MyWordStore가 실패로 받는다)', () async {
    await expectLater(cloud.setMeaning('none', 'x'), throwsA(anything));
  });
}
