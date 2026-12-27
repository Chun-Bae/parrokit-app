// 모은 단어로 하는 게임의 문제 만들기(2026-12-10, 사용자 요청).
//
// 게임은 모두 '보기 가운데 하나 고르기' 꼴이다. 무엇을 보여 주고 무엇을
// 고르게 하느냐만 다르다.
//
// - 예문 빈칸 채우기: 예문에서 그 단어를 비우고, 단어를 고른다
// - 뜻 고르기: 단어를 보여 주고, 뜻을 고른다
// - 듣고 고르기: 단어를 읽어 주고(글은 감춘다), 뜻을 고른다
// - OX 퀴즈: 단어와 뜻 한 쌍을 보여 주고, 맞는 짝인지 고른다
//
// 고르지 않는 게임도 둘 있다(사용자 요청 2026-12-10).
//
// - 뜻 그대로 쓰기·스펠링 쓰기: 답을 글로 적는다([WordTypingQuestion])
// - 카드 짝 맞추기: 단어 카드와 뜻 카드를 짝짓는다([WordMatchCard])
//
// 화면은 여기서 만든 [WordGameQuestion]만 받아 그린다. 뽑는 차례는 복습할
// 때가 된 단어가 먼저다 — 게임도 복습이 되게 하려는 것이다. 어느 단어가
// 복습할 때인지는 여기서 판단하지 않고 받는다(기한 판단은
// `word_review_entry.dart` 한 곳에만 둔다).

import 'dart:collection';
import 'dart:math';

import 'package:flutter/foundation.dart';

import 'package:parrokit/core/content/latin_accents.dart';
import 'package:parrokit/core/content/meaning_list.dart';
import 'package:parrokit/core/content/my_word_store.dart';
import 'package:parrokit/core/content/word_base_form.dart';

/// 한 판에 내는 문제 수.
const int wordGameQuestionCount = 10;

/// 문제 하나에 두는 보기 수(정답 포함). 단어가 모자라면 이보다 적다.
const int wordGameChoiceCount = 4;

/// 빈칸 자리에 적는 글. 길이로 답이 드러나지 않게 늘 같은 길이다.
const String wordGameBlank = '_____';

/// 보기 가운데 하나를 고르는 문제 하나.
@immutable
class WordGameQuestion {
  const WordGameQuestion({
    required this.wordId,
    required this.prompt,
    required this.choices,
    required this.answerIndex,
    this.hint = '',
    this.hintReveal = '',
    this.reveal = '',
    this.speak = '',
    this.wrongNote = '',
    this.rightNote = '',
    this.recap,
    this.say = '',
    this.choicesKeepOrder = false,
  });

  /// 묻는 단어의 id.
  final String wordId;

  /// 크게 보여 주는 글(빈칸이 든 예문, 또는 단어). 듣는 문제는 빈 글이다.
  final String prompt;

  /// 그 아래 작게 적는 글(예문의 해석). 없으면 빈 글.
  final String hint;

  /// 답한 뒤에 [hint] 자리에 보여 주는 글. 없으면 [hint]를 그대로 둔다.
  ///
  /// 해석에 그 단어가 그대로 들었으면 답이 보여서 [hint]는 그 자리를 비운다
  /// (`_____을 샀다`). 답한 뒤에는 예문의 빈칸이 채워지는데 해석만 빈칸으로
  /// 남아 있었다(손님 눈 목록 10 '투', 12-24 에뮬레이터). 채운 해석을 싣는다.
  final String hintReveal;

  /// 보기.
  final List<String> choices;

  /// [choices]에서 정답의 자리.
  final int answerIndex;

  /// 답한 뒤에 보여 주는 글(빈칸을 채운 예문, 듣는 문제의 단어). 없으면 빈 글.
  final String reveal;

  /// 읽어 줄 글. 있으면 듣는 문제다 — 화면은 글 대신 듣기 단추를 둔다.
  final String speak;

  /// 틀렸을 때 '정답은 …' 대신 적는 말. 없으면 빈 글. 보기가 '맞아요/아니에요'
  /// 같은 것이면 '정답은 아니에요'가 말이 안 되어서 둔다.
  final String wrongNote;

  /// 맞혔을 때 화면 읽기에 덧붙일 말. 없으면 빈 글(2026-12-13). 화면에는
  /// [reveal]로 보이는 것을 말로도 알린다 - OX 퀴즈에서 틀린 짝을 '아니에요'로
  /// 맞히면 화면에는 제 뜻이 뜨는데, 화면 읽기는 '맞았어요!'만 했다.
  final String rightNote;

  /// 결과 화면의 틀린 줄에 적는 (왼쪽, 오른쪽). 없으면 문제 글과 정답을 적는다.
  final (String, String)? recap;

  /// 답한 뒤에 듣기 단추로 들려줄 글(그 단어, 빈칸 문제는 채운 예문). 없으면
  /// 단추를 두지 않는다. 듣는 문제는 [speak]의 단추가 이미 있어 비워 둔다.
  final String say;

  /// 보기의 자리가 뜻인지(`맞아요` / `아니에요`). 그런 보기는 섞지 않는다.
  final bool choicesKeepOrder;

  String get answer => choices[answerIndex];

  /// 보기의 자리만 섞은 같은 문제. 틀린 문제를 다시 풀 때 쓴다(2026-12-13) -
  /// 보기가 같은 자리에 있으면, 방금 표시된 정답의 자리를 기억해서 고른다.
  /// [choicesKeepOrder]인 문제는 그대로다.
  WordGameQuestion withShuffledChoices(Random random) {
    if (choicesKeepOrder) return this;
    final order = [for (var i = 0; i < choices.length; i++) i]..shuffle(random);
    return WordGameQuestion(
      wordId: wordId,
      prompt: prompt,
      choices: [for (final i in order) choices[i]],
      answerIndex: order.indexOf(answerIndex),
      hint: hint,
      hintReveal: hintReveal,
      reveal: reveal,
      speak: speak,
      wrongNote: wrongNote,
      rightNote: rightNote,
      recap: recap,
      say: say,
    );
  }
}

/// [text]에서 [word]가 나오는 자리를 모두 [wordGameBlank]로 바꾼다. 한 군데도
/// 못 찾으면 null.
///
/// 글자 그대로(대소문자 무시) 찾고, 영어는 꼴이 바뀐 낱말(runs·running → run,
/// went → go)도 찾는다. 여러 낱말로 된 말(give up)도 낱말의 꼴이 바뀌어 이어진
/// 자리(gave up)를 통째로 비운다. 알파벳 낱말은 다른 낱말의 일부(art ⊂ start)를
/// 비우지 않는다.
///
/// 일본어는 글자 그대로 든 것이 없을 때 꼴이 바뀌어도 그대로인 앞부분으로
/// 찾는다(食べる → 食べた의 食べ, 書く → 書いた의 書, [japaneseInflectionStem]).
/// 그 앞부분만 비운다.
///
/// 단어에 붙인 덧말과 틀 표시('run (v.)', 'be good at ~', '食べる(たべる)',
/// '喜欢 (xǐhuan)')는 예문에 없다. 적힌 그대로 못 찾으면 그것을 떼고
/// ([wordGameSpokenText]) 다시 찾는다(2026-12-12).
///
/// [adjective]는 그 단어가 꾸미는 말인지다(뜻의 꼴로 안다). 그럴 때만 영어의
/// 비교급·최상급(bigger, happiest)을 그 단어의 꼴로 본다 - 아무 단어에나 보면
/// teach를 묻는데 teacher가, work를 묻는데 worker가 비워진다(2026-12-12).
String? blankOutWord(
  String text,
  String word, {
  required String language,
  bool adjective = false,
}) =>
    _blankOutWord(text, word, language, () => adjective);

/// [blankOutWord]와 같되, 꾸미는 말인지를 **필요할 때만** 묻는다([isAdjective]).
/// 비교급·최상급으로 보이는 낱말이 그 단어와 맞을 때만 부른다 - 문제를 만드는
/// 쪽은 그때만 단어의 뜻을 읽는다(단어가 수천 개일 때 뜻을 전부 읽지 않게).
String? _blankOutWord(
  String text,
  String word,
  String language,
  bool Function() isAdjective,
) {
  final target = word.trim();
  // 예문이 비었으면 아래에서 찾을 것이 없어 저절로 null이 된다.
  if (target.isEmpty) return null;
  // 因为…所以…, so ... that 같은 틀 말은 조각마다 비운다(2026-12-13). 조각이
  // 하나뿐인 것(Well..., …因为)은 아래에서 그대로 찾는다.
  final frame = _asFrame(target);
  if (frame != null) {
    final framed = _blankFrame(text, frame, language);
    if (framed != null) return framed;
  }
  final asWritten = _blankOut(text, target, language, isAdjective);
  if (asWritten != null) return asWritten;
  final bare = wordGameSpokenText(target);
  if (bare != target) {
    final withoutNote = _blankOut(text, bare, language, isAdjective);
    if (withoutNote != null) return withoutNote;
  }
  // 영국·미국 철자가 다르게 적혔으면(colour를 묻는데 예문은 color) 다른 철자로
  // 찾는다(2026-12-13). 적은 답을 견줄 때와 같게 본다([_americanSpelling]).
  for (final other in _otherSpellings(bare)) {
    final found = _blankOut(text, other, language, isAdjective);
    if (found != null) return found;
  }
  // to borrow로 모았으면 Can I borrow your pen?에서 borrow를 찾는다
  // (2026-12-13). 적은 답을 견줄 때와 같게 본다([_withoutInfinitiveTo]).
  final withoutTo = _withoutInfinitiveTo(bare);
  if (withoutTo != null) {
    final found = _blankOut(text, withoutTo, language, isAdjective);
    if (found != null) return found;
  }
  // make up one's mind로 모았으면 I made up my mind에서 찾는다(2026-12-13).
  // 사전의 one's·oneself는 예문에서 my·his·ourselves 따위로 바뀐다.
  for (final form in _personalForms(withoutTo ?? bare)) {
    final found = _blankOut(text, form, language, isAdjective);
    if (found != null) return found;
  }
  // 줄인 말(can't)과 풀어 쓴 말(cannot·can not)은 서로 찾는다(2026-12-13).
  // 자막에서 can't로 모았는데 예문은 I cannot swim이면 빈칸 문제가 안 났다.
  // 꼴을 바꿔 찾지 않는다 - don't를 묻는데 did not을 비우면 때가 어긋난다.
  if (canGuessBaseForm(language)) {
    for (final form in _contractionForms(bare)) {
      final pattern = _wordPattern(form);
      if (pattern.hasMatch(text)) {
        return text.replaceAll(pattern, wordGameBlank);
      }
    }
  }
  return null;
}

/// 영어 줄인 말과 풀어 쓴 말([word]가 한쪽이면 다른 쪽들). 아니면 빈 목록.
List<String> _contractionForms(String word) {
  final lower = word.trim().toLowerCase().replaceAll('’', "'");
  final fixed = _contractionTable[lower];
  if (fixed != null) return fixed;
  final reverse = [
    for (final MapEntry(key: short, value: longs) in _contractionTable.entries)
      if (longs.contains(lower)) short,
  ];
  if (reverse.isNotEmpty) return reverse;
  final notMatch = _endsWithNot.firstMatch(lower);
  if (notMatch != null) return ['${notMatch[1]} not'];
  final apostrophe = _shortEnding.firstMatch(lower);
  // 이름 뒤의 's는 대개 '~의'다(Tom's book). 's·'d는 가리키는 말 뒤에서만 푼다.
  if (apostrophe != null &&
      (!const {'s', 'd'}.contains(apostrophe[2]) ||
          _pronounsBeforeShort.contains(apostrophe[1]))) {
    return [
      for (final long in _shortEndings[apostrophe[2]]!)
        '${apostrophe[1]} $long',
    ];
  }
  final spelled = _spelledNot.firstMatch(lower);
  if (spelled != null) return ["${spelled[1]}n't"];
  return const [];
}

/// 규칙을 따르지 않는 줄인 말 → 풀어 쓴 말.
const Map<String, List<String>> _contractionTable = {
  "can't": ['cannot', 'can not'],
  "won't": ['will not'],
  "shan't": ['shall not'],
  "let's": ['let us'],
  "i'm": ['i am'],
  'gonna': ['going to'],
  'wanna': ['want to'],
  'gotta': ['got to'],
};

final RegExp _endsWithNot = RegExp(r"^([a-z]+)n't$");
final RegExp _spelledNot = RegExp(r'^([a-z]+) not$');
final RegExp _shortEnding = RegExp(r"^([a-z]+)'(re|s|ve|ll|d)$");

/// 's·'d를 풀어 쓸 수 있는 앞말.
const Set<String> _pronounsBeforeShort = {
  'i',
  'you',
  'he',
  'she',
  'it',
  'we',
  'they',
  'that',
  'this',
  'there',
  'here',
  'what',
  'who',
  'where',
  'when',
  'how',
  'why',
};

/// 줄인 끝 → 풀어 쓴 말('s는 is·has, 'd는 would·had).
const Map<String, List<String>> _shortEndings = {
  're': ['are'],
  's': ['is', 'has'],
  've': ['have'],
  'll': ['will'],
  'd': ['would', 'had'],
};

/// 틀 말의 빈 자리 표시: 말줄임표(…·⋯)나 점 둘 이상.
final RegExp _ellipsis = RegExp(r'\s*(?:[…⋯]+|\.{2,})\s*');

/// 영어 교과서식 자리 글자 A·B(both A and B, either A or B).
final RegExp _placeA = RegExp(r"(?<![A-Za-z'’])A(?![A-Za-z'’])");
final RegExp _placeB = RegExp(r"(?<![A-Za-z'’])B(?![A-Za-z'’])");

/// 일본어 틀의 빈 자리 표시(〜ば〜ほど). 로마자가 든 말은 보지 않는다 - 'be
/// interested in 〜ing'의 〜는 틀 표시다([_patternMark]).
final RegExp _waveDash = RegExp('[〜～]');
final RegExp _latinLetter = RegExp('[A-Za-z]');

/// [word]를 틀 말([_blankFrame]이 받는 꼴)로 바꾼 것. 틀 말이 아니면 null
/// (2026-12-13).
///
/// - 말줄임표가 든 말(因为…所以…)은 그대로.
/// - A와 B가 둘 다 따로 선 말(both A and B, not A but B)은 A·B를 빈 자리로
///   본다. 하나만 있는 것(plan A, vitamin B)은 말의 일부다.
/// - 로마자 없이 〜가 둘 이상인 말(〜ば〜ほど)은 〜를 빈 자리로 본다.
String? _asFrame(String word) {
  if (_ellipsis.hasMatch(word)) return word;
  if (_placeA.hasMatch(word) && _placeB.hasMatch(word)) {
    return word.replaceAll(_placeA, '…').replaceAll(_placeB, '…');
  }
  if (!_latinLetter.hasMatch(word) && _waveDash.allMatches(word).length >= 2) {
    return word.replaceAll(_waveDash, '…');
  }
  return null;
}

/// 틀 말 [frame](因为…所以…, 越…越…, not only ... but also)의 조각들이
/// [text]에 차례대로 든 자리를 조각마다 비운 글(2026-12-13). 조각 사이에는
/// 한 글자 이상 [_frameGapMax]자 이하가 낀다. 조각이 둘이 안 되거나 못
/// 찾으면 null.
///
/// 중국어 문법 낱말은 사전에서 이렇게 적는다. 전에는 글자 그대로 찾아 예문
/// (因为下雨，所以我没去)에서 못 찾았고, 빈칸 문제로 나지 않았다.
String? _blankFrame(String text, String frame, String language) {
  final parts = [
    for (final part in frame.split(_ellipsis))
      if (part.trim().isNotEmpty) part.trim(),
  ];
  if (parts.length < 2) return null;
  // 사이에 낀 글에는 띄어쓰기 말고 글자가 하나는 있어야 한다 - so ... that이
  // I left early so that I could rest의 so that(접속사)을 비웠다(2026-12-13).
  final pattern = RegExp(
      parts
          .map((part) => '(${_wordPattern(part).pattern})')
          .join('(\\s*\\S[\\s\\S]{0,${_frameGapMax - 1}}?)'),
      caseSensitive: false);
  final match = pattern.firstMatch(text);
  if (match != null) {
    final buffer = StringBuffer(text.substring(0, match.start));
    for (var i = 1; i <= match.groupCount; i++) {
      // 홀수 묶음이 조각, 짝수 묶음이 사이에 낀 글이다.
      buffer.write(i.isOdd ? wordGameBlank : match[i]);
    }
    buffer.write(text.substring(match.end));
    return buffer.toString();
  }
  // 영어는 조각의 낱말이 꼴이 바뀌어 들 수 있다(prefer A to B ← I preferred
  // tea to coffee, spend A on B ← spent).
  return canGuessBaseForm(language) ? _blankEnglishFrame(text, parts) : null;
}

/// 영어 틀 말의 조각들([parts])을, 낱말마다 꼴이 바뀐 것([_isEnglishFormOf])도
/// 받아 [text]에서 차례대로 찾아 조각마다 비운 글(2026-12-13). 조각 사이에는
/// 띄어쓰기 말고 글자가 있어야 하고 [_frameGapMax]자를 넘지 않는다. 못 찾으면
/// null.
String? _blankEnglishFrame(String text, List<String> parts) {
  final words = [
    for (final part in parts) part.toLowerCase().split(_spaces),
  ];
  final tokens = _englishToken.allMatches(text).toList();
  // [p]번째 조각부터, [from]번째 낱말 뒤에서, 앞 조각이 [prevEnd]에서 끝났을 때
  // 조각마다 (처음, 끝) 자리.
  List<(int, int)>? search(int p, int from, int prevEnd) {
    if (p == words.length) return const [];
    final need = words[p];
    for (var t = from; t + need.length <= tokens.length; t++) {
      final start = tokens[t].start;
      if (p > 0) {
        final gap = text.substring(prevEnd, start);
        if (gap.length > _frameGapMax) break;
        if (gap.trim().isEmpty) continue;
      }
      var fits = true;
      for (var k = 0; k < need.length && fits; k++) {
        fits = _isEnglishFormOf(tokens[t + k][0]!, need[k]) &&
            (k == 0 ||
                text
                    .substring(tokens[t + k - 1].end, tokens[t + k].start)
                    .trim()
                    .isEmpty);
      }
      if (!fits) continue;
      final end = tokens[t + need.length - 1].end;
      final rest = search(p + 1, t + need.length, end);
      if (rest != null) return [(start, end), ...rest];
    }
    return null;
  }

  final spans = search(0, 0, 0);
  if (spans == null) return null;
  final buffer = StringBuffer();
  var at = 0;
  for (final (start, end) in spans) {
    buffer
      ..write(text.substring(at, start))
      ..write(wordGameBlank);
    at = end;
  }
  buffer.write(text.substring(at));
  return buffer.toString();
}

/// 틀 말의 조각 사이에 낄 수 있는 가장 긴 글.
const int _frameGapMax = 40;

final RegExp _onesMark = RegExp(r"\bone(?:['’]s|self)\b", caseSensitive: false);

/// [phrase]의 one's·oneself를 사람마다의 꼴로 바꾼 것들. 없으면 빈 목록.
List<String> _personalForms(String phrase) {
  if (!_onesMark.hasMatch(phrase)) return const [];
  return [
    for (final (possessive, reflexive) in const [
      ('my', 'myself'),
      ('your', 'yourself'),
      ('his', 'himself'),
      ('her', 'herself'),
      ('its', 'itself'),
      ('our', 'ourselves'),
      ('your', 'yourselves'),
      ('their', 'themselves'),
    ])
      phrase.replaceAllMapped(_onesMark,
          (m) => m[0]!.toLowerCase().endsWith('self') ? reflexive : possessive),
  ];
}

/// 미국 철자를 영국 철자로 바꿀 때 뺄 것: 미국 쪽 글이 다른 뜻으로 흔히 쓰인다
/// (check는 '확인', tire는 '지치다', curb는 '억제').
const Set<String> _americanOnly = {'check', 'tire', 'curb', 'practic'};

/// [word]의 다른 철자들(영국 철자면 미국 철자, 미국 철자면 영국 철자). 표
/// ([_britishPrefixes])에 없는 말이면 빈 목록.
List<String> _otherSpellings(String word) {
  final lower = word.toLowerCase();
  final american = _americanSpelling(lower);
  final others = <String>{if (american != lower) american};
  for (final MapEntry(key: uk, value: us) in _britishPrefixes.entries) {
    if (_americanOnly.contains(us)) continue;
    // 영국 철자가 미국 철자보다 길고 그것으로 시작하면(enrol→enroll의 반대가
    // 아니라 colour·color처럼) 미국 철자로 시작하는 낱말을 영국 철자로 바꾼다.
    if (american.startsWith(us) &&
        !(uk.length > us.length && american.startsWith(uk))) {
      final british = uk + american.substring(us.length);
      if (british != lower) others.add(british);
    }
  }
  return others.toList();
}

/// 단어 [word]에서 덧말(괄호)과 틀 표시('~', '~ing')를 뗀 글. 읽어 줄 때와
/// 예문에서 찾을 때 쓴다. 떼면 남는 것이 없으면 그대로 돌려준다.
///
/// 'run (v.)'를 그대로 읽으면 'run v'가 되고, '食べる(たべる)'는 두 번 읽고,
/// '喜欢 (xǐhuan)'은 병음을 글자대로 읽는다(2026-12-12).
String wordGameSpokenText(String word) {
  final text = word.trim();
  final bare = _meaningForms(text).last.replaceAll(_spaces, ' ').trim();
  return bare.isEmpty ? text : bare;
}

