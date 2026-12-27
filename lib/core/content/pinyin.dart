import 'package:parrokit/core/content/pasted_text.dart';

// 중국어 병음(손님 눈 목록 48 '그3', 12-27). 발음 칸은 한글뿐이라 买(사다)와
// 卖(팔다)가 둘 다 '마이'였고, 성조를 볼 곳도 적을 길도 없었다.

/// 발음 칸에 보일 귀띔.
String pronunciationHint(String language) =>
    language == '중국어' ? '병음(ni3 hao3)이나 한글' : '한글로 소리 나는 대로';

/// 저장할 발음. 중국어면 숫자로 적은 성조를 부호로 바꾼다(ni3 hao3 → nǐ hǎo).
/// 폰 자판에는 ǐ·ǎ가 없다.
String tidyPronunciation(String text, String language) {
  final tidy = tidyPastedText(text);
  return language == '중국어' ? pinyinFromNumbers(tidy) : tidy;
}

/// 병음 한 음절과 성조 숫자. 병음이 아닌 것(mp3)은 걸리지 않는다. 5와 0은
/// 가벼운 소리라 부호가 없다. ü는 v나 u:로도 적는다.
final RegExp _syllable = RegExp(
  '(?<![A-Za-zü:])((?:zh|ch|sh|[bpmfdtnlgkhjqxrzcsyw])?)'
  '(iang|iong|uang|ueng|ang|eng|ong|iao|ian|ing|uai|uan|u:e|u:|üan|üe|ün|'
  'ai|ei|ao|ou|an|en|er|ia|ie|iu|in|ua|uo|ui|un|ue|ve|a|o|e|i|u|ü|v)(r?)'
  '([0-5])(?![0-9.,:]*[0-9])',
  caseSensitive: false,
);

const Map<String, String> _toned = {
  'a': 'āáǎà', 'e': 'ēéěè', 'i': 'īíǐì', //
  'o': 'ōóǒò', 'u': 'ūúǔù', 'ü': 'ǖǘǚǜ',
  'A': 'ĀÁǍÀ', 'E': 'ĒÉĚÈ', 'I': 'ĪÍǏÌ',
  'O': 'ŌÓǑÒ', 'U': 'ŪÚǓÙ', 'Ü': 'ǕǗǙǛ',
};

/// [text]에서 숫자로 적은 성조를 부호로 바꾼 글.
String pinyinFromNumbers(String text) =>
    text.replaceAllMapped(_syllable, (match) {
      final sound = match[2]!
          .replaceAll('u:', 'ü')
          .replaceAll('U:', 'Ü')
          .replaceAll('v', 'ü')
          .replaceAll('V', 'Ü');
      final tone = int.parse(match[4]!);
      if (tone == 0 || tone == 5) return '${match[1]}$sound${match[3]}';
      // 부호 자리: a나 e, ou는 o, 나머지는 마지막 모음.
      final lower = sound.toLowerCase();
      var at = lower.indexOf(RegExp('[ae]'));
      if (at < 0) at = lower.indexOf('ou');
      if (at < 0) at = lower.lastIndexOf(RegExp('[iouü]'));
      final marked = _toned[sound[at]]![tone - 1];
      return '${match[1]}${sound.substring(0, at)}$marked'
          '${sound.substring(at + 1)}${match[3]}';
    });
