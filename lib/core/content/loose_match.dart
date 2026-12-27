// 손으로 적은 글을 견줄 때 쓰는 꼴(손님 눈 목록 27 '모2', 12-26).
//
// 자판은 사람이 적지 않은 것을 덧붙인다. 빈칸을 두 번 누르면 마침표가 붙고,
// 말로 적거나 복사해 오면 'apple.'·'“apple,”'이 되고, 아이폰은 don't의 따옴표를
// 굽은 것(’)으로 적는다. 사람 눈에는 같은 말인데 앱은 다르게 봤다 - 이미 있는
// 단어가 묻지도 않고 하나 더 담겼고, 담아 둔 문장이 찾기에 안 나왔다.

import 'package:parrokit/core/content/latin_accents.dart';

final RegExp _spaces = RegExp(r'\s+');

/// 찾을 때 안 보는 것: 띄어쓰기, 따옴표, 문장 부호. '+'·'#'·이모지처럼 그것
/// 자체로 뜻이 있는 것은 남긴다(C++와 C#).
final RegExp _ignoredInSearch =
    RegExp('[\\s\'’‘"“”`´.,!?;:…·。、，．！？；：「」『』()（）\\-‐–—~〜～]');

/// [query]가 든 글인지 보는 함수. 대소문자·띄어쓰기·문장 부호·악센트를 안 본다
/// ('cafe'로 'café'를 찾는다. 한글 자판에는 é가 없다). 여러 글을 견줄 때 찾는 말은 한 번만 푼다. 찾는 말이 비었으면 null.
///
/// 부호만 적었으면 그 부호를 찾는다('?'로 묻는 문장을 찾는다).
bool Function(String text)? searchMatcher(String query) {
  final bare = foldAccents(query.toLowerCase()).replaceAll(_spaces, '');
  if (bare.isEmpty) return null;
  final key = bare.replaceAll(_ignoredInSearch, '');
  if (key.isEmpty) {
    return (text) => text.toLowerCase().replaceAll(_spaces, '').contains(bare);
  }
  return (text) => foldAccents(text.toLowerCase())
      .replaceAll(_ignoredInSearch, '')
      .contains(key);
}

/// [query]로 [search]를 해 보고, 하나도 없으면 아직 다 안 만들어진 한글로 보고
/// 한 번 더 찾는다. 찾는 말이 비었으면 null.
///
/// 한글은 글자가 쌓이면서 만들어진다. '연습'을 치면 '연ㅅ'·'연스'를 거치는데,
/// 그때마다 목록이 사라지고 "'연ㅅ' 검색 결과가 없어요."가 번쩍였다(손님 눈 목록
/// 39 '다3', 12-26 에뮬레이터). 그대로 맞는 것이 있으면 그것만 보인다.
R? searchTyping<R>(
  String query,
  R Function(bool Function(String text) has) search, {
  required bool Function(R result) isEmpty,
}) {
  final has = searchMatcher(query);
  if (has == null) return null;
  final found = search(has);
  if (!isEmpty(found)) return found;
  final typing = _unfinishedHangulMatcher(query);
  return typing == null ? found : search(typing);
}

const int _hangulFirst = 0xAC00;
const int _hangulLast = 0xD7A3;
const int _vowels = 21;
const int _finals = 28;

/// 첫소리(유니코드 차례)와 받침(첫 자리는 받침 없음).
const String _initialJamo = 'ㄱㄲㄴㄷㄸㄹㅁㅂㅃㅅㅆㅇㅈㅉㅊㅋㅌㅍㅎ';
const String _finalJamo = ' ㄱㄲㄳㄴㄵㄶㄷㄹㄺㄻㄼㄽㄾㄿㅀㅁㅂㅄㅅㅆㅇㅈㅊㅋㅌㅍㅎ';

/// 겹받침이 나뉘는 꼴. 뒤엣것은 다음 글자의 첫소리가 된다('닭' → '달' + ㄱ).
const Map<String, String> _splitFinals = {
  'ㄳ': 'ㄱㅅ', 'ㄵ': 'ㄴㅈ', 'ㄶ': 'ㄴㅎ', 'ㄺ': 'ㄹㄱ', 'ㄻ': 'ㄹㅁ', //
  'ㄼ': 'ㄹㅂ', 'ㄽ': 'ㄹㅅ', 'ㄾ': 'ㄹㅌ', 'ㄿ': 'ㄹㅍ', 'ㅀ': 'ㄹㅎ', 'ㅄ': 'ㅂㅅ',
};

/// 홑모음이 겹모음의 앞 절반일 때, 그 모음 차례와 겹모음의 끝 차례
/// (ㅗ → ㅘㅙㅚ, ㅜ → ㅝㅞㅟ, ㅡ → ㅢ). 유니코드에서 이어져 있다.
const Map<int, int> _growingVowels = {8: 11, 13: 16, 18: 19};