/// [text]에서 [target](앞뒤 빈칸을 뗀 단어)이 나오는 자리를 비운다.
String? _blankOut(
    String text, String target, String language, bool Function() isAdjective) {
  final japanese = language.trim() == '일본어';
  // 가나 짧은 말(いる·いい·なる)은 그대로 든 꼴도 표의 앞뒤로 본다 - 글자
  // 그대로 찾으면 いいえ·なるほど 안에서 걸렸다(2026-12-13).
  final exact = japanese && _japaneseShortVerbs.containsKey(target)
      ? _japaneseShortVerbs[target]!
      : japanese && _oneKanji.hasMatch(target)
          ? RegExp('$_notAfterKanji${_wordPattern(target).pattern}'
              '$_notBeforeKanji$_japaneseAfterNoun')
          : _wordPattern(target);
  var found = false;
  var result = text.replaceAllMapped(exact, (_) {
    found = true;
    return wordGameBlank;
  });

  if (canGuessBaseForm(language)) {
    // 예문의 낱말은 악센트 없이 적혔을 수 있다(jalapeño를 묻는데 jalapenos).
    final lower = foldAccents(target.toLowerCase());
    result = result.replaceAllMapped(RegExp(r"[A-Za-z]+"), (m) {
      final token = m.group(0)!;
      if (guessBaseForms(token).contains(lower) ||
          _englishPluralBases(token).contains(lower) ||
          (_englishComparedBases(token).contains(lower) && isAdjective())) {
        found = true;
        return wordGameBlank;
      }
      return token;
    });
    // 규칙대로 바뀌지 않는 꼴(went·bought·children)은 위에서 못 찾는다. 그대로
    // 든 것도, 규칙대로 바뀐 것도 없을 때만 본다 - 'I have had enough'에서
    // have와 had를 둘 다 비우지 않는다.
    if (!found) {
      result = text.replaceAllMapped(RegExp(r"[A-Za-z]+"), (m) {
        final token = m.group(0)!;
        if (englishIrregularBaseOf(token) == lower) {
          found = true;
          return wordGameBlank;
        }
        return token;
      });
    }
    // 여러 낱말로 된 말(give up)은 위의 낱말 하나짜리 규칙에 걸리지 않는다.
    // 낱말의 꼴이 바뀌어 이어진 자리(gave up, giving up)를 통째로 비운다.
    final phrase = _blankEnglishPhrase(result, lower);
    if (phrase != null) {
      found = true;
      result = phrase;
    }
    // 구동사는 말할 때 사이에 다른 말이 끼는 일이 많다(pick me up, turn it
    // off). 붙어 있는 자리가 없을 때만 찾는다.
    if (!found) {
      final apart = _blankSeparatedPhrasalVerb(text, lower);
      if (apart != null) {
        found = true;
        result = apart;
      }
    }
  }
  if (!found && japanese && !_japaneseShortVerbs.containsKey(target)) {
    final stem = japaneseInflectionStem(target);
    if (stem != null) {
      // 바로 뒤에 바뀐 끝이 이어져야 한다. する로 끝나는 말은 する의 꼴
      // (し·す·さ·せ), 한자 뒤에 가나가 남은 앞부분(食べ)은 히라가나, 한자만
      // 남았거나(書) 한자가 아예 없는 앞부분(たべ)은 그 끝 가나가 바뀌는
      // 글자들이다 - 한자가 없으면 다른 말과 겹치기 쉬워 더 좁게 본다.
      final ending = target.substring(stem.length);
      final next = ending == 'する'
          ? '[しすさせ]'
          : _kanji.hasMatch(stem) && _hiragana.hasMatch(stem[stem.length - 1])
              ? _hiraganaClass
              : _japaneseNextOf(ending);
      // 이어 붙는 꼴(行き·思い) 바로 뒤가 한자면 이름꼴 낱말이다(行き先·思い出·
      // 書き方). 그 안은 비우지 않는다(2026-12-13).
      final link = _japaneseNounLinks[ending];
      final notNoun = link == null ? '' : '(?![$link][\u4E00-\u9FFF\u3005])';
      // 앞부분이 한자 한 글자면 앞에 한자가 붙지 않아야 한다(電話して의 話,
      // 気持ち의 持는 話す·持つ가 아니다).
      final alone = _oneKanji.hasMatch(stem) ? _notAfterKanji : '';
      result = text.replaceAllMapped(
          RegExp('$alone${RegExp.escape(stem)}(?=$next)$notNoun'), (_) {
        found = true;
        return wordGameBlank;
      });
    }
  }
  return found ? result : null;
}

/// 가나 두 글자로 된 움직임 말(いる·ある)의 바뀐 꼴을 찾는 식(2026-12-13).
///
/// 앞부분이 한 글자뿐이라 [japaneseInflectionStem]으로는 못 찾는다(어디에나
/// 걸린다). 대신 자주 쓰는 꼴을 통째로 적고, 앞뒤를 좁게 본다: 앞은 글의 처음,
/// 부호, 띄어쓰기, 조사 따위(家に·猫が·まだ)여야 하고, 뒤는 글의 끝, 가나가 아닌
/// 글자, 조사 따위여야 한다(ます꼴 뒤의 か는 받는다 — いますか). 書いて·
/// いたずら·ありがとう·あったかい는 그래서 안 걸린다.
final Map<String, RegExp> _japaneseShortVerbs = {
  for (final MapEntry(key: word, value: forms) in const {
    'いる': [
      'いなかった',
      'いました',
      'いません',
      'います',
      'いれば',
      'いない',
      'いよう',
      'いた',
      'いて',
      'いろ'
    ],
    'ある': ['ありました', 'ありません', 'あります', 'あれば', 'あろう', 'あった', 'あって'],
    // なる는 꾸미는 말 뒤에 붙어 쓴다(きれいになった·寒くなります, 2026-12-13).
    // 앞에 く도 받는다. する·くる는 넣지 않았다 - した(下)·したがって·
    // きたない처럼 다른 말과 글자가 같다.
    'なる': [
      'ならなかった',
      'なりました',
      'なりません',
      'なります',
      'なりたい',
      'ならない',
      'なれば',
      'なろう',
      'なった',
      'なって'
    ],
    // いい(좋다)는 꼴이 よ로 바뀐다(よかった·よくない, 2026-12-13). よく 하나는
    // '자주'와 같아 넣지 않았다. 앞에 すごく·あまり의 く·り도 받는다.
    'いい': ['よくなかった', 'よかった', 'よくない', 'よければ', 'よくて', 'よさそう'],
    'ない': ['なかった', 'なければ', 'なくて', 'なさそう'],
    // する(2026-12-13): 宿題をした·何もしない. したがって(따라서)의 した는
    // 뒤를 보고 거른다([_shortWordNotThen]). 앞에 そう·早く의 う·く도 받고,
    // の 뒤는 안 받는다(机のした는 下를 가나로 적은 것이다).
    'する': [
      'しなかった',
      'しました',
      'しません',
      'します',
      'したい',
      'しない',
      'しよう',
      'すれば',
      'した',
      'して',
      'しろ'
    ],
    // くる(2026-12-13): 友達がきた·帰ってきた. できた(出来る)의 きた는 앞의 で로
    // 거르고, きたない(汚い)는 뒤로 거른다. て 뒤(帰ってきた)도 받는다.
    'くる': [
      'こなかった',
      'きました',
      'きません',
      'きます',
      'くれば',
      'こない',
      'こよう',
      'きた',
      'きて',
      'こい'
    ],
  }.entries)
    word: RegExp('(?:(?<![^'
        '${'にがはもでとをへやらねよかのだ'.replaceAll(_shortWordNotAfter[word] ?? '_', '')}'
        '、。！？「」『』\\s　${_shortWordAlsoAfter[word] ?? ''}])'
        '(?:${forms.join('|')})'
        // 그대로 든 꼴(いる·なる)은 뒤만 본다 - どうなる·もういる처럼 앞에 무엇이
        // 와도 그 말이다. 뒤를 보면 なるほど·いいえ·あるいは 안에서 안 걸린다.
        '|${RegExp.escape(word)})'
        // て꼴 뒤의 いる·おく·ある·くる·ください도, ば꼴 뒤의 무엇이든 받는다
        // (なっています·よければどうぞ).
        '(?=\$|[^\u3041-\u3096]|[のよねがはもとけでにへやなぞさわ]|(?<=ます)か|'
        '(?<=て)[いおあく]|(?<=ば))'
        '${_shortWordNotThen[word] ?? ''}'),
};

/// 가나 짧은 말마다 앞에 더 받는 글자: 寒くなる의 く, すごくいい·あまりよくない의
/// く·り.
const Map<String, String> _shortWordAlsoAfter = {
  'なる': 'く',
  'いい': 'くり',
  'する': 'うく',
  'くる': 'て',
};

/// 가나 짧은 말마다 바로 뒤에 오면 안 되는 것: したがって(따라서),
/// きたない(汚い).
const Map<String, String> _shortWordNotThen = {
  'する': '(?!がって)',
  'くる': '(?!ない|なく|なかっ)',
};

/// 가나 짧은 말마다 앞에 와도 안 받는 조사: 机のした(下), できた(出来た).
const Map<String, String> _shortWordNotAfter = {'する': 'の', 'くる': 'で'};

final RegExp _englishToken = RegExp(r'[A-Za-z]+');
final RegExp _spaces = RegExp(r'\s+');
final RegExp _onlySpaces = RegExp(r'^\s+$');

/// 영어 낱말 [token]이 [base](소문자)의 꼴인지: 그대로이거나, 규칙대로 바뀐
/// 꼴(gives·giving)이거나, 규칙을 따르지 않는 꼴(gave)이다.
bool _isEnglishFormOf(String token, String base) {
  final lower = token.toLowerCase();
  return lower == base ||
      guessBaseForms(lower).contains(base) ||
      englishIrregularBaseOf(lower) == base;
}

/// 여러 낱말로 된 영어 말 [phrase](소문자, give up)가 [text]에 낱말의 꼴이
/// 바뀌어 든 자리(gave up, giving up)를 통째로 비운다. 없으면 null
/// (2026-12-11).
///
/// 구동사는 예문에 꼴이 바뀌어 드는 일이 더 많아서, 그대로만 찾으면 그런
/// 단어가 빈칸 문제로 나지 않는다. 낱말들이 띄어쓰기만 사이에 두고 차례대로
/// 이어져야 한다 - 사이에 다른 말이 낀 꼴(looked it up)은
/// [_blankSeparatedPhrasalVerb]가 찾는다.
String? _blankEnglishPhrase(String text, String phrase) {
  final parts = phrase.split(_spaces);
  if (parts.length < 2) return null;
  final tokens = _englishToken.allMatches(text).toList();
  bool fitsAt(int at) {
    for (var j = 0; j < parts.length; j++) {
      final token = tokens[at + j];
      if (!_isEnglishFormOf(token.group(0)!, parts[j])) return false;
      if (j > 0 &&
          !_onlySpaces
              .hasMatch(text.substring(tokens[at + j - 1].end, token.start))) {
        return false;
      }
    }
    return true;
  }

  final out = StringBuffer();
  var copied = 0;
  var at = 0;
  while (at + parts.length <= tokens.length) {
    if (!fitsAt(at)) {
      at++;
      continue;
    }
    out
      ..write(text.substring(copied, tokens[at].start))
      ..write(wordGameBlank);
    copied = tokens[at + parts.length - 1].end;
    at += parts.length;
  }
  if (copied == 0) return null;
  out.write(text.substring(copied));
  return out.toString();
}

/// 구동사에서 움직임 말과 떨어져 쓰일 수 있는 뒷말.
const Set<String> _separableParticles = {
  'up', 'down', 'off', 'on', 'out', 'in', 'away', 'back', 'over', 'through', //
  'around', 'round', 'apart', 'aside', 'together', 'along', 'across', 'forward',
};

/// 구동사 사이에 혼자 끼는 말: 대명사와 가리키는 말.
const Set<String> _phrasalGapPronouns = {
  'it', 'them', 'me', 'you', 'him', 'her', 'us', 'this', 'that', 'these', //
  'those', 'one', 'ones', 'all', 'both', 'some', 'everything', 'something',
  'anything', 'nothing', 'everyone', 'someone', 'anyone', 'everybody',
  'somebody', 'anybody', 'myself', 'yourself', 'himself', 'herself', 'itself',
  'ourselves', 'yourselves', 'themselves',
};

/// 구동사 사이에 여러 낱말이 낄 때 그 첫 낱말: 관사, 누구의 것인지, 가리키는
/// 말(the lights, your shoes, this form).
const Set<String> _phrasalGapStarters = {
  'the', 'a', 'an', 'my', 'your', 'his', 'her', 'its', 'our', 'their',
  'this', //
  'that', 'these', 'those', 'some', 'any', 'no', 'every', 'each', 'both', 'all',
};

/// 구동사 사이에 끼는 낱말의 수는 이만큼까지다(your wet shoes).
const int _phrasalGapMax = 3;

/// 두 낱말로 된 구동사 [phrase](소문자, pick up)가 [text]에 **사이에 다른 말을
/// 끼고** 든 자리(pick me up, turned the lights off)를 비운다. 움직임 말과
/// 뒷말을 따로 비우고 사이의 말은 둔다(`_____ me _____`). 없으면 null
/// (2026-12-13).
///
/// 말할 때는 이 꼴이 흔해서(자막의 Pick me up, Turn it off, Check it out),
/// 붙은 꼴만 찾으면 그런 문장에서 모은 구동사가 빈칸 문제로 나지 않는다.
/// 엉뚱한 자리를 비우지 않게 좁게 본다: 뒷말은 떨어져 쓰이는 것
/// ([_separableParticles])이어야 하고, 사이에는 대명사 하나나 이름 하나,
/// 대명사에 한 낱말이 더 붙은 것, 또는 관사·누구의 것으로 시작하는 낱말 두셋만
/// 온다. 낱말 사이에는 띄어쓰기만 있어야 한다(쉼표나 마침표를 건너지 않는다).
///
/// 낱말은 그렇게 놓였지만 구동사가 아닌 문장(Put it on the table, Give her up
/// to three days)은 가리지 못한다. 그 단어의 예문에서만 찾으니 드물다.
String? _blankSeparatedPhrasalVerb(String text, String phrase) {
  final parts = phrase.split(_spaces);
  if (parts.length != 2 || !_separableParticles.contains(parts[1])) return null;
  final tokens = _englishToken.allMatches(text).toList();
  String wordAt(int i) => tokens[i].group(0)!;
  bool spaceBefore(int i) =>
      _onlySpaces.hasMatch(text.substring(tokens[i - 1].end, tokens[i].start));

  // [at]번째 낱말이 움직임 말이면, 짝이 되는 뒷말의 자리. 없으면 -1.
  int particleFor(int at) {
    if (!_isEnglishFormOf(wordAt(at), parts[0])) return -1;
    for (var gap = 1; gap <= _phrasalGapMax; gap++) {
      final end = at + gap + 1;
      if (end >= tokens.length) return -1;
      // 사이에 띄어쓰기 말고 다른 것이 있으면 더 멀리도 볼 것이 없다.
      if (!spaceBefore(at + gap) || !spaceBefore(end)) return -1;
      if (wordAt(end).toLowerCase() != parts[1]) continue;
      final first = wordAt(at + 1);
      final lower = first.toLowerCase();
      final fits = switch (gap) {
        // 대명사 하나나 이름 하나(pick me up, pick Tom up).
        1 => _phrasalGapPronouns.contains(lower) || first[0] != lower[0],
        // 대명사에 한 낱말이 더 붙은 것(take it all back, send it right back).
        2 => _phrasalGapPronouns.contains(lower) ||
            _phrasalGapStarters.contains(lower),
        _ => _phrasalGapStarters.contains(lower),
      };
      if (fits) return end;
    }
    return -1;
  }

  final out = StringBuffer();
  var copied = 0;
  var at = 0;
  while (at < tokens.length) {
    final end = particleFor(at);
    if (end < 0) {
      at++;
      continue;
    }
    out
      ..write(text.substring(copied, tokens[at].start))
      ..write(wordGameBlank)
      ..write(text.substring(tokens[at].end, tokens[end].start))
      ..write(wordGameBlank);
    copied = tokens[end].end;
    at = end + 1;
  }
  if (copied == 0) return null;
  out.write(text.substring(copied));
  return out.toString();
}

/// 영어 낱말 [token]이 비교급·최상급이면 그 원형 후보들(bigger → big,
/// happiest → happy, nicer → nice). 아니면 빈 목록(2026-12-12).
///
/// 꾸미는 말을 물을 때만 쓴다([blankOutWord]의 `adjective`). '-er'은 '~하는
/// 사람'이기도 해서(teacher, worker) 아무 단어에나 쓰면 다른 말을 비운다.
/// 꾸미는 말에도 드물게 겹치는 것이 있다(numb과 number).
List<String> _englishComparedBases(String token) {
  final w = token.toLowerCase();
  final String stem;
  if (w.length >= 5 && w.endsWith('er')) {
    stem = w.substring(0, w.length - 2);
  } else if (w.length >= 6 && w.endsWith('est')) {
    stem = w.substring(0, w.length - 3);
  } else {
    return const [];
  }
  return [
    stem, // older → old
    '${stem}e', // nicer → nice
    if (stem.endsWith('i')) '${stem.substring(0, stem.length - 1)}y', // happier
    if (stem.length >= 3 &&
        stem[stem.length - 1] == stem[stem.length - 2] &&
        !'aeiou'.contains(stem[stem.length - 1]))
      stem.substring(0, stem.length - 1), // bigger → big
  ];
}

/// [guessBaseForms]가 못 보는 복수 꼴의 원형 후보(2026-12-12): potatoes →
/// potato, heroes → hero, quizzes → quiz. 아니면 빈 목록.
///
/// 짧은 말은 보지 않는다 - toes를 to로, shoes를 sho로 보면 안 된다. 단어를
/// 모을 때 겹치는지 보는 데도 쓰는 [guessBaseForms]에는 넣지 않았다.
List<String> _englishPluralBases(String token) {
  final w = token.toLowerCase();
  return [
    if (w.length >= 6 && w.endsWith('oes')) w.substring(0, w.length - 2),
    if (w.length >= 7 && w.endsWith('zzes')) w.substring(0, w.length - 3),
  ];
}

/// 규칙대로 바뀌지 않는 영어 낱말의 꼴들(원형 → 바뀐 꼴, 2026-12-11).
///
/// 예문에는 과거형이 흔한데 go·buy·eat처럼 먼저 모으는 동사일수록 규칙을 따르지
/// 않는다. 이 표가 없으면 'I bought a phone'이 예문인 buy는 빈칸 문제로 나지
/// 않는다. 흔한 것만 둔다 - 빠진 낱말은 전처럼 그대로 든 예문에서만 문제로
/// 난다. put·read·set·let처럼 꼴이 같은 것은 넣을 것이 없다.
const Map<String, List<String>> englishIrregularForms = {
  'be': ['am', 'is', 'are', 'was', 'were', 'been'],
  'have': ['has', 'had'],
  'do': ['does', 'did', 'done'],
  'go': ['goes', 'went', 'gone'],
  'say': ['said'],
  'get': ['got', 'gotten'],
  'make': ['made'],
  'know': ['knew', 'known'],
  'think': ['thought'],
  'take': ['took', 'taken'],
  'see': ['saw', 'seen'],
  'come': ['came'],
  'find': ['found'],
  'give': ['gave', 'given'],
  'tell': ['told'],
  'feel': ['felt'],
  'become': ['became'],
  'leave': ['left'],
  'mean': ['meant'],
  'keep': ['kept'],
  'begin': ['began', 'begun'],
  'show': ['shown'],
  'hear': ['heard'],
  'run': ['ran'],
  'bring': ['brought'],
  'write': ['wrote', 'written'],
  'sit': ['sat'],
  'stand': ['stood'],
  'lose': ['lost'],
  'pay': ['paid'],
  'meet': ['met'],
  'lead': ['led'],
  'understand': ['understood'],
  'speak': ['spoke', 'spoken'],
  'spend': ['spent'],
  'grow': ['grew', 'grown'],
  'win': ['won'],
  'teach': ['taught'],
  'buy': ['bought'],
  'send': ['sent'],
  'build': ['built'],
  'fall': ['fell', 'fallen'],
  'sell': ['sold'],
  'break': ['broke', 'broken'],
  'eat': ['ate', 'eaten'],
  'drive': ['drove', 'driven'],
  'catch': ['caught'],
  'draw': ['drew', 'drawn'],
  'choose': ['chose', 'chosen'],
  'wear': ['wore', 'worn'],
  'fly': ['flew', 'flown'],
  'forget': ['forgot', 'forgotten'],
  'sleep': ['slept'],
  'drink': ['drank', 'drunk'],
  'sing': ['sang', 'sung'],
  'swim': ['swam', 'swum'],
  'throw': ['threw', 'thrown'],
  'hold': ['held'],
  'ride': ['rode', 'ridden'],
  'rise': ['rose', 'risen'],
  'shake': ['shook', 'shaken'],
  'steal': ['stole', 'stolen'],
  'wake': ['woke', 'woken'],
  'hide': ['hid', 'hidden'],
  'bite': ['bit', 'bitten'],
  'blow': ['blew', 'blown'],
  'feed': ['fed'],
  'fight': ['fought'],
  'forgive': ['forgave', 'forgiven'],
  'freeze': ['froze', 'frozen'],
  'hang': ['hung'],
  'lend': ['lent'],
  'ring': ['rang', 'rung'],
  'seek': ['sought'],
  'shoot': ['shot'],
  'sink': ['sank', 'sunk'],
  'stick': ['stuck'],
  'strike': ['struck'],
  'swear': ['swore', 'sworn'],
  'sweep': ['swept'],
  'tear': ['tore', 'torn'],
  'child': ['children'],
  'man': ['men'],
  'woman': ['women'],
  'person': ['people'],
  'foot': ['feet'],
  'tooth': ['teeth'],
  'mouse': ['mice'],
  'good': ['better', 'best'],
  'bad': ['worse', 'worst'],
  'far': ['farther', 'farthest', 'further', 'furthest'],
  'little': ['less', 'least'],
  // -ie로 끝나는 동사의 -ying 꼴(원형 짐작 규칙에 없다)과 lie의 과거.
  'lie': ['lay', 'lain', 'lying'],
  'die': ['dying'],
  'tie': ['tying'],
  // -f·-fe로 끝나는 명사의 복수.
  'leaf': ['leaves'],
  'knife': ['knives'],
  'life': ['lives'],
  'wife': ['wives'],
  'half': ['halves'],
  'shelf': ['shelves'],
  'thief': ['thieves'],
  'wolf': ['wolves'],
};

