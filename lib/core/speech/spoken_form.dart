import 'package:parrokit/core/content/latin_accents.dart';
import 'package:parrokit/core/speech/hant_hans.dart';
import 'package:parrokit/core/speech/japanese_reading.dart';

/// 글의 한 조각과, 그것을 소리 내어 읽었을 때 견줄 글자.
///
/// '7:30'은 [letters]가 'seventhirty'인 한 조각이다. 부호와 빈칸은 비어 있다.
class SpokenPiece {
  const SpokenPiece(this.start, this.end, this.letters, {this.exact = false});

  final int start;
  final int end;
  final String letters;

  /// 수라서 다 맞아야 맞은 것으로 친다. '10'을 'eleven'이라 해도 세 글자 중 둘이
  /// 겹쳐 맞은 것으로 켜졌다(손님 눈 목록 44 '오3', 12-27).
  final bool exact;
}

final _numeral = RegExp('^(?:$_numberWords)\$|'
    r'\d|^[一二三四五六七八九十百千万]');

/// [text]를 읽는 소리에 맞춰 나눈다.
///
/// 음성 인식은 들은 말을 제 나름의 표기로 적는다. 'seven thirty'를 바르게 말해도
/// '7:30'으로 적혀 48점, '她很好'는 '他很好'로 적혀 67점이라 통과하지 못했다(손님
/// 눈 목록 41 '파3', 12-27). 목표와 들은 말을 둘 다 이 꼴로 바꿔 견준다.
/// [language]는 'en', 'ja', 'zh'.
///
/// 같은 숫자를 두 가지로 읽기도 한다. '$3.50'은 'three dollars fifty'이기도 하고
/// 'three fifty'이기도 하다. [casual]이면 짧게 읽는 쪽으로 바꾼다(영어만).
List<SpokenPiece> spokenPieces(String text,
    {required String language, bool casual = false}) {
  // 전각 숫자·영문은 한 글자 대 한 글자라 자리가 안 바뀐다.
  final plain = text.replaceAllMapped(RegExp('[０-９Ａ-Ｚａ-ｚ：％]'),
      (m) => String.fromCharCode(m[0]!.codeUnitAt(0) - 0xFEE0));
  final rules = switch (language) {
    'ja' => _japanese,
    'zh' => _chinese,
    _ => casual ? _englishCasual : _english,
  };
  final pieces = <SpokenPiece>[];
  var at = 0;
  while (at < plain.length) {
    final rule = _firstMatch(rules, plain, at);
    final hit = rule ?? (language == 'ja' ? _japaneseWord(plain, at) : null);
    if (hit != null) {
      pieces.add(SpokenPiece(at, at + hit.$1, hit.$2,
          exact: rule != null &&
              _numeral.hasMatch(rule.$2.isEmpty
                  ? ''
                  : plain.substring(at, at + rule.$1).toLowerCase())));
      at += hit.$1;
      continue;
    }
    final char = (RuneIterator.at(plain, at)..moveNext()).currentAsString;
    // 음성 인식은 'café'를 'cafe'로도 적는다. 'Café?'를 바르게 말해도 75점이라
    // 통과하지 못했다(손님 눈 목록 47 '후3', 12-27).
    var letters = _silent.hasMatch(char) ? '' : foldAccents(char.toLowerCase());
    if (language == 'ja') {
      letters = _hiragana(letters);
    } else if (language == 'zh') {
      letters = toHans(letters);
      letters = _sameSound[letters] ?? letters;
    }
    pieces.add(SpokenPiece(at, at + char.length, letters));
    at += char.length;
  }
  return pieces;
}

/// 빈칸, 문장부호, 이모지. 이모지에 딸린 안 보이는 글자도 뺀다 - 남으면
/// 'Hi ❤️'를 바르게 말해도 셋 중 둘만 맞은 것이 된다.
final _silent =
    RegExp(r'[\s\p{P}\p{S}\u200D\uFE0E\uFE0F\u20E3]', unicode: true);

typedef _Rule = (RegExp, String Function(Match));

