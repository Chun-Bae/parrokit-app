/// 뜻 칸에 여러 뜻을 늘어놓은 글을 낱뜻으로 가르기 좋게 다듬는다(손님 눈 목록
/// 27 '오2', 12-26).
///
/// 사전에서 옮긴 뜻은 쉼표가 아니라 번호와 품사로 나뉜다('1. 떠나다 2. 출발하다',
/// '[동사] 떠나다 [명사] 휴가', 'v. 떠나다 n. 휴가'). 쉼표만 보던 게임은 이것을 한
/// 덩어리로 봐서, 뜻 쓰기에 '떠나다'를 적으면 틀렸다고 했고, 뜻이 같은 다른
/// 단어를 틀린 보기로 냈다.
library;

/// 뜻 글에서 낱뜻을 가르는 자리: 쉼표·쌍반점·빗금·세로줄·가운뎃점·줄바꿈(전각
/// 포함). 가운뎃점은 자판마다 글자가 달라(ㆍ, •, ‧, ∙, ⋅) 다 넣는다.
const String _separators = r',;/|·ㆍ•‧∙⋅、，；／｜\n';
final RegExp meaningSeparators = RegExp('[$_separators]');

const String _fullPos = '명사|대명사|동사|자동사|타동사|조동사|구동사|형용사|부사|'
    '전치사|접속사|감탄사|관사|한정사|숙어';
const String _shortPos = '명|대|동|자|타|조|형|부|전|접|감|관';
const String _latinPos = 'n|v|vt|vi|a|ad|adj|adv|prep|conj|pron|int|interj|'
    'aux|det|num|phr|noun|verb|adjective|adverb';

/// 괄호로 적은 품사: [동사], (v.), <명>.
const String _posTag =
    r'[(\[（［【〔]\s*(?:' '$_fullPos|$_shortPos|$_latinPos' r')\.?\s*[)\]）］】〕]';

/// 번호나 품사가 들었을 법한 글인지(빨리 거르려고 본다 - 모은 단어 전체에
/// 묻는다).
final RegExp _mayHaveMark =
    RegExp(r'[0-9①-⑳⑴-⒇❶-❿]|[A-Za-z]\.|[(\[<（［【〔]\s*[명대동자타조구형부전접감관한숙nvapcid]');

/// 번호: '1.', '2)', '(3)', '①'. 앞에 괄호 없이 적은 품사('동사 1.')도 같이 집는다.
final RegExp _number = RegExp('(?:(?<![가-힣])($_fullPos)\\s*[:.,]?\\s*)?'
    r'(?:(?<![\d.])([(（]?)(\d{1,2})[.)．）]\s*(?=[^\d\s.])|[①-⑳⑴-⒇❶-❿]\s*)');

/// 한글 뜻 앞에 적은 영어 품사: 'n. 사과'.
final RegExp _latinTag = RegExp(
    "(?<![A-Za-z.'’(\\[<])($_latinPos)\\.\\s*"
    r'(?=[가-힣(\[~〜～①-⑳]|\d{1,2}[.)])',
    caseSensitive: false);

/// 뜻 뒤에 나누는 부호 없이 이어진 괄호 품사: '떠나다 [명사] 휴가'의 [명사].
final RegExp _tagInside = RegExp(
    '(?<=[^\\s$_separators$_cut])\\s*($_posTag)(?=\\s*[^\\s$_separators$_cut])',
    caseSensitive: false);

/// 낱뜻 앞에 붙은 괄호 품사로 끝나는 글.
final RegExp _endsWithTag =
    RegExp('(?:^|[$_separators$_cut])\\s*$_posTag\$', caseSensitive: false);

/// 여기서 나눈다는 표(글에 안 쓰는 글자).
const String _cut = '\uE000';
final RegExp _cuts = RegExp('\\s*$_cut[\\s$_cut]*');

