// 적은 답을 받아 주는 규칙과 '거의 맞았어요'를, 답을 달아 둔 묶음으로 잰다
// (2026-12-12).
//
// 규칙을 고칠 때 보지 않은 답들이다: 같은 답을 달리 적은 것(대소문자·띄어쓰기·
// 부호·전각·덧말·낱뜻의 차례·악센트), 다른 답, 오타 하나쯤인 답, 오타가 아닌
// 답. 처음 쟀을 때 같은 답 61쌍 가운데 12쌍을 안 받았다 - 전부 악센트가 든
// 말이었다(café를 cafe로).
//
// 실행: flutter test test/core/content/word_typed_answer_table_test.dart
import 'package:flutter_test/flutter_test.dart';
import 'package:parrokit/core/content/word_game.dart';

/// (정답, 적은 답) - 같은 답을 달리 적은 것. 맞다고 해야 한다.
const _same = [
  // 영어 철자.
  ('nervous', 'Nervous'),
  ('nervous', ' nervous '),
  ('nervous', 'NERVOUS'),
  ("don't", 'don’t'),
  ("don't", 'dont'),
  ('give up', 'give  up'),
  ('give up', 'Give Up'),
  ('well-known', 'well known'),
  ('well-known', 'well‑known'),
  ('ice cream', 'icecream'),
  ('e-mail', 'email'),
  ('U.S.A.', 'USA'),
  ('Mr.', 'Mr'),
  ("o'clock", 'oclock'),
  ('twenty-one', 'twenty one'), ('T-shirt', 't shirt'), ('OK', 'ok'),
  ('a lot of', 'a lot of '), ('Monday', 'monday'), ('I', 'i'),
  // 악센트가 든 말(영어 자판으로는 적기 어렵다).
  ('café', 'cafe'),
  ('résumé', 'resume'),
  ('cliché', 'cliche'),
  ('naïve', 'naive'),
  ('fiancé', 'fiance'),
  ('jalapeño', 'jalapeno'),
  ('déjà vu', 'deja vu'),
  ('café', 'café'), ('Pokémon', 'pokemon'), ('façade', 'facade'),
  ('piñata', 'pinata'), ('crème brûlée', 'creme brulee'),
  // 일본어·중국어.
  ('食べる', '食べる '), ('Tシャツ', 'Ｔシャツ'), ('コーヒー', 'コーヒー。'), ('10時', '１０時'),
  ('お願いします', 'お願いします！'), ('谢谢', '谢谢。'), ('你好', ' 你好'),
  ('食べる(たべる)', '食べる'), ('学校【がっこう】', '学校'), ('喜欢 (xǐhuan)', '喜欢'),
  // 한글 뜻.
  ('긴장한', ' 긴장한 '), ('긴장한', '긴장한.'), ('잘 부러지는, 깨지기 쉬운', '깨지기 쉬운, 잘 부러지는'),
  ('잘 부러지는, 깨지기 쉬운', '잘부러지는 깨지기쉬운'),
  ('잘 부러지는, 깨지기 쉬운', '잘 부러지는 / 깨지기 쉬운'), ('(값이) 비싼', '비싼'),
  ('(값이) 비싼', '값이 비싼'), ('~을 기대하다', '기대하다'), ('~을 기대하다', '을 기대하다'),
  ('포기하다 (give up)', '포기하다'), ('미루다, 연기하다', '연기하다, 미루다'),
  ('미루다, 연기하다', '미루다 연기하다'), ('일, 일하다', '일하다, 일'), ('커피', '커 피'),
  ('고맙습니다', '고맙습니다!'), ('무엇', '무엇?'), ('1시', '１시'), ('TV', 'tv'),
  ('A4 용지', 'a4용지'),
];

/// (정답, 적은 답) - 다른 답. 틀렸다고 해야 한다.
const _different = [
  ('nervous', 'nervos'),
  ('nervous', 'nervouss'),
  ('give up', 'give'),
  ('give up', 'up give'),
  ('affect', 'effect'),
  ('desert', 'dessert'),
  ('its', "it's"),
  ('resume', 'résumé'),
  ('cat', 'cut'),
  ('run', 'ran'),
  ('big', 'bigger'),
  ('食べる', '食べた'),
  ('食べる', 'たべる'),
  ('コーヒー', 'コーヒ'),
  ('谢谢', '謝謝'),
  ('你好', '您好'),
  ('긴장한', '긴장'),
  ('긴장한', '긴장하다'),
  ('잘 부러지는, 깨지기 쉬운', '잘 부러지는'),
  ('미루다, 연기하다', '미루다'),
  ('(값이) 비싼', '값이'),
  ('~을 기대하다', '기대'),
  ('커피', '코피'),
  ('일', '일하다'),
  ('크다', '큰'),
  ('좋은', '좋다'),
  ('비싼', '싼'),
  ('먹다', '안 먹다'),
  ('긴장한', '아주 긴장한'),
];