(int, String)? _firstMatch(List<_Rule> rules, String text, int at) {
  for (final (pattern, say) in rules) {
    final match = pattern.matchAsPrefix(text, at);
    if (match != null && match.end > at) return (match.end - at, say(match));
  }
  return null;
}

int _int(String? digits) => int.parse(digits!.replaceAll(',', ''));

/// 전화번호는 하나씩 읽는다. '010-1234-5678', '555-1234', 붙여 쓴 '01012345678'.
final _phone = RegExp(r'(?<!\d)(?:\d{2,4}[-. ]\d{3,4}[-. ]\d{4}|\d{3}[- ]\d{4}'
    r'|0\d{8,}|\d{10,})(?!,?\d)');

String _eachDigit(String text, List<String> names) => [
      for (final d in text.split(''))
        if (int.tryParse(d) case final n?) names[n]
    ].join();

// ── 영어 ──

const _numberWords = 'one|two|three|four|five|six|seven|eight|nine|ten|eleven'
    '|twelve|thirteen|fourteen|fifteen|sixteen|seventeen|eighteen|nineteen'
    '|twenty|thirty|forty|fifty|sixty|seventy|eighty|ninety';

final List<_Rule> _english = [
  (
    RegExp('\\b(?:$_numberWords)\\b', caseSensitive: false),
    (m) => m[0]!.toLowerCase(),
  ),
  // 'a hundred'와 '100'은 같은 말이다.
  (
    RegExp(r'\ba(?=\s(?:hundred|thousand|million|billion)\b)',
        caseSensitive: false),
    (_) => 'one',
  ),
  (
    RegExp(r'(?<!\d)(\d{1,2}):(\d{2})(?!\d)'),
    (m) => _englishNumber(_int(m[1])) + _englishMinutes(_int(m[2])),
  ),
  (_phone, (m) => _englishDigits(m[0]!)),
  (
    RegExp(
        r'([$€£¥₩])\s?(\d{1,3}(?:,\d{3}){1,3}|\d{1,12})(?:\.(\d{1,2}))?(?!\d)'
        r'(?:\s?(thousand|million|billion|trillion)\b)?'),
    _englishMoney,
  ),
  (RegExp('¢'), (_) => 'cents'),
  // 음성 인식은 'three dollars and fifty cents'를 '$3.50'으로 적는다.
  (
    RegExp(r'(?<=\b(?:dollars?|euros?|pounds?|hundred)\s)and(?=\s)',
        caseSensitive: false),
    (_) => '',
  ),
  (
    RegExp(r'(?<![\d/.])(1/2|1/3|2/3|1/4|3/4)(?![\d/])|[½⅓⅔¼¾]'),
    (m) => _fractions[m[0]]!,
  ),
  (
    RegExp(r'(\d{1,3})(?:st|nd|rd|th)\b', caseSensitive: false),
    (m) => _englishOrdinal(_int(m[1])),
  ),
  // '1990s'는 'nineteen nineties', '20s'는 'twenties'.
  (RegExp(r"(?<!\d)(\d{1,3}0)['’]?s\b"), (m) => _englishDecade(_int(m[1]))),
  (
    RegExp(r'(\d{1,9})\.(\d{1,6})(?!\d)'),
    (m) => '${_englishNumber(_int(m[1]))}point${_englishDigits(m[2]!)}',
  ),
  (
    RegExp(r'\d{1,3}(?:,\d{3})+(?!\d)|\d+'),
    (m) => m[0]!.length > 11 || (m[0]!.length > 1 && m[0]!.startsWith('0'))
        ? _englishDigits(m[0]!)
        : _englishNumber(_int(m[0])),
  ),
  (RegExp('%'), (_) => 'percent'),
  (RegExp(r'#(?=\d)|\bno\.(?=\s?\d)', caseSensitive: false), (_) => 'number'),
  (RegExp(r'°\s?C\b|℃'), (_) => 'degreescelsius'),
  (RegExp(r'°\s?F\b|℉'), (_) => 'degreesfahrenheit'),
  (RegExp('°'), (_) => 'degrees'),
  // '10 km'. 숫자 뒤에서만 단위로 읽는다.
  (
    RegExp('(?<=\\d\\s?)(${_units.keys.join('|')})\\b'),
    (m) => _units[m[1]]!,
  ),
  (RegExp('&'), (_) => 'and'),
  // '7:00'과 'seven o'clock'은 같은 말이다.
  (RegExp(r"\bo['’]?clock\b", caseSensitive: false), (_) => ''),
  for (final (written, spoken) in const [
    ('okay', 'ok'),
    ('gonna', 'goingto'),
    ('wanna', 'wantto'),
    ('gotta', 'gotto'),
    ('mr', 'mister'),
    ('mrs', 'misses'),
    ('missus', 'misses'),
    ('dr', 'doctor'),
    ('prof', 'professor'),
    ('jr', 'junior'),
    ('sr', 'senior'),
    ('vs', 'versus'),
    ('etc', 'etcetera'),
    ('ave', 'avenue'),
    ('blvd', 'boulevard'),
    ('rd', 'road'),
  ])
    (RegExp('\\b$written\\b', caseSensitive: false), (_) => spoken),
  // 'St. Patrick'은 saint, 'Main St.'는 street.
  (RegExp(r'\b[Ss]t\b(?=\.?\s+[A-Z])'), (_) => 'saint'),
  (RegExp(r'\bst\b', caseSensitive: false), (_) => 'street'),
];

