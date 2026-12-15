// 영어 구동사가 사이에 다른 말을 끼고 든 예문(Pick me up, Turn it off)에서
// 빈칸을 찾는지, 답을 달아 둔 문장 묶음으로 잰다(2026-12-13).
//
// 처음 쟀을 때 사이에 말이 낀 구동사 서른 가운데 하나도 못 찾았다. 규칙을
// 만들 때 본 묶음(_apartMade)과 보지 않고 따로 둔 묶음(_apartHeldOut)이 있다.
//
// 실행: flutter test test/core/content/word_phrasal_apart_table_test.dart
import 'package:flutter_test/flutter_test.dart';
import 'package:parrokit/core/content/word_game.dart';

/// (구동사, 예문, 바라는 빈칸 글).
const _apartMade = [
  ('pick up', 'Pick me up at 7.', '_____ me _____ at 7.'),
  ('pick up', "I'll pick you up.", "I'll _____ you _____."),
  ('pick up', 'She picked the kids up.', 'She _____ the kids _____.'),
  ('pick up', 'Can you pick it up?', 'Can you _____ it _____?'),
  ('turn off', 'Turn it off!', '_____ it _____!'),
  ('turn off', 'Turn the lights off.', '_____ the lights _____.'),
  ('turn off', 'She turned the TV off.', 'She _____ the TV _____.'),
  ('look up', "I'll look it up.", "I'll _____ it _____."),
  ('look up', 'She looked it up.', 'She _____ it _____.'),
  ('figure out', "I can't figure it out.", "I can't _____ it _____."),
  (
    'figure out',
    'We figured this out together.',
    'We _____ this _____ together.'
  ),
  ('check out', 'Check it out!', '_____ it _____!'),
  ('check out', 'Check this out.', '_____ this _____.'),
  ('give up', "Don't give it up.", "Don't _____ it _____."),
  ('take off', 'Take your shoes off.', '_____ your shoes _____.'),
  ('take off', 'He took it off.', 'He _____ it _____.'),
  ('put on', 'Put your coat on.', '_____ your coat _____.'),
  ('throw away', 'Throw it away.', '_____ it _____.'),
  ('throw away', "Don't throw that away.", "Don't _____ that _____."),
  ('bring back', 'Bring my book back.', '_____ my book _____.'),
  ('let down', "Don't let me down.", "Don't _____ me _____."),
  ('wake up', 'Wake me up at six.', '_____ me _____ at six.'),
  ('call back', "I'll call you back.", "I'll _____ you _____."),
  ('work out', "We'll work it out.", "We'll _____ it _____."),
  ('pay back', "I'll pay you back.", "I'll _____ you _____."),
  ('set up', 'He set everything up.', 'He _____ everything _____.'),
  ('turn down', 'They turned him down.', 'They _____ him _____.'),
  ('fill in', 'Fill this form in.', '_____ this form _____.'),
  ('think over', 'Let me think it over.', 'Let me _____ it _____.'),
  ('pick up', 'Could you pick Tom up?', 'Could you _____ Tom _____?'),
];

/// (구동사, 예문) - 구동사가 아니다. 찾으면 안 된다.
const _notThereMade = [
  ('look up', 'Look at the sky up there.'),
  ('look up', "Look, it's up there."),
  ('turn off', 'Turn left off the main road.'),
  ('pick up', 'I pick apples. Up we go!'),
  ('give up', 'Give me the cup.'),
  ('take off', 'Take it. Off you go.'),
  ('put on', 'Put it here, on the left.'),
  ('work out', 'I work a lot outside.'),
  ('call back', 'Call me when you are back.'),
  ('set up', 'The sun set. Up in the hills it was dark.'),
  ('check out', 'Check the list and go out.'),
  ('wake up', 'I wake early and get up late.'),
];

/// (구동사, 예문) - 규칙을 만든 뒤에 따로 쟀다.
const _apartHeldOut = [
  ('turn on', 'Turn the radio on, please.'),
  ('turn on', 'Can you turn it on?'),
  ('pick up', 'He picks his daughter up every day.'),
  ('try on', 'Try these on.'),
  ('try on', 'Try this jacket on.'),
  ('write down', 'Write it down.'),
  ('write down', 'Write your name down here.'),
  ('hand in', 'Hand your homework in.'),
  ('cut off', 'They cut us off.'),
  ('cheer up', 'Cheer her up!'),
  ('drop off', "I'll drop you off."),
  ('drop off', 'Drop the package off tomorrow.'),
  ('take out', 'Take the trash out.'),
  ('show around', "I'll show you around."),
  ('calm down', 'Calm yourself down.'),
  ('slow down', 'Slow it down.'),
  ('tear apart', 'It tore them apart.'),
  ('bring up', "Don't bring that up again."),
  ('look over', 'Look these papers over.'),
  ('keep away', 'Keep the dog away from me.'),
  ('make up', 'She made the whole story up.'),
  ('put away', 'Put all your toys away.'),
  ('let in', 'Let me in!'),
  ('kick out', 'They kicked him out of the bar.'),
  ('talk over', "Let's talk it over."),
  ('pass on', 'Pass it on.'),
  ('wear out', 'These shoes wore me out.'),
  ('take back', 'I take it all back.'),
  ('send back', 'Send it right back.'),
  ('pick up', 'Pick Mom up at the airport.'),
  ('give back', 'Give me my pen back.'),
  ('turn down', 'Turn the music down a little.'),
  ('blow up', 'They blew the bridge up.'),
  ('hold up', 'Sorry to hold you up.'),
  ('back up', 'Back it up a little.'),
];

