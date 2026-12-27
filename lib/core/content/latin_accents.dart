// 라틴 글자의 악센트. 단어 게임이 쓰던 것을 따라 말하기와 찾기도 쓰게 옮겼다
// (손님 눈 목록 47 '후3', 12-27).

/// 악센트가 붙은 라틴 글자와, 글자 뒤에 따로 붙이는 악센트 표.
final RegExp _accented = RegExp('[\u00C0-\u024F\u0300-\u036F]');

/// 글자 뒤에 따로 붙이는 악센트 표(e 뒤의 U+0301 같은 것).
const String accentMarks = r'\u0300-\u036F';

/// 악센트가 붙은 라틴 글자(소문자) → 바탕 글자. 영어에 들어온 말(café,
/// résumé, naïve, jalapeño)과 병음(nǐ hǎo)에 나오는 것들이다. æ·œ·ß처럼 글자
/// 둘로 풀리는 것은 넣지 않았다.
const Map<String, String> _accentBases = {
  'à': 'a', 'á': 'a', 'â': 'a', 'ã': 'a', 'ä': 'a', 'å': 'a', 'ā': 'a', //
  'ă': 'a', 'ą': 'a', 'ǎ': 'a',
  'ç': 'c', 'ć': 'c', 'č': 'c',
  'ď': 'd',
  'è': 'e', 'é': 'e', 'ê': 'e', 'ë': 'e', 'ē': 'e', 'ě': 'e', 'ę': 'e',
  'ğ': 'g',
  'ì': 'i', 'í': 'i', 'î': 'i', 'ï': 'i', 'ī': 'i', 'ǐ': 'i',
  'ł': 'l',
  'ñ': 'n', 'ń': 'n', 'ň': 'n',
  'ò': 'o', 'ó': 'o', 'ô': 'o', 'õ': 'o', 'ö': 'o', 'ø': 'o', 'ō': 'o', //
  'ő': 'o', 'ǒ': 'o',
  'ř': 'r',
  'ś': 's', 'š': 's', 'ş': 's',
  'ť': 't',
  'ù': 'u', 'ú': 'u', 'û': 'u', 'ü': 'u', 'ū': 'u', 'ů': 'u', 'ű': 'u', //
  'ǔ': 'u', 'ǖ': 'u', 'ǘ': 'u', 'ǚ': 'u', 'ǜ': 'u',
  'ý': 'y', 'ÿ': 'y',
  'ź': 'z', 'ż': 'z', 'ž': 'z',
};

/// 바탕 글자 → 그 글자에 악센트가 붙은 꼴들([_accentBases]를 뒤집은 것).
final Map<String, String> accentVariants = () {
  final variants = <String, StringBuffer>{};
  _accentBases.forEach((accented, base) {
    (variants[base] ??= StringBuffer()).write(accented);
  });
  return {for (final entry in variants.entries) entry.key: '${entry.value}'};
}();

/// 소문자 글 [lower]에서 라틴 글자의 악센트를 뗀 글(2026-12-12): café → cafe,
/// naïve → naive, nǐ hǎo → ni hao. 글자 뒤에 따로 붙인 악센트 표도 뗀다 - 같은
/// é를 한 글자로도, e와 표 둘로도 적을 수 있다.
///
/// 스펠링 쓰기는 자판의 자동 고침을 꺼서 é를 적으려면 e를 길게 눌러야 한다.
/// cafe로 적으면 틀렸다고 했다. 가나의 탁점과 한글 자모는 건드리지 않는다.
String foldAccents(String lower) {
  if (!_accented.hasMatch(lower)) return lower;
  return lower.replaceAllMapped(_accented, (match) {
    final char = match.group(0)!;
    final code = char.codeUnitAt(0);
    if (code >= 0x0300 && code <= 0x036F) return '';
    return _accentBases[char] ?? char;
  });
}
