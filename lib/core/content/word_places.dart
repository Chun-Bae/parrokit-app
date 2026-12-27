import 'package:parrokit/core/content/clip_sentence_match.dart';
import 'package:parrokit/core/content/default_conversation_sentences.dart';
import 'package:parrokit/core/content/my_word_store.dart';
import 'package:parrokit/core/content/text_language.dart';
import 'package:parrokit/core/content/word_base_form.dart';
import 'package:parrokit/core/content/word_game.dart';

/// 단어 하나가 나오는 곳: 내 문장과 클립 자막 줄.
///
/// 단어 상세에는 예문만 있고 그 문장이나 클립으로 가는 길이 없었다. 보관함 검색은
/// 글자가 든 것만 찾아 go를 치면 good·ago가 나오고 went는 안 나왔다(손님 눈 목록 41
/// '거3', 12-27).
class WordPlaces {
  const WordPlaces({this.sentences = const [], this.lines = const []});

  final List<DefaultConversationSentence> sentences;
  final List<ClipSegmentRef> lines;

  int get length => sentences.length + lines.length;
}

/// 한 번에 볼 글의 수. 이만큼 보고 화면에 차례를 넘긴다 - 클립이 많으면 자막이
/// 만 줄이 넘는다.
const _batch = 400;

/// [word]가 나오는 [sentences]와 [lines]. 적힌 꼴 그대로 나온 것이 먼저다.
///
/// 꼴이 바뀐 것(go의 went, 食べる의 食べた)도 찾는다. 바뀐 꼴로 담은 단어
/// (coffees, 食べます)는 원형으로도 찾는다.
Future<WordPlaces> findWordPlaces(
  MyWord word, {
  required List<DefaultConversationSentence> sentences,
  required List<ClipSegmentRef> lines,
}) async {
  final forms = [
    word.word,
    ...{...baseFormsOf(word.word, language: word.language)}
  ];
  final adjective = wordMeaningKind(word.meaning) == WordMeaningKind.modifier;
  var checked = 0;
  Future<List<T>> pick<T>(Iterable<T> all, String Function(T) textOf) async {
    final found = [for (final _ in forms) <T>[]];
    for (final one in all) {
      if (++checked % _batch == 0) await Future<void>.delayed(Duration.zero);
      final at = forms.indexWhere((form) =>
          blankOutWord(textOf(one), form,
              language: word.language, adjective: adjective) !=
          null);
      if (at >= 0) found[at].add(one);
    }
    return [for (final some in found) ...some];
  }

  return WordPlaces(
    sentences: await pick(
        sentences.where((s) => s.language == word.language), (s) => s.text),
    // 자막 줄에는 언어가 없다. 다른 언어인 것이 분명한 줄은 뺀다(先生은 중국어
    // 자막에도 나온다).
    lines: await pick(
        lines.where((l) =>
            likelyLanguages(l.original, language: word.language).isEmpty),
        (l) => l.original),
  );
}

/// 바뀐 꼴일 수 있는 [word]의 원형 후보. 원형이면 대개 비어 있다.
List<String> baseFormsOf(String word, {required String language}) {
  final text = wordGameSpokenText(word);
  if (canGuessBaseForm(language)) {
    return [
      if (englishIrregularBaseOf(text) case final base?) base,
      ...guessBaseForms(text),
    ];
  }
  if (language.trim() != '일본어') return const [];
  final stem = _polite.firstMatch(text)?.group(1);
  if (stem == null || stem.isEmpty) return const [];
  if (stem.endsWith('し')) {
    final noun = stem.substring(0, stem.length - 1);
    // します는 する, 話します는 話す, 勉強します는 勉強する.
    return noun.isEmpty ? const ['する'] : ['$nounす', '$nounする'];
  }
  final last = stem[stem.length - 1];
  final row = _iRow.indexOf(last);
  return [
    // 行きます → 行く. 起きます·見ます처럼 る가 붙는 말도 있어 둘 다 본다.
    if (row >= 0) stem.substring(0, stem.length - 1) + _uRow[row],
    '$stemる',
  ];
}

final _polite = RegExp(r'^(.*?)(?:ます|ました|ません|ませんでした|ましょう)$');
const _iRow = 'いきぎちにびみり';
const _uRow = 'うくぐつぬぶむる';