/// 바뀐 꼴 → 원형.
final Map<String, String> _englishIrregularBases = {
  for (final entry in englishIrregularForms.entries)
    for (final form in entry.value) form: entry.key,
};

/// 영어 낱말 [form]이 규칙대로 바뀌지 않은 꼴이면 그 원형(went → go). 아니면 null.
String? englishIrregularBaseOf(String form) =>
    _englishIrregularBases[form.trim().toLowerCase()];

/// 히라가나 한 글자.
const String _hiraganaClass = r'[\u3041-\u3096]';
final RegExp _hiragana = RegExp(_hiraganaClass);

/// 한자 한 글자(되풀이 표 々 포함).
final RegExp _kanji = RegExp(r'[\u4E00-\u9FFF\u3005]');

/// 한자 한 글자뿐인 글(話·本·雨).
final RegExp _oneKanji = RegExp(r'^[\u4E00-\u9FFF\u3005]$');

/// 앞·뒤에 한자가 붙어 있지 않은지(2026-12-13). 일본어 한 글자 한자는 앞뒤에
/// 한자가 붙으면 여러 글자 낱말의 한 글자다: 日 ← 明日·日本語, 人 ← 人生,
/// 手 ← 上手, 話す의 話 ← 電話して, 持つ의 持 ← 気持ち. 大雨が처럼 낱말이
/// 붙은 것도 함께 빠진다 - 그 예문으로 문제가 안 날 뿐이다. 다만 때를 나타내는
/// 말(毎日·今日·昨日…)은 조사 없이 바로 이어 쓰는 일이 많아 앞에 붙어도
/// 받는다(毎日見ます·今日雨が降る).
const String _notAfterKanji = '(?:(?<![\u4E00-\u9FFF\u3005])|'
    '(?<=(?:毎日|今日|明日|昨日|毎朝|毎晩|毎週|毎月|毎年|今朝|今晩|今夜|今年|'
    '来年|去年|今週|来週|先週|今月|来月|先月|最近|時々)))';
const String _notBeforeKanji = '(?![\u4E00-\u9FFF\u3005])';

/// 일본어 한자 한 글자 이름꼴(話·本)의 바로 뒤에 올 수 있는 것(2026-12-13):
/// 글의 끝, 히라가나가 아닌 글자, 조사. 話를 묻는데 話した(話す의 꼴)의 話를
/// 비웠다 - 한 글자 한자는 움직임 말의 앞부분과 글자가 같다. 히라가나가
/// 이어지면 조사일 때만 받는다(話を·本しか·雨まで). 話しかける의 しか는 조사가
/// 아니다. 上がる의 が처럼 조사와 글자가 같은 것은 가릴 수 없다.
const String _japaneseAfterNoun = '(?=\$|[^\u3041-\u3096]|'
    '[をがはにのでともへやかよねだ]|しか(?!け)|じゃ|まで|くらい|ぐらい|ばかり|より|'
    'こそ|さえ|など|なんて|って)';

/// 끝에 가나가 한 글자뿐인 말(書く·見る·高い)에서, 그 끝 가나가 꼴이 바뀔 때
/// 한자 바로 뒤에 올 수 있는 글자들(2026-12-11). 한자만으로는 다른 낱말과 가릴
/// 수 없어(書く와 書類, 見る와 見せる, 出る와 出す) 뒤따르는 글자까지 본다.
///
/// - 동사는 그 줄의 소리와 て·た 앞에서 바뀌는 소리(書く → 書か·書き·書け·書こ,
///   書いた. 行く는 行った라 っ도 받는다).
/// - `る`는 글자만으로 五段(帰る → 帰った)인지 一段(見る → 見た)인지 알 수 없어
///   둘 다 받는다. 一段의 見に行く(보러 가다)도 받는다(2026-12-13).
/// - `い`는 형용사다(高い → 高く·高かった·高ければ·高さ·高そう).
/// - '~すぎる'는 따로 받는다([_japaneseNextOf]).
///
/// 사전 꼴 그대로는 여기 오기 전에 찾으므로 넣지 않는다.
const Map<String, String> _japaneseOneKanaEndings = {
  'う': 'わいえおっ',
  'く': 'かきけこいっ',
  'ぐ': 'がぎげごい',
  'す': 'さしせそ',
  'つ': 'たちてとっ',
  'ぬ': 'なにねのん',
  'ぶ': 'ばびべぼん',
  'む': 'まみめもん',
  'る': 'らりれろってたまなよずに',
  'い': 'かくけさそ',
};

/// 움직임 말의 끝 가나 → 이어 붙는 꼴(連用形)의 끝 가나(書く → 書き). 이 뒤에
/// 한자가 오면 움직임 말이 아니라 이름꼴 낱말이다(書き方·行き先·思い出·帰り道·
/// 話し合い). 一段(見る·食べる)은 앞부분 그대로가 이어 붙는 꼴이라 이미 뒤
/// 글자로 거른다. `い`(형용사)는 넣지 않는다 - 高い本의 い 뒤 한자는 이름꼴이
/// 아니다.
///
/// 東京に行き友達に会う처럼 쉼표 없이 이어 쓴 것과 書き始める 같은 겹친
/// 움직임 말도 함께 빠진다 - 그 예문으로 문제가 안 날 뿐이다.
const Map<String, String> _japaneseNounLinks = {
  'う': 'い',
  'く': 'き',
  'ぐ': 'ぎ',
  'す': 'し',
  'つ': 'ち',
  'ぬ': 'に',
  'ぶ': 'び',
  'む': 'み',
  'る': 'り',
};

/// 끝 가나가 [ending]인 말의 한자 바로 뒤에 올 수 있는 글자를 찾는 식.
///
/// '~すぎる'(너무 ~하다)는 `すぎ`가 통째로 이어질 때 받는다: 高すぎる,
/// 寝すぎた, 見すぎる. `す`만 보면 強い를 묻는데 勉強する의 強이 걸린다
/// (2026-12-12).
String _japaneseNextOf(String ending) =>
    '(?:[${_japaneseOneKanaEndings[ending]}]|すぎ)';

/// 일본어 낱말 [word]에서 꼴이 바뀌어도 그대로인 앞부분. 가릴 수 없으면 null.
///
/// - `する`로 끝나는 말은 그 앞(勉強する → 勉強).
/// - 한자 뒤에 히라가나가 붙은 말은 끝 글자만 뺀 것(食べる → 食べ,
///   新しい → 新し, 書く → 書). 바뀌는 자리는 끝 글자다. 가나가 한 글자뿐이면
///   그 글자가 꼴이 바뀌는 글자([_japaneseOneKanaEndings])일 때만이다 - 少し,
///   必ず 같은 말은 바뀌지 않는다.
/// - 가나로만 적은 말(たべる·できる·おいしい·サボる)도 끝 글자만 뺀다
///   (2026-12-11). 세 글자가 넘고 끝 글자가 꼴이 바뀌는 글자일 때만이다. 두 글자
///   (いる·ある·のむ)는 한 글자만 남아 어디에나 걸리므로 다루지 않는다 - いる·
///   ある만 [_japaneseShortVerbs]가 따로 찾는다.
String? japaneseInflectionStem(String word) {
  final w = word.trim();
  if (w.length > 2 && w.endsWith('する')) return w.substring(0, w.length - 2);
  var tail = 0;
  while (tail < w.length && _hiragana.hasMatch(w[w.length - 1 - tail])) {
    tail++;
  }
  if (tail == 0) return null;
  final changes = _japaneseOneKanaEndings.containsKey(w[w.length - 1]);
  if (!_kanji.hasMatch(w.substring(0, w.length - tail))) {
    // 한자가 없다. 가나로만 된 세 글자 넘는 말이고 끝 글자가 바뀔 때만.
    if (w.length < 3 || !changes || !_kanaOnly.hasMatch(w)) return null;
  } else if (tail == 1 && !changes) {
    return null;
  }
  return w.substring(0, w.length - 1);
}

/// 히라가나·가타카나(긴소리표 포함)로만 된 글.
final RegExp _kanaOnly = RegExp(r'^[\u3041-\u3096\u30A1-\u30FAー]+$');

/// 작은따옴표로 쓰는 글자들: 곧은 것, 둥근 것 둘, 글자꼴 따옴표, 전각.
const String _apostrophes = "'\u2019\u2018\u02BC\uFF07";

/// 붙임표로 쓰는 글자들: 자판의 것, 붙임표, 줄 안 바뀌는 붙임표, 숫자 줄표,
/// 짧은 줄표, 전각.
const String _hyphens = '-\u2010\u2011\u2012\u2013\uFF0D';

/// 물결표로 쓰는 글자들: 자판의 것, 전각, 물결 줄표. 일본어 글에는 뒤의 둘이
/// 섞여 있다.
const String _tildes = '~\uFF5E\u301C';

/// 낱말을 이루는 글자: 영문자(악센트가 붙은 것 포함)·숫자와 그 전각 꼴. 낱말
/// 경계를 볼 때 쓴다.
const String _wordChars =
    r'A-Za-z0-9\u00C0-\u024F\uFF10-\uFF19\uFF21-\uFF3A\uFF41-\uFF5A';

final RegExp _whitespace = RegExp(r'\s');

/// [word]를 글자 그대로 찾는 무늬. 알파벳·숫자로 시작하거나 끝나면 그쪽에
/// 낱말 경계를 둔다(한글·한자·가나는 붙여 쓰므로 경계를 두지 않는다).
///
/// 꼴만 다른 글자는 가리지 않는다(2026-12-12): 작은따옴표(don't와 don’t),
/// 붙임표(well-known과 well‑known), 물결표, 낱말 사이의 빈칸(수와 꼴), 전각과
/// 반각의 영문자·숫자·부호(Tシャツ와 Ｔシャツ). 아이폰 자판은
/// 작은따옴표를 둥근 것으로 넣는다 - 단어와 예문을 다른 데서 적으면 꼴이
/// 어긋나 빈칸 문제가 나지 않았다.
RegExp _wordPattern(String word) {
  final wordChar = RegExp('[$_wordChars]');
  // 경계는 악센트를 뗀 글로 본다: 'café'의 끝은 낱말 글자다. 그러지 않으면
  // café가 cafeteria 안에서 걸린다.
  final plain = foldAccents(word.toLowerCase());
  final head = plain.isNotEmpty && wordChar.hasMatch(plain[0])
      ? '(?<![$_wordChars])'
      : '';
  final tail = plain.isNotEmpty && wordChar.hasMatch(plain[plain.length - 1])
      ? '(?![$_wordChars])'
      : '';
  final body = StringBuffer();
  var inSpace = false;
  for (final rune in word.runes) {
    final char = String.fromCharCode(rune);
    final isSpace = _whitespace.hasMatch(char);
    // 빈칸이 이어지면 한 번만 적는다.
    if (isSpace && inSpace) continue;
    inSpace = isSpace;
    // 글자 뒤에 따로 붙인 악센트 표는 앞 글자가 이미 받는다(아래).
    if (rune >= 0x0300 && rune <= 0x036F) continue;
    if (isSpace) {
      body.write(r'\s+');
    } else if (_apostrophes.contains(char)) {
      body.write('[$_apostrophes]');
    } else if (_hyphens.contains(char)) {
      // 붙임표는 묶음의 맨 앞에 있어 범위로 읽히지 않는다.
      body.write('[$_hyphens]');
    } else if (_tildes.contains(char)) {
      body.write('[$_tildes]');
    } else {
      // 영문자·숫자·부호는 전각과 반각을 가리지 않는다(Tシャツ와 Ｔシャツ).
      // 적은 답을 견줄 때([_foldWidth])와 같게 본다.
      // 라틴 글자는 악센트도 가리지 않는다(café와 cafe, 한 글자 é와 e+표).
      final half = foldAccents(_foldWidth(char).toLowerCase());
      final code = half.codeUnitAt(0);
      if (half.length == 1 && code > 0x20 && code < 0x7F) {
        final full = String.fromCharCode(code + _fullWidthGap);
        final variants = accentVariants[half];
        body.write(variants == null
            ? '(?:${RegExp.escape(half)}|$full)'
            : '(?:[$half$variants]|$full)');
        // 영문자 뒤에는 따로 붙인 악센트 표가 올 수 있다.
        if (code >= 0x61 && code <= 0x7A) body.write('[$accentMarks]*');
      } else {
        body.write(RegExp.escape(char));
      }
    }
  }
  return RegExp('$head$body$tail', caseSensitive: false);
}

/// **이 게임에서 덜 푼 단어부터**, 푼 횟수가 같으면 복습할 때가 된 단어
/// ([dueIds])를 먼저 낸다(2026-12-14). 같은 자리끼리는 섞는다.
///
/// 덜 푼 단어부터 내는 것은 2026-12-12부터다. [plays]는 단어
/// id마다 이 게임에서 푼 횟수다(없으면 0). 그냥 섞기만 하면 단어가 많을 때
/// 나오는 단어만 또 나온다. 덜 푼 것부터 내면 그 묶음의 모든 단어가 한 번씩
/// 돈 뒤에야 같은 단어가 다시 나온다. 푼 횟수가 같은 단어끼리는 섞인 차례다.
///
/// 복습할 때가 된 묶음도 그렇게 한다. **복습한 적 없는 단어는 모두 '복습할
/// 때가 된 단어'라서**, 그 묶음을 그냥 섞으면 게임만 하는 사람에게는 달라지는
/// 것이 없다(처음에는 나머지 묶음만 고쳐서 그랬다).
List<MyWord> _askOrder(
  List<MyWord> words,
  Set<String> dueIds,
  Random random, [
  Map<String, int> plays = const {},
]) {
  final due = [
    for (final w in words)
      if (dueIds.contains(w.id)) w,
  ];
  final rest = [
    for (final w in words)
      if (!dueIds.contains(w.id)) w,
  ];
  due.shuffle(random);
  rest.shuffle(random);
  if (plays.isEmpty) return [...due, ...rest];
  // 푼 횟수가 먼저, 같으면 복습할 단어가 먼저다(사용자 결정 2026-12-14). 전에는
  // 복습할 단어를 늘 먼저 내서, 복습할 단어가 한 판보다 많으면 복습 창에서
  // 복습하기 전까지 다른 단어는 한 번도 안 나왔다(200개 가운데 50개가 복습할
  // 단어면 스무 판 내내 그 50개). 이제 복습할 단어가 한 바퀴 돌면 안 푼 다른
  // 단어가 나온다.
  return _leastPlayedFirst([...due, ...rest], plays);
}

/// [shuffled]를 푼 횟수([plays])가 적은 것부터 놓는다. 횟수가 같은 것끼리는
/// 받은 차례를 지킨다(정렬은 같은 값의 차례를 지켜 주지 않아 횟수대로 묶는다).
List<MyWord> _leastPlayedFirst(List<MyWord> shuffled, Map<String, int> plays) {
  final byPlays = SplayTreeMap<int, List<MyWord>>();
  for (final w in shuffled) {
    (byPlays[plays[w.id] ?? 0] ??= []).add(w);
  }
  return [for (final group in byPlays.values) ...group];
}

/// 뜻 글이 어떤 꼴로 끝나는지(2026-12-12). 틀린 보기를 정답과 같은 꼴에서 먼저
/// 뽑으려고 가른다.
enum WordMeaningKind {
  /// 움직임·상태를 말하는 꼴: '먹다', '포기하다', '비싸다'.
  predicate,

  /// 꾸미는 꼴: '긴장한', '좋은', '달리는', '깨지기 쉬운'.
  modifier,

  /// 그 밖(이름, 한글이 아닌 뜻).
  other,
}

/// 같은 꼴의 단어가 이만큼은 있어야 그 가운데서 먼저 뽑는다. 더 적으면 물을
/// 때마다 같은 보기가 나와서, 뜻이 아니라 보기 묶음을 외우게 된다.
const int wordGameSameKindMinPool = 6;

/// 꾸미는 꼴의 끝 글자. 꾸미는 꼴은 받침 ㄴ으로 끝나지만 '시간'·'사진'·'장난'
/// 같은 이름도 그래서, 이름에는 드물고 꾸미는 말에 흔한 것만 둔다.
///
/// 2026-12-12에 흔한 뜻 360개로 재서 '든'·'얀'·'힌'·'찬'을 더했다(힘든·모든,
/// 하얀, 닫힌·막힌, 가득 찬·활기찬). 이름 156개 가운데 잘못 걸리는 것이 없는
/// 끝만 골랐다. '큰'은 넣지 않았다 - 한 글자 말이라 [_knownModifiers]가
/// 본다('더 큰'도 끝 낱말로 걸린다).
const Set<String> _modifierEndings = {
  '한', '은', '는', '운', '른', '린', '쁜', '픈', '싼', '긴', '친', '된', //
  '든', '얀', '힌', '찬',
};

/// 끝 글자로는 가릴 수 없는 흔한 꾸미는 말. 끝이 이름에도 흔해서
/// ([_modifierEndings]에 넣으면 '장난'·'계란'·'시간'·'당근'·'사진'·'생선'이
/// 걸린다) 말을 통째로 적어 둔다. 한 글자짜리도 여기 둔다 - 한 글자 뜻은 거의
/// 이름이라('문', '산', '돈') 끝 글자로 보지 않는다.
const Set<String> _knownModifiers = {
  // 한 글자.
  '큰', '긴', '싼', '짠', '쓴', '흰', '먼', '빈', '센', '헌',
  // ~난.
  '화난', '성난', '신난', '잘난', '못난', '별난', '유별난', '뛰어난', '엄청난',
  '지난', '끝난', '태어난', '일어난',
  // ~란·~간·~만(빛깔과 크기).
  '노란', '샛노란', '파란', '새파란', '빨간', '새빨간', '까만', '새까만',
  '커다란', '기다란', '동그란', '조그만', '자그만',
  // ~근·~진·~선.
  '둥근', '멋진', '값진', '깨진', '낯선',
};

/// '~진'으로 끝나는 꾸미는 꼴(되거나 달라진 것): 알려진, 망가진, 정해진.
/// '사진'·'지진'·'전진'·'승진' 같은 이름은 이 앞 글자로 끝나지 않는다.
const Set<String> _becomeEndings = {
  '어진', '아진', '해진', '워진', '려진', '겨진', '러진', '가진', //
};

/// 끝은 움직임 말·꾸미는 말 같지만 그렇지 않은 흔한 말.
const Set<String> _kindLookalikes = {
  // '다'로 끝나는 이름.
  '바다', '수다', '판다', '소다', '사이다', '캐나다',
  // 꾸미는 꼴처럼 끝나는 이름과 이음말.
  '어른', '기린', '바이올린', '행운', '불운', '기운',
  '제한', '권한', '북한', '남한', '사실은', '실은',
  '가든', '반찬', '칭찬', '만찬', '오찬',
  // 2026-12-12에 따로 둔 이름 171개로 재서 걸린 것들.
  '기한', '무한', '유한', '원한', '극한', '최대한', '최소한',
  '부친', '모친', '양친', '절친', '오픈', '수은', '여운',
};

/// 뜻이나 단어에 붙인 덧말: '포기하다 (give up)', '(값이) 비싼', '食べる【たべる】'.
/// 둥근·꺾쇠·전각 괄호와 사전에서 쓰는 괄호(【】, 〔〕).
final RegExp _meaningNote = RegExp(r'[(\[（【〔][^)\]）】〕]*[)\]）】〕]');

/// 뜻 끝의 부호: '거대한.', '먹다~'.
final RegExp _trailingMarks = RegExp(r'[\s.!?~…]+$');

/// 뜻 글 [meaning]의 꼴. 낱뜻이 여럿이면 첫 낱뜻으로 본다('비싸다, 높다').
/// 괄호로 붙인 덧말과 끝의 부호는 떼고 본다.
///
/// 뜻 고르기에서 '거대한'의 보기로 '강둑'·'월요일'·'상관없다'가 나오면 뜻을
/// 몰라도 꼴만 보고 고른다. 예문 빈칸에서도 꾸미는 말 자리에 움직임 말이
/// 보기로 나온다. 외국어 낱말의 품사는 모르지만, 한글 뜻의 끝을 보면 대강
/// 가릴 수 있다.
///
/// 거친 구분이다. 잘못 가르면 그 단어만 꼴이 다른 보기들 사이에 놓여 오히려
/// 눈에 띈다('사실은'이 '거대한'·'긴장한'·'조용한'과 나온다). 그래서 확실한
/// 끝([_modifierEndings], '~적인', '~다')만 보고, 흔한 예외([_kindLookalikes])는
/// 따로 둔다. 모르겠으면 [WordMeaningKind.other]다.
WordMeaningKind wordMeaningKind(String meaning) {
  final part = tidyMeaningList(meaning)
      .replaceAll(_meaningNote, '')
      .split(_meaningSeparators)
      .map((part) => part.replaceFirst(_trailingMarks, '').trim())
      .firstWhere((part) => part.isNotEmpty, orElse: () => '');
  // 여러 낱말이면 끝 낱말이 꼴을 정한다('아주 큰', '잘 부러지는').
  final last = part.substring(part.lastIndexOf(' ') + 1);
  if (_knownModifiers.contains(last)) return WordMeaningKind.modifier;
  if (part.length < 2 || _kindLookalikes.contains(part)) {
    return WordMeaningKind.other;
  }
  if (part.endsWith('다')) return WordMeaningKind.predicate;
  if (part.endsWith('적인') ||
      _becomeEndings.any(part.endsWith) ||
      _modifierEndings.contains(part[part.length - 1])) {
    return WordMeaningKind.modifier;
  }
  return WordMeaningKind.other;
}

/// 단어 id → 뜻의 꼴.
Map<String, WordMeaningKind> _kindsOf(Iterable<MyWord> words) => {
      for (final word in words) word.id: wordMeaningKind(word.meaning),
    };