/// 짧게 읽는 쪽. '$3.50'은 'three fifty', '1999'는 'nineteen ninety nine',
/// 0은 'oh'. 음성 인식이 'three fifty'를 '350'이나 '3:50'으로 적기도 해서 다 같은
/// 꼴로 바꾼다.
final List<_Rule> _englishCasual = [
  (RegExp(r'\bzero\b', caseSensitive: false), (_) => 'oh'),
  // 소리가 같은 말. 'I have two dogs'를 'to dogs'로 적기도 한다.
  (RegExp(r'\btoo?\b', caseSensitive: false), (_) => 'two'),
  (RegExp(r'\bfor\b', caseSensitive: false), (_) => 'four'),
  (RegExp(r'\bate\b', caseSensitive: false), (_) => 'eight'),
  (RegExp(r'\bwon\b', caseSensitive: false), (_) => 'one'),
  // 긴급 전화.
  (RegExp(r'(?<!\d)(?:911|999|119|112)(?!\d)'), (m) => _englishDigits(m[0]!)),
  (_phone, (m) => _englishDigits(m[0]!, zero: 'oh')),
  (
    RegExp(r'[$€£]?(?<![\d.,])([1-9]\d{0,2})\.(?!00)(\d{2})(?!\.?\d)'
        r'(?!\s(?:thousand|million|billion|trillion))'),
    (m) => _englishNumber(_int(m[1])) + _englishMinutes(_int(m[2])),
  ),
  // '1,200 people'은 'twelve hundred people'.
  (
    RegExp(r'(?<![\d,.$€£¥₩])([1-9]),?([1-9])00(?![,.]?\d)'),
    (m) => '${_englishNumber(_int(m[1]! + m[2]!))}hundred',
  ),
  (
    RegExp(
        r'(?<=\b(?:january|february|march|april|may|june|july|august'
        r'|september|october|november|december)\s)(\d{1,2})(?![\d:%]|[.,]\d)',
        caseSensitive: false),
    (m) => _englishOrdinal(_int(m[1])),
  ),
  // '$350'도 'three fifty'를 적은 것일 수 있다. '$300'은 아니다.
  (
    RegExp(r'\$?(?<![\d,.€£¥₩])([1-9](?:,?\d)?)(?!00)(\d{2})(?![,.]?\d|%)'),
    (m) => _englishNumber(_int(m[1])) + _englishMinutes(_int(m[2])),
  ),
  (
    RegExp(r'(?<![\d.,])\d{5,}(?!,?\d)'),
    (m) => _englishDigits(m[0]!, zero: 'oh')
  ),
  (RegExp(r'(?<![\d/.])1/2(?![\d/])|½'), (_) => 'half'),
  (RegExp(r'°\s?[CF]\b|℃|℉'), (_) => 'degrees'),
  ..._english,
];

