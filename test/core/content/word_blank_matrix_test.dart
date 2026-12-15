// 예문마다 어느 단어가 정말 들어 있는지를 적어 두고, 모든 예문 × 모든 단어를
// 견준다(2026-12-11).
//
// 빈칸을 만드는 코드(`blankOutWord`)의 테스트는 '이 예문에서 이 단어'를 하나씩
// 본다. 여기서는 예문과 단어를 표로 두고 **모든 짝**을 본다 - 한 단어를 찾게
// 하려고 넓힌 규칙이 다른 단어를 잘못 잡는지는 그 단어를 따로 떠올려야만 볼 수
// 있었다. 찾아야 하는데 못 찾는 것, 찾으면 안 되는데 찾는 것이 모두 드러난다.
//
// 지금 못 가리는 짝은 `known`에 까닭과 함께 적어 둔다. 고쳐지면 이 테스트가
// 그 줄을 지우라고 알려 준다.
//
// 실행: flutter test test/core/content/word_blank_matrix_test.dart
import 'package:flutter_test/flutter_test.dart';
import 'package:parrokit/core/content/word_game.dart';

/// 예문 → 그 예문에 정말 들어 있는 단어들.
const _japanese = <String, Set<String>>{
  '朝ごはんを食べた。': {'食べる'},
  '食べ物を買った。': {'食べ物', '買う'},
  '食事をした。': {'食事'},
  '手紙を書いた。': {'書く'},
  '書類を出した。': {'書類', '出す'},
  '映画を見た。': {'見る', '映画'},
  '写真を見せてください。': {'見せる'},
  '山が見える。': {'見える'},
  '家を出た。': {'出る', '家'},
  '値段が高かった。': {'高い'},
  '高校に行った。': {'高校', '行く'},
  '買い物に行く。': {'買い物', '行く'},
  '本を読んでいる。': {'読む', '本', 'いる'},
  '友達と話した。': {'話す', '友達'},
  '話を聞いた。': {'話', '聞く'},
  '毎日勉強している。': {'勉強する', '勉強', 'いる'},
  'あさごはんをたべた。': {'たべる'},
  'たべものをかった。': <String>{},
  'にほんごができます。': {'できる'},
  'やっとわかった。': {'わかる'},
  '新しく買った靴。': {'新しい', '買う', '靴'},
  '静かに話す。': {'静かな', '話す'},
  '図書館で本を読む。': {'読む', '本'},
  '見学に行った。': {'行く'},
  '外に出かけた。': <String>{},
  '食べすぎた。': {'食べる'},
  '高さを測る。': {'高い'},
  // 2026-12-13에 더한 것: 한 글자 한자·여러 글자 낱말·조사 없이 이은 것.
  '明日は雨が降るでしょう。': {'明日', '雨', '降る'},
  '彼女はとても優しい人です。': {'彼女', '優しい', '人'},
  '電車に乗って会社へ行きます。': {'電車', '乗る', '会社', '行く'},
  '昨日、友達と映画を見に行った。': {'昨日', '友達', '映画', '見る', '行く'},
  '新しい靴を買いたいです。': {'新しい', '靴', '買う'},
  'この問題は難しすぎる。': {'問題', '難しい'},
  '早く寝なさい。': {'早い', '寝る'},
  '日本語を勉強しています。': {'日本語', '勉強する', '勉強'},
  'お金を借りてもいいですか。': {'お金', '借りる', 'いい'},
  '部屋がきれいになった。': {'部屋', 'きれい', 'なる'},
  '窓を開けてください。': {'窓', '開ける'},
  'ドアが開いている。': {'ドア', '開く', 'いる'},
  '仕事が終わったら電話して。': {'仕事', '終わる', '電話', '電話する'},
  '子供たちが公園で遊んでいる。': {'子供', '公園', '遊ぶ', 'いる'},
  '暑いから窓を開けた。': {'暑い', '窓', '開ける'},
  '彼は背が高い。': {'背', '高い'},
  '時間がない。': {'時間', 'ない'},
  '人生は短い。': {'人生', '短い'},
  '先生に聞いてみる。': {'先生', '聞く', 'みる'},
  '手を洗ってから食べる。': {'手', '洗う', '食べる'},
  '気持ちがいい。': {'気持ち', 'いい'},
  '上手に話せる。': {'上手', '話す'},
  '入学式に出た。': {'入学式', '出る'},
  '料理を作るのが好き。': {'料理', '作る', '好き'},
  '待ち合わせに遅れた。': {'待ち合わせ', '遅れる'},
  '雨の日は家にいる。': {'雨', '日', '家', 'いる'},
  '本を読む。': {'本', '読む'},
  'この本は面白い。': {'本', '面白い'},
  '人が多い。': {'人', '多い'},
  '手が冷たい。': {'手', '冷たい'},
  '話を聞く。': {'話', '聞く'},
  '寝に帰る。': {'寝る', '帰る'},
};

