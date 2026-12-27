// 와이파이는 붙었는데 인터넷이 안 되는 폰에서 단어를 저장·고칠 때(손님 눈 목록 23
// '타2', 12-25). 저장 단추가 6초 넘게 흐린 채 멈췄다 - 겹치는지 서버에 세 번 묻고
// 그때마다 답을 기다렸다. 이제 이 기기에 받아 둔 것으로 본다.
//
// 실행: flutter test test/core/content/word_offline_save_test.dart
import 'dart:async';

import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:parrokit/core/content/my_word_store.dart';
import 'package:parrokit/core/content/word_cloud_store.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// 서버에 물으면 답이 안 온다. 이 기기에 받아 둔 것은 읽힌다.
class _NoAnswer extends FirestoreWordCloud {
  _NoAnswer(FakeFirebaseFirestore firestore) : super(firestore: firestore);

  final waiting = <Completer<List<MyWord>>>[];

  @override
  Future<List<MyWord>> load(String ownerId) {
    final answer = Completer<List<MyWord>>();
    waiting.add(answer);
    return answer.future;
  }
}

void main() {
  late FirestoreWordCloud online;
  late _NoAnswer offline;

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    final firestore = FakeFirebaseFirestore();
    online = FirestoreWordCloud(firestore: firestore);
    offline = _NoAnswer(firestore);
    MyWordStore.cloud = online;
    await MyWordStore.add('me', language: '영어', word: 'subway', meaning: '지하철');
    await MyWordStore.add('me', language: '영어', word: 'bus', meaning: '버스');
    MyWordStore.cloud = offline;
  });

  tearDown(() async {
    MyWordStore.cloud = null;
    // 답해 두지 않으면 다음 테스트도 '답이 없다'고 본다.
    for (final answer in offline.waiting) {
      answer.complete([]);
    }
    await pumpEventQueue();
  });

  test('찾고 저장하는 데 오래 걸리지 않는다', () async {
    final clock = Stopwatch()..start();
    expect(await MyWordStore.findSame('me', language: '영어', word: 'train'),
        isNull);
    expect(
        await MyWordStore.add('me',
            language: '영어', word: 'train', meaning: '기차'),
        WordAddResult.added);
    expect(clock.elapsed, lessThan(const Duration(seconds: 3)));
    expect((await online.load('me')).map((w) => w.word), contains('train'));
  });

  test('이 기기에 있는 같은 단어는 여전히 알아본다', () async {
    final same =
        await MyWordStore.findSame('me', language: '영어', word: 'Subway');
    expect(same?.meaning, '지하철');
    expect(await MyWordStore.add('me', language: '영어', word: 'subway'),
        WordAddResult.duplicate);
    expect(
        (await MyWordStore.findRelatedWords('me',
                language: '영어', word: 'buses'))
            .map((w) => w.word),
        ['bus']);
  });

  test('고치기도 저장되고, 이미 있는 낱말로는 못 고친다', () async {
    final bus =
        (await online.load('me')).firstWhere((word) => word.word == 'bus');
    Future<WordEditResult> edit(String word) => MyWordStore.saveEdits(
          'me',
          bus.id,
          word: word,
          language: '영어',
          meaning: '버스요',
          pronunciation: '버스',
          synonyms: const ['coach'],
          examples: const [WordExample(text: 'Take the bus.')],
        );
    expect(await edit('subway'), WordEditResult.duplicate);
    expect(await edit('buses'), WordEditResult.saved);
    final saved =
        (await online.load('me')).firstWhere((word) => word.id == bus.id);
    expect((saved.word, saved.meaning, saved.pronunciation),
        ('buses', '버스요', '버스'));
    expect(saved.synonyms, ['coach']);
    expect(saved.example, 'Take the bus.');
  });
}