const _fractions = {
  '1/2': 'onehalf', '½': 'onehalf', '1/3': 'onethird', '⅓': 'onethird', //
  '2/3': 'twothirds', '⅔': 'twothirds', '1/4': 'onequarter', '¼': 'onequarter',
  '3/4': 'threequarters', '¾': 'threequarters',
};

const _units = {
  'km/h': 'kilometersperhour', 'kph': 'kilometersperhour', //
  'mph': 'milesperhour', 'km': 'kilometers', 'cm': 'centimeters',
  'mm': 'millimeters', 'kg': 'kilograms', 'ml': 'milliliters', 'ft': 'feet',
  'lbs': 'pounds', 'lb': 'pounds', 'hrs': 'hours', 'hr': 'hours',
  'mins': 'minutes', 'min': 'minutes', 'sec': 'seconds', 'l': 'liters',
  'L': 'liters',
};

const _currencies = {
  '\$': ('dollar', 'dollars', 'cents'),
  '€': ('euro', 'euros', 'cents'),
  '£': ('pound', 'pounds', 'pence'),
  '¥': ('yen', 'yen', ''),
  '₩': ('won', 'won', ''),
};

/// '$3.50'은 'three dollars fifty cents', '$0.99'는 'ninety nine cents',
/// '$1.5 million'은 'one point five million dollars'.
String _englishMoney(Match m) {
  final (one, many, small) = _currencies[m[1]]!;
  final whole = _int(m[2]);
  final part = m[3], scale = m[4];
  if (scale != null || part?.length == 1) {
    return '${_englishNumber(whole)}'
        '${part == null ? '' : 'point${_englishDigits(part)}'}${scale ?? ''}$many';
  }
  final cents =
      part == null || part == '00' ? '' : '${_englishNumber(_int(part))}$small';
  if (whole == 0 && cents.isNotEmpty) return cents;
  return '${_englishNumber(whole)}${whole == 1 ? one : many}$cents';
}

const _ones = [
  'zero', 'one', 'two', 'three', 'four', 'five', 'six', 'seven', 'eight', //
  'nine', 'ten', 'eleven', 'twelve', 'thirteen', 'fourteen', 'fifteen',
  'sixteen', 'seventeen', 'eighteen', 'nineteen',
];
const _tens = [
  '', '', 'twenty', 'thirty', 'forty', 'fifty', 'sixty', 'seventy', 'eighty', //
  'ninety',
];

String _englishNumber(int n) {
  if (n < 20) return _ones[n];
  if (n < 100) return _tens[n ~/ 10] + (n % 10 == 0 ? '' : _ones[n % 10]);
  for (final (unit, name) in const [
    (1000000000, 'billion'),
    (1000000, 'million'),
    (1000, 'thousand'),
    (100, 'hundred'),
  ]) {
    if (n >= unit) {
      return '${_englishNumber(n ~/ unit)}$name'
          '${n % unit == 0 ? '' : _englishNumber(n % unit)}';
    }
  }
  return '$n';
}

String _englishDigits(String digits, {String zero = 'zero'}) =>
    _eachDigit(digits, [zero, ..._ones.sublist(1, 10)]);

/// 7:05는 'seven oh five', 7:00은 'seven'.
String _englishMinutes(int n) => n == 0
    ? ''
    : n < 10
        ? 'oh${_ones[n]}'
        : _englishNumber(n);

String _englishDecade(int n) {
  final word = n > 1000 && n % 1000 != 0
      ? _englishNumber(n ~/ 100) +
          (n % 100 == 0 ? 'hundred' : _englishNumber(n % 100))
      : _englishNumber(n);
  return word.endsWith('ty')
      ? '${word.substring(0, word.length - 1)}ies'
      : '${word}s';
}

String _englishOrdinal(int n) {
  final word = _englishNumber(n);
  for (final (cardinal, ordinal) in const [
    ('one', 'first'),
    ('two', 'second'),
    ('three', 'third'),
    ('five', 'fifth'),
    ('eight', 'eighth'),
    ('nine', 'ninth'),
    ('twelve', 'twelfth'),
    ('ty', 'tieth'),
  ]) {
    if (word.endsWith(cardinal)) {
      return word.substring(0, word.length - cardinal.length) + ordinal;
    }
  }
  return '${word}th';
}

