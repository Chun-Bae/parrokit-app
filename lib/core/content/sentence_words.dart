/// 문장에서 골라 담을 낱말들(문장 상세의 '단어 저장'). 앞에서 [limit]개까지,
/// 같은 낱말은 한 번만.
///
/// 띄어쓰기 말고도 줄표·줄임표·빗금·이모지에서 나눈다. 영어는 줄표를 붙여 쓰는
/// 일이 많아 'Wait—what?'이 한 낱말로 나왔다(손님 눈 목록 25 '처2', 12-25).
/// 숫자 사이의 빗금('24/7')과 붙임표('well-known')에서는 나누지 않는다.
///
/// 문장 그대로인 낱말은 뺀다 - 문장이 곧 그 낱말이라 나눠 담을 것이 없다.
///
/// [repeats]면 같은 낱말도 나온 만큼 준다. 'step by step'을 묶어 담으려면 step이
/// 둘 다 있어야 한다.
List<String> sentenceWords(
  String text, {
  int limit = 12,
  bool repeats = false,
}) {
  final seen = <String>{};
  final words = <String>[];
  // 홑따옴표로 감싼 말 안인지. 끝의 '는 낱말의 일부일 수도(dogs', goin') 닫는
  // 따옴표일 수도 있다. 앞에서 연 것이 있으면 닫는 따옴표로 본다.
  var quoted = false;
  for (final raw in text.split(_between)) {
    if (_opens.hasMatch(raw)) quoted = true;
    var word = raw.replaceAll(_edges, '');
    final closing = _closes.firstMatch(word);
    if (closing != null && (quoted || closing[1]!.isNotEmpty)) {
      word = word.substring(0, closing.start);
      quoted = false;
    }
    // 'a.m.'의 끝 점은 문장부호가 아니라 낱말의 일부다.
    if (_initials.hasMatch(word) && raw.contains('$word.')) word = '$word.';
    if (word.isEmpty || word.length == text.trim().length) continue;
    if (seen.add(word.toLowerCase()) || repeats) words.add(word);
    if (words.length >= limit) break;
  }
  return words;
}

final RegExp _between = RegExp(
    r'\s+|[—–―…⋯]+|-{2,}|\.{2,}|(?<!\d)/|/(?!\d)|\p{Extended_Pictographic}',
    unicode: true);
final RegExp _edges =
    RegExp(r"^[^\p{L}\p{N}]+|[^\p{L}\p{N}'’]+$", unicode: true);

final RegExp _initials = RegExp(r'^(?:\p{L}\.)+\p{L}$', unicode: true);

/// 낱말 앞에 붙은 여는 홑따옴표.
final RegExp _opens =
    RegExp(r"^[^\p{L}\p{N}]*['‘][^\p{L}\p{N}]*[\p{L}\p{N}]", unicode: true);

/// 낱말 끝의 홑따옴표(앞에 문장부호가 붙었으면 그것까지).
final RegExp _closes = RegExp(r"([^\p{L}\p{N}'’]*)['’]+$", unicode: true);
