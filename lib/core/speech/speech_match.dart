import 'package:parrokit/core/content/latin_accents.dart';
import 'package:parrokit/core/speech/spoken_form.dart';

/// 비교를 위해 공백, 문장부호, 이모지, 악센트를 없애고 소문자로 맞춘다. 이모지에 딸린
/// 안 보이는 글자(그림꼴 표시·잇는 글자·네모 테두리)는 부호로 치지 않아 따로
/// 뺀다 - 남으면 'Hi ❤️'를 바르게 말해도 셋 중 둘만 맞은 것이 된다.
String normalizeForMatch(String text) =>
    foldAccents(text.toLowerCase()).replaceAll(
        RegExp(r'[\s\p{P}\p{S}\u200D\uFE0E\uFE0F\u20E3]', unicode: true), '');

/// 두 글자열에서 순서를 지킨 채 겹치는 글자 수(LCS).
int _commonLength(List<int> a, List<int> b) {
  var previous = List<int>.filled(b.length + 1, 0);
  for (var i = 1; i <= a.length; i++) {
    final current = List<int>.filled(b.length + 1, 0);
    for (var j = 1; j <= b.length; j++) {
      current[j] = a[i - 1] == b[j - 1]
          ? previous[j - 1] + 1
          : (previous[j] > current[j - 1] ? previous[j] : current[j - 1]);
    }
    previous = current;
  }
  return previous[b.length];
}

/// 들은 문장이 목표 문장을 얼마나 따라 했는지 0~1로 돌려준다.
double speechMatchScore(String target, String heard, {String locale = 'en'}) =>
    matchSpeech(target, heard, locale: locale).score;

/// 따라 말한 결과. [said]는 목표 글의 자리(UTF-16)마다 말한 것으로 볼지.
class SpeechMatch {
  const SpeechMatch(this.score, this.said);

  final double score;
  final List<bool> said;
}

/// 들은 문장을 목표 문장과 견준다. 둘 다 읽는 소리에 맞춰 바꾼 뒤([spokenPieces])
/// 순서를 지킨 공통 글자 수(LCS)를 목표 길이로 나눈다.
///
/// 들은 말이 목표보다 훨씬 길면 깎는다. 글자 단위 LCS라 긴 말에는 목표 글자가
/// 순서대로 흩어져 들어 있기 쉬워서, 'Thank you'에 'I think the food was okay
/// and you know it'이 0.88로 통과했다(5차). 목표의 1.5배 + 2글자까지는 덧붙인
/// 말('… too', '… please')로 보고 그대로 둔다.
///
/// 영어는 숫자를 짧게 읽기도 해서('three fifty', 'nineteen ninety nine') 두 가지로
/// 견주고 나은 쪽을 쓴다(손님 눈 목록 44 '오3', 12-27).
SpeechMatch matchSpeech(String target, String heard, {String locale = 'en'}) {
  final language = locale.split(RegExp('[-_]')).first;
  final match = _match(target, heard, language);
  if (match.score == 1 || language != 'en' || !_hasNumber.hasMatch(target)) {
    return match;
  }
  final casual = _match(target, heard, language, casual: true);
  return casual.score > match.score ? casual : match;
}

/// 숫자나, 폰이 숫자로 적을 수 있는 낱말.
final _hasNumber = RegExp(
    r'\d|½|zero|\boh\b|one|two|three|four|five|six|seven|eight|nine|ten|eleven'
    r'|twelve|teen|ty\b|hundred|half',
    caseSensitive: false);

SpeechMatch _match(String target, String heard, String language,
    {bool casual = false}) {
  final pieces = spokenPieces(target, language: language, casual: casual);
  final a = [for (final piece in pieces) ...piece.letters.runes];
  final b = [
    for (final piece in spokenPieces(heard, language: language, casual: casual))
      ...piece.letters.runes
  ];
  final said = List<bool>.filled(target.length, false);
  if (a.isEmpty || b.isEmpty) return SpeechMatch(0, said);
  final matched = _matchedLetters(a, b);
  var letter = 0;
  for (final piece in pieces) {
    final end = letter + piece.letters.runes.length;
    if (piece.exact && matched.sublist(letter, end).contains(false)) {
      matched.fillRange(letter, end, false);
    }
    letter = end;
  }
  final coverage = matched.where((one) => one).length / a.length;
  final allowed = a.length * 1.5 + 2;
  final penalty = b.length <= allowed ? 1.0 : allowed / b.length;
  _markSaid(target, pieces, matched, said);
  return SpeechMatch(coverage * penalty, said);
}

/// [phrase]를 말한 곳과 아직인 곳으로 이어 나눈다. 전에는 점수만큼 앞에서부터
/// 켜서, 뒤만 말해도 앞이 켜졌다(12-27).
List<(String, bool)> saidRuns(String phrase, List<bool>? said) {
  if (said == null || said.length != phrase.length) return [(phrase, false)];
  final runs = <(String, bool)>[];
  for (var from = 0, to = 1; from < phrase.length; from = to++) {
    while (to < phrase.length && said[to] == said[from]) {
      to++;
    }
    runs.add((phrase.substring(from, to), said[from]));
  }
  return runs;
}