// ── 한자 숫자(일본어·중국어) ──

const _hanDigits = {
  '〇': 0, '零': 0, '一': 1, '二': 2, '两': 2, '兩': 2, '三': 3, '四': 4, //
  '五': 5, '六': 6, '七': 7, '八': 8, '九': 9,
};
const _hanUnits = {'十': 10, '百': 100, '千': 1000};

/// '25'나 '二十五'를 25로. 너무 길거나 '二〇二六'처럼 자리만 늘어놓은 것도 읽는다.
int? _hanNumber(String text) {
  if (text.length > 12) return null;
  final digits = int.tryParse(text);
  if (digits != null) return digits;
  if (int.tryParse(text.substring(0, text.length - 1)) case final tens?) {
    return tens * 10000; // 2万
  }
  if (text.length > 1 && text.split('').every(_hanDigits.containsKey)) {
    return int.parse(text.split('').map((c) => _hanDigits[c]).join());
  }
  var total = 0, section = 0, digit = 0;
  var sawDigit = false;
  for (final char in text.split('')) {
    if (_hanDigits[char] case final value?) {
      digit = value;
      sawDigit = true;
    } else if (_hanUnits[char] case final unit?) {
      section += (sawDigit && digit > 0 ? digit : 1) * unit;
      digit = 0;
      sawDigit = false;
    } else {
      total += (section + digit == 0 ? 1 : section + digit) * 10000;
      section = digit = 0;
      sawDigit = false;
    }
  }
  return total + section + digit;
}

// ── 일본어 ──

final List<_Rule> _japanese = [
  (
    RegExp(r'(?<!\d)(\d{1,2}):(\d{2})(?!\d)'),
    (m) =>
        _japaneseCount(_int(m[1]), '時') +
        switch (_int(m[2])) {
          0 => '',
          30 => 'はん',
          final minutes => _japaneseCount(minutes, '分'),
        },
  ),
  // '10時30分'과 '10時半'은 같은 말이다.
  (RegExp('(?<=[\\d一二三四五六七八九十]時)(?:30|三十)分'), (_) => 'はん'),
  (_phone, (m) => _eachDigit(m[0]!, ['ぜろ', ..._japaneseOnes.sublist(1)])),
  (
    RegExp(r'[¥￥]\s?(\d{1,3}(?:,\d{3}){1,2}|\d{1,9})'),
    (m) => _japaneseCount(_int(m[1]), '円'),
  ),
  (RegExp(r'(?<=\d)\.(?=\d)|(?<=[一二三四五六七八九十])点(?=[一二三四五六七八九])'), (_) => 'てん'),
  (RegExp(r'(?<=\d\s?)(?:km|kg)\b|キロ(?:メートル|グラム)'), (_) => 'きろ'),
  (RegExp(r'(?<=\d\s?)cm\b|センチメートル'), (_) => 'せんち'),
  (RegExp(r'(?<=[\d一二三四五六七八九十]\s?)(?:度|℃|°\s?C?)'), (_) => 'ど'),
  (
    // '一緒', '一番', '十分'은 수가 아니다. 읽기 표([readingAt])가 맡는다.
    RegExp('(?!一緒|一番|一度|一生|十分)'
        r'(\d{1,4}万|\d{1,3}(?:,\d{3}){1,2}(?!\d)|\d{1,9}|[一二三四五六七八九十百千万]+)([つ人時分月日年円歳回個本枚杯番階])?'),
    (m) =>
        _japaneseCount(_hanNumber(m[1]!.replaceAll(',', '')) ?? 0, m[2] ?? ''),
  ),
  (RegExp('%'), (_) => 'ぱーせんと'),
];

(int, String)? _japaneseWord(String text, int at) {
  final hit = readingAt(text, at);
  return hit == null ? null : (hit.$1, hit.$2);
}

/// 가타카나를 히라가나로. 'ネコ'와 'ねこ'는 같은 소리다.
String _hiragana(String char) {
  final code = char.isEmpty ? 0 : char.runes.first;
  return code >= 0x30A1 && code <= 0x30F6
      ? String.fromCharCode(code - 0x60)
      : char;
}

