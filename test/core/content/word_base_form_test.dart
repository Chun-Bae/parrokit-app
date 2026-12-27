// 고른 낱말의 원형을 짐작한다(5차, 사용자 질문).

import 'package:flutter_test/flutter_test.dart';
import 'package:parrokit/core/content/word_base_form.dart';
import 'package:parrokit/core/content/my_word_store.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  test('복수·3인칭 -s, -es, -ies', () {
    expect(guessBaseForms('projections'), contains('projection'));
    expect(guessBaseForms('boxes'), contains('box'));
    expect(guessBaseForms('studies'), contains('study'));
    // -ss는 자르지 않는다.
    expect(guessBaseForms('class'), isEmpty);
  });

  test('과거 -ed, -ied', () {
    expect(guessBaseForms('worked'), contains('work'));
    expect(guessBaseForms('liked'), contains('like'));
    expect(guessBaseForms('tried'), contains('try'));
    expect(guessBaseForms('stopped'), contains('stop'));
  });

  test('진행형 -ing', () {
    expect(guessBaseForms('working'), contains('work'));
    expect(guessBaseForms('making'), contains('make'));
    expect(guessBaseForms('running'), contains('run'));
  });

  test('짧은 낱말이나 띄어쓴 표현은 짐작하지 않는다', () {
    expect(guessBaseForms('is'), isEmpty);
    expect(guessBaseForms('figure out'), isEmpty);
  });

  test('영어가 아니면 짐작하지 않는다', () {
    expect(canGuessBaseForm('영어'), isTrue);
    expect(canGuessBaseForm('일본어'), isFalse);
  });

  group('단어장에서 같은 단어 찾기', () {
    setUp(() => SharedPreferences.setMockInitialValues({}));

    test('같은 낱말이면 그대로 찾는다', () async {
      await MyWordStore.add('guest', language: '영어', word: 'projection');
      final found = await MyWordStore.findSameOrBaseForm('guest',
          language: '영어', word: 'Projection');
      expect(found?.word, 'projection');
    });

    test('다른 꼴이어도 원형으로 찾는다', () async {
      await MyWordStore.add('guest', language: '영어', word: 'projection');
      final found = await MyWordStore.findSameOrBaseForm('guest',
          language: '영어', word: 'projections');
      expect(found?.word, 'projection');
    });

    test('없으면 null, 다른 언어는 짐작하지 않는다', () async {
      expect(
          await MyWordStore.findSameOrBaseForm('guest',
              language: '영어', word: 'nothing'),
          isNull);
      await MyWordStore.add('guest', language: '일본어', word: '読む');
      expect(
          await MyWordStore.findSameOrBaseForm('guest',
              language: '일본어', word: '読みます'),
          isNull);
    });

    test('예문만 더하면 단어는 그대로고 예문이 늘어난다', () async {
      await MyWordStore.add('guest',
          language: '영어', word: 'projection', example: '첫 예문');
      final word = (await MyWordStore.loadFor('guest', '영어')).single;

      final added = await MyWordStore.addExample('guest', word.id,
          const WordExample(text: '두 번째 예문', translation: '뜻'));
      expect(added, isTrue);

      final after = (await MyWordStore.loadFor('guest', '영어')).single;
      expect(after.word, 'projection');
      expect(after.examples.map((e) => e.text), ['첫 예문', '두 번째 예문']);

      // 같은 예문은 또 더하지 않는다.
      expect(
          await MyWordStore.addExample(
              'guest', word.id, const WordExample(text: '두 번째 예문')),
          isFalse);
    });

    test('어형이 다른 단어들을 모두 찾아 준다', () async {
      // 같은 낱말이 먼저, 그다음 어형만 다른 것들.
      await MyWordStore.add('guest', language: '영어', word: 'projection');
      await MyWordStore.add('guest', language: '영어', word: 'project');
      final found = await MyWordStore.findRelatedWords('guest',
          language: '영어', word: 'projections');
      expect(found.map((w) => w.word), ['projection']);
    });

    test('단어장에 든 쪽이 어형이어도 찾는다', () async {
      // 'projections'를 저장해 뒀고 이번에 'projection'을 골랐을 때.
      await MyWordStore.add('guest', language: '영어', word: 'projections');
      final found = await MyWordStore.findRelatedWords('guest',
          language: '영어', word: 'projection');
      expect(found.map((w) => w.word), ['projections']);
    });

    test('같은 낱말이 먼저 온다', () async {
      await MyWordStore.add('guest', language: '영어', word: 'runs');
      await MyWordStore.add('guest', language: '영어', word: 'run');
      final found = await MyWordStore.findRelatedWords('guest',
          language: '영어', word: 'run');
      expect(found.first.word, 'run');
      expect(found.map((w) => w.word), containsAll(['run', 'runs']));
    });

    // 하나만 필요할 때도 같은 낱말(정리 잡 반복 905). 위 테스트는 목록 차례만 보고
    // `findSameOrBaseForm`은 찾는 것이 하나뿐인 경우만 봐서, 목록의 `.first`를
    // `.last`로 바꿔도 통과했다 - 그러면 'run'과 'runs'가 다 있을 때 'runs'를 준다.
    test('하나만 찾을 때도 같은 낱말을 어형보다 먼저 준다', () async {
      await MyWordStore.add('guest', language: '영어', word: 'runs');
      await MyWordStore.add('guest', language: '영어', word: 'run');
      final found = await MyWordStore.findSameOrBaseForm('guest',
          language: '영어', word: 'run');
      expect(found?.word, 'run');
    });

    // 단어가 어느 문장에서 왔는지는 첫 예문이 정한다(정리 잡 반복 905). 예문이
    // 하나뿐인 테스트만 있어서 `examples.first.sourceSentenceId`를 `.last`로 바꿔도
    // 통과했다 - 그러면 예문을 더할 때마다 '처음 건진 문장'이 바뀐다.
    test('처음 건진 문장은 첫 예문의 문장이다', () {
      final word = MyWord(
        id: 'w',
        language: '영어',
        word: 'run',
        meaning: '달리다',
        examples: const [
          WordExample(text: 'I run.', sourceSentenceId: 's-first'),
          WordExample(text: 'They run.', sourceSentenceId: 's-later'),
        ],
      );
      expect(word.sourceSentenceId, 's-first');
    });
  });

  // 앞뒤 공백(정리 잡 반복 577). 빼도 다 통과했다. 빠지면 ' 영어 '로 넘어온
  // 언어나 공백 붙은 낱말에서 원형을 못 짐작한다(공백이 있으면 구절로 본다).
  test('언어와 낱말의 앞뒤 공백을 떼고 본다', () {
    expect(canGuessBaseForm(' 영어 '), isTrue);
    expect(guessBaseForms(' Studies '), contains('study'));
  });

  // 후보는 두 글자부터 낸다(정리 잡 반복 593). `>= 2`를 `> 2`로 바꿔도
  // 다 통과했다 - 그러면 'axes'에서 'ax'를 못 짐작한다.
  test('두 글자 원형도 후보로 낸다', () {
    expect(guessBaseForms('axes'), ['ax', 'axe']);
  });

  // 조건을 잇는 `&&`·`||`(정리 잡 반복 625). 넷을 하나씩 바꿔도 다 통과했다.
  // 낱말 묶음으로 원본과 견줘 가르는 낱말을 골랐다.
  group('후보를 거르는 조건', () {
    test('네 글자보다 짧으면 짐작하지 않는다', () {
      expect(guessBaseForms('ats'), isEmpty);
      expect(guessBaseForms('bed'), isEmpty);
    });

    test('같은 후보를 두 번 내지 않는다', () {
      expect(guessBaseForms('needed'), ['need', 'neede']);
    });

    test('겹자음 줄이기는 자음끼리일 때만(ee·ve는 줄이지 않는다)', () {
      expect(guessBaseForms('loved'), ['love']);
      expect(guessBaseForms('stopped'), contains('stop'));
    });
  });

  // -es를 떼는 다섯 끝소리가 `||`로 이어져 있는데 테스트는 x만 봤다. z·ch를
  // 잇는 `||`를 `&&`로 바꾸면 buzzes·watches에서 원형을 못 짐작하는데도
  // 통과했다(정리 잡 반복 639).
  test('-es는 s·x·z·ch·sh 뒤에서 뗀다', () {
    for (final (word, base) in [
      ('kisses', 'kiss'),
      ('boxes', 'box'),
      ('buzzes', 'buzz'),
      ('watches', 'watch'),
      ('wishes', 'wish'),
    ]) {
      expect(guessBaseForms(word), contains(base), reason: word);
    }
  });
}