const _japaneseWords = [
  '食べる',
  '食べ物',
  '食事',
  '書く',
  '書類',
  '見る',
  '見せる',
  '見える',
  '出る',
  '出す',
  '高い',
  '高校',
  '行く',
  '買う',
  '買い物',
  '読む',
  '話す',
  '話',
  '勉強する',
  '勉強',
  'たべる',
  'できる',
  'わかる',
  '新しい',
  '静かな',
  '明日',
  '雨',
  '降る',
  '彼女',
  '優しい',
  '人',
  '電車',
  '乗る',
  '会社',
  '昨日',
  '友達',
  '映画',
  '靴',
  '問題',
  '難しい',
  '早い',
  '寝る',
  '日本語',
  'お金',
  '借りる',
  '部屋',
  'きれい',
  'なる',
  '窓',
  '開ける',
  'ドア',
  '開く',
  '仕事',
  '終わる',
  '電話',
  '電話する',
  '子供',
  '公園',
  '遊ぶ',
  '暑い',
  '背',
  '時間',
  'ない',
  '人生',
  '短い',
  '先生',
  '聞く',
  'みる',
  '手',
  '洗う',
  '気持ち',
  'いい',
  '上手',
  '入学式',
  '料理',
  '作る',
  '好き',
  '待ち合わせ',
  '遅れる',
  '待つ',
  '上',
  '生',
  '日',
  '本',
  '語',
  '会う',
  '気',
  '持つ',
  '入る',
  '学ぶ',
  '式',
  '友',
  '子',
  '作',
  '金',
  '家',
  'いる',
  '面白い',
  '多い',
  '冷たい',
  '帰る',
];

/// 지금 못 가리는 짝(예문, 단어) → 까닭. 값이 true면 '찾으면 안 되는데 찾는다',
/// false면 '찾아야 하는데 못 찾는다'.
const _japaneseKnown = <(String, String), (bool, String)>{
  // 買い物 × 買う는 2026-12-13에 고쳤다(이어 붙는 꼴 뒤가 한자면 이름꼴 낱말).
  // 話 × 話した·話す도 2026-12-13에 고쳤다(한 글자 한자 이름꼴 뒤는 조사만).
  ('お金を借りてもいいですか。', '金'): (true, '높임 머리 お는 히라가나라 金을 홀로 선 것으로 본다'),
  ('窓を開けてください。', '開く'): (true, '開ける의 開け가 開く의 꼴(開け — 할 수 있다·하라)과 글자가 같다'),
  ('暑いから窓を開けた。', '開く'): (true, '위와 같다'),
};