/// [answer]와 [others]에서 뽑은 오답으로 보기를 만들어 섞는다. 오답의 글은
/// [textOf]로 꺼낸다. 같은 글은 한 번만 넣는다(대소문자 무시). 오답이 하나도
/// 없으면 null.
///
/// [alsoFits]가 true인 단어는 오답으로 내지 않는다 - 정답으로도 맞는 것을
/// 틀린 보기로 내면, 맞게 고른 사람이 틀렸다는 말을 듣는다(2026-12-11).
/// 섞은 뒤 뽑힌 것만 따져 보므로 단어가 많아도 느려지지 않는다.
///
/// 글 길이는 보지 않는다(2026-12-13). 길이가 가까운 것을 먼저 뽑았더니, 길이가
/// 튀는 뜻(하나뿐인 긴 뜻)은 틀린 보기로 거의 안 나와 나오기만 하면 답이었다 -
/// 서른 단어에서 '혼자 가장 긴 보기 고르기'가 36% 맞았다(넷 가운데 하나면 25%).
/// 틀린 보기를 정답과 같은 주머니에서 고르게 뽑으면 생김새로는 못 고른다.
/// [sameKind]를 주면, 그것이 true인 단어가 [wordGameSameKindMinPool]개 이상일 때
/// 그 가운데서 먼저 뽑는다(모자라면 나머지에서 잇는다). 그보다 적으면 그
/// 가운데 하나만 먼저 넣고 나머지는 가리지 않는다(2026-12-12).
/// [sameChoice]를 주면, 이미 뽑은 틀린 보기와 그것이 true인 단어는 뽑지 않는다 -
/// '포기하다'와 '포기하다 (give up)'이 틀린 보기로 같이 나오면 둘 다 지울 수
/// 있는 보기가 된다(2026-12-12).
({List<String> choices, int answerIndex})? _choicesFor(
  String answer,
  Iterable<MyWord> others,
  Random random, {
  required String Function(MyWord other) textOf,
  required bool Function(MyWord other) alsoFits,
  bool Function(MyWord other)? sameKind,
  bool Function(MyWord picked, MyWord other)? sameChoice,
  bool Function(MyWord other)? lastResort,
}) {
  // 보기는 꼴만 달라도 같은 글이면 한 번만 낸다(`can't`와 `can’t`).
  final seen = {_plainChoice(answer)};
  final wrong = <String>[];
  final picked = <MyWord>[];
  final mixed = others.toList()..shuffle(random);
  // [lastResort]인 것(방금 물은 단어)은 모자랄 때만 쓴다 - 섞은 차례를 지키며
  // 맨 뒤로 보낸다(2026-12-13).
  final shuffled = lastResort == null
      ? mixed
      : [
          for (final other in mixed)
            if (!lastResort(other)) other,
          for (final other in mixed)
            if (lastResort(other)) other,
        ];
  // 정답과 뜻의 꼴이 같은 단어가 넉넉하면 그 가운데서 먼저 뽑는다.
  final byKind = sameKind == null ? null : _splitByKind(shuffled, sameKind);
  final ordered =
      byKind == null ? shuffled : [...byKind.alike, ...byKind.unlike];
  // [other]를 틀린 보기로 뽑는다. 못 쓰는 것이면 false.
  bool take(MyWord other) {
    final text = textOf(other).trim();
    if (text.isEmpty || seen.contains(_plainChoice(text))) return false;
    if (alsoFits(other)) return false;
    // 이미 뽑은 틀린 보기와 같은 것(뜻이 겹치는 것)은 또 뽑지 않는다.
    if (sameChoice != null && picked.any((one) => sameChoice(one, other))) {
      return false;
    }
    seen.add(_plainChoice(text));
    wrong.add(text);
    picked.add(other);
    return true;
  }

  // 같은 꼴이 넉넉하지 않아도(byKind == null) 하나는 먼저 넣는다 - 정답만 그
  // 꼴이면 꼴만 보고 고른다. 하나만 넣고 나머지는 가리지 않고 뽑아, 같은 꼴이
  // 두엇뿐이어도 보기가 판마다 달라지게 한다.
  if (sameKind != null && byKind == null) {
    for (final other in shuffled.where(sameKind)) {
      if (take(other)) break;
    }
  }
  for (final other in ordered) {
    if (wrong.length == wordGameChoiceCount - 1) break;
    take(other);
  }
  if (wrong.isEmpty) return null;
  final choices = [answer.trim(), ...wrong]..shuffle(random);
  return (choices: choices, answerIndex: choices.indexOf(answer.trim()));
}

/// 보기 글을 견줄 열쇠: 소문자로, 전각은 반각으로, 띄어쓰기와 부호를 뺀다
/// ([_normalizeTyped]). 덧말은 떼지 않는다 - 보기에는 덧말까지 보인다. 남는 것이
/// 없는 글(부호·그림 글자뿐)은 소문자로 바꾼 글 그대로다.
String _plainChoice(String text) {
  final key = _normalizeTyped(text);
  return key.isEmpty ? text.trim().toLowerCase() : key;
}

/// [shuffled]를 [sameKind]인 것과 아닌 것으로 가른다(받은 차례를 지킨다).
/// [sameKind]인 것이 [wordGameSameKindMinPool]개가 안 되면 null - 가리지 않고
/// 뽑으라는 뜻이다.
({List<MyWord> alike, List<MyWord> unlike})? _splitByKind(
  List<MyWord> shuffled,
  bool Function(MyWord other) sameKind,
) {
  final alike = <MyWord>[];
  final unlike = <MyWord>[];
  for (final other in shuffled) {
    (sameKind(other) ? alike : unlike).add(other);
  }
  if (alike.length < wordGameSameKindMinPool) return null;
  return (alike: alike, unlike: unlike);
}

/// 뜻 글에서 낱뜻을 가르는 자리([meaningSeparators]).
final RegExp _meaningSeparators = meaningSeparators;

/// 뜻 글 [meaning]에 든 낱뜻들. '잘 부러지는, 깨지기 쉬운'은 둘이다. 견주기
/// 쉽게 소문자로 바꾸고 띄어쓰기와 부호를 뺀다. 번호로 나눈 것('1. 떠나다
/// 2. 출발하다')도 둘이다([tidyMeaningList]).
Set<String> meaningParts(String meaning) => {
      for (final part in tidyMeaningList(meaning)
          .split(_meaningSeparators)
          .map(_normalizeTyped))
        if (part.isNotEmpty) part,
    };

/// 두 뜻 글에 같은 낱뜻이 하나라도 있는지('잘 부러지는, 깨지기 쉬운'과
/// '깨지기 쉬운'). 있으면 한쪽을 다른 쪽 문제의 오답으로 낼 수 없다.
bool meaningsOverlap(String a, String b) {
  final partsOfA = meaningParts(a);
  return meaningParts(b).any(partsOfA.contains);
}

/// 한글 낱뜻 [part]에서 꼴이 바뀌는 끝을 뗀 것(2026-12-12). '좋다'·'좋은'은
/// '좋', '크다'·'큰'은 '크', '긴장한'·'긴장하다'는 '긴장하'가 된다.
///
/// 떼는 것: 끝의 '다', 끝의 '은'·'는', 끝 글자의 받침 ㄴ. 한 번만 뗀다.
/// 떼고 나면 남는 것이 없는 글('다')과 한글이 아닌 글은 그대로 둔다.
///
/// 거친 규칙이라 다른 말이 우연히 같아질 수 있다('산'과 '사다'). 그래서 틀린
/// 보기를 **빼는** 데만 쓴다 - 잘못 겹쳐도 보기 하나가 덜 나올 뿐이다. 적은
/// 답을 정답으로 **받아 주는** 데는 쓰지 않는다([meaningsOverlap]).
String koreanMeaningRoot(String part) {
  if (part.length >= 2) {
    for (final ending in const ['다', '은', '는']) {
      if (part.endsWith(ending)) {
        return part.substring(0, part.length - ending.length);
      }
    }
  }
  if (part.isEmpty) return part;
  // 한글 음절의 받침은 28가지다(4번째가 ㄴ).
  if (_finalOf(part.codeUnitAt(part.length - 1)) == _finalNieun) {
    return _withFinal(part, 0)!;
  }
  return part;
}

/// 덧말이나 틀 표시가 들었을 법한 뜻 글인지(빨리 거르려고 본다).
final RegExp _mayHaveNoteOrMark = RegExp('[(\\[（【〔~～〜]');

/// 뜻 글 [meaning]을 견줄 세 꼴: 그대로 / 괄호 덧말을 뺀 것 / 덧말과 '~을' 같은
/// 틀 표시를 뺀 것(2026-12-12). 덧말도 틀 표시도 없으면 그대로 하나뿐이다.
///
/// '(값이) 비싼'과 '비싼', '~을 기대하다'와 '기대하다'는 같은 뜻이다. 적은 답을
/// 받을 때([typedAnswerFits])와 틀린 보기를 뺄 때([meaningRoots]) 같이 쓴다.
List<String> _meaningForms(String written) {
  // 번호와 품사를 먼저 고른다 - 덧말을 빼면 '(1) 가다 (2) 떠나다'가 붙는다.
  final meaning = tidyMeaningList(written);
  if (!_mayHaveNoteOrMark.hasMatch(meaning) &&
      !_englishPlaceholder.hasMatch(meaning) &&
      !_trailingSomeone.hasMatch(meaning)) {
    return [meaning];
  }
  final withoutNotes = meaning.replaceAll(_meaningNote, ' ');
  return [
    meaning,
    withoutNotes,
    _withoutTrailingSomeone(withoutNotes
        .replaceAll(_patternMark, ' ')
        .replaceAll(_englishPlaceholder, ' ')),
  ];
}

/// 영어 사전의 자리 표시: sb·sth(someone·something을 줄인 것), sb/sth, -ing
/// (2026-12-13). 'look after sb', 'give sth up', 'be good at -ing'로 모으면
/// 예문(I look after my sister)에서 못 찾았고, 스펠링 쓰기에서 look after만
/// 적으면 틀렸고, 듣기에서 sb를 글자대로 읽었다. '~'처럼 뗀다.
final RegExp _englishPlaceholder = RegExp(
    r"(?<![A-Za-z'’])(?:sb/sth|sth/sb|sb|sth|smb|smth|-ing)(?![A-Za-z])");

/// 끝의 someone·somebody·something도 자리 표시다('look after someone'). 앞에
/// 낱말이 둘 이상일 때만 뗀다 - 'do something'(뭔가 하다)·'someone'은 그 자체가
/// 말이다.
String _withoutTrailingSomeone(String text) {
  final match = _trailingSomeone.firstMatch(text);
  if (match == null) return text;
  final rest = text.substring(0, match.start).trim();
  return rest.split(_spaces).length >= 2 ? rest : text;
}

final RegExp _trailingSomeone =
    RegExp(r'\s+(?:someone|somebody|something)\s*$', caseSensitive: false);

/// 뜻 글 [meaning]의 낱뜻들을 끝을 뗀 꼴([koreanMeaningRoot])로 바꾼 것. 덧말과
/// 틀 표시를 뺀 꼴([_meaningForms])의 낱뜻도 같이 넣는다 - '(값이) 비싼'은
/// '값이비싸'이기도 하고 '비싸'이기도 하다.
///
/// 불규칙하게 바뀌는 말은 뗀 꼴이 하나로 모이지 않아([koreanMeaningRoots]),
/// 될 수 있는 뿌리를 모두 넣는다. '시작하다'에는 '시작'도 넣는다
/// ([_meaningNouns]).
Set<String> meaningRoots(String meaning) => {
      for (final form in _meaningForms(meaning))
        for (final part in meaningParts(form)) ...[
          ...koreanMeaningRoots(part),
          ..._meaningNouns(part),
        ],
    };

/// 한글 낱뜻 [part]가 이름에 '~하다'·'~되다'를 붙인 말이거나 '~기'로 끝나면 그
/// 앞부분(손님 눈 목록 25 '저2', 12-25). '시작하다'·'시작되다'는 '시작',
/// '고치기'는 '고치'다.
///
/// start를 '시작', begin을 '시작하다'로 모으면 서로의 뜻이 틀린 보기로 나왔다 -
/// 단어가 적은 사람은 문제 스무 개에 하나꼴로 맞는 답이 둘이었다. 꾸미는 꼴
/// ('행복한')은 '행복'과 묶지 않는다 - happy와 happiness를 가리는 문제다.
///
/// [koreanMeaningRoots]처럼 틀린 보기를 **빼는** 데만 쓴다. 적은 뜻을 맞다고
/// 하는 데([typedMeaningPartFits])는 쓰지 않는다.
Iterable<String> _meaningNouns(String part) sync* {
  var root = part;
  for (final ending in const ['다', '기']) {
    if (part.length > 2 && part.endsWith(ending)) {
      root = part.substring(0, part.length - 1);
      if (ending == '기') yield root;
    }
  }
  if (root != part && (root.endsWith('하') || root.endsWith('되'))) {
    yield root.substring(0, root.length - 1);
  }
}

/// 두 뜻이 끝만 다른 같은 말인지('큰'과 '크다', '시작'과 '시작하다').
/// [meaningsNearlyOverlap]과 달리 꼴이 우연히 같은 이름('산'과 '사다')은 거른다 -
/// '비슷한 뜻'이라고 말로 알릴 때 쓴다.
bool _meaningsSoundAlike(
  Map<String, WordMeaningKind> a,
  Map<String, WordMeaningKind> b,
) {
  bool inflected(WordMeaningKind kind) => kind != WordMeaningKind.other;
  bool fromNoun(String part, String other, WordMeaningKind kindOfOther) =>
      _meaningNouns(part).any((noun) =>
          noun == other ||
          inflected(kindOfOther) && koreanMeaningRoots(other).contains(noun));
  return a.entries.any((one) => b.entries.any((other) =>
      one.key == other.key ||
      fromNoun(one.key, other.key, other.value) ||
      fromNoun(other.key, one.key, one.value) ||
      inflected(one.value) &&
          inflected(other.value) &&
          koreanMeaningRoots(one.key)
              .any(koreanMeaningRoots(other.key).contains)));
}

/// 뜻 글 [meaning]의 낱뜻들과 저마다의 꼴([_meaningsSoundAlike]이 받는다).
Map<String, WordMeaningKind> _partKinds(String meaning) => {
      for (final form in _meaningForms(meaning))
        for (final part in meaningParts(form)) part: wordMeaningKind(part),
    };

const int _hangulFirst = 0xAC00;
const int _hangulLast = 0xD7A3;

/// 한글 음절 [code]의 받침 번호(없으면 0). 한글 음절이 아니면 -1.
int _finalOf(int code) =>
    code < _hangulFirst || code > _hangulLast ? -1 : (code - _hangulFirst) % 28;

// 받침 번호.
const int _finalNieun = 4; // ㄴ
const int _finalDigeut = 7; // ㄷ
const int _finalRieul = 8; // ㄹ
const int _finalBieup = 17; // ㅂ
const int _finalSiot = 19; // ㅅ
const int _finalHieut = 27; // ㅎ

/// [text]의 끝 글자 받침을 [to]로 바꾼 글. 끝 글자가 한글 음절이 아니면 null.
String? _withFinal(String text, int to) {
  if (text.isEmpty) return null;
  final last = text.codeUnitAt(text.length - 1);
  final from = _finalOf(last);
  if (from < 0) return null;
  return text.substring(0, text.length - 1) +
      String.fromCharCode(last - from + to);
}

/// 한글 낱뜻 [part]의 뿌리가 될 수 있는 것들(2026-12-12). 첫째는
/// [koreanMeaningRoot]이고, 불규칙하게 바뀌는 말이면 본디 뿌리를 더한다.
///
/// 꾸미는 꼴에서 받침이 바뀌거나 빠지는 말이 많다. 끝만 떼면 '쉽다'는 '쉽',
/// '쉬운'은 '쉬우'가 되어 같은 말인 줄 모른다(재 보니 끝만 다른 79쌍 가운데
/// 43쌍을 놓쳤다). 꾸미는 꼴 쪽에서 될 수 있는 본디 뿌리를 만들어 넣는다:
///
/// - ㅂ이 '우'로: 쉬운→쉽, 어려운→어렵, 아름다운→아름답
/// - ㄹ이 빠짐: 긴→길, 힘든→힘들, 사는→살, 아는→알
/// - ㅎ이 빠짐: 하얀→하얗, 노란→노랗, 그런→그렇
/// - ㅅ이 빠짐: 나은→낫, 지은→짓
/// - ㄷ이 ㄹ로: 들은→듣, 걸은→걷, 물은→묻
///
/// 어느 것이 맞는지는 모른다('배운'은 '배우'지 '뱁'이 아니다). 없는 말이 섞여도
/// 견줄 상대가 없으니 해롭지 않다. [koreanMeaningRoot]처럼 틀린 보기를 **빼는**
/// 데만 쓴다.
Set<String> koreanMeaningRoots(String part) {
  final roots = {koreanMeaningRoot(part)};
  if (part.length < 2) {
    // 한 글자('긴', '먼', '단'): 받침 ㄴ을 뗀 것에 ㄹ·ㅎ을 붙여 본다.
    if (part.isNotEmpty && _finalOf(part.codeUnitAt(0)) == _finalNieun) {
      roots
        ..add(_withFinal(part, _finalRieul)!)
        ..add(_withFinal(part, _finalHieut)!);
    }
    return roots;
  }
  final stem = part.substring(0, part.length - 1);
  final stemFinal = _finalOf(stem.codeUnitAt(stem.length - 1));
  if (part.endsWith('운')) {
    // 쉬운 → 쉽.
    if (stemFinal == 0) roots.add(_withFinal(stem, _finalBieup)!);
  } else if (part.endsWith('는')) {
    // 사는 → 살.
    if (stemFinal == 0) roots.add(_withFinal(stem, _finalRieul)!);
  } else if (part.endsWith('은')) {
    // 나은 → 낫, 들은 → 듣.
    if (stemFinal == 0) roots.add(_withFinal(stem, _finalSiot)!);
    if (stemFinal == _finalRieul) roots.add(_withFinal(stem, _finalDigeut)!);
  } else if (_finalOf(part.codeUnitAt(part.length - 1)) == _finalNieun) {
    // 힘든 → 힘들, 하얀 → 하얗.
    roots
      ..add(_withFinal(part, _finalRieul)!)
      ..add(_withFinal(part, _finalHieut)!);
  }
  return roots;
}

/// 두 뜻 글에 끝만 다른 낱뜻이 하나라도 있는지('좋다'와 '좋은, 멋진').
/// [meaningsOverlap]보다 넓게 본다. 틀린 보기·틀린 짝을 고를 때 쓴다.
bool meaningsNearlyOverlap(String a, String b) {
  final rootsOfA = meaningRoots(a);
  return meaningRoots(b).any(rootsOfA.contains);
}

/// [word]에 사용자가 적어 둔 유의어들. 견주기 좋게 앞뒤 빈칸을 떼고 소문자로.
Set<String> _synonymsOf(MyWord word) => {
      for (final one in word.synonyms)
        if (one.trim().isNotEmpty) _plainWord(one),
    };

/// 단어 글을 견줄 열쇠: 덧말과 틀 표시를 떼고([wordGameSpokenText]), 소문자로,
/// 전각은 반각으로 바꾸고, 띄어쓰기와 부호를 뺀다(2026-12-12). 꼴만 다른 글이
/// 같은 열쇠가 된다 - `don't`와 `don’t`, `Tシャツ`와 `Ｔシャツ`, `run (v.)`와 `run`.
/// 예문에서 찾을 때([_wordPattern])·적은 답을 견줄 때([_normalizeTyped])와 같은
/// 기준이다. 남는 것이 없는 글(부호뿐)은 소문자로 바꾼 글 그대로다.
///
/// **틀린 보기·틀린 짝·한 판의 카드를 뺄 때만** 쓴다. `it's`와 `its`도 같은
/// 열쇠가 되지만, 빼는 쪽은 잘못 겹쳐도 보기 하나가 덜 나올 뿐이다. 적은 답을
/// 받아 주는 데는 쓰지 않는다.
String _plainWord(String word) {
  // to borrow와 borrow는 같은 단어다(2026-12-13) - 둘 다 모았으면 서로의 뜻을
  // 틀린 보기로 내지 않고, 짝 맞추기 한 판에 같이 놓지 않는다.
  final spoken = wordGameSpokenText(word);
  final key = _normalizeTyped(_withoutInfinitiveTo(spoken) ?? spoken);
  return key.isEmpty ? word.trim().toLowerCase() : key;
}

/// [words]의 단어 글을 차례대로 열쇠([_plainWord])로 바꾼 것. 단어마다 한 번만
/// 만든다(문제마다 다시 만들면 단어가 많을 때 느리다).
List<String> _plainWordsOf(Iterable<MyWord> words) =>
    [for (final word in words) _plainWord(word.word)];

/// 두 단어가 유의어로 적혀 있는지. **어느 한쪽에만** 적혀 있어도 그렇다 -
/// big의 유의어에 large를 적어 두었으면 large 쪽에서 봐도 같은 뜻이다
/// (2026-12-12).
///
/// 틀린 보기·틀린 짝·한 판의 카드를 고를 때만 쓴다. 사용자가 같은 뜻이라고
/// 적어 둔 단어를 틀렸다고 하지 않으려는 것이다.
bool _areSynonyms(MyWord a, MyWord b) =>
    _listsAsSynonym(a, b.word) || _listsAsSynonym(b, a.word);

/// [word]의 유의어에 [text]가 적혀 있는지(대소문자·앞뒤 빈칸은 보지 않는다).
/// 유의어가 없는 단어가 대부분이라 묶음을 만들지 않고 바로 견준다.
bool _listsAsSynonym(MyWord word, String text) {
  if (word.synonyms.isEmpty) return false;
  final wanted = _plainWord(text);
  return word.synonyms.any((one) => _plainWord(one) == wanted);
}

