// 중국어 병음을 적고 찾는 길(손님 눈 목록 48 '그3', 12-27).
//
// 실행: flutter test test/core/content/pinyin_test.dart
import 'package:flutter_test/flutter_test.dart';
import 'package:parrokit/core/content/loose_match.dart';
import 'package:parrokit/core/content/my_sentence_store.dart';
import 'package:parrokit/core/content/my_word_store.dart';
import 'package:parrokit/core/content/pinyin.dart';
import 'package:parrokit/core/content/sentence_import_plan.dart';
import 'package:parrokit/core/content/sentence_transfer.dart';
import 'package:parrokit/core/content/starter_sentences.dart';
import 'package:parrokit/core/content/word_game.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  test('숫자로 적은 성조를 부호로 바꾼다', () {
    for (final (typed, want) in [
      ('ni3 hao3', 'nǐ hǎo'),
      ('ni3hao3', 'nǐhǎo'),
      ('Ni3 hao3', 'Nǐ hǎo'),
      ('zhong1guo2', 'zhōngguó'),
      ('xie4xie5', 'xièxie'),
      ('ma1ma0', 'māma'),
      ('lv4 lu:4 lü4 nv3', 'lǜ lǜ lǜ nǚ'),
      ('jiu3 gui4 dou1 guo4', 'jiǔ guì dōu guò'),
      ('xiong2 shuang1 liang3 quan2', 'xióng shuāng liǎng quán'),
      ('yi1 er2 zher4 nar3', 'yī ér zhèr nǎr'),
      ('lve4 xue2 yue4', 'lüè xué yuè'),
      ('ni3 hao3 (니 하오)', 'nǐ hǎo (니 하오)'),
    ]) {
      expect(pinyinFromNumbers(typed), want, reason: typed);
    }
  });

  test('병음이 아닌 것은 그대로 둔다', () {
    for (final text in [
      'nǐ hǎo', '니 하오', 'nihao', 'mp3', 'covid19', 'page 3', 'wo30', //
      '3 hao', '',
    ]) {
      expect(pinyinFromNumbers(text), text, reason: text);
    }
    // 다른 언어의 발음은 안 건드린다.
    expect(tidyPronunciation(' san3 ', '일본어'), 'san3');
  });

  test('문장과 단어를 담고 고칠 때, 파일에서 가져올 때 바뀐다', () async {
    await MySentenceStore.add('me',
        language: '중국어', text: '你好', pronunciation: 'ni3 hao3');
    var mine = (await MySentenceStore.load('me')).single;
    expect(mine.pronunciation, 'nǐ hǎo');
    await MySentenceStore.update('me', mine.id,
        from: mine,
        text: mine.text,
        language: mine.language,
        pronunciation: 'ni2 hao3');
    mine = (await MySentenceStore.load('me')).single;
    expect(mine.pronunciation, 'ní hǎo');

    await MyWordStore.add('me',
        language: '중국어', word: '卖', meaning: '팔다', pronunciation: 'mai4');
    expect((await MyWordStore.load('me')).single.pronunciation, 'mài');

    final imported = tidyImported(
      [const ImportedSentence(text: '谢谢', pronunciation: 'xie4xie5')],
      saved: const [],
      language: '중국어',
    ).single;
    expect((imported.language, imported.pronunciation), ('중국어', 'xièxie'));
  });

  test('처음 고르는 중국어 문장에는 병음과 한글이 다 있고, 병음으로도 찾는다', () {
    for (final s in starterSentencesFor('중국어')) {
      expect(s.pronunciation, matches(RegExp(r'^[a-zà-ǜ ]+ \([가-힣 ]+\)$')),
          reason: s.text);
      // 낱글자마다 음절이 하나씩이다.
      final hanzi = s.text.runes.where((r) => r >= 0x4E00 && r < 0x9FFF).length;
      final marks = RegExp('[āáǎàēéěèīíǐìōóǒòūúǔùǖǘǚǜ]')
          .allMatches(s.pronunciation)
          .length;
      expect(marks, inInclusiveRange(hanzi - 2, hanzi), reason: s.text);
    }
    final coffee = starterSentencesFor('중국어')[1];
    expect(searchMatcher('qing gei wo')!(coffee.pronunciation), isTrue);
    expect(searchMatcher('kafei')!(coffee.pronunciation), isTrue);
    expect(searchMatcher('카페이')!(coffee.pronunciation), isTrue);
  });

  test('병음이 붙어도 뜻과 같은 소리는 게임에서 가린다', () {
    MyWord word(String text, String meaning, String sound) => MyWord(
          id: text,
          language: '중국어',
          word: text,
          meaning: meaning,
          pronunciation: sound,
          addedAt: DateTime(2026),
        );
    expect(
        wordGamePronunciationHint(word('妈妈', '마마, 엄마', 'māma (마마)')), isEmpty);
    expect(wordGamePronunciationHint(word('买', '사다', 'mǎi (마이)')), 'mǎi (마이)');
  });
}