const _english = <String, Set<String>>{
  'She is running late.': {'run', 'be'},
  'We went home early.': {'go'},
  'I bought a new phone.': {'buy'},
  'He ate my lunch.': {'eat'},
  'It took an hour.': {'take'},
  'The children are asleep.': {'child', 'be'},
  'This one is better.': {'good', 'be'},
  'I have had enough.': {'have'},
  'Start the art class.': {'start', 'art'},
  'A start is a start.': {'start', 'be'},
  'He was late.': {'be'},
  "Don't give up now.": {'give up', 'give'},
  'He gave up smoking.': {'give up', 'give'},
  'She is giving up.': {'give up', 'give', 'be'},
  'I ran out of time.': {'run out of', 'run'},
  'Look up the word.': {'look up', 'word'},
  'She looked it up.': {'look up'},
  'He gave uptown directions.': {'give'},
  'She is lying.': {'lie', 'be'},
  'The leaves fell.': {'leaf'},
  'She makes words.': {'make', 'word'},
  'The biggest bank.': {'big', 'bank'},
  'He runs and ran.': {'run'},
  'They were going.': {'be', 'go'},
  'Goodness me.': <String>{},
  'I took the bus and she takes the train.': {'take'},
  'Banking is hard.': {'be'},
};

const _englishWords = [
  'run',
  'go',
  'buy',
  'eat',
  'take',
  'be',
  'have',
  'child',
  'good',
  'big',
  'art',
  'start',
  'word',
  'give up',
  'make',
  'bank',
  'give',
  'look up',
  'run out of',
  'lie',
  'leaf',
  'leave',
];

const _englishKnown = <(String, String), (bool, String)>{
  ('The leaves fell.', 'leave'): (
    true,
    'leaves를 leave의 -s 꼴로 본다(동사 leave라면 맞다)'
  ),
  ('The biggest bank.', 'big'): (
    false,
    '-er·-est로 바뀐 꼴은 짐작하지 않는다(teacher를 teach로 잘못 볼까 봐)'
  ),
  ('Banking is hard.', 'bank'): (
    true,
    'banking을 bank의 -ing 꼴로 본다(동사 bank라면 맞다)'
  ),
};

void main() {
  void check(
    String language,
    Map<String, Set<String>> sentences,
    List<String> words,
    Map<(String, String), (bool, String)> known,
  ) {
    final surprises = <String>[];
    final fixed = <String>[];
    for (final MapEntry(key: sentence, value: truth) in sentences.entries) {
      for (final word in truth) {
        expect(words, contains(word), reason: '표에 없는 단어: $word');
      }
      for (final word in words) {
        final found = blankOutWord(sentence, word, language: language) != null;
        final shouldFind = truth.contains(word);
        final limit = known[(sentence, word)];
        if (limit != null) {
          // 적어 둔 대로 여전히 못 가리는지. 고쳐졌으면 그 줄을 지운다.
          if (found != limit.$1 || found == shouldFind) {
            fixed.add("'$sentence' × $word: 이제 가린다 - known에서 지운다");
          }
          continue;
        }
        if (found != shouldFind) {
          surprises.add(shouldFind
              ? "못 찾음: '$sentence'에서 $word"
              : "잘못 찾음: '$sentence'에서 $word → "
                  "${blankOutWord(sentence, word, language: language)}");
        }
      }
    }
    expect(surprises, isEmpty, reason: surprises.join('\n'));
    expect(fixed, isEmpty, reason: fixed.join('\n'));
  }

  test('일본어: 모든 예문 × 모든 단어', () {
    check('일본어', _japanese, _japaneseWords, _japaneseKnown);
  });

  test('영어: 모든 예문 × 모든 단어', () {
    check('영어', _english, _englishWords, _englishKnown);
  });

  test('표가 헛돌지 않는다: 찾아야 하는 짝이 넉넉하다', () {
    int pairs(Map<String, Set<String>> m) =>
        m.values.fold(0, (n, truth) => n + truth.length);
    expect(pairs(_japanese), greaterThan(25));
    expect(pairs(_english), greaterThan(20));
    expect(_japanese.length * _japaneseWords.length, greaterThan(600));
    expect(_english.length * _englishWords.length, greaterThan(280));
  });
}