/// 어떤 단어의 뜻이 [word]를 묻는 문제의 답으로도 맞는지 가리는 것을 만든다.
///
/// 맞는 것: 글이 같은 단어(같은 단어를 뜻만 달리 두 번 모은 것), 뜻이 겹치는
/// 단어, 그리고 **글이 같은 다른 단어의 뜻과 겹치는 단어**(2026-12-11) - bank를
/// '은행'과 '둑'으로 두 번 모았으면, shore의 '둑'도 bank의 맞는 뜻이라 bank
/// 문제의 틀린 보기로 낼 수 없다. 글이 같은 단어는 [pool]에서 찾는다.
/// 유의어로 적어 둔 단어([_areSynonyms])와, 한쪽의 뜻에 다른 쪽 단어를 적어 둔
/// 것([_meaningNames])도 맞는 것으로 친다.
/// [keysOfPool]은 [pool]과 같은 차례로 미리 만들어 둔 열쇠([_plainWordsOf])다.
///
/// [sounds]를 주면(단어 id → [_plainSound]) **소리가 같은 단어**도 글이 같은
/// 단어처럼 다룬다(2026-12-12). 단어를 소리로만 내는 문제에서 쓴다 - 暑い를
/// 읽어 줬는데 熱い의 뜻이 틀린 보기로 나오면 둘 다 맞는 답이다.
bool Function(MyWord other) _meaningAlsoFitsFor(
    MyWord word, List<MyWord> pool, List<String> keysOfPool,
    {Map<String, String>? sounds}) {
  final text = _plainWord(word.word);
  final sound = sounds == null ? '' : sounds[word.id] ?? _plainSound(word);
  bool soundsSame(MyWord other) =>
      sound.isNotEmpty && (sounds![other.id] ?? _plainSound(other)) == sound;
  final right = [
    word.meaning,
    for (var i = 0; i < pool.length; i++)
      if (keysOfPool[i] == text || soundsSame(pool[i])) pool[i].meaning,
  ];
  return (other) =>
      _plainWord(other.word) == text ||
      soundsSame(other) ||
      _areSynonyms(word, other) ||
      _meaningNames(other, word) ||
      _meaningNames(word, other) ||
      right.any((meaning) => meaningsNearlyOverlap(meaning, other.meaning));
}

/// [word]의 뜻에 [other]의 단어 글이 적혀 있는지(2026-12-13). 'quit'의 뜻을
/// '그만두다 (give up)'로 적었으면 적은 사람이 둘을 같은 말로 본 것이다 - give
/// up을 묻는 문제에 그 뜻을 틀린 보기로 내면, 맞게 보이는 보기가 틀렸다고 한다.
bool _meaningNames(MyWord word, MyWord other) =>
    // 단어 글의 앞 두 글자가 뜻에 없으면 무늬를 만들지 않는다(무늬는 비싸다).
    // OX 퀴즈는 틀린 짝에 붙일 뜻을 찾을 때까지 이것을 단어마다 묻는다 - 뜻이
    // 겹치는 단어가 많으면 수천 번이다(8000개에 5초 걸렸다).
    _normalizeTyped(word.meaning).contains(_headOf(_plainWord(other.word))) &&
    // 단어나 뜻이 비었으면 [blankOutWord]가 null을 준다.
    blankOutWord(word.meaning, other.word, language: other.language) != null;

/// 단어 [word]에 읽어 줄 글자가 있는지: 덧말을 빼고([wordGameSpokenText])
/// 부호·기호·그림 글자·띄어쓰기 말고 남는 것이 있다.
bool _hasLettersToSay(String word) =>
    _normalizeTyped(wordGameSpokenText(word)).isNotEmpty;

/// 소리를 견주는 열쇠: 단어에 적어 둔 발음([MyWord.pronunciation] - 소리 나는
/// 대로 적은 한글)에서 띄어쓰기·부호·대소문자를 뺀 것. 발음을 안 적었으면 빈
/// 글이고, 그런 단어는 어느 단어와도 소리가 같다고 보지 않는다.
///
/// 한글로 적은 발음은 성조(买·卖)나 r과 l(right·light)을 가리지 못한다. 그런
/// 단어도 소리가 같다고 본다 - 헷갈리는 보기 하나가 덜 나올 뿐이다.
String _plainSound(MyWord word) => _normalizeTyped(word.pronunciation);

/// 낱말 앞에서 건너뛰고 보는 것: 띄어쓰기와 따옴표·여는 괄호·줄표.
final RegExp _beforeSentenceStart = RegExp('[\\s"\'“”‘’(\\[「『¿¡\\-–—]+\$');

/// 낱말 바로 앞이 이것으로 끝나면 그 낱말은 문장 가운데다: 글자·숫자, 쉼표·
/// 쌍반점, 낱말에 붙는 부호.
final RegExp _midSentenceEnd = RegExp(r"[\p{L}\p{N},;'’&/]$", unicode: true);

/// 낱말 바로 앞에 따옴표·여는 괄호가 붙어 있는지.
final RegExp _openedJustBefore = RegExp('["\'“‘「『(\\[]\$');

/// 빈칸 문제의 보기 [choices]를, 첫 글자의 대소문자가 답을 알려 주지 않게
/// 다듬은 것(2026-12-12). [text]는 예문, [blanked]는 빈칸을 낸 예문이다.
///
/// 문장에서 낱말을 눌러 모으면 문장 첫 낱말은 대문자로 들어온다(`What`,
/// `Actually`). 그 단어를 묻는 빈칸은 보기 넷 가운데 답만 대문자였다.
///
/// - 빈칸이 모두 문장의 첫머리이고 거기 든 말이 모두 대문자로 시작하면, 보기를
///   모두 대문자로 시작하게 한다 - 어느 말이 들어가도 대문자로 적을 자리다.
/// - 빈칸에 든 말 가운데 소문자로 시작하는 것이 있는데 답은 첫 글자만
///   대문자로 모았으면(`Honestly`를 묻는데 예문은 `I honestly forgot.`), 답을
///   소문자로 시작하게 한다 - 본래 대문자인 말이 아니다.
/// - 그 밖에는 모은 그대로다. 대소문자가 없는 글(가나·한자)은 늘 그대로다.
///
/// 틀린 보기로 나온 대문자 단어(`Monday`, `What`)는 그대로 둔다 - 본래 대문자인
/// 말인지 문장 첫머리라 대문자인지 알 길이 없다.
List<String> _choicesInBlankCase(
  List<String> choices,
  int answerIndex,
  String text,
  String blanked,
) {
  final letters = _lettersUnderBlanks(text, blanked);
  if (letters == null) return choices;
  if (letters.every((letter) => letter.toLowerCase() != letter) &&
      _blanksAllStartSentences(blanked)) {
    return [for (final choice in choices) _capitalized(choice)];
  }
  final answer = choices[answerIndex];
  if (!_isCapitalizedOnly(answer)) return choices;
  final first = String.fromCharCode(answer.runes.first);
  final lower = first.toLowerCase();
  // 같은 글자로 시작하는 것만 본다(go를 묻는데 예문에는 went).
  if (!letters.contains(lower)) return choices;
  return [
    for (final (index, choice) in choices.indexed)
      index == answerIndex ? lower + choice.substring(first.length) : choice,
  ];
}

/// 빈칸마다 그 자리에 있던 예문의 글의 첫 글자. [text]는 예문, [blanked]는
/// 빈칸을 낸 예문이다. 맞춰 보지 못하면 null.
///
/// 빈칸 사이의 글은 예문 그대로이니, 그 글을 예문에서 차례로 찾으면 다음 빈칸이
/// 시작하는 자리를 안다. 빈칸이 어디서 끝나는지는 몰라도 된다. 빈칸이 붙어
/// 있으면(`加油加油`) 다음 빈칸의 자리를 알 수 없어 엉뚱한 글자가 나오는데,
/// 대소문자가 있는 글에서는 낱말이 붙어 나오지 않는다.
List<String>? _lettersUnderBlanks(String text, String blanked) {
  final parts = blanked.split(wordGameBlank);
  if (parts.length < 2) return null;
  final letters = <String>[];
  var at = parts.first.length;
  for (var i = 1; i < parts.length; i++) {
    if (at >= text.length) return null;
    letters.add(String.fromCharCode(text.substring(at).runes.first));
    if (i == parts.length - 1) break;
    // 다음 빈칸은 이 빈칸 뒤에 오는 글([parts]의 i번째) 바로 다음이다.
    final next = text.indexOf(parts[i], at + 1);
    // 빈칸 사이의 글이 예문에 없을 수는 없다(빈칸만 바꿔 넣었다). 그래도 없으면
    // 자리가 음수가 되지 않게 그만둔다.
    if (next < 0) return null;
    at = next + parts[i].length;
  }
  return letters;
}

/// [before] 다음에 오는 낱말이 문장(말)의 첫 낱말일 수 있는지. **너그럽게
/// 본다** - 대문자로 시작하는 낱말에만 쓰니, 문장 가운데인 것이 확실할 때만
/// 아니라고 한다: 같은 줄에서 낱말·숫자·쉼표·쌍반점 바로 뒤.
///
/// 자막에는 문장을 끝내는 부호 없이 새 말이 시작되는 자리가 많다(2026-12-12에
/// 쉰네 가지로 쟀다 - 처음에는 스물둘을 놓쳤다): `(laughs) What?`, `[music]`,
/// `♪`, `TOM: What?`, `He said, "What?"`, 줄을 바꾼 뒤, 목록 표시(`1)`, `•`).
bool _startsSentence(String before) {
  final rest = before.replaceFirst(_beforeSentenceStart, '');
  if (rest.isEmpty) return true;
  // 줄이 바뀌었거나 바로 앞에서 따옴표·괄호가 열렸으면 새 말이다.
  if (before.substring(rest.length).contains('\n') ||
      _openedJustBefore.hasMatch(before)) {
    return true;
  }
  return !_midSentenceEnd.hasMatch(rest);
}

/// [blanked]의 빈칸이 모두 문장의 첫머리에 있는지.
bool _blanksAllStartSentences(String blanked) {
  var from = 0;
  while (true) {
    final at = blanked.indexOf(wordGameBlank, from);
    if (at < 0) return true;
    if (!_startsSentence(blanked.substring(0, at))) return false;
    from = at + wordGameBlank.length;
  }
}

/// 첫 글자만 대문자인 말인지(`What`). `TV`, `iPhone`, `what`은 아니다.
bool _isCapitalizedOnly(String text) {
  if (text.isEmpty) return false;
  final first = String.fromCharCode(text.runes.first);
  final rest = text.substring(first.length);
  return first.toLowerCase() != first && rest.toLowerCase() == rest;
}

/// [text]의 첫 글자를 대문자로. 소문자로 시작하지 않거나 뒤에 대문자가 섞인
/// 말(`iPhone`, `eBay` - 일부러 그렇게 적는 말이다)은 그대로 둔다.
String _capitalized(String text) {
  if (text.isEmpty) return text;
  final first = String.fromCharCode(text.runes.first);
  final rest = text.substring(first.length);
  if (first.toUpperCase() == first || rest.toLowerCase() != rest) return text;
  return first.toUpperCase() + rest;
}

/// 빈칸을 낸 예문 [blanked]에 빈칸과 부호·띄어쓰기 말고는 남은 글이 없는지.
bool _nothingButBlanks(String blanked) => blanked
    .replaceAll(wordGameBlank, '')
    .replaceAll(_ignoredInTyped, '')
    .isEmpty;

/// 예문 빈칸 채우기 문제들. [words]는 한 언어의 단어, [dueIds]는 그 가운데
/// 복습할 때가 된 단어의 id다.
///
/// 예문에 그 단어가 들어 있는 단어만 문제가 된다. 낼 것이 없으면 빈 목록.
/// 빈칸만 남는 예문은 해석이 있을 때만 낸다([_nothingButBlanks]).
/// 한 판에 같은 예문을 두 번 쓰지 않는다 - 쓸 예문이 이미 나온 문장뿐인 단어는
/// 뒤로 미뤘다가, 판이 덜 찼을 때 낸다(복습할 단어는 나머지 단어보다 먼저).
///
/// 오답은 [pool]에서 뽑는다(없으면 [words]). 낼 단어를 걸러서 몇 개만 넘겨도
/// 보기는 모은 단어 전체에서 나오게 하려는 것이다. 그 예문에 이미 든 단어와,
/// 정답과 뜻이 겹치는 단어는 오답으로 내지 않는다.
List<WordGameQuestion> buildClozeQuestions({
  required List<MyWord> words,
  required String language,
  List<MyWord>? pool,
  Set<String> dueIds = const {},
  Map<String, int> plays = const {},
  Random? random,
  int count = wordGameQuestionCount,
}) {
  final rng = random ?? Random();
  final questions = <WordGameQuestion>[];
  final others = pool ?? words;
  // 낱뜻은 단어마다 한 번만 나눈다(문제마다 다시 나누면 단어가 많을 때 느리다).
  late final rootsOfOthers = [
    for (final other in others) meaningRoots(other.meaning),
  ];
  late final keysOfOthers = _plainWordsOf(others);
  // 뜻에 다른 단어를 적어 두었는지 볼 때 쓴다(한 번만 만든다).
  late final plainMeaningsOfOthers = [
    for (final other in others) _normalizeTyped(other.meaning),
  ];
  late final kinds = _kindsOf([...?pool, ...words]);
  // 이 판에서 이미 쓴 예문(열쇠). 한 문장에서 단어를 여럿 모았으면 그 문장이
  // 빈칸만 바꿔 또 나온다 - 앞 문제에서 답과 함께 본 문장이라 답이 드러난다
  // (2026-12-12). 쓴 예문은 다시 쓰지 않고, 그것뿐인 단어는 뒤로 미룬다.
  final usedSentences = <String>{};

  // [word]의 문제. [avoid]에 든 예문은 건너뛰고, 그런 예문이 있었으면
  // [onAvoided]를 부른다. 쓴 예문은 [avoid]에 적는다.
  WordGameQuestion? questionOf(
    MyWord word, {
    required Set<String> avoid,
    void Function()? onAvoided,
  }) {
    final examples = word.examples.toList()..shuffle(rng);
    final recentIds = {
      for (final q in questions.reversed.take(_recentAvoid)) q.wordId,
    };
    // 뜻이 겹치는 단어(brittle을 묻는데 fragile)는 그 빈칸에 들어가도 말이 된다.
    // 뜻을 고르는 게임과 같은 기준으로 틀린 보기에서 뺀다(2026-12-12). 보기는
    // 글로 보이니, 그 글로 모은 단어 가운데 하나라도 뜻이 겹치면 뺀다.
    late final sameMeaningTexts = _textsSharingMeaning(
        word, others, rootsOfOthers, keysOfOthers, plainMeaningsOfOthers);
    // 띄어쓰기 없는 언어에서 이 단어를 품은 더 긴 단어(学을 묻는데 学习·学校).
    late final longer = _spacelessLanguages.contains(language.trim())
        ? _longerWordsContaining(word, others)
        : const <String>[];
    for (final example in examples) {
      // 꾸미는 말은 예문에 비교급·최상급으로 든 것도 찾는다(bigger, biggest).
      // 꾸미는 말인지는 그런 낱말이 예문에 있을 때만 묻는다 - 낼 문제가 없는데
      // 단어마다 뜻을 읽지 않는다. 모은 더 긴 단어 안의 것은 비우지 않는다.
      final blanked = _outsideOf(
          example.text,
          longer,
          (text) => _blankAllForms(text, word.word, language,
              () => wordMeaningKind(word.meaning) == WordMeaningKind.modifier));
      if (blanked == null) continue;
      // 예문이 그 단어뿐이면(Absolutely!) 빈칸만 남는다. 해석도 없으면 고를
      // 실마리가 없어 찍는 문제가 된다. 다른 예문으로 해 본다(2026-12-12).
      final hint = _hintWithoutWord(example.translation, word, language);
      if (hint.isEmpty && _nothingButBlanks(blanked)) continue;
      final sentence = _sentenceKey(example.text);
      if (avoid.contains(sentence)) {
        onAvoided?.call();
        continue;
      }
      final picked = _choicesFor(
        word.word,
        [
          for (final other in pool ?? words)
            if (other.id != word.id) other,
        ],
        rng,
        textOf: (other) => other.word,
        // 그 예문에 이미 든 단어는 보기로 내지 않는다. 빈칸 자리에 꼴만 바뀌어
        // 들어맞는 단어(run을 묻는데 running)가 여기서 걸린다.
        alsoFits: (other) =>
            sameMeaningTexts.contains(_plainWord(other.word)) ||
            _blankOutWord(example.text, other.word, language,
                    () => kinds[other.id] == WordMeaningKind.modifier) !=
                null,
        // 뜻의 꼴이 같은 단어(꾸미는 말 자리에는 꾸미는 말)를 먼저 낸다.
        sameKind: (other) => kinds[other.id] == kinds[word.id],
        // 바로 앞 두 문제의 답(방금 채운 단어)은 모자랄 때만 보기로 낸다
        // (2026-12-13에 쟀다: 열한 단어 단어장에서 문제의 31%에 들었다 -
        // 방금 쓴 단어라 기억만으로 하나를 지운다).
        lastResort: (other) => recentIds.contains(other.id),
      );
      // 이 예문에 다른 단어가 모두 들어 있으면 틀린 보기가 없다. 다른 예문으로
      // 해 본다(예문을 섞으니, 여기서 그만두면 판마다 됐다 안 됐다 한다).
      if (picked == null) continue;
      // 판의 차례대로 낼 때는 [avoid]가 곧 [usedSentences]다. 미뤄 둔 단어의
      // 예문은 이미 거기 있다.
      avoid.add(sentence);
      return WordGameQuestion(
        wordId: word.id,
        prompt: blanked,
        hint: hint,
        hintReveal: _hintToReveal(example.translation, hint),
        choices: _choicesInBlankCase(
            picked.choices, picked.answerIndex, example.text, blanked),
        answerIndex: picked.answerIndex,
        reveal: example.text.trim(),
        say: example.text.trim(),
      );
    }
    return null;
  }

  // 쓸 예문이 이미 나온 문장뿐이라 미뤄 둔 단어들. 낼 수 있는 데까지 미뤘다가
  // 낸다 - 같은 문장이 또 나오더라도 되도록 멀리 떨어지게. 미뤄 둔 것끼리도
  // 같은 문장이면(한 문장에서 단어를 셋 모았다) 한 바퀴에 하나씩만 낸다.
  final later = <MyWord>[];
  void askLater() {
    var waiting = later.toList();
    later.clear();
    while (waiting.isNotEmpty) {
      final usedThisTurn = <String>{};
      final next = <MyWord>[];
      for (final word in _crowdedSentencesFirst(waiting)) {
        if (questions.length >= count) break;
        var avoided = false;
        final question = questionOf(word,
            avoid: usedThisTurn, onAvoided: () => avoided = true);
        if (question != null) {
          questions.add(question);
        } else if (avoided) {
          next.add(word);
        }
      }
      waiting = next;
    }
  }

  var pastDue = false;
  for (final word in _askOrder(words, dueIds, rng, plays)) {
    if (questions.length >= count) break;
    // 복습할 단어가 먼저다: 복습할 단어를 다 지났으면, 미뤄 둔 복습할 단어를
    // 나머지 단어보다 먼저 낸다.
    if (!pastDue && !dueIds.contains(word.id)) {
      pastDue = true;
      askLater();
      if (questions.length >= count) break;
    }
    var avoided = false;
    final question =
        questionOf(word, avoid: usedSentences, onAvoided: () => avoided = true);
    if (question != null) {
      questions.add(question);
    } else if (avoided) {
      later.add(word);
    }
  }
  askLater();
  return questions;
}

/// 빈칸 문제 밑에 보일 예문의 해석 [translation]에서 그 단어 [word]를 비운 글
/// (2026-12-13). 한국어 해석에도 줄임말·이름은 영어 그대로 적는 일이 많아(나는
/// TV를 본다, iPhone을 샀다) 해석이 답을 보여 줬다. 비우고 나서 빈칸·부호뿐이면
/// 빈 글이다 - 보일 것이 없다.
String _hintWithoutWord(String translation, MyWord word, String language) {
  final hint = translation.trim();
  // 빈칸이 붙어도 괜찮다(문제 글이 아니다).
  final hidden = _blankEveryForm(hint, word.word, language,
          () => wordMeaningKind(word.meaning) == WordMeaningKind.modifier) ??
      hint;
  return _nothingButBlanks(hidden) ? '' : hidden;
}

/// 답한 뒤에 보일 해석. [hint]가 [translation]에서 단어를 비운 글일 때만 채운
/// 해석을 돌려준다. 비운 것이 없거나 [hint]가 아예 없으면(빈칸뿐이라 줄을
/// 두지 않은 것) 빈 글이다 - 답한 뒤에 없던 줄이 생기면 화면이 밀린다.
String _hintToReveal(String translation, String hint) {
  final full = translation.trim();
  return hint.isEmpty || hint == full ? '' : full;
}

/// 빈칸 둘이 띄어쓰기만 두고 붙은 것.
final RegExp _adjacentBlanks = RegExp('$wordGameBlank\\s*$wordGameBlank');

/// [text]에서 [word]의 꼴을 **모두** 비운 글. 없으면 null(2026-12-13).
///
/// [_blankOutWord]는 그대로 든 꼴·규칙대로 바뀐 꼴을 찾으면 규칙을 따르지 않는
/// 꼴(ran)과 일본어의 바뀐 꼴(走って)은 보지 않는다. 한 예문에 같은 말이 꼴만
/// 달리 두 번 들면(He runs and ran) 한쪽이 그대로 남아 답이 보였다. 남은 꼴이
/// 없을 때까지 다시 비운다. 빈칸 둘이 붙으면(I have had enough의 have와 had)
/// 어색한 문제가 되니 이 예문은 쓰지 않는다(null).
String? _blankAllForms(
    String text, String word, String language, bool Function() isAdjective) {
  final blanked = _blankEveryForm(text, word, language, isAdjective);
  if (blanked == null) return null;
  return _adjacentBlanks.hasMatch(blanked) ? null : blanked;
}

/// 띄어쓰기 없이 적는 언어. 낱말 경계를 글로 알 수 없다.
const Set<String> _spacelessLanguages = {'중국어', '일본어'};