/// 끝 글자가 아직 만들어지는 중인 것으로 보고 찾는 함수. 끝이 한글이 아니면 null.
bool Function(String text)? _unfinishedHangulMatcher(String query) {
  final key = query.toLowerCase().replaceAll(_ignoredInSearch, '');
  if (key.isEmpty) return null;
  final last = key.codeUnitAt(key.length - 1);

  String range(int from, int to) =>
      '[${String.fromCharCode(from)}-${String.fromCharCode(to)}]';
  // 이 첫소리로 시작하는 모든 글자.
  String startingWith(int initial) {
    final from = _hangulFirst + initial * _vowels * _finals;
    return range(from, from + _vowels * _finals - 1);
  }

  final String tail;
  if (last >= _hangulFirst && last <= _hangulLast) {
    final offset = last - _hangulFirst;
    final finalIndex = offset % _finals;
    if (finalIndex == 0) {
      // 받침이 붙거나 모음이 더 자랄 수 있다('스' → 습, '고' → 과).
      final vowel = offset ~/ _finals % _vowels;
      final grown = (_growingVowels[vowel] ?? vowel) - vowel;
      tail = range(last, last + grown * _finals + _finals - 1);
    } else {
      // 받침이 다음 글자의 첫소리일 수 있다('옇' → 여행).
      final jamo = _finalJamo[finalIndex];
      final split = _splitFinals[jamo] ?? ' $jamo';
      final base = last - finalIndex + _finalJamo.indexOf(split[0]);
      final next = _initialJamo.indexOf(split[1]);
      tail = '${String.fromCharCode(base)}${startingWith(next)}';
    }
  } else {
    final initial = _initialJamo.indexOf(key[key.length - 1]);
    if (initial < 0) return null;
    tail = startingWith(initial);
  }
  final pattern =
      RegExp(RegExp.escape(key.substring(0, key.length - 1)) + tail);
  return (text) =>
      pattern.hasMatch(text.toLowerCase().replaceAll(_ignoredInSearch, ''));
}

const Map<String, String> _quotePairs = {
  '"': '"', "'": "'", '“': '”', '‘': '’', '「': '」', '『': '』', '`': '`', //
};

/// 끝의 마침표가 낱말의 일부인 줄임말(소문자, 마침표 뺀 것). sun·sat·wed·fig처럼
/// 그대로도 낱말인 것은 넣지 않는다.
const Set<String> _abbreviations = {
  'mr', 'mrs', 'ms', 'dr', 'st', 'jr', 'sr', 'prof', 'gen', 'capt', //
  'lt', 'sgt', 'etc', 'vs', 'inc', 'ltd', 'co', 'corp', 'dept', 'ave', //
  'blvd', 'rd', 'approx', 'est', 'vol', 'pp', 'jan', 'feb', 'apr', 'jun',
  'jul', 'aug', 'sep', 'sept', 'oct', 'nov', 'dec', 'mon', 'tue', 'tues',
  'thu', 'thur', 'thurs', 'fri',
};

final RegExp _trailingCommas = RegExp(r'[\s,;:，、；：]+$');

/// 단어로 담을 글에서 딸려 온 부호를 뗀다: 앞뒤를 감싼 따옴표, 끝의 쉼표와
/// 마침표. 물음표·느낌표·줄임표는 말의 일부일 수 있어('What's up?') 둔다.
/// a.m.·U.S.·etc.처럼 마침표까지가 낱말이면 안 뗀다.
String tidyTypedWord(String word) {
  var text = word.trim();
  while (true) {
    final before = text;
    text = text.replaceFirst(_trailingCommas, '');
    if (text.length > 2 && _quotePairs[text[0]] == text[text.length - 1]) {
      text = text.substring(1, text.length - 1).trim();
    }
    if (text.endsWith('.')) {
      final stem = text.substring(0, text.length - 1).trimRight();
      final last = stem.split(_spaces).last.toLowerCase();
      if (last.length > 1 &&
          !last.contains('.') &&
          !_abbreviations.contains(last)) {
        text = stem;
      }
    } else if (text.endsWith('。') && !text.endsWith('。。')) {
      text = text.substring(0, text.length - 1).trimRight();
    }
    if (text.isEmpty) return word.trim();
    if (text == before) return text;
  }
}

/// 같은 단어인지 가리는 꼴. 대소문자, 겹친 빈칸, 딸려 온 부호, 따옴표 모양을
/// 안 본다.
String sameWordKey(String word) => tidyTypedWord(word)
    .toLowerCase()
    .replaceAll(RegExp('[’‘`´]'), "'")
    .replaceAll(_spaces, ' ');

/// 같은 문장인지 가리는 꼴. 대소문자, 겹친 빈칸, 따옴표 모양, 끝의 마침표를
/// 안 본다. 물음표와 느낌표는 남긴다 - 'Really?'와 'Really!'는 말투가 다르다.
String sameSentenceKey(String text) => text
    .trim()
    .toLowerCase()
    .replaceAll(RegExp('[’‘`´]'), "'")
    .replaceAll(RegExp('[“”]'), '"')
    .replaceAll('？', '?')
    .replaceAll('！', '!')
    .replaceAll(_spaces, ' ')
    .replaceFirst(RegExp(r'\s*(?<![.。])[.。]$'), '');