/// 뜻 글 [meaning]의 번호를 쉼표로 바꾸고, 품사는 괄호 덧말로 적은 것.
/// '1. 떠나다 2. 출발하다'는 '떠나다, 출발하다', 'v. 떠나다 n. 휴가'는
/// '(v.) 떠나다, (n.) 휴가'다. 번호도 품사도 없으면 그대로다.
///
/// 번호는 1부터 차례대로 이어질 때만 번호로 본다 - '3.5배', '9) 시'를 자르지
/// 않는다.
String tidyMeaningList(String meaning) {
  if (!_mayHaveMark.hasMatch(meaning)) return meaning;
  var text = meaning
      .replaceAllMapped(_latinTag, (m) => '$_cut(${m[1]}.) ')
      .replaceAllMapped(_tagInside, (m) => '$_cut${m[1]}');
  var expected = 1;
  final numbered = text;
  text = numbered.replaceAllMapped(_number, (m) {
    final digits = m[3];
    if (digits != null) {
      final number = int.parse(digits);
      if (number != 1 && (expected == 1 || number != expected)) return m[0]!;
      // 덧말을 닫는 괄호('(시제 1) 지나다')는 번호가 아니다.
      if (m[2]!.isEmpty && _opensBefore(numbered, m.start)) return m[0]!;
      expected = number + 1;
    }
    return m[1] == null ? _cut : '$_cut(${m[1]}) $_cut';
  });
  if (!text.contains(_cut)) return meaning;
  final whole = text;
  return whole.replaceAllMapped(_cuts, (m) {
    final before = whole.substring(0, m.start).trimRight();
    final after = whole.substring(m.end);
    if (before.isEmpty || after.isEmpty) return '';
    if (meaningSeparators.hasMatch(before[before.length - 1]) ||
        _endsWithTag.hasMatch(before)) {
      return ' ';
    }
    return meaningSeparators.hasMatch(after[0]) ? '' : ', ';
  }).trim();
}

/// [text]의 [at] 앞에 아직 안 닫힌 괄호가 있는지.
bool _opensBefore(String text, int at) {
  var open = 0;
  for (var i = 0; i < at; i++) {
    if ('([（［'.contains(text[i])) open++;
    if (')]）］'.contains(text[i]) && open > 0) open--;
  }
  return open > 0;
}

final RegExp _lineBreaks = RegExp(r'[ \t]*[\r\n]+[ \t]*');
final RegExp _barePos = RegExp('^(?:$_fullPos)\$');

/// 여러 줄로 붙여 넣은 뜻을 쉼표로 잇는다. 한 줄 칸은 줄바꿈을 그냥 지워서
/// '떠나다'와 '출발하다'가 '떠나다출발하다'가 됐다. 나누는 부호가 이미 있거나
/// 품사만 적힌 줄 뒤에는 빈칸만 둔다.
String joinPastedMeanings(String text) {
  if (!text.contains('\n') && !text.contains('\r')) return text;
  final lines = [
    for (final line in text.split(_lineBreaks))
      if (line.trim().isNotEmpty) line,
  ];
  final out = StringBuffer();
  for (final (i, line) in lines.indexed) {
    // 품사만 적힌 줄은 덧말로 둔다. 그 줄뿐이면 그것이 뜻이다('noun'의 '명사').
    final isPos = i < lines.length - 1 && _barePos.hasMatch(line.trim());
    if (i > 0) {
      final before = out.toString().trimRight();
      out.write(meaningSeparators.hasMatch(before[before.length - 1]) ||
              meaningSeparators.hasMatch(line.trimLeft()[0]) ||
              _endsWithTag.hasMatch(before)
          ? ' '
          : ', ');
    }
    out.write(isPos ? '(${line.trim()})' : line);
  }
  return out.toString();
}

/// 뜻 글 [meaning] 뒤에 [more]의 낱뜻을 쉼표로 잇는다. 이미 있는 낱뜻은 뺀다.
String joinMeanings(String meaning, String more) {
  String key(String part) => part
      .toLowerCase()
      .replaceAll(RegExp(r'[\s\p{P}\p{S}]', unicode: true), '');
  final kept = meaning.trim();
  final seen = {
    for (final part in tidyMeaningList(kept).split(meaningSeparators)) key(part)
  };
  final added = [
    for (final part in tidyMeaningList(more).split(meaningSeparators))
      if (part.trim().isNotEmpty && seen.add(key(part))) part.trim(),
  ];
  if (added.isEmpty) return meaning;
  if (kept.isEmpty) return added.join(', ');
  final open = meaningSeparators.hasMatch(kept[kept.length - 1]);
  return '$kept${open ? ' ' : ', '}${added.join(', ')}';
}
