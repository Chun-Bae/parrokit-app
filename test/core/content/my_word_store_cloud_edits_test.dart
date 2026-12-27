// 내 단어: 서버에 있는 단어 고치기의 성공·실패(정리 잡 반복 261).
//
// `my_word_store.dart`의 서버 갈래 — 한 번에 고치기(`saveEdits`)가 서버에 칸을 차례로
// 쓰는 길, 뜻·발음·유의어 하나씩 고치기의 실패, 서버 지우기 실패 — 가 돌지 않았다.
// 틀리면 고쳤는데 안 고쳐졌다고 하거나, 실패했는데 고쳤다고 해서 고친 것이 사라진다.
//
// - 한 번에 고치기: 아는 언어면 언어부터 낱말·뜻·발음·유의어·예문 차례로 쓴다. 모르는
//   언어면 언어는 안 쓴다. 넘어지면 실패, 목록 알림도 안 올린다
// - 하나씩 고치기: 서버 단어면 서버에 쓰고 true, 넘어지면 false
// - 지우기: 서버가 넘어져도 던지지 않는다(다음에 다시 지울 수 있다). 기기에 있던 것은
//   서버를 부르지 않는다
//
// 실행: flutter test test/core/content/my_word_store_cloud_edits_test.dart
import 'package:firebase_core/firebase_core.dart' show FirebaseException;
import 'package:flutter_test/flutter_test.dart';
import 'package:parrokit/core/content/my_word_store.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// 부른 것을 적는 서버. [failOn]에 든 이름이면 넘어진다.
class _Cloud implements WordCloud {
  final calls = <String>[];
  final failOn = <String>{};
  List<MyWord> words = [];

  bool gone = false;

  Future<void> _do(String name) async {
    calls.add(name);
    if (gone) {
      throw FirebaseException(plugin: 'cloud_firestore', code: 'not-found');
    }
    if (failOn.contains(name.split(' ').first)) {
      throw Exception('permission-denied');
    }
  }

  @override
  Future<List<MyWord>> load(String ownerId) async => words;
  @override
  Future<bool> add(String ownerId, MyWord word,
      {bool allowDuplicate = false}) async {
    await _do('add ${word.word}');
    return true;
  }

  @override
  Future<void> setLanguage(String id, String language) =>
      _do('language $language');
  @override
  Future<void> setWord(String id, String word) => _do('word $word');
  @override
  Future<void> setMeaning(String id, String meaning) => _do('meaning $meaning');
  @override
  Future<void> setPronunciation(String id, String pronunciation) =>
      _do('pronunciation $pronunciation');
  @override
  Future<void> setSynonyms(String id, List<String> synonyms) =>
      _do('synonyms ${synonyms.join(',')}');
  @override
  Future<void> setExamples(String id, List<WordExample> examples) =>
      _do('examples ${examples.length}');
  @override
  Future<void> remove(String id) => _do('remove $id');
}

const _uid = 'u1';
const _id = 'word-1';

MyWord _word() => MyWord(
      id: _id,
      language: '영어',
      word: 'apple',
      meaning: '사과',
      examples: const [],
      topic: '내 단어',
      addedAt: DateTime(2026, 12, 1),
    );