/// 알고 둔 것: 작은따옴표와 악센트를 안 보니 따라온다.
const _knownAccepted = {
  ('its', "it's"),
  ('resume', 'résumé'),
};

/// (정답, 적은 답) - 오타 하나쯤. '거의 맞았어요'여야 한다.
const _close = [
  ('nervous', 'nervos'),
  ('nervous', 'nervouss'),
  ('nervous', 'nervuos'),
  ('nervous', 'nerveus'),
  ('schedule', 'shedule'),
  ('receive', 'recieve'),
  ('definitely', 'definately'),
  ('separate', 'seperate'),
  ('occurred', 'occured'),
  ('which', 'wich'),
  ('believe', 'beleive'),
  ('friend', 'freind'),
  ('until', 'untill'),
  ('address', 'adress'),
  ('give up', 'give uo'),
  ('give up', 'giv up'),
  ("don't", 'dont t'),
  ('café', 'caffe'),
  ('résumé', 'resumee'),
  ('コーヒー', 'コーヒ'),
  ('ありがとう', 'ありがと'),
  ('お願いします', 'お願いしまう'),
  ('勉強する', '勉強すり'),
  ('不好意思', '不好意恩'),
  ('포기하다', '포기했다'),
  ('기대하다', '기대하'),
  ('아름다운', '아름다은'),
  ('잘 부러지는, 깨지기 쉬운', '잘 부러지는, 깨지기 쉬은'),
  ('잘 부러지는, 깨지기 쉬운', '깨지기 쉬운, 잘 부러지느'),
  ('(값이) 비싼, 높은', '비싼, 높으'),
  ('~을 기대하다', '기대하디'),
  ('포기하다 (give up)', '포기하디'),
  ('미루다, 연기하다', '미루다, 연기하'),
];

/// (정답, 적은 답) - 오타가 아니다(너무 다르다, 너무 짧다, 맞았다).
const _far = [
  ('nervous', 'nerv'),
  ('nervous', 'anxious'),
  ('schedule', 'schdle'),
  ('tomorrow', 'tommorow'),
  ('cat', 'cut'),
  ('run', 'ran'),
  ('big', 'bag'),
  ('give up', 'give'),
  ('give up', 'gave in'),
  ('食べる', '食べた'),
  ('学校', '学生'),
  ('谢谢', '谢'),
  ('긴장한', '긴장된'),
  ('크다', '큰'),
  ('포기하다', '포기'),
  ('포기하다', '시작하다'),
  ('잘 부러지는, 깨지기 쉬운', '잘 부러지는'),
  ('미루다, 연기하다', '미루다'),
  ('커피', '코피'),
  ('nervous', ''),
  ('nervous', 'nervous'),
  ('포기하다', '포기하다'),
  // 뒤바뀐 두 글자가 이웃이 아니면 오타 하나가 아니다.
  ('nervous', 'servoun'), ('포기하다', '다기하포'),
];

void main() {
  WordTypingQuestion question(String answer) =>
      WordTypingQuestion(wordId: 'x', prompt: 'p', answer: answer);

  test('같은 답을 달리 적은 것은 모두 맞다', () {
    expect(_same.length, greaterThan(50));
    for (final (answer, typed) in _same) {
      expect(question(answer).accepts(typed), isTrue,
          reason: '$answer ← $typed');
    }
  });

  test('다른 답은 틀리다', () {
    for (final (answer, typed) in _different) {
      if (_knownAccepted.contains((answer, typed))) continue;
      expect(question(answer).accepts(typed), isFalse,
          reason: '$answer ← $typed');
    }
  });

  // 고쳐지면 이 테스트가 깨져서 목록에서 빼라고 알려 준다.
  test('알고 둔 것은 아직 그대로다', () {
    for (final (answer, typed) in _knownAccepted) {
      expect(question(answer).accepts(typed), isTrue,
          reason: '$answer ← $typed');
    }
  });

  test("오타 하나쯤이면 '거의 맞았어요'다", () {
    for (final (answer, typed) in _close) {
      expect(question(answer).isClose(typed), isTrue,
          reason: '$answer ← $typed');
      expect(question(answer).accepts(typed), isFalse,
          reason: '거의 맞은 것은 맞은 것이 아니다: $answer ← $typed');
    }
  });

  test("오타가 아니면 '거의 맞았어요'가 아니다", () {
    for (final (answer, typed) in _far) {
      expect(question(answer).isClose(typed), isFalse,
          reason: '$answer ← $typed');
    }
  });
}