/// [pool]에서 [word]의 글을 품은 더 긴 단어의 글. 学을 묻는데
/// 学习·学校를 모았으면 그 둘이다.
List<String> _longerWordsContaining(MyWord word, List<MyWord> pool) {
  final target = wordGameSpokenText(word.word).trim();
  if (target.isEmpty) return const [];
  final found = <String>{
    for (final other in pool)
      if (other.id != word.id)
        if (wordGameSpokenText(other.word).trim() case final text
            when text.length > target.length && text.contains(target))
          text,
  };
  return found.toList();
}

/// 쓰지 않는 글자(사용자 영역)로 가린 자리. 가린 것 하나에 한 글자.
final RegExp _maskedMark = RegExp('[\uE000-\uF8FF]');

/// [text]에서 [longer]에 든 글을 가리고 [blank]로 비운 뒤 가린 것을 되돌린
/// 글(2026-12-13). 学을 묻는데 我想学习中文이면, 모은 学习 안의 学은 비우지
/// 않는다(`我想_____习中文`이 됐다). 띄어쓰기 없는 언어는 낱말 경계를 몰라,
/// 모은 더 긴 단어로만 가린다. 가린 밖에서 못 찾으면 null.
String? _outsideOf(
    String text, List<String> longer, String? Function(String text) blank) {
  if (longer.isEmpty || _maskedMark.hasMatch(text)) return blank(text);
  final hidden = <String>[];
  var masked = text;
  for (final long in longer) {
    masked = masked.replaceAllMapped(long, (match) {
      final mark = String.fromCharCode(0xE000 + hidden.length);
      hidden.add(match[0]!);
      return mark;
    });
  }
  // 가릴 글자가 모자라면(6400자리 넘게 가렸다) 가리지 않는다.
  if (hidden.isEmpty || hidden.length > 0xF8FF - 0xE000) return blank(text);
  final blanked = blank(masked);
  if (blanked == null) return null;
  return blanked.replaceAllMapped(
      _maskedMark, (match) => hidden[match[0]!.codeUnitAt(0) - 0xE000]);
}

/// [text]에서 [word]의 꼴을 모두 비운 글. 없으면 null.
String? _blankEveryForm(
    String text, String word, String language, bool Function() isAdjective) {
  final first = _blankOutWord(text, word, language, isAdjective);
  if (first == null) return null;
  // 한 번 더 비우면 된다. [_blankOutWord]가 먼저 찾는 무리(그대로·규칙대로
  // 바뀐 꼴·붙은 구동사)를 찾고 나서 남기는 무리는 하나뿐이다: 영어 낱말 하나는
  // 불규칙 꼴, 영어 구동사는 사이에 말이 낀 꼴, 일본어는 바뀐 꼴.
  return _blankOutWord(first, word, language, isAdjective) ?? first;
}

/// 예문을 견주는 열쇠: 대소문자·띄어쓰기·부호를 뺀 글. 같은 문장을 부호만
/// 달리 적은 것도 같은 예문으로 본다.
String _sentenceKey(String text) => _normalizeTyped(text);

/// [words]를, 같은 예문(첫 예문으로 본다)의 단어가 많은 것부터 놓는다. 수가
/// 같으면 받은 차례다. 미뤄 둔 단어를 한 바퀴씩 낼 때, 다음 바퀴에 또 나올
/// 문장을 이번 바퀴의 앞쪽에 두어 둘이 붙지 않게 한다.
List<MyWord> _crowdedSentencesFirst(List<MyWord> words) {
  String keyOf(MyWord word) =>
      word.examples.isEmpty ? '' : _sentenceKey(word.examples.first.text);
  final crowd = <String, int>{};
  for (final word in words) {
    crowd.update(keyOf(word), (n) => n + 1, ifAbsent: () => 1);
  }
  final order = [for (var i = 0; i < words.length; i++) i]..sort((a, b) {
      final byCrowd =
          crowd[keyOf(words[b])]!.compareTo(crowd[keyOf(words[a])]!);
      return byCrowd != 0 ? byCrowd : a.compareTo(b);
    });
  return [for (final i in order) words[i]];
}

/// 뜻 안의 괄호 덧말: (…) [ … ] 【…】 （…） ［…］.
final RegExp _meaningBracket = RegExp(r'[(\[【（［][^)\]】）］]*[)\]】）］]');

/// 게임에서 [word]의 뜻으로 **보여 줄** 글: 뜻에 그 단어가 들어 있으면 뺀 것
/// (2026-12-13). 다 맞힌 뒤에 보여 주는 뜻(정답 풀이, 결과 줄)은 적은 그대로다.
///
/// 뜻을 '포기하다 (give up)', '카페(café)', 'OK, 좋아'처럼 단어를 붙여 적으면,
/// 스펠링 쓰기는 문제 글에 답이 보이고, 뜻 고르기·듣고 고르기·카드 짝·OX
/// 퀴즈는 그 단어가 든 뜻이 짝인 것이 글자만 보고 드러났다. 단어(꼴이 바뀐 것
/// 포함, [blankOutWord])가 든 괄호 덧말을 빼고, 쉼표 따위로 나눈 낱뜻 가운데
/// 단어가 든 것을 뺀다. 다 빼면 남는 것이 없으면 적은 그대로다.
String wordGameShownMeaning(MyWord word) {
  final meaning = word.meaning.trim();
  final target = word.word.trim();
  if (meaning.isEmpty || target.isEmpty) return meaning;
  // 단어 글의 앞 두 글자가 뜻에 없으면 무늬를 만들어 찾지 않는다 - 보기를 고를
  // 때 모은 단어 전체의 뜻에 이것을 묻는다(8000개에 뜻 고르기 한 판이 1분
  // 걸렸다). 앞이 바뀌는 불규칙 꼴(go · went)은 그래서 못 뺀다.
  if (!_normalizeTyped(meaning).contains(_headOf(_plainWord(target)))) {
    return meaning;
  }
  bool hasWord(String text) =>
      blankOutWord(text, target, language: word.language) != null;
  if (!hasWord(meaning)) return meaning;
  var shown = meaning.replaceAllMapped(
      _meaningBracket, (m) => hasWord(m.group(0)!) ? ' ' : m.group(0)!);
  if (hasWord(shown)) {
    // 낱뜻으로 나눈다. 나눈 부호는 남은 것 사이에 처음 것을 다시 쓴다.
    final separator = _meaningSeparators.firstMatch(shown)?.group(0) ?? ',';
    final parts = tidyMeaningList(shown).split(_meaningSeparators);
    final kept = [
      for (final part in parts)
        if (part.trim().isNotEmpty && !hasWord(part)) part.trim(),
    ];
    shown = kept.join(switch (separator) {
      '/' || '／' => ' $separator ',
      '·' || '、' => separator,
      _ => '$separator ',
    });
  }
  shown =
      shown.replaceAll(_spaceRun, ' ').replaceAll(_spaceBeforeComma, '').trim();
  return shown.isEmpty || hasWord(shown) ? meaning : shown;
}

/// 뜻을 묻는 문제(뜻 고르기, 뜻 그대로 쓰기)에서 단어 아래에 보일 발음. 발음이
/// 뜻과 겹치면 빈 글이다(2026-12-13).
///
/// 발음 칸은 소리 나는 대로 적은 한글이다. 외래어는 발음이 곧 뜻이라(coffee의
/// 발음 '커피', 뜻 '커피') 힌트가 답을 보여 줬다. 발음이 뜻이나 뜻의 한 낱뜻에
/// 들어 있거나 그 반대면 감춘다(띄어쓰기·부호는 안 본다. 한 글자는 같을 때만).
String wordGamePronunciationHint(MyWord word) {
  final sound = word.pronunciation.trim();
  final plainSound = _normalizeTyped(sound);
  // 부호뿐인 발음('-')은 보일 것이 없다.
  if (plainSound.isEmpty) return '';
  final meaning = word.meaning.trim();
  for (final part in [meaning, ...meaning.split(_meaningSeparators)]) {
    final plainPart = _normalizeTyped(part);
    // 한 글자는 같을 때만 본다(pen의 '펜'). 한 글자가 든 것까지 보면 거의 다 걸린다.
    if (plainPart == plainSound ||
        (plainSound.length >= 2 && plainPart.contains(plainSound)) ||
        (plainPart.length >= 2 && plainSound.contains(plainPart)) ||
        _oneLetterApart(plainPart, plainSound)) {
      return '';
    }
  }
  return sound;
}

/// 두 글자 이상이고 길이가 같은 [a]와 [b]가 한 글자만 다른지. 외래어는 적는 법이
/// 여럿이다(주스·쥬스, 초콜릿·초콜렛).
bool _oneLetterApart(String a, String b) {
  if (a.length != b.length || a.length < 2) return false;
  var differ = 0;
  for (var i = 0; i < a.length; i++) {
    if (a[i] != b[i]) differ++;
  }
  return differ == 1;
}

/// 뜻 고르기 문제들. [words]는 한 언어의 단어, [dueIds]는 그 가운데 복습할
/// 때가 된 단어의 id다.
///
/// 뜻이 적힌 단어만 문제가 되고, 오답도 뜻이 적힌 다른 단어에서 뽑는다.
/// 뜻이 겹치는 단어와 글이 같은 단어의 뜻은 오답으로 내지 않는다. 오답은
/// [pool]에서 뽑는다(없으면 [words]).
List<WordGameQuestion> buildMeaningQuestions({
  required List<MyWord> words,
  List<MyWord>? pool,
  Set<String> dueIds = const {},
  Map<String, int> plays = const {},
  Random? random,
  int count = wordGameQuestionCount,
}) =>
    _meaningQuestions(
        words: words,
        pool: pool,
        dueIds: dueIds,
        plays: plays,
        random: random,
        count: count,
        bySound: false);

/// 뜻을 고르는 문제들. [bySound]면 단어를 소리로만 내는 문제라, 소리가 같은
/// 단어의 뜻도 틀린 보기로 내지 않는다([_meaningAlsoFitsFor]).
List<WordGameQuestion> _meaningQuestions({
  required List<MyWord> words,
  required List<MyWord>? pool,
  required Set<String> dueIds,
  required Map<String, int> plays,
  required Random? random,
  required int count,
  required bool bySound,
}) {
  final rng = random ?? Random();
  final questions = <WordGameQuestion>[];
  late final kinds = _kindsOf([...?pool, ...words]);
  late final keysOfPool = _plainWordsOf(pool ?? words);
  late final sounds = {
    for (final other in pool ?? words) other.id: _plainSound(other),
  };
  // 보기를 고를 때 모은 단어 전체의 보이는 뜻을 본다. 단어마다 한 번만 만든다.
  final shown = <String, String>{};
  String shownOf(MyWord other) =>
      shown.putIfAbsent(other.id, () => wordGameShownMeaning(other));
  // 바로 앞 두 문제에서 물은 단어. 그 뜻은 방금 정답으로 본 것이라 틀린 보기로
  // 내면 기억만으로 하나를 지운다(2026-12-13에 쟀다: 열한 단어 단어장에서
  // 문제의 31%에 바로 앞 문제의 정답이 보기로 들었다).
  final recent = <String>[];
  for (final word in _askOrder(words, dueIds, rng, plays)) {
    if (questions.length >= count) break;
    if (word.meaning.trim().isEmpty) continue;
    // 읽을 글자가 없는 단어(`…`, `♥`)는 소리로 낼 수 없다.
    if (bySound && !_hasLettersToSay(word.word)) continue;
    final picked = _choicesFor(
      shownOf(word),
      [
        for (final other in pool ?? words)
          if (other.id != word.id) other,
      ],
      rng,
      textOf: shownOf,
      alsoFits: _meaningAlsoFitsFor(word, pool ?? words, keysOfPool,
          sounds: bySound ? sounds : null),
      // 뜻의 꼴이 같은 것('거대한'에는 '긴장한'·'조용한')을 먼저 낸다.
      sameKind: (other) => kinds[other.id] == kinds[word.id],
      sameChoice: (one, other) =>
          meaningsNearlyOverlap(one.meaning, other.meaning),
      lastResort: (other) => recent.contains(other.id),
    );
    if (picked == null) continue;
    questions.add(WordGameQuestion(
      wordId: word.id,
      prompt: word.word.trim(),
      hint: wordGamePronunciationHint(word),
      choices: picked.choices,
      answerIndex: picked.answerIndex,
      say: wordGameSpokenText(word.word),
    ));
    recent.add(word.id);
    if (recent.length > _recentAvoid) recent.removeAt(0);
  }
  return questions;
}

/// 듣고 고르기 문제들. 단어를 읽어 주고 뜻을 고르게 한다.
///
/// 뜻 고르기와 같은 단어·보기를 쓰되 단어 글을 감춘다. 답한 뒤에 단어를 보여 준다.
/// 글이 안 보이니 **소리가 같은 단어**(暑い·熱い, 他·她, flower·flour)의 뜻은
/// 틀린 보기로 내지 않는다 - 발음을 같게 적어 둔 단어로 안다([_plainSound]).
List<WordGameQuestion> buildListenQuestions({
  required List<MyWord> words,
  List<MyWord>? pool,
  Set<String> dueIds = const {},
  Map<String, int> plays = const {},
  Random? random,
  int count = wordGameQuestionCount,
}) =>
    [
      for (final q in _meaningQuestions(
          words: words,
          pool: pool,
          dueIds: dueIds,
          plays: plays,
          random: random,
          count: count,
          bySound: true))
        WordGameQuestion(
          wordId: q.wordId,
          prompt: '',
          // 읽을 때는 단어에 붙인 덧말을 뺀다. 답한 뒤에는 모은 그대로 보인다.
          speak: wordGameSpokenText(q.prompt),
          reveal: q.prompt,
          choices: q.choices,
          answerIndex: q.answerIndex,
        ),
    ];

/// OX 퀴즈의 보기. 앞이 '맞는 짝'이다.
const List<String> wordGameTrueFalseChoices = ['맞아요', '아니에요'];

/// OX 퀴즈 문제들: 단어와 뜻 한 쌍을 보여 주고 맞는 짝인지 고르게 한다
/// (2026-12-11. 다른 단어 게임들의 '맞다/아니다' 문제 꼴을 참고했다).
///
/// 절반쯤은 다른 단어의 뜻을 붙여 틀린 짝으로 낸다. 뜻이 겹치는 단어나 글이
/// 같은 단어의 뜻은 붙이지 않는다 - 틀린 짝으로 냈는데 사실은 맞는 짝이 된다.
/// 붙일 뜻이 없으면 맞는 짝으로 낸다. 틀린 짝에 쓸 뜻은 [pool]에서 뽑는다
/// (없으면 [words]).
List<WordGameQuestion> buildTrueFalseQuestions({
  required List<MyWord> words,
  List<MyWord>? pool,
  Set<String> dueIds = const {},
  Map<String, int> plays = const {},
  Random? random,
  int count = wordGameQuestionCount,
}) {
  final rng = random ?? Random();
  final questions = <WordGameQuestion>[];
  late final kinds = _kindsOf([...?pool, ...words]);
  late final keysOfPool = _plainWordsOf(pool ?? words);
  final asked =
      _wordsWithMeaning(words, dueIds, rng, plays).take(count).toList();
  // 이 판에서 틀린 짝으로 쓴 뜻(보이는 글)과, 아직 묻지 않은 단어.
  final usedDecoys = <String>{};
  final askedLater = {for (final word in asked) word.id};
  // 보이는 뜻은 단어마다 한 번만 만든다(모은 단어 전체를 차례 매길 때 본다).
  final shown = <String, String>{};
  String shownOf(MyWord other) =>
      shown.putIfAbsent(other.id, () => wordGameShownMeaning(other));
  // 바로 앞 두 문제에서 물은 단어. 그 뜻은 방금 본 것이라 틀린 짝에 붙이면
  // 기억만으로 가려낸다(2026-12-13에 쟀다: 열한 단어 단어장에서 틀린 짝의
  // 33%가 바로 앞 문제 단어의 뜻이었다 - 아무렇게나면 10%).
  final recent = <String>[];
  for (final word in asked) {
    askedLater.remove(word.id);
    final text = word.word.trim();
    final meaning = word.meaning.trim();
    String? wrongMeaning;
    if (rng.nextBool()) {
      final shuffled = [
        for (final other in pool ?? words)
          if (other.id != word.id) other,
      ]..shuffle(rng);
      // 틀린 짝에 붙일 뜻도 꼴이 같은 것에서 먼저 고른다('take / 월요일'보다
      // 'take / 포기하다'가 가려내기 어렵다).
      final byKind =
          _splitByKind(shuffled, (other) => kinds[other.id] == kinds[word.id]);
      // 한 판에 같은 뜻을 틀린 짝으로 두 번 붙이지 않는다 - 두 번째부터는 '그
      // 뜻은 미끼'로 외워 고른다. 뒤에 물을 단어의 뜻도 되도록 안 붙인다 - 미끼로
      // 본 뜻이 뒤에 제 단어와 맞는 짝으로 나오면 외운 대로 '아니에요'를 고른다
      // (2026-12-13에 쟀다: 열한 단어 단어장의 판 69%에서 같은 뜻이 두 번 나왔다).
      // 둘 다 모자라면 쓴다 - 틀린 짝이 없는 것보다 낫다. 차례: 안 쓴 뜻이
      // 먼저(같은 꼴, 그 안에서 뒤에 안 물을 단어가 먼저), 쓴 뜻은 맨 뒤.
      List<MyWord> fresh(List<MyWord> group, {required bool later}) => [
            for (final other in group)
              if (!usedDecoys.contains(shownOf(other)) &&
                  askedLater.contains(other.id) == later)
                other,
          ];
      final groups =
          byKind == null ? [shuffled] : [byKind.alike, byKind.unlike];
      // 안 쓴 뜻 가운데 바로 앞에 물은 단어의 것은 그 무리의 뒤로 보낸다.
      List<MyWord> notRecentFirst(List<MyWord> group) => [
            for (final other in group)
              if (!recent.contains(other.id)) other,
            for (final other in group)
              if (recent.contains(other.id)) other,
          ];
      final others = [
        for (final group in groups) ...[
          ...notRecentFirst(fresh(group, later: false)),
          ...fresh(group, later: true),
        ],
        for (final group in groups)
          for (final other in group)
            if (usedDecoys.contains(shownOf(other))) other,
      ];
      final alsoFits = _meaningAlsoFitsFor(word, pool ?? words, keysOfPool);
      for (final other in others) {
        if (other.meaning.trim().isEmpty || alsoFits(other)) {
          continue;
        }
        wrongMeaning = shownOf(other);
        usedDecoys.add(wrongMeaning);
        break;
      }
    }
    final isTrue = wrongMeaning == null;
    questions.add(WordGameQuestion(
      wordId: word.id,
      prompt: '$text\n${wrongMeaning ?? shownOf(word)}',
      choices: wordGameTrueFalseChoices,
      choicesKeepOrder: true,
      answerIndex: isTrue ? 0 : 1,
      // 틀린 짝이었으면 답한 뒤에 제 뜻을 보여 준다.
      reveal: isTrue ? '' : '$text\n$meaning',
      wrongNote: isTrue ? '맞는 짝이에요' : '뜻은 $meaning',
      rightNote: isTrue ? '' : '뜻은 $meaning',
      recap: (text, meaning),
      say: wordGameSpokenText(text),
    ));
    recent.add(word.id);
    if (recent.length > _recentAvoid) recent.removeAt(0);
  }
  return questions;
}

/// 틀린 보기·틀린 짝의 뜻으로 되도록 안 쓰는 '바로 앞에 물은 단어'의 수
/// (뜻 고르기·듣고 고르기·OX 퀴즈).
const int _recentAvoid = 2;

// ── 답을 글로 적는 게임 ─────────────────────────────────────────────────

/// 답을 글로 적는 문제 하나.
@immutable
class WordTypingQuestion {
  const WordTypingQuestion({
    required this.wordId,
    required this.prompt,
    required this.answer,
    this.hint = '',
    this.alsoAccepted = const [],
    this.alike = const [],
    this.say = '',
    this.anyMeaningPart = false,
    this.letters = const [],
  });

  /// 묻는 단어의 id.
  final String wordId;

  /// 자판 대신 눌러 적을 글자들([spellingLetters]). 영문 자판으로 적을 수 있는
  /// 답이면 비어 있다.
  final List<String> letters;

  /// 보여 주는 글(단어, 또는 뜻).
  final String prompt;

  /// 적어야 하는 글(뜻, 또는 단어).
  final String answer;

  /// 그 아래 작게 적는 글. 없으면 빈 글.
  final String hint;

  /// [answer] 말고도 맞다고 치는 글(2026-12-11). 보여 준 글만으로는 어느 것을
  /// 묻는지 가릴 수 없는 답이다 - 스펠링 쓰기에서 뜻이 겹치는 다른 단어,
  /// 뜻 그대로 쓰기에서 글이 같은 단어의 다른 뜻.
  final List<String> alsoAccepted;

  /// 묻는 단어는 아니지만 뜻이 비슷한 다른 단어들(손님 눈 목록 25 '저2', 12-25):
  /// 끝만 다른 뜻으로 모은 것('큰'을 묻는데 large를 '크다'로)과 유의어로 적어 둔
  /// 것. 적으면 틀렸다고 하지 않고 다른 단어라고 알린다([isAlike]).
  final List<String> alike;

  /// 답을 매긴 뒤에 듣기 단추로 들려줄 글(그 단어). 없으면 단추를 두지 않는다.
  final String say;

  /// 낱뜻 가운데 하나만 적어도 맞는지(뜻 그대로 쓰기, 사용자 결정 2026-12-14).
  /// '미루다, 연기하다'에 '미루다'만 적어도, 끝만 다른 꼴('크다'에 '큰')로
  /// 적어도 맞다([typedMeaningPartFits]).
  final bool anyMeaningPart;

  /// 적은 답 [typed]가 맞는지([typedAnswerFits]).
  bool accepts(String typed) =>
      typedAnswerFits(typed, answer) ||
      alsoAccepted.any((other) => typedAnswerFits(typed, other)) ||
      (anyMeaningPart &&
          [answer, ...alsoAccepted]
              .any((right) => typedMeaningPartFits(typed, right)));