const _counters = {
  '人': 'にん', '時': 'じ', '分': 'ふん', '月': 'がつ', '日': 'にち', '年': 'ねん', //
  '円': 'えん', '歳': 'さい', '回': 'かい', '個': 'こ', '本': 'ほん', '枚': 'まい',
  '杯': 'はい', '番': 'ばん', '階': 'かい',
};

/// 수에 따라 읽기가 바뀌는 것.
const _odd = {
  'つ': [
    '', 'ひとつ', 'ふたつ', 'みっつ', 'よっつ', 'いつつ', 'むっつ', 'ななつ', //
    'やっつ', 'ここのつ',
  ],
  '人': ['', 'ひとり', 'ふたり', '', 'よにん'],
  '時': ['', '', '', '', 'よじ', '', '', 'しちじ', '', 'くじ'],
  '月': ['', '', '', '', 'しがつ', '', '', 'しちがつ', '', 'くがつ'],
  '分': [
    '', 'いっぷん', '', 'さんぷん', 'よんぷん', '', 'ろっぷん', '', 'はっぷん', //
    '', 'じゅっぷん',
  ],
  '日': [
    '', 'ついたち', 'ふつか', 'みっか', 'よっか', 'いつか', 'むいか', 'なのか', //
    'ようか', 'ここのか', 'とおか', '', '', '', 'じゅうよっか', '', '', '', '', '',
    'はつか', '', '', '', 'にじゅうよっか',
  ],
  '杯': ['', 'いっぱい', '', 'さんばい', '', '', 'ろっぱい', '', 'はっぱい'],
  '本': ['', 'いっぽん', '', 'さんぼん', '', '', 'ろっぽん', '', 'はっぽん'],
  '個': ['', 'いっこ', '', '', '', '', 'ろっこ', '', 'はっこ'],
  '回': ['', 'いっかい', '', '', '', '', 'ろっかい', '', 'はっかい'],
  '階': ['', 'いっかい', '', 'さんがい', '', '', 'ろっかい', '', 'はっかい'],
  '歳': ['', 'いっさい', '', '', '', '', '', '', 'はっさい'],
};

String _japaneseCount(int n, String counter) {
  final odd = _odd[counter];
  if (odd != null) {
    if (n < odd.length && odd[n].isNotEmpty) return odd[n];
    // 14時는 じゅうよじ, 21個는 にじゅういっこ.
    if (counter != 'つ' && counter != '人' && counter != '日' && n > 10) {
      final last = n % 10;
      if (last > 0 && last < odd.length && odd[last].isNotEmpty) {
        return _japaneseNumber(n - last) + odd[last];
      }
    }
  }
  return _japaneseNumber(n) + (_counters[counter] ?? counter);
}

const _japaneseOnes = [
  '', 'いち', 'に', 'さん', 'よん', 'ご', 'ろく', 'なな', 'はち', 'きゅう', //
];

String _japaneseNumber(int n) {
  if (n == 0) return 'ぜろ';
  final out = StringBuffer();
  void unit(int size, String name, Map<int, String> odd) {
    final count = n ~/ size;
    n %= size;
    if (count == 0) return;
    out.write(odd[count] ??
        '${count == 1 && size < 10000 ? '' : _japaneseNumber(count)}$name');
  }

  unit(100000000, 'おく', const {});
  unit(10000, 'まん', const {});
  unit(1000, 'せん', const {3: 'さんぜん', 8: 'はっせん'});
  unit(100, 'ひゃく', const {3: 'さんびゃく', 6: 'ろっぴゃく', 8: 'はっぴゃく'});
  unit(10, 'じゅう', const {});
  out.write(_japaneseOnes[n]);
  return '$out';
}

// ── 중국어 ──

