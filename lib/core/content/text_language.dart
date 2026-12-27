/// 글자를 보고 어느 언어의 글인지 가린다.
///
/// 공유로 받은 글을 담을 언어를 고를 때와, 고른 언어와 적은 글이 어긋날 때 쓴다.
library;

import 'package:parrokit/core/speech/hant_hans.dart';

final _hangul = RegExp(r'[\uAC00-\uD7A3]');
final _kana = RegExp(r'[\u3041-\u3096\u30A1-\u30FA]');
final _han = RegExp(r'[\u4E00-\u9FFF]');
final _latin = RegExp(r'[A-Za-z]');

/// [text]에 든 글자 수를 종류별로 센다.
({int hangul, int kana, int han, int latin}) countLetters(String text) => (
      hangul: _hangul.allMatches(text).length,
      kana: _kana.allMatches(text).length,
      han: _han.allMatches(text).length,
      latin: _latin.allMatches(text).length,
    );

/// [text]가 [language]의 글이 아닌 것이 분명할 때, 그 글일 수 있는 언어들.
/// 맞거나 잘 모르겠으면 비어 있다.
///
/// 많은 쪽의 글자를 본다. 일본어 문장에 'LINE'이 들거나 영어 문장에 'ありがとう'가
/// 한 번 나오는 것은 어긋난 것이 아니다. 한자만 있으면 일본어일 수도 중국어일
/// 수도 있어, 둘 가운데 하나를 골라 두었으면 그대로 둔다. 중국어에만 쓰는
/// 글자(你·们·请)가 있으면 중국어다.
List<String> likelyLanguages(String text, {required String language}) {
  final n = countLetters(text);
  // 뜻을 원문 칸에 적는 중일 수 있다.
  if (n.hangul > n.kana + n.han + n.latin) return const [];
  if (n.kana + n.han > n.latin) {
    if (n.kana > 0) return language == '일본어' ? const [] : const ['일본어'];
    if (hasChineseOnlyLetter(text)) {
      return language == '중국어' ? const [] : const ['중국어'];
    }
    return language == '영어' ? const ['중국어', '일본어'] : const [];
  }
  // 한두 글자는 'A'나 'OK'처럼 어느 언어에나 있다.
  return n.latin > 2 && language != '영어' ? const ['영어'] : const [];
}

/// 한 파일에서 온 글 [texts]를 줄마다 어느 언어에 담을지. 모르겠으면 [language].
///
/// 한자만 있는 줄은 그 줄만 봐서는 일본어인지 중국어인지 알 수 없다. 다른 줄들을
/// 보고 정한다.
List<String> guessLanguages(List<String> texts, {required String language}) {
  final han = _hanOnlyLanguage(texts, language: language);
  return [
    for (final text in texts)
      switch (likelyLanguages(text, language: language)) {
        [] => _isHanOnly(text) ? han : language,
        [final only] => only,
        _ => han,
      },
  ];
}

/// 가나 없이 한자로만 적은 줄인지.
bool _isHanOnly(String text) {
  final n = countLetters(text);
  return n.kana == 0 && n.han > n.latin && n.han >= n.hangul;
}

/// 한 파일 [texts] 안의 한자만 있는 줄을 어느 언어로 볼지.
///
/// 전에는 고른 언어가 중국어면 일본어 영상의 '大丈夫?'가 중국어 단어로, 고른
/// 언어가 일본어면 중국어 영상이 통째로 일본어 단어로 갔다(손님 눈 목록 40 '카3',
/// 12-27).
String _hanOnlyLanguage(List<String> texts, {required String language}) {
  final kana = texts.where(_kana.hasMatch).length;
  final only = texts.where(_isHanOnly).toList();
  if (kana > 0) {
    // 중국어를 고른 사람의 파일에 일본어가 몇 줄 섞인 것일 수도 있다.
    return language == '중국어' && kana < only.length ? '중국어' : '일본어';
  }
  if (language != '일본어' || only.any(hasChineseOnlyLetter)) return '중국어';
  // 일본어 글이 가나 하나 없이 길게 이어지지는 않는다. '学校', '一期一会'처럼
  // 짧은 한자 낱말을 모은 목록은 일본어로 둔다.
  final letters = only.fold(0, (sum, text) => sum + countLetters(text).han);
  return letters >= 20 && letters >= only.length * 5 ? '중국어' : '일본어';
}