  /// 맞았지만 적어 둔 뜻을 다 적은 것은 아닌지(여러 뜻 가운데 하나만, 또는 끝만
  /// 다른 꼴로). 그때는 맞았다는 말에 적어 둔 뜻을 붙인다 - 안 적은 뜻도 한 번
  /// 더 본다(손님 눈 목록 27 '오2', 12-26).
  bool leavesOutMeaning(String typed) =>
      anyMeaningPart && accepts(typed) && !typedAnswerFits(typed, answer);

  /// 맞는 답은 아니지만 뜻이 비슷한 다른 단어([alike])인지.
  bool isAlike(String typed) =>
      !accepts(typed) && alike.any((other) => typedAnswerFits(typed, other));

  /// 틀렸지만 글자 하나 차이인지. 틀렸다고 알릴 때 '거의 맞았어요'를 붙인다.
  /// 안 적어도 되는 글자([optionalAnswerLetters])를 뺀 것과도, 낱뜻의 차례를
  /// 바꾼 것과도 견준다 - 그렇게 적어도 맞는 답이기 때문이다.
  bool isClose(String typed) =>
      !accepts(typed) &&
      ([answer, ...alsoAccepted].any((right) => {right, _requiredText(right)}
              .any((form) => _reorderings(form)
                  .any((one) => typedAnswerIsClose(typed, one)))) ||
          // 낱뜻 하나만 적어도 맞는 문제는 낱뜻 하나와도 견준다('미루다,
          // 연기하다'에 '미류다', 2026-12-14).
          (anyMeaningPart &&
              _meaningSpans(answer).any((span) =>
                  typedAnswerIsClose(typed, _requiredText(span.text)))));

  /// 정답에서 짚을 글자([missedAnswerLetters]). 낱뜻 하나만 적어도 맞는 문제는
  /// 적은 것과 가장 가까운 낱뜻 안에서 짚는다(2026-12-14) - 정답 전체와 견주면
  /// 다른 낱뜻을 통째로 빠뜨린 것으로 보아 아무것도 짚지 않았다.
  Set<int> missedLetters(String typed) {
    // 낱뜻부터 본다 - 정답 전체와 먼저 견주면 안 적은 낱뜻까지 빠뜨렸다고 짚는다
    // ('가다, 지나가다'에 '지나거다').
    for (final span in anyMeaningPart
        ? _meaningSpans(answer)
        : const <({String text, int start})>[]) {
      if (!typedAnswerIsClose(typed, _requiredText(span.text))) continue;
      final inPart = missedAnswerLetters(typed, span.text);
      if (inPart.isNotEmpty) return {for (final at in inPart) at + span.start};
    }
    return missedAnswerLetters(typed, answer);
  }
}

/// 뜻 글 [meaning]을 쉼표 따위로 나눈 낱뜻들과 그 시작 자리(rune 차례).
List<({String text, int start})> _meaningSpans(String meaning) {
  final runes = meaning.runes.toList();
  // 덧말 안의 쉼표('(시간, 세월이) 지나다')에서는 나누지 않는다.
  final optional = optionalAnswerLetters(meaning);
  final spans = <({String text, int start})>[];
  var start = 0;
  // 낱뜻 앞뒤의 빈칸은 그대로 둔다 - 견줄 때 빈칸은 안 보고, 짚는 자리는
  // rune 차례라 빈칸을 넣어 세도 같다.
  void close(int end) {
    if (String.fromCharCodes(runes.sublist(start, end)).trim().isNotEmpty) {
      spans.add((
        text: String.fromCharCodes(runes.sublist(start, end)),
        start: start
      ));
    }
  }

  for (var i = 0; i < runes.length; i++) {
    if (!optional.contains(i) &&
        _meaningSeparators.hasMatch(String.fromCharCode(runes[i]))) {
      close(i);
      start = i + 1;
    }
  }
  close(runes.length);
  return spans;
}

/// 견줄 때 보지 않는 것: 띄어쓰기와 문장 부호·기호, 글자 뒤에 따로 붙인 악센트
/// 표(그 글자의 악센트는 [foldAccents]가 뗀다).
final RegExp _ignoredInTyped =
    RegExp(r'[\s\p{P}\p{S}\u0300-\u036F]', unicode: true);

/// 전각 영문자·숫자·부호(Ａ, １, ？). 반각보다 0xFEE0 뒤에 같은 차례로 있다.
final RegExp _fullWidth = RegExp('[\uFF01-\uFF5E]');
const int _fullWidthGap = 0xFEE0;

/// 전각 영문자·숫자·부호를 반각으로 바꾼 글(2026-12-12). 일본어·중국어 글에는
/// 전각 글자가 섞여 있고(Ｔシャツ, １０時), 자판에 따라 같은 글자가 전각으로도
/// 반각으로도 들어간다. 견줄 때는 같은 글자로 본다. 글자 수는 바뀌지 않는다.
///
/// 반각 가타카나(ｺｰﾋｰ)는 바꾸지 않는다 - 탁점이 따로 떨어져 글자 수가 달라진다.
String _foldWidth(String text) => text.replaceAllMapped(
      _fullWidth,
      (match) =>
          String.fromCharCode(match.group(0)!.codeUnitAt(0) - _fullWidthGap),
    );

/// 영문 자판에 없는 글자: 로마자(악센트가 붙은 것 포함)·숫자·띄어쓰기·부호가
/// 아닌 것.
final RegExp _notOnLatinKeys = RegExp(
  r'[^\s\p{P}\p{S}\p{M}0-9\p{Script=Latin}]',
  unicode: true,
);

/// 정답 [answer]를 영문 자판으로 적을 수 있는지(2026-12-12). 한자·가나·한글·
/// 키릴 글자 같은 것이 하나라도 들면 아니다. 전각 영문자는 반각으로 적어도
/// 맞으니([typedAnswerMatches]) 로마자로 친다.
///
/// 스펠링 쓰기는 자판이 답을 알려 주지 않게 추천을 끄는데, 안드로이드는
/// '추천 끔'을 받으면 영문 전용 자판을 띄운다(Flutter가 비밀번호 칸 방식으로
/// 넘긴다). 그러면 일본어·중국어 답을 아예 못 적는다. 이것이 true인 답만 있을
/// 때 추천을 끈다.
bool typedWithLatinKeys(String answer) =>
    !_notOnLatinKeys.hasMatch(_foldWidth(answer));

String _normalizeTyped(String text) =>
    _americanSpelling(foldAccents(_foldWidth(text).toLowerCase()))
        .replaceAll(_ignoredInTyped, '');

/// 영국 철자의 앞부분 → 미국 철자(2026-12-13). 낱말이 이것으로 시작하면 그
/// 앞부분을 바꾼다 - colours·coloured·colourful, realised·realisation도 함께
/// 바뀐다. 영국 자막에서 colour로 모았는데 color로 적으면 틀렸다(같은 말이다).
///
/// 규칙(our→or, re→er, ise→ize)으로 바꾸지 않고 낱말을 적어 둔다 - 규칙으로
/// 바꾸면 your·four·hour가 yor·for·hor가 되고, fire·entire가 바뀐다.
const Map<String, String> _britishPrefixes = {
  // -our
  'colour': 'color', 'favour': 'favor', 'flavour': 'flavor', 'honour': 'honor',
  'humour': 'humor', 'labour': 'labor', 'neighbour': 'neighbor',
  'behaviour': 'behavior', 'harbour': 'harbor', 'rumour': 'rumor',
  'vapour': 'vapor', 'savour': 'savor', 'armour': 'armor',
  'endeavour': 'endeavor',
  'odour': 'odor', 'vigour': 'vigor', 'glamour': 'glamor',
  // -re
  'centre': 'center', 'theatre': 'theater', 'metre': 'meter', 'litre': 'liter',
  'fibre': 'fiber', 'calibre': 'caliber', 'sombre': 'somber',
  'spectre': 'specter',
  // -ce / -ogue / 그 밖
  'defence': 'defense', 'offence': 'offense', 'licence': 'license',
  'pretence': 'pretense', 'catalogue': 'catalog', 'dialogue': 'dialog',
  'analogue': 'analog', 'programme': 'program', 'grey': 'gray',
  'jewellery': 'jewelry', 'plough': 'plow', 'mould': 'mold', 'tyre': 'tire',
  'pyjama': 'pajama', 'aluminium': 'aluminum', 'practis': 'practic',
  'cheque': 'check', 'kerb': 'curb', 'sceptic': 'skeptic',
  'manoeuvre': 'maneuver',
  // -ise / -yse
  'realis': 'realiz', 'organis': 'organiz', 'recognis': 'recogniz',
  'apologis': 'apologiz', 'criticis': 'criticiz', 'emphasis': 'emphasiz',
  'memoris': 'memoriz', 'prioritis': 'prioritiz', 'summaris': 'summariz',
  'specialis': 'specializ', 'categoris': 'categoriz', 'minimis': 'minimiz',
  'maximis': 'maximiz', 'utilis': 'utiliz', 'finalis': 'finaliz',
  'customis': 'customiz', 'personalis': 'personaliz', 'visualis': 'visualiz',
  'analys': 'analyz', 'paralys': 'paralyz',
  // 겹친 l
  'travell': 'travel', 'cancell': 'cancel', 'labell': 'label',
  'modell': 'model',
  'fuell': 'fuel', 'signall': 'signal', 'totall': 'total',
  'counsell': 'counsel',
  'quarrell': 'quarrel', 'marvell': 'marvel', 'jewell': 'jewel',
  'dialled': 'dialed',
  'enrol': 'enroll', 'fulfil': 'fulfill', 'skilful': 'skillful',
};

/// [_britishPrefixes]를 첫 글자로 묶은 것(낱말마다 다 견주지 않게).
final Map<String, List<MapEntry<String, String>>> _britishByFirst = () {
  final byFirst = <String, List<MapEntry<String, String>>>{};
  for (final entry in _britishPrefixes.entries) {
    (byFirst[entry.key[0]] ??= []).add(entry);
  }
  // 긴 것부터 본다(jewellery가 jewell보다 먼저).
  for (final list in byFirst.values) {
    list.sort((a, b) => b.key.length.compareTo(a.key.length));
  }
  return byFirst;
}();

final RegExp _latinWord = RegExp('[a-z]+');

/// 소문자 글 [lower]의 영국 철자 낱말을 미국 철자로 바꾼다.
String _americanSpelling(String lower) {
  return lower.replaceAllMapped(_latinWord, (m) {
    final word = m.group(0)!;
    final candidates = _britishByFirst[word[0]];
    if (candidates == null) return word;
    for (final MapEntry(key: uk, value: us) in candidates) {
      // 미국 철자가 영국 철자보다 길고 그것으로 시작하면(enroll·fulfill), 그렇게
      // 시작하는 낱말은 이미 미국 철자다.
      final alreadyAmerican = us.length > uk.length && word.startsWith(us);
      if (word.startsWith(uk) && !alreadyAmerican) {
        return us + word.substring(uk.length);
      }
    }
    return word;
  });
}

/// 적은 답 [typed]가 정답 [answer]와 같은지.
///
/// 글자는 **빠짐없이** 같아야 한다. 대소문자, 띄어쓰기, 문장 부호는 보지
/// 않는다('잘 부러지는, 깨지기 쉬운'을 '잘부러지는 깨지기쉬운'으로 적어도
/// 맞다). 전각 영문자·숫자는 반각과 같은 글자로 본다('ＯＫ'를 'OK'로 적어도
/// 맞다). 부호만으로 된 정답은 그대로 견준다.
bool typedAnswerMatches(String typed, String answer) {
  final want = _normalizeTyped(answer);
  if (want.isEmpty) {
    return _foldWidth(typed.trim()) == _foldWidth(answer.trim());
  }
  return _normalizeTyped(typed) == want;
}

/// '~을', '~에' 같은 틀 표시: 낱말 맨 앞의 물결표부터 띄어쓰기 전까지. 낱말
/// 가운데의 물결표('10~20분')는 틀 표시가 아니다.
final RegExp _patternMark = RegExp(r'(?<![^\s,;])[~～〜]\S*');

/// 낱뜻이 이보다 많으면 차례를 바꿔 맞춰 보지 않는다(맞춰 볼 가짓수가 너무
/// 많아진다).
const int typedPartsMaxCount = 6;

/// 적은 답 [typed]를 정답 [answer]로 받아 줄지(2026-12-12).
/// [typedAnswerMatches]로 같으면 물론 맞고, 다 맞게 적었는데 틀렸다는 말을
/// 듣지 않게 다음도 받는다:
///
/// - 낱뜻의 차례만 다르다('미루다, 연기하다'에 '연기하다 미루다').
/// - 괄호로 붙인 덧말을 안 적었다('(값이) 비싼'에 '비싼').
/// - '~을' 같은 틀 표시를 안 적었다('~을 기대하다'에 '기대하다').
///
/// 낱뜻은 **빠짐없이** 적어야 한다 - 하나만 적은 것은 받지 않는다('뜻 그대로
/// 쓰기'다).
bool typedAnswerFits(String typed, String answer) {
  if (_fitsAsWritten(typed, answer)) return true;
  // 앞의 to(움직임 말 앞에 붙이는 것)는 있든 없든 같은 답이다(2026-12-13):
  // give up을 to give up으로, to borrow를 borrow로 적어도 맞다.
  final bareTyped = typed.replaceFirst(_leadingTo, '');
  final bareAnswer = _withoutInfinitiveTo(answer) ?? answer;
  if (bareTyped == typed && bareAnswer == answer) return false;
  return _fitsAsWritten(bareTyped, bareAnswer);
}

/// [word]가 to + 움직임 말(to borrow·to give up)이면 to를 뺀 것, 아니면 null.
/// to를 빼면 다른 말이 되는 것(to be honest·to and fro·to date·to my
/// surprise)은 null - 뒤 첫 낱말로 가린다([_notAfterInfinitiveTo]).
String? _withoutInfinitiveTo(String word) {
  final bare = word.replaceFirst(_leadingTo, '');
  if (bare == word) return null;
  final first = bare.trim().split(RegExp(r'\s+')).first.toLowerCase();
  return _notAfterInfinitiveTo.contains(first) ? null : bare;
}

/// 앞의 to를 움직임 말 앞의 to로 보지 않는 뒤 첫 낱말. be는 to be honest·to
/// be fair, 나머지는 움직임 말이 아니다(to date는 '지금까지', to go는 '포장').
const Set<String> _notAfterInfinitiveTo = {
  'be',
  'and',
  'the',
  'a',
  'an',
  'my',
  'your',
  'his',
  'her',
  'its',
  'our',
  'their',
  'some',
  'this',
  'that',
  'me',
  'you',
  'him',
  'us',
  'them',
  'what',
  'which',
  'whom',
  'no',
  'date',
  'go',
  'boot',
  'wit',
};

/// 글 맨 앞의 to와 그 뒤 띄어쓰기(뒤에 낱말이 이어질 때만).
final RegExp _leadingTo = RegExp(r'^\s*to\s+(?=\S)', caseSensitive: false);

/// [typedAnswerFits]에서 앞의 to를 따로 보기 전의 것.
bool _fitsAsWritten(String typed, String answer) {
  if (typedAnswerMatches(typed, answer)) return true;
  final got = _normalizeTyped(typed);
  for (final form in _meaningForms(answer)) {
    final parts = meaningParts(form).toList();
    if (parts.isEmpty) continue;
    if (parts.length > typedPartsMaxCount
        ? parts.join() == got
        : _madeOfAll(got, parts)) {
      return true;
    }
  }
  return false;
}

/// [text]가 [parts]를 하나도 빠짐없이, 차례와 상관없이 이어 붙인 글인지.
bool _madeOfAll(String text, List<String> parts) {
  if (parts.isEmpty) return text.isEmpty;
  for (var i = 0; i < parts.length; i++) {
    if (!text.startsWith(parts[i])) continue;
    final rest = [...parts]..removeAt(i);
    if (_madeOfAll(text.substring(parts[i].length), rest)) return true;
  }
  return false;
}

/// 정답 [answer]에서 **안 적어도 되는** 글자의 자리(글자 차례, 0부터): 괄호로
/// 붙인 덧말, '~을' 같은 틀 표시, 영어 사전의 자리 표시(sb·sth)
/// ([typedAnswerFits]가 빼고도 받는 것).
/// 힌트와 틀린 글자 짚기가 이 글자들을 빼고 본다(2026-12-12).
///
/// 그것을 빼면 적을 글자가 남지 않는 정답('(동사)', '~하다')은 빈 집합이다 -
/// 전부 적어야 한다.
Set<int> optionalAnswerLetters(String answer) {
  // 코드 단위로 표시해 두고 글자 차례로 옮긴다.
  final skipped = List.filled(answer.length, false);
  void mark(Iterable<RegExpMatch> matches) {
    for (final match in matches) {
      skipped.fillRange(match.start, match.end, true);
    }
  }

  mark(_meaningNote.allMatches(answer));
  // 덧말을 같은 길이의 빈칸으로 바꿔, 자리를 지킨 채 틀 표시를 찾는다.
  final withoutNotes = answer.replaceAllMapped(
      _meaningNote, (match) => ' ' * (match.end - match.start));
  mark(_patternMark.allMatches(withoutNotes));
  // 영어 사전의 자리 표시(sb·sth·-ing)와 끝의 someone도 안 적어도 된다
  // (2026-12-13). 'look after sb'의 힌트가 'l··· ····· ··'였다.
  mark(_englishPlaceholder.allMatches(withoutNotes));
  final someone = _trailingSomeone.firstMatch(withoutNotes);
  if (someone != null &&
      _withoutTrailingSomeone(withoutNotes) != withoutNotes) {
    mark([someone]);
  }

  final optional = <int>{};
  var required = 0;
  var unit = 0;
  var at = 0;
  for (final rune in answer.runes) {
    if (skipped[unit]) {
      optional.add(at);
    } else if (!_ignoredInTyped.hasMatch(String.fromCharCode(rune))) {
      required++;
    }
    unit += rune > 0xFFFF ? 2 : 1;
    at++;
  }
  return required == 0 ? const {} : optional;
}

/// [answer]에서 안 적어도 되는 글자를 뺀 글.
String _requiredText(String answer) {
  final optional = optionalAnswerLetters(answer);
  if (optional.isEmpty) return answer;
  final buffer = StringBuffer();
  var at = 0;
  for (final rune in answer.runes) {
    if (!optional.contains(at)) buffer.writeCharCode(rune);
    at++;
  }
  return buffer.toString();
}

/// 이보다 짧은 정답은 '거의 맞았다'를 보지 않는다. 짧은 말에서는 글자 하나가
/// 큰 차이다(cat과 cut).
const int typedCloseMinLength = 4;

/// 적은 답 [typed]가 정답 [answer]와 글자 하나 차이인지: 하나 빠졌거나, 하나
/// 더 적었거나, 하나가 다르거나, 이웃한 두 글자가 뒤바뀌었다(2026-12-11).
///
/// **맞은 것이 아니다.** 오타쯤으로 틀린 것을 알려 주려는 것이다. 견주는 법은
/// [typedAnswerMatches]와 같아 대소문자·띄어쓰기·문장 부호는 보지 않는다.
bool typedAnswerIsClose(String typed, String answer) {
  final a = _normalizeTyped(typed).runes.toList();
  final b = _normalizeTyped(answer).runes.toList();
  if (b.length < typedCloseMinLength) return false;

  if (a.length == b.length) {
    final differ = [
      for (var i = 0; i < a.length; i++)
        if (a[i] != b[i]) i,
    ];
    if (differ.length == 1) return true;
    return differ.length == 2 &&
        differ[1] == differ[0] + 1 &&
        a[differ[0]] == b[differ[1]] &&
        a[differ[1]] == b[differ[0]];
  }

  // 길이가 다르다: 긴 쪽에서 한 글자만 빼면 짧은 쪽이 되는지. 둘 넘게 길면
  // 두 번째로 건너뛸 때 걸린다.
  final longer = a.length > b.length ? a : b;
  final shorter = a.length > b.length ? b : a;
  var skipped = false;
  for (var i = 0, j = 0; i < longer.length; i++) {
    if (j < shorter.length && longer[i] == shorter[j]) {
      j++;
    } else if (skipped) {
      return false;
    } else {
      skipped = true;
    }
  }
  return true;
}

/// 정답이나 적은 답이 이보다 길면 틀린 글자를 짚지 않는다(견주는 일이 두
/// 글자 수의 곱만큼 든다).
const int typedDiffMaxLength = 80;

/// 정답 [answer]에서, 적은 답 [typed]에 빠졌거나 다르게 적힌 글자의 자리들
/// ([answer]를 rune으로 셌을 때의 차례, 2026-12-11). 틀린 답에 정답을 보일 때
/// 그 글자를 짚어(굵게, 뒤에 옅은 바탕) 어디서 틀렸는지 보이게 한다.
///
/// 견주는 법은 [typedAnswerMatches]와 같아 대소문자·띄어쓰기·문장 부호는 보지
/// 않는다. 두 글에 차례대로 같이 든 글자(가장 길게 잡은 것)를 맞게 적은 것으로
/// 치고, 정답의 나머지 글자를 돌려준다. 같은 글자가 이어지면(brittle의 tt)
/// 뒤의 것을 짚는다.
///
/// 짚어 줄 것이 없으면 빈 집합이다: 적은 것이 없다, 정답의 글자는 다 적었다
/// (더 적었을 뿐이다), 맞게 적은 글자가 정답의 절반이 안 된다(다른 말을 적었다 -
/// 거의 다 짚이면 알려 주는 것이 없다), 너무 길다([typedDiffMaxLength]).
Set<int> missedAnswerLetters(String typed, String answer) {
  // 안 적어도 되는 글자(괄호 덧말, 틀 표시)는 빠뜨려도 틀린 것이 아니다.
  final optional = optionalAnswerLetters(answer);
  // 견주는 글자만 낱뜻마다 모은다. 정답은 원래 자리를 같이 들고 간다.
  final parts = <List<(int, String)>>[[]];
  var at = 0;
  for (final rune in answer.runes) {
    final letter = String.fromCharCode(rune);
    if (optional.contains(at)) {
      // 덧말 안의 쉼표에서 낱뜻을 가르지 않는다.
    } else if (_meaningSeparators.hasMatch(letter)) {
      if (parts.last.isNotEmpty) parts.add([]);
    } else if (!_ignoredInTyped.hasMatch(letter)) {
      parts.last.add((at, foldAccents(_foldWidth(letter).toLowerCase())));
    }
    at++;
  }
  if (parts.length > 1 && parts.last.isEmpty) parts.removeLast();
  final got = [
    for (final rune in typed.runes)
      if (!_ignoredInTyped.hasMatch(String.fromCharCode(rune)))
        foldAccents(_foldWidth(String.fromCharCode(rune)).toLowerCase()),
  ];
  final n = parts.fold(0, (sum, part) => sum + part.length);
  if (n > typedDiffMaxLength || got.length > typedDiffMaxLength) {
    return const {};
  }

  // 낱뜻의 차례를 바꿔 적어도 맞는 답이다. 적은 것과 가장 많이 맞는 차례로
  // 짚는다(같으면 적어 둔 차례 - [_orderings]의 맨 앞이다).
  var bestSame = -1;
  var best = const <int>{};
  for (final order in _orderings(parts.length)) {
    final (same, missed) = _missedIn([for (final i in order) ...parts[i]], got);
    if (same > bestSame) {
      bestSame = same;
      best = missed;
    }
  }
  // 절반도 못 맞혔으면 짚지 않는다. 다 맞게 적었으면 짚이는 것이 없다.
  return bestSame * 2 < n ? const {} : best;
}