const _notThereHeldOut = [
  ('turn on', 'Turn left on Main Street.'),
  ('look up', 'Look at me up here.'),
  ('take out', 'Take two out of three.'),
  ('pick up', 'Pick a card. Up next is Tom.'),
  ('call back', 'Call them, back at the office.'),
  ('go on', 'Go to the store on Monday.'),
  ('come in', 'Come and sit in the back.'),
  ('look out', 'Look how far out it is.'),
  ('turn up', 'Turn right and go up the hill.'),
  ('work out', 'Work hard, out there.'),
  ('get in', 'Get some rest in the evening hours and more.'),
  ('pick up', 'Pick three more cards and stand up.'),
];

/// 낱말은 구동사처럼 놓였지만 뜻은 아닌 문장. 가릴 길이 없어 찾는다(알고 둔 것).
const _lookalike = [
  ('put on', 'Put it on the table.'),
  ('give up', 'Give her up to three days.'),
  ('get up', 'Get them up to speed.'),
  ('hold on', 'Hold it on your lap.'),
  ('run out', 'Run the test out of hours.'),
];

/// 알고 둔 것: 못 찾는 것과 잘못 찾는 것.
const _knownMissed = {('give back', 'Give me my pen back.')};
const _knownWrong = {
  ('get in', 'Get some rest in the evening hours and more.')
};

String? _blank(String text, String word) =>
    blankOutWord(text, word, language: '영어');

void main() {
  test('사이에 말이 낀 구동사를 찾아 둘 다 비운다(만들 때 본 묶음)', () {
    for (final (word, text, want) in _apartMade) {
      expect(_blank(text, word), want, reason: '$word ← $text');
    }
  });

  test('구동사가 아닌 문장은 찾지 않는다(만들 때 본 묶음)', () {
    for (final (word, text) in _notThereMade) {
      expect(_blank(text, word), isNull, reason: '$word ← $text');
    }
  });

  test('따로 둔 묶음: 사이에 말이 낀 구동사를 찾는다', () {
    var found = 0;
    for (final (word, text) in _apartHeldOut) {
      final got = _blank(text, word);
      if (_knownMissed.contains((word, text))) {
        expect(got, isNull, reason: '고쳐지면 _knownMissed에서 뺀다: $text');
        continue;
      }
      expect(got, isNotNull, reason: '$word ← $text');
      expect(wordGameBlank.allMatches(got!).length, 2, reason: text);
      found++;
    }
    expect(found, greaterThanOrEqualTo(34));
  });

  test('따로 둔 묶음: 구동사가 아닌 문장은 찾지 않는다', () {
    for (final (word, text) in _notThereHeldOut) {
      final got = _blank(text, word);
      if (_knownWrong.contains((word, text))) {
        expect(got, isNotNull, reason: '고쳐지면 _knownWrong에서 뺀다: $text');
        continue;
      }
      expect(got, isNull, reason: '$word ← $text');
    }
  });

  test('낱말만 맞게 놓인 문장은 가리지 못한다(알고 둔 것)', () {
    for (final (word, text) in _lookalike) {
      expect(_blank(text, word), isNotNull, reason: text);
    }
  });

  test('붙어 있는 꼴은 전과 같이 통째로 비우고, 사이에 말이 낀 꼴보다 먼저다', () {
    expect(
        _blank('Pick up the phone.', 'pick up'), '$wordGameBlank the phone.');
    expect(
        _blank('He gave up smoking.', 'give up'), 'He $wordGameBlank smoking.');
    expect(_blank('Turn off the lights and turn them off again.', 'turn off'),
        '$wordGameBlank the lights and turn them off again.');
  });

  test('떨어져 쓰이지 않는 뒷말이나 세 낱말 말은 사이를 보지 않는다', () {
    expect(_blank('I ran it out of time.', 'run out of'), isNull);
    expect(_blank('Look it after.', 'look after'), isNull);
  });

  test('한 예문에 여러 번 들었으면 모두 비운다', () {
    expect(_blank('Pick it up. Pick me up too.', 'pick up'),
        '$wordGameBlank it $wordGameBlank. $wordGameBlank me $wordGameBlank too.');
  });

  test('쉼표·마침표를 건너지 않고, 사이 말은 셋까지다', () {
    expect(_blank('Pick it, up.', 'pick up'), isNull);
    expect(_blank('Pick it. Up!', 'pick up'), isNull);
    expect(_blank('Put your wet muddy shoes on.', 'put on'), isNull,
        reason: '사이 말 넷');
    expect(_blank('Put your wet shoes on.', 'put on'),
        '$wordGameBlank your wet shoes $wordGameBlank.');
  });
}
