// 올리기 전에 거르는 욕설·비하 낱말(2026-12-15, 애플 심사 1.2).
//
// 애플은 남이 쓴 글이 보이는 앱에 '불쾌한 글을 거르는 장치'를 요구한다. 글·
// 댓글·질문·답변·둘러보기 문장을 올리기 전에 여기서 한 번 본다. 걸리면 올리지
// 않고 짧게 알린다. 신고·차단과 서버 쪽 확인이 뒤를 받친다 - 여기는 첫 그물이다.
//
// **낱말 목록은 이 파일 하나에만 둔다.** 더하거나 뺄 때 여기만 고친다.
//
// 무엇을 넣지 않았나. 이 앱은 언어를 배우는 앱이라 보통 낱말을 막으면 안 된다.
// - '보지'(보지 마)·'자지'(자지 마)·'씹다'(껌을 씹다)·'새끼'(강아지 새끼)·'걸레'
// - 영어 'hell'·'damn'·'ass'(class·pass)·'dick'(Moby Dick)
// 그래서 한국어는 욕으로만 쓰이는 꼴을, 영어는 낱말 하나가 통째로 욕인 것만 넣는다.
//
// 빈칸·기호로 띄워 쓰는 꼼수('씨 발', '시.발', 'f u c k', 'f.u.c.k')는 붙여서 본다.
// 다만 **낱말 사이의 빈칸은 붙이지 않는다** - '당뇨병 신경'을 붙이면 '병신'이
// 생긴다. 한 글자씩 띄운 것만 잇는다.

/// 걸렸을 때 띄우는 말.
const String objectionableTextMessage = '올릴 수 없는 표현이 있어요. 고쳐서 다시 올려 주세요.';

/// 한국어. 낱말 안 어디에 있어도 걸린다(빈칸·기호·숫자를 걷은 뒤).
const List<String> _koreanWords = [
  '씨발',
  '씨팔',
  '씨빨',
  '씨바',
  '시발',
  '시팔',
  '쓰발',
  '썅',
  'ㅅㅂ',
  'ㅆㅂ',
  'ㅅㅃ',
  '병신',
  '븅신',
  '빙신',
  'ㅂㅅ',
  'ㅄ',
  '좆',
  '존나',
  'ㅈㄴ',
  '지랄',
  'ㅈㄹ',
  '개새끼',
  '개새기',
  '개색기',
  '개색끼',
  '개세끼',
  '개쉐이',
  '개자식',
  '씹새',
  '씹년',
  '씹놈',
  '씹창',
  '씹할',
  '니애미',
  '니애비',
  '느금마',
  '느금빠',
  '엠창',
  '애미뒤',
  '애비뒤',
  '미친년',
  '미친놈',
  '썅년',
  '썅놈',
  '창녀',
  '걸레년',
  '한남충',
  '김치녀',
  '맘충',
  '틀딱',
  '급식충',
  '짱깨',
  '쪽바리',
  '깜둥이',
  '섹스',
];

/// 한국어 낱말 안에 들어 있어도 욕이 아닌 말. 거르기 전에 걷어 낸다.
const List<String> _koreanAllowed = [
  '시발점',
  '시발역',
  '시발택시',
];

/// 영어. 이 뿌리가 낱말 안에 있으면 걸린다(fucking, motherfucker).
const List<String> _englishRoots = [
  'fuck',
  'nigger',
  'nigga',
  'cunt',
  'faggot',
  'motherf',
];

/// 영어. 낱말이 이것과 같아야 걸린다(shitake·classic 같은 오인을 막는다).
const Set<String> _englishWords = {
  'shit',
  'shits',
  'shitty',
  'bullshit',
  'bitch',
  'bitches',
  'bitchy',
  'slut',
  'sluts',
  'whore',
  'whores',
  'retard',
  'retarded',
  'retards',
  'asshole',
  'assholes',
  'bastard',
  'bastards',
  'dickhead',
  'fag',
  'fags',
  'wtf',
  'stfu',
};

/// 숫자·기호로 바꿔 쓴 영어 글자를 되돌린다(sh1t, b!tch, a$$hole).
const Map<String, String> _leet = {
  '0': 'o',
  '1': 'i',
  '3': 'e',
  '4': 'a',
  '5': 's',
  '7': 't',
  '@': 'a',
  r'$': 's',
  '!': 'i',
};

/// [texts] 가운데 하나라도 거를 말이 있으면 true. 빈 값·null은 건너뛴다.
bool hasObjectionableText(Iterable<String?> texts) =>
    texts.any((text) => text != null && isObjectionableText(text));

/// [text]에 거를 말이 있는지.
bool isObjectionableText(String text) {
  if (text.trim().isEmpty) return false;
  for (final word in _words(text)) {
    if (_koreanHit(word) || _englishHit(word)) return true;
  }
  return false;
}

/// 빈칸으로 나눈 낱말. 한 글자짜리가 이어지면 하나로 잇는다('씨 발' → '씨발').
Iterable<String> _words(String text) sync* {
  final tokens = text
      .toLowerCase()
      .split(RegExp(r'\s+'))
      .map(_squeeze)
      .where((t) => t.isNotEmpty)
      .toList();
  final joined = StringBuffer();
  for (final token in tokens) {
    if (token.runes.length == 1) {
      joined.write(token);
      continue;
    }
    if (joined.isNotEmpty) {
      yield joined.toString();
      joined.clear();
    }
    yield token;
  }
  if (joined.isNotEmpty) yield joined.toString();
}

/// 낱말 안의 기호를 걷는다. 영어 글자를 대신한 숫자·기호는 글자로 되돌리고,
/// 한글 사이의 숫자는 걷는다('시1발' → '시발').
String _squeeze(String token) {
  final out = StringBuffer();
  final hasLatin = RegExp(r'[a-z]').hasMatch(token);
  for (final char in token.split('')) {
    if (RegExp(r'[a-z]').hasMatch(char) || _isHangul(char)) {
      out.write(char);
    } else if (hasLatin && _leet.containsKey(char)) {
      out.write(_leet[char]);
    }
  }
  return out.toString();
}

bool _isHangul(String char) {
  final code = char.codeUnitAt(0);
  return (code >= 0xAC00 && code <= 0xD7A3) || // 완성형
      (code >= 0x3131 && code <= 0x318E); // 자모(ㅅㅂ)
}

bool _koreanHit(String word) {
  var rest = word;
  for (final allowed in _koreanAllowed) {
    rest = rest.replaceAll(allowed, ' ');
  }
  return _koreanWords.any(rest.contains);
}

bool _englishHit(String word) {
  final latin = word.replaceAll(RegExp(r'[^a-z]'), '');
  if (latin.isEmpty) return false;
  if (_englishWords.contains(latin)) return true;
  return _englishRoots.any(latin.contains);
}
