import 'package:parrokit/core/content/pasted_text.dart';
import 'package:parrokit/core/content/text_language.dart';
import 'package:parrokit/core/speech/hant_hans.dart';

/// 다른 앱이 공유로 보낸 글을 문장 추가 창에 넣을 모양으로 바꾼다.
class SharedSentenceDraft {
  const SharedSentenceDraft({
    required this.language,
    this.text = '',
    this.translation = '',
    this.cut = false,
  });

  final String language;

  /// 원문 칸에 넣을 글.
  final String text;

  /// 뜻 칸에 넣을 글. 한국어를 공유하면 여기로 온다.
  final String translation;

  /// 글이 길어 앞부분만 담았는지. 창에서 그렇다고 말한다(12-25).
  final bool cut;
}

final _trailingLink = RegExp(r'\s*https?://\S+\s*$');

const _quotes = {'"': '"', '“': '”', '‘': '’', '「': '」', '『': '』'};

/// 공유로 받은 [raw]를 다듬는다. 담을 글이 없으면(주소만 온 경우) null.
///
/// 크롬은 고른 글을 따옴표로 감싸고 뒤에 그 쪽의 주소를 붙여 보낸다. 주소와
/// 따옴표를 뗀다. [homeLanguage]는 글만 보고 언어를 가릴 수 없을 때 쓴다.
SharedSentenceDraft? parseSharedText(
  String raw, {
  required String homeLanguage,
  required int maxLength,
}) {
  var text = raw;
  while (_trailingLink.hasMatch(text)) {
    text = text.replaceFirst(_trailingLink, '');
  }
  text = tidyPastedText(text);
  final closing = text.isEmpty ? null : _quotes[text[0]];
  if (text.length > 2 && closing != null && text.endsWith(closing)) {
    final inside = text.substring(1, text.length - 1);
    // '"가" 그리고 "나"'처럼 안에도 따옴표가 있으면 감싼 것이 아니다.
    if (!inside.contains(text[0]) && !inside.contains(closing)) {
      text = inside.trim();
    }
  }
  if (text.isEmpty) return null;
  final whole = text;
  text = _fit(text, maxLength);
  final cut = text.length < whole.length;

  final (:hangul, :kana, :han, :latin) = countLetters(text);
  if (hangul > kana + han + latin) {
    return SharedSentenceDraft(
        language: homeLanguage, translation: text, cut: cut);
  }
  final language = kana > 0
      ? '일본어'
      : han > 0
          // 한자만 있으면 일본어 낱말일 수도 있다. 일본어를 배우는 중이면 중국어에만
          // 쓰는 글자(请·你)가 없는 한 그대로 둔다.
          ? (homeLanguage == '일본어' && !hasChineseOnlyLetter(text)
              ? '일본어'
              : '중국어')
          : latin > 0
              ? '영어'
              : homeLanguage;
  return SharedSentenceDraft(language: language, text: text, cut: cut);
}

/// [max]자를 넘으면 문장 끝에서, 없으면 낱말 사이에서 자른다.
String _fit(String text, int max) {
  if (text.length <= max) return text;
  final head = text.substring(0, max);
  final end = head.lastIndexOf(RegExp(r'[.!?。！？]'));
  if (end > 0) return head.substring(0, end + 1).trim();
  final space = head.lastIndexOf(' ');
  return (space > 0 ? head.substring(0, space) : head).trim();
}