/// [a]의 글자마다 [b]와 순서를 지켜 겹치는지. 겹치는 길이가 같으면 앞쪽에
/// 붙여, 말하는 대로 앞에서부터 켜지게 한다.
List<bool> _matchedLetters(List<int> a, List<int> b) {
  final width = b.length + 1;
  // rest[i * width + j]: a[i..]와 b[j..]의 LCS.
  final rest = List<int>.filled((a.length + 1) * width, 0);
  for (var i = a.length - 1; i >= 0; i--) {
    for (var j = b.length - 1; j >= 0; j--) {
      final down = rest[(i + 1) * width + j], right = rest[i * width + j + 1];
      rest[i * width + j] = a[i] == b[j]
          ? rest[(i + 1) * width + j + 1] + 1
          : (down > right ? down : right);
    }
  }
  final matched = List<bool>.filled(a.length, false);
  for (var i = 0, j = 0; i < a.length && j < b.length;) {
    if (a[i] == b[j]) {
      matched[i++] = true;
      j++;
    } else if (rest[(i + 1) * width + j] >= rest[i * width + j + 1]) {
      i++;
    } else {
      j++;
    }
  }
  return matched;
}

/// 글자마다 켜면 'coffee' 가운데 몇 글자만 켜진다. 띄어 쓴 영어 낱말은 [_wordSaid]
/// 넘게 맞았을 때 통째로 켠다. 한자·가나는 조각마다 켠다. 부호와 빈칸은 앞을 따른다.
void _markSaid(String target, List<SpokenPiece> pieces, List<bool> matched,
    List<bool> said) {
  var letter = 0;
  bool? before;
  var leading = 0; // 첫 낱말 앞의 따옴표 따위.
  for (var i = 0; i < pieces.length;) {
    var end = i + 1;
    if (_latin.hasMatch(target[pieces[i].start])) {
      while (
          end < pieces.length && _latin.hasMatch(target[pieces[end].start])) {
        end++;
      }
    }
    var total = 0, hit = 0;
    for (final piece in pieces.sublist(i, end)) {
      for (final _ in piece.letters.runes) {
        total++;
        if (matched[letter++]) hit++;
      }
    }
    final on = total == 0 ? before ?? false : hit / total >= _wordSaid;
    said.fillRange(pieces[i].start, pieces[end - 1].end, on);
    if (total > 0) {
      if (before == null) said.fillRange(0, leading, on);
      before = on;
    } else if (before == null) {
      leading = pieces[end - 1].end;
    }
    i = end;
  }
}

final _latin = RegExp(r"[\p{Script=Latin}\d'’$]", unicode: true);
const _wordSaid = 0.6;

/// 두 문장이 얼마나 같은 문장인지 0~1로 돌려준다. 어느 쪽이 길어도 같은 값이다.
double sentenceSimilarity(String a, String b) {
  final x = normalizeForMatch(a).runes.toList();
  final y = normalizeForMatch(b).runes.toList();
  if (x.isEmpty || y.isEmpty) return 0;
  return _commonLength(x, y) / (x.length > y.length ? x.length : y.length);
}

/// 앞은 맞게 말했는데 문장 끝까지 가지 않았는지. 숨을 쉬는 중일 수 있다.
///
/// 엉뚱한 말(들은 것의 60%도 안 맞음)이나 길이가 거의 다 찬 말은 끝난 것으로 본다.
bool stoppedMidway(String target, String heard, SpeechMatch? match) {
  if (match == null || match.said.isEmpty || match.said.last) return false;
  final all = normalizeForMatch(target).length;
  final mine = normalizeForMatch(heard).length;
  // 켜진 낱말의 글자로 센다. 낱자로 세면 'hello'도 긴 문장에 흩어져 맞는다.
  final right = [
    for (final (text, on) in saidRuns(target, match.said))
      if (on) normalizeForMatch(text).length
  ].fold(0, (sum, one) => sum + one);
  return mine > 0 && mine < all * 0.95 && right >= mine * _wordSaid;
}

/// 문장 하나를 따라 말할 시간. 전에는 길이와 상관없이 15초라, 긴 문장(200자까지
/// 쓸 수 있다)은 다 말하기 전에 마이크가 꺼졌다(손님 눈 목록 45 '포3', 12-27).
/// 천천히 읽어도 되게 영어는 1초에 5자, 한자·가나는 2.5자로 잡는다.
Duration practiceTimeLimit(String phrase) {
  final letters = normalizeForMatch(phrase).runes;
  final wide = letters.where((rune) => rune > 0x2E7F).length;
  final seconds = 10 + (letters.length - wide) / 5 + wide / 2.5;
  return Duration(seconds: seconds.clamp(15, 50).round());
}

/// 이 점수 이상이면 따라 말하기를 성공으로 본다.
const speechPassScore = 0.8;