/// 낱뜻이 이보다 많으면 틀린 글자를 짚거나 '거의 맞았어요'를 볼 때 차례를 바꿔
/// 보지 않는다(차례의 가짓수가 넷이면 24, 다섯이면 120이다).
const int typedReorderMaxParts = 4;

/// 0부터 [count] - 1까지를 늘어놓는 차례들. 맨 앞이 적어 둔 차례(0, 1, 2…)다.
/// [count]가 둘이 안 되거나 [typedReorderMaxParts]보다 크면 그것 하나뿐이다.
List<List<int>> _orderings(int count) {
  final written = [for (var i = 0; i < count; i++) i];
  if (count < 2 || count > typedReorderMaxParts) return [written];
  final all = <List<int>>[];
  void build(List<int> picked, List<int> rest) {
    if (rest.isEmpty) return all.add(picked);
    for (var i = 0; i < rest.length; i++) {
      build([...picked, rest[i]], [...rest]..removeAt(i));
    }
  }

  build(const [], written);
  return all;
}

/// [text]의 낱뜻 차례를 바꾼 글들. 낱뜻이 하나이거나 너무 많으면 [text]뿐이다.
List<String> _reorderings(String text) {
  final parts = [
    for (final part in text.split(_meaningSeparators))
      if (_normalizeTyped(part).isNotEmpty) part,
  ];
  final orders = _orderings(parts.length);
  if (orders.length == 1) return [text];
  return [
    for (final order in orders) [for (final i in order) parts[i]].join(','),
  ];
}

/// 정답의 글자들 [want](자리, 글자)와 적은 글자들 [got]에 차례대로 같이 든 글자
/// 수와, 정답에서 빠졌거나 다르게 적힌 글자의 자리들.
(int, Set<int>) _missedIn(List<(int, String)> want, List<String> got) {
  final n = want.length;
  final m = got.length;
  // same[i][j]: 정답의 i번째부터, 적은 답의 j번째부터 차례대로 같이 든 글자 수.
  final same = [for (var i = 0; i <= n; i++) List.filled(m + 1, 0)];
  for (var i = n - 1; i >= 0; i--) {
    for (var j = m - 1; j >= 0; j--) {
      same[i][j] = want[i].$2 == got[j]
          ? same[i + 1][j + 1] + 1
          : max(same[i + 1][j], same[i][j + 1]);
    }
  }
  final missed = <int>{};
  var i = 0;
  var j = 0;
  while (i < n) {
    if (j < m && want[i].$2 == got[j]) {
      i++;
      j++;
    } else if (j < m && same[i][j + 1] > same[i + 1][j]) {
      j++;
    } else {
      missed.add(want[i].$1);
      i++;
    }
  }
  return (same[0][0], missed);
}

/// 힌트에서 가린 글자 자리에 놓는 표.
const String wordGameMaskedLetter = '·';

/// 정답의 **첫 글자만** 보이고 나머지 글자는 가린 글(2026-12-11). 쓰기 게임에서
/// '모르겠어요'로 넘기기 전에 한 번 볼 수 있다.
///
/// 띄어쓰기와 문장 부호는 그대로 둔다 - 몇 낱말이고 몇 글자인지가 보인다
/// ('give up'은 'g··· ··'). 적을 글자가 하나뿐인 정답은 첫 글자가 곧 정답이라
/// 힌트가 없다(빈 글).
///
/// 안 적어도 되는 글자([optionalAnswerLetters])는 **힌트에 넣지 않는다**
/// (2026-12-12). 덧말에 읽는 법이나 다른 철자를 적어 둔 단어는 덧말이 곧
/// 답이다 - '食べる(たべる)'의 힌트가 '食··(たべる)'였다. 이제 '食··'이고,
/// '(값이) 비싼'은 '비·', '~을 기대하다'는 '기···'다.
String firstLetterHint(String answer) {
  final text = answer.trim();
  final optional = optionalAnswerLetters(text);
  final buffer = StringBuffer();
  var letters = 0;
  var at = 0;
  for (final rune in text.runes) {
    final char = String.fromCharCode(rune);
    if (optional.contains(at)) {
      // 덧말·틀 표시: 넣지 않는다.
    } else if (rune >= 0x0300 && rune <= 0x036F) {
      // 글자 뒤에 따로 붙인 악센트 표: 보이는 첫 글자의 것만 둔다. 가린 글자의
      // 것까지 두면 가린 표(·)에 악센트가 붙는다.
      if (letters == 1) buffer.write(char);
    } else if (_ignoredInTyped.hasMatch(char)) {
      buffer.write(char);
    } else {
      buffer.write(letters == 0 ? char : wordGameMaskedLetter);
      letters++;
    }
    at++;
  }
  if (letters < 2) return '';
  // 덧말이 빠진 자리에 남은 빈칸을 고른다('be (very) good'의 빈칸 둘, 쉼표 앞).
  return buffer
      .toString()
      .replaceAll(_spaceRun, ' ')
      .replaceAll(_spaceBeforeComma, '')
      .trim();
}

/// 이어진 빈칸.
final RegExp _spaceRun = RegExp(r'\s+');

/// 쉼표·쌍반점 바로 앞의 빈칸.
final RegExp _spaceBeforeComma = RegExp(r' (?=[,;、，；])');

/// 화면 읽기가 첫 글자 힌트를 읽을 말('첫 글자 n, 모두 7글자'). 가린 표(·)를
/// 하나씩 읽지 않게 한다. 세는 글자는 [firstLetterHint]가 가리는 글자와 같다
/// (띄어쓰기·부호는 세지 않는다). 힌트가 없으면 빈 글.
String firstLetterHintSpoken(String answer) {
  final text = answer.trim();
  final optional = optionalAnswerLetters(text);
  final letters = [
    for (final (at, rune) in text.runes.indexed)
      if (!optional.contains(at) &&
          !_ignoredInTyped.hasMatch(String.fromCharCode(rune)))
        String.fromCharCode(rune),
  ];
  return letters.length < 2
      ? ''
      : '첫 글자 ${letters.first}, 모두 ${letters.length}글자';
}

/// 뜻이 적힌 단어를 낼 차례대로. 쓰기 게임 둘이 같이 쓴다.
Iterable<MyWord> _wordsWithMeaning(
  List<MyWord> words,
  Set<String> dueIds,
  Random random, [
  Map<String, int> plays = const {},
]) =>
    _askOrder(words, dueIds, random, plays)
        .where((w) => w.word.trim().isNotEmpty && w.meaning.trim().isNotEmpty);

/// [answer]를 눌러 적을 글자판: 답에 든 글자와, 다른 단어에서 가져온 글자를 섞은
/// 것(손님 눈 목록 45 '구3', 12-27). 일본어·중국어 자판이 없는 폰은 스펠링 쓰기에서
/// '모르겠어요'밖에 누를 수 없었다. 영문 자판으로 적을 수 있으면 빈 목록이다.
///
/// 같은 글자는 한 번만 나온다. 섞는 글자는 넷 이상, 모두 합쳐 여덟 이상으로 맞춘다.
List<String> spellingLetters(
  String answer,
  List<String> others,
  Random random,
) {
  if (typedWithLatinKeys(answer)) return const [];
  Iterable<String> lettersOf(String text) => text.runes
      .map(String.fromCharCode)
      .where((letter) => !_ignoredInTyped.hasMatch(letter));
  final own = {...lettersOf(answer)};
  final all = {...own};
  final want = max(8, own.length + 4);
  // 모은 단어가 수천 개여도 몇 개만 뽑아 본다.
  for (var i = 0; i < 60 && all.length < want && others.isNotEmpty; i++) {
    final other = lettersOf(others[random.nextInt(others.length)])
        .where((letter) => !typedWithLatinKeys(letter))
        .toList();
    if (other.isNotEmpty) all.add(other[random.nextInt(other.length)]);
  }
  // 모은 단어가 적으면 흔한 글자로 채운다.
  final common = _kana.hasMatch(answer) ? 'かしたいのとりん' : '人大一日上下学生';
  for (final letter in lettersOf(common)) {
    if (all.length >= want) break;
    all.add(letter);
  }
  return all.toList()..shuffle(random);
}

final RegExp _kana = RegExp('[\u3041-\u30FF]');

/// 스펠링 쓰기 문제들: 뜻을 보여 주고 단어를 철자대로 적게 한다.
///
/// 뜻이 겹치는 다른 단어를 적어도 맞다 - '깨지기 쉬운'을 보고 fragile을
/// 적든 brittle을 적든 틀린 답이 아니다. 그런 단어는 [pool]에서 찾는다
/// (없으면 [words]).
List<WordTypingQuestion> buildSpellingQuestions({
  required List<MyWord> words,
  List<MyWord>? pool,
  Set<String> dueIds = const {},
  Map<String, int> plays = const {},
  Random? random,
  int count = wordGameQuestionCount,
}) {
  final others = pool ?? words;
  // 모은 단어의 낱뜻은 단어마다 한 번만 나눈다. 문제마다 다시 나누면 단어가
  // 수천 개일 때 게임을 누르고 한참 멈춘다(2000개에 0.5초, 2026-12-11).
  late final partsOfOthers = [
    for (final other in others) meaningParts(other.meaning),
  ];
  late final kindsOfOthers = [
    for (final other in others) _partKinds(other.meaning),
  ];
  final textsOfOthers = [for (final other in others) other.word];
  return [
    for (final word
        in _wordsWithMeaning(words, dueIds, random ?? Random(), plays)
            .take(count))
      WordTypingQuestion(
        wordId: word.id,
        prompt: wordGameShownMeaning(word),
        answer: word.word.trim(),
        say: wordGameSpokenText(word.word),
        alsoAccepted: _othersSharingMeaning(word, others, partsOfOthers),
        alike: _othersAlike(word, others, kindsOfOthers),
        letters: spellingLetters(word.word, textsOfOthers, Random()),
      ),
  ];
}

/// [word]를 묻는 빈칸에 들어가도 말이 되는 글들(소문자): 제 글, [word]나 글이
/// 같은 단어의 뜻과 겹치는(끝만 다른 것 포함) 뜻으로 모은 단어의 글, 그리고
/// 유의어로 적어 둔 말(어느 쪽에 적었든).
/// [rootsOfOthers]는 [others]와 같은 차례로 미리 만들어 둔 [meaningRoots],
/// [keysOfOthers]는 같은 차례의 열쇠([_plainWordsOf])다. 돌려주는 글도 열쇠다.
Set<String> _textsSharingMeaning(
  MyWord word,
  List<MyWord> others,
  List<Set<String>> rootsOfOthers,
  List<String> keysOfOthers,
  List<String> plainMeaningsOfOthers,
) {
  final text = _plainWord(word.word);
  final plainMeaning = _normalizeTyped(word.meaning);
  // 그 글의 맞는 뜻들: 제 뜻과, 글이 같은 단어들의 뜻.
  final right = {
    ...meaningRoots(word.meaning),
    for (var i = 0; i < others.length; i++)
      if (keysOfOthers[i] == text) ...rootsOfOthers[i],
  };
  return {
    text,
    // 유의어로 적어 둔 말은 그 빈칸에 들어가도 말이 된다.
    ..._synonymsOf(word),
    for (var i = 0; i < others.length; i++)
      if (rootsOfOthers[i].any(right.contains) ||
          _listsAsSynonym(others[i], word.word) ||
          // 뜻에 서로를 적어 둔 단어(quit · '그만두다 (give up)')도 같은 말이다.
          // 단어 글의 앞 두 글자가 뜻에 없으면 무늬를 만들지 않는다 - 모은
          // 단어 전체에 묻는다(8000개에 1분 걸렸다). 앞이 바뀌는 불규칙 꼴(go ·
          // went)은 여기서 못 찾는다.
          (plainMeaningsOfOthers[i].contains(_headOf(text)) &&
              _meaningNames(others[i], word)) ||
          (plainMeaning.contains(_headOf(keysOfOthers[i])) &&
              _meaningNames(word, others[i])))
        keysOfOthers[i],
  };
}

/// 열쇠 [key]의 앞 두 글자(짧으면 그대로). 뜻에 그 단어가 있을 수 있는지 미리
/// 거를 때 쓴다.
String _headOf(String key) => key.length <= 2 ? key : key.substring(0, 2);

/// [word]와 뜻이 겹치는 다른 단어들의 글. [partsOfOthers]는 [others]와 같은
/// 차례로 미리 나눠 둔 낱뜻이다.
List<String> _othersSharingMeaning(
  MyWord word,
  List<MyWord> others,
  List<Set<String>> partsOfOthers,
) {
  final mine = meaningParts(word.meaning);
  return [
    for (var i = 0; i < others.length; i++)
      if (others[i].id != word.id &&
          others[i].word.trim().isNotEmpty &&
          partsOfOthers[i].any(mine.contains))
        others[i].word.trim(),
  ];
}

/// [word]와 뜻이 비슷한 다른 단어들의 글: 끝만 다른 뜻으로 모은 것
/// ([_meaningsSoundAlike])과 유의어로 적어 둔 것(어느 쪽에 적었든).
/// [kindsOfOthers]는 [others]와 같은 차례로 미리 나눠 둔 [_partKinds]다.
List<String> _othersAlike(
  MyWord word,
  List<MyWord> others,
  List<Map<String, WordMeaningKind>> kindsOfOthers,
) {
  final mine = _partKinds(word.meaning);
  return [
    for (final one in word.synonyms)
      if (one.trim().isNotEmpty) one.trim(),
    for (var i = 0; i < others.length; i++)
      if (others[i].id != word.id &&
          others[i].word.trim().isNotEmpty &&
          (_listsAsSynonym(others[i], word.word) ||
              _meaningsSoundAlike(mine, kindsOfOthers[i])))
        others[i].word.trim(),
  ];
}

/// 뜻 그대로 쓰기 문제들: 단어를 보여 주고 적어 둔 뜻을 그대로 적게 한다.
///
/// 글이 같은 단어를 뜻만 달리 두 번 모았으면 어느 쪽 뜻을 적어도 맞다.
/// 그런 단어는 [pool]에서 찾는다(없으면 [words]). 글이 같은지는 다른 게임과
/// 같은 열쇠([_plainWord])로 본다(2026-12-12) - 뜻 고르기는 `don't`와
/// `don’t`를 같은 단어로 보고 서로의 뜻을 틀린 보기로 안 내는데, 여기서만
/// 대소문자만 같게 봐서 다른 쪽 뜻을 적으면 틀렸다.
List<WordTypingQuestion> buildMeaningTypingQuestions({
  required List<MyWord> words,
  List<MyWord>? pool,
  Set<String> dueIds = const {},
  Map<String, int> plays = const {},
  Random? random,
  int count = wordGameQuestionCount,
}) {
  final others = pool ?? words;
  // 열쇠는 단어마다 한 번만 만든다(문제마다 다시 만들면 단어가 많을 때 느리다).
  late final keysOfOthers = _plainWordsOf(others);
  return [
    for (final word
        in _wordsWithMeaning(words, dueIds, random ?? Random(), plays)
            .take(count))
      WordTypingQuestion(
        wordId: word.id,
        prompt: word.word.trim(),
        answer: tidyMeaningList(word.meaning.trim()),
        hint: wordGamePronunciationHint(word),
        say: wordGameSpokenText(word.word),
        alsoAccepted: _otherMeaningsOf(word, others, keysOfOthers),
        anyMeaningPart: true,
      ),
  ];
}

/// 적은 뜻 [typed]가 뜻 글 [meaning]의 낱뜻 몇 개로만 되어 있는지(2026-12-14).
/// 쉼표 따위로 나눠 적은 조각마다 [meaning]의 낱뜻(덧말·틀 표시를 뺀 꼴도)과
/// 같거나, 끝만 다른 꼴([koreanMeaningRoots] - '크다'와 '큰')이어야 한다.
/// 낱뜻 하나만 적어도 맞고, 쉼표 없이 이어 적어도('가다 떠나다') 맞다. 적은
/// 것이 없으면 아니다. 끝만 다른 꼴은 거친
/// 규칙이라 앞부분이 같은 다른 말('사다'에 '산')도 받는다.
bool typedMeaningPartFits(String typed, String meaning) {
  final pieces = meaningParts(typed);
  if (pieces.isEmpty) return false;
  final parts = {
    for (final form in _meaningForms(meaning)) ...meaningParts(form),
  };
  if (parts.isEmpty) return false;
  final roots = {for (final part in parts) ...koreanMeaningRoots(part)};
  return pieces.every((piece) =>
      parts.contains(piece) ||
      _madeOfSome(piece, parts) ||
      (_hangulSyllable.hasMatch(piece) &&
          // 끝을 떼지 않은 앞부분만 적은 것('하다'에 '하')은 아니다.
          !koreanMeaningRoots(piece).contains(piece) &&
          koreanMeaningRoots(piece).any(roots.contains)));
}

/// [text]가 [parts] 가운데 몇 개를 한 번씩만 이어 붙인 글인지.
bool _madeOfSome(String text, Set<String> parts) => parts.any((part) =>
    text.startsWith(part) &&
    (text.length == part.length ||
        _madeOfSome(text.substring(part.length), {...parts}..remove(part))));

final RegExp _hangulSyllable = RegExp('[가-힣]');

/// [word]와 글이 같은 다른 단어들의 뜻. [keysOfOthers]는 [others]와 같은 차례로
/// 미리 만들어 둔 열쇠([_plainWordsOf])다.
List<String> _otherMeaningsOf(
  MyWord word,
  List<MyWord> others,
  List<String> keysOfOthers,
) {
  final text = _plainWord(word.word);
  return [
    for (var i = 0; i < others.length; i++)
      if (others[i].id != word.id &&
          keysOfOthers[i] == text &&
          others[i].meaning.trim().isNotEmpty)
        others[i].meaning.trim(),
  ];
}

// ── 카드 짝 맞추기 ───────────────────────────────────────────────────

/// 한 판에 놓는 짝의 수(카드는 그 두 배).
const int wordMatchPairCount = 6;

/// 짝 맞추기 카드 한 장. 단어 카드와 뜻 카드가 한 짝이다.
@immutable
class WordMatchCard {
  const WordMatchCard({
    required this.wordId,
    required this.text,
    required this.isWord,
  });

  /// 이 카드가 속한 단어의 id. 같은 id의 단어 카드와 뜻 카드가 짝이다.
  final String wordId;

  /// 카드에 적는 글(단어, 또는 뜻).
  final String text;

  /// 단어 카드인지(아니면 뜻 카드).
  final bool isWord;
}

/// 두 카드가 한 짝인지(같은 단어의 단어 카드와 뜻 카드).
bool wordMatchCardsPair(WordMatchCard a, WordMatchCard b) =>
    a.wordId == b.wordId && a.isWord != b.isWord;

/// 짝 맞추기 판에 놓을 카드들(섞은 것). [pairs]짝까지 놓는다.
///
/// 뜻이 적힌 단어만 쓰고, 글이 같은 단어나 뜻이 같거나 겹치는 단어는 한 판에
/// 하나만 넣는다(어느 것이 짝인지 가릴 수 없다). 두 짝이 안 되면 빈 목록.
List<WordMatchCard> buildMatchCards({
  required List<MyWord> words,
  Set<String> dueIds = const {},
  Map<String, int> plays = const {},
  Random? random,
  int pairs = wordMatchPairCount,
}) {
  final rng = random ?? Random();
  final seenWords = <String>{};
  final seenMeanings = <String>{};
  final seenParts = <String>{};
  final picked = <MyWord>[];
  for (final word in _wordsWithMeaning(words, dueIds, rng, plays)) {
    if (picked.length >= pairs) break;
    final w = _plainWord(word.word);
    final m = word.meaning.trim().toLowerCase();
    // 끝만 다른 뜻(좋다·좋은)도 겹치는 것으로 본다. 한 판에 같이 놓이면 어느
    // 단어의 짝인지 가릴 수 없다.
    final parts = meaningRoots(word.meaning);
    if (seenWords.contains(w) ||
        seenMeanings.contains(m) ||
        parts.any(seenParts.contains) ||
        // 유의어로 적어 둔 단어도, 뜻에 서로를 적어 둔 단어도 같이 놓지 않는다.
        picked.any((one) =>
            _areSynonyms(one, word) ||
            _meaningNames(one, word) ||
            _meaningNames(word, one))) {
      continue;
    }
    seenWords.add(w);
    seenMeanings.add(m);
    seenParts.addAll(parts);
    picked.add(word);
  }
  if (picked.length < 2) return const [];
  return [
    for (final word in picked) ...[
      WordMatchCard(wordId: word.id, text: word.word.trim(), isWord: true),
      WordMatchCard(
          wordId: word.id, text: wordGameShownMeaning(word), isWord: false),
    ],
  ]..shuffle(rng);
}