final List<_Rule> _chinese = [
  (
    RegExp(r'(?<!\d)(\d{1,2}):(\d{2})(?!\d)'),
    (m) => '${_chineseNumber(_int(m[1]))}点${_chineseMinutes(_int(m[2]))}',
  ),
  (
    RegExp(r'(\d{1,2}|[一二两兩三四五六七八九十]+)[点點](三十|30)分?'),
    (m) => '${_chineseNumber(_hanNumber(m[1]!) ?? 0)}点半',
  ),
  // 해는 숫자를 하나씩 읽는다.
  (
    RegExp(r'(\d{4}|[〇零一二三四五六七八九]{4})年'),
    (m) => '${[
          for (final c in m[1]!.split(''))
            _chineseOnes[int.tryParse(c) ?? _hanDigits[c]!]
        ].join()}年',
  ),
  (
    RegExp(r'(\d{1,9})%'),
    (m) => '百分之${_chineseNumber(_int(m[1]))}',
  ),
  (_phone, (m) => _eachDigit(m[0]!, _chineseOnes)),
  // '¥3.5', '3.5元', '三块五'는 같은 말이다. '元'과 '块钱'은 '块'로 맞춘다.
  (
    RegExp(r'[¥￥]\s?(\d{1,3}(?:,\d{3}){1,2}|\d{1,9})(?:\.(\d)0?)?(?!\d)'),
    _chineseMoney,
  ),
  (
    RegExp(r'(\d{1,3}(?:,\d{3}){1,2}|\d{1,9})(?:\.(\d)0?)?\s?[元块塊圆圓](?:钱|錢)?'),
    _chineseMoney,
  ),
  (RegExp('(?<=[$_hanNumerals])[元块塊圆圓](?:钱|錢)?'), (_) => '块'),
  (RegExp('(?<=[元块塊圆圓][$_hanNumerals])[毛角]'), (_) => ''),
  (RegExp(r'(?<=\d)\.(?=\d)'), (_) => '点'),
  (RegExp(r'(?<=\d\s?)km\b'), (_) => '公里'),
  (RegExp(r'(?<=\d\s?)kg\b'), (_) => '公斤'),
  (RegExp(r'°\s?C|℃'), (_) => '度'),
  (
    RegExp(r'\d{1,3}(?:,\d{3}){1,2}(?!\d)|\d+'),
    (m) => m[0]!.length > 11 || (m[0]!.length > 1 && m[0]!.startsWith('0'))
        ? _eachDigit(m[0]!, _chineseOnes)
        : _chineseNumber(_int(m[0])),
  ),
  // '哪儿'과 '哪'. '女儿'의 儿도 함께 빠지지만 두 쪽이 똑같이 빠진다.
  (RegExp('[儿兒]'), (_) => ''),
];

const _hanNumerals = '一二两兩三四五六七八九十百千万萬';

String _chineseMoney(Match m) => '${_chineseNumber(_int(m[1]))}块'
    '${m[2] == null || m[2] == '0' ? '' : _chineseOnes[_int(m[2])]}';

String _chineseMinutes(int n) => switch (n) {
      0 => '',
      30 => '半',
      < 10 => '零${_chineseOnes[n]}',
      _ => _chineseNumber(n),
    };

const _chineseOnes = [
  '零', '一', '二', '三', '四', '五', '六', '七', '八', '九', //
];

String _chineseNumber(int n) {
  if (n < 10) return _chineseOnes[n];
  if (n < 20) return '十${n == 10 ? '' : _chineseOnes[n - 10]}';
  for (final (unit, name) in const [
    (100000000, '亿'),
    (10000, '万'),
    (1000, '千'),
    (100, '百'),
    (10, '十'),
  ]) {
    if (n >= unit) {
      final rest = n % unit;
      final gap = rest > 0 && rest < unit ~/ 10 ? '零' : '';
      // 110은 一百一十.
      final tail = rest == 0
          ? ''
          : rest >= 10 && rest < 20
              ? '一${_chineseNumber(rest)}'
              : _chineseNumber(rest);
      return '${_chineseNumber(n ~/ unit)}$name$gap$tail';
    }
  }
  return '$n';
}

/// 소리가 같아 듣기만 해서는 가를 수 없는 글자.
const _sameSound = {
  '她': '他', '它': '他', '得': '的', '地': '的', '再': '在', '嘛': '吗', //
  '作': '做', '两': '二', '〇': '零', '象': '像', '妳': '你',
};