void main() {
  late _Cloud cloud;

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    cloud = _Cloud()..words = [_word()];
    MyWordStore.cloud = cloud;
  });

  tearDown(() => MyWordStore.cloud = null);

  Future<WordEditResult> edit({String language = '일본어'}) =>
      MyWordStore.saveEdits(_uid, _id,
          word: ' apples ',
          language: language,
          meaning: '사과들',
          pronunciation: '애플즈',
          synonyms: const ['fruit'],
          examples: const [WordExample(text: 'I like apples.')]);

  group('한 번에 고치기', () {
    test('아는 언어면 언어부터 예문까지 차례로 쓴다', () async {
      final before = MyWordStore.revision.value;
      expect(await edit(), WordEditResult.saved);
      expect(cloud.calls, [
        'language 일본어',
        'word apples',
        'meaning 사과들',
        'pronunciation 애플즈',
        'synonyms fruit',
        'examples 1',
      ]);
      expect(MyWordStore.revision.value, before + 1);
    });

    test('모르는 언어면 언어는 쓰지 않는다', () async {
      await edit(language: '클링온어');
      expect(cloud.calls.first, 'word apples');
      expect(cloud.calls, isNot(contains(startsWith('language'))));
    });

    test('중간에 넘어지면 실패, 목록 알림도 안 올린다', () async {
      cloud.failOn.add('meaning');
      final before = MyWordStore.revision.value;
      expect(await edit(), WordEditResult.failed);
      expect(cloud.calls.last, 'meaning 사과들', reason: '넘어진 뒤로는 안 쓴다');
      expect(MyWordStore.revision.value, before);
    });

    // 고치기 창을 연 채로 다른 기기에서 뜻을 고친 사람(손님 눈 목록 40 '아3').
    // 여섯 칸을 늘 다 적어서, 예문만 고쳐도 옛 뜻으로 되돌아갔다.
    test('창을 열 때 보던 단어를 주면 바뀐 칸만 쓴다', () async {
      final opened = MyWord(
        id: _id,
        language: '영어',
        word: 'apple',
        meaning: '사과',
        pronunciation: '애플',
        synonyms: const ['fruit'],
        examples: const [WordExample(text: 'An apple.', translation: '사과.')],
      );
      Future<WordEditResult> save({
        String meaning = '사과',
        List<WordExample> examples = const [
          WordExample(text: 'An apple.', translation: '사과.')
        ],
      }) =>
          MyWordStore.saveEdits(_uid, _id,
              from: opened,
              word: 'apple',
              language: '영어',
              meaning: meaning,
              pronunciation: '애플',
              synonyms: const ['fruit'],
              examples: examples);

      expect(await save(), WordEditResult.saved);
      expect(cloud.calls, isEmpty);
      await save(meaning: '능금');
      expect(cloud.calls, ['meaning 능금']);
      cloud.calls.clear();
      await save(examples: const [
        WordExample(text: 'An apple.', translation: '사과 하나.')
      ]);
      expect(cloud.calls, ['examples 1'], reason: '예문의 뜻만 고친 것도 고친 것이다');
    });

    test('다른 기기에서 지운 단어면 지웠다고 한다', () async {
      cloud.gone = true;
      expect(await edit(), WordEditResult.gone);
      expect(wordEditFailedText(WordEditResult.gone), '이미 지운 단어예요.');
      expect(wordEditFailedText(WordEditResult.duplicate), '이미 저장한 단어예요.');
      expect(wordEditFailedText(WordEditResult.failed), contains('다시 시도'));
    });

    test('낱말을 비우면 아무것도 안 쓰고 실패', () async {
      final result = await MyWordStore.saveEdits(_uid, _id,
          word: '  ',
          language: '영어',
          meaning: '',
          pronunciation: '',
          synonyms: const [],
          examples: const []);
      expect(result, WordEditResult.failed);
      expect(cloud.calls, isEmpty);
    });
  });

  group('하나씩 고치기', () {
    test('서버 단어면 서버에 쓰고 true', () async {
      expect(await MyWordStore.setMeaning(_uid, _id, ' 사과 '), isTrue);
      expect(await MyWordStore.setPronunciation(_uid, _id, ' 애플 '), isTrue);
      expect(await MyWordStore.setSynonyms(_uid, _id, const ['fruit']), isTrue);
      expect(cloud.calls, ['meaning 사과', 'pronunciation 애플', 'synonyms fruit']);
    });

    test('서버가 넘어지면 false, 알림도 안 올린다', () async {
      cloud.failOn.addAll(['meaning', 'pronunciation', 'synonyms']);
      final before = MyWordStore.revision.value;
      expect(await MyWordStore.setMeaning(_uid, _id, '사과'), isFalse);
      expect(await MyWordStore.setPronunciation(_uid, _id, '애플'), isFalse);
      expect(await MyWordStore.setSynonyms(_uid, _id, const ['x']), isFalse);
      expect(MyWordStore.revision.value, before);
    });

    test('게스트의 없는 단어면 서버를 안 부르고 false', () async {
      expect(
          await MyWordStore.setPronunciation('guest', 'none', '애플'), isFalse);
      expect(
          await MyWordStore.setSynonyms('guest', 'none', const ['x']), isFalse);
      expect(cloud.calls, isEmpty);
    });
  });

  group('지우기', () {
    test('서버가 넘어져도 던지지 않고 알림은 올린다', () async {
      cloud.failOn.add('remove');
      final before = MyWordStore.revision.value;
      await MyWordStore.remove(_uid, _id);
      expect(cloud.calls, ['remove $_id']);
      expect(MyWordStore.revision.value, before + 1);
    });

    test('기기에 있던 단어면 서버를 부르지 않는다', () async {
      MyWordStore.cloud = null; // 게스트처럼 기기에 넣는다
      await MyWordStore.add(_uid, language: '영어', word: 'pear', meaning: '배');
      final local = (await MyWordStore.load(_uid)).single;
      MyWordStore.cloud = cloud;
      await MyWordStore.remove(_uid, local.id);
      expect(cloud.calls, isEmpty);
    });
  });

  test('예문은 글·번역·원래 문장 id가 같으면 같다', () {
    const a = WordExample(text: 't', translation: '번', sourceSentenceId: 's');
    const b = WordExample(text: 't', translation: '번', sourceSentenceId: 's');
    const c = WordExample(text: 't', translation: '번', sourceSentenceId: 'x');
    expect(a, b);
    expect(a.hashCode, b.hashCode);
    expect(a == c, isFalse);
  });
}
