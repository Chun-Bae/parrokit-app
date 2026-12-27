/// 다른 앱에서 복사해 온 글을 문장 한 줄로 다듬는다(손님 눈 목록 3 '러', 12-24).
///
/// 웹이나 PDF에서 복사한 문장에는 줄바꿈·탭·끊기지 않는 빈칸이 섞여 온다.
/// 그대로 저장하면 목록과 말풍선에서 문장이 두 줄로 끊겨 보였고, 같은 문장이
/// 줄바꿈 하나 차이로 따로 저장됐다.
library;

/// 한자·가나·전각 문장부호. 이런 글자 사이의 줄바꿈은 빈칸 없이 붙인다
/// (일본어·중국어는 낱말을 띄우지 않는다).
const _cjk = r'\u3001-\u303F\u3040-\u30FF\u3400-\u9FFF\uFF00-\uFFEF';

final _cjkLineBreak = RegExp('([$_cjk])[ \\t]*[\\r\\n]+[ \\t]*(?=[$_cjk])');
final _lineBreak = RegExp(r'[ \t]*[\r\n]+[ \t]*');
final _invisible = RegExp(r'[\u200B\u2060\uFEFF]');
final _spaces = RegExp(r'\s+');

/// 줄바꿈만 없앤다. 글자를 치는 중에도 쓸 수 있게 앞뒤와 보통 빈칸은 그대로
/// 둔다. 줄바꿈은 빈칸 하나로, 한자·가나 사이에서는 빈칸 없이 잇는다.
String joinPastedLines(String text) {
  if (!text.contains('\n') && !text.contains('\r')) return text;
  return text
      .replaceAllMapped(_cjkLineBreak, (m) => m[1]!)
      .replaceAll(_lineBreak, ' ');
}

/// 저장할 글로 다듬는다. 줄을 잇고, 보이지 않는 글자를 빼고, 이어진 빈칸
/// (탭·끊기지 않는 빈칸 포함)을 하나로 줄이고, 앞뒤 빈칸을 뗀다.
String tidyPastedText(String text) => joinPastedLines(text)
    .replaceAll(_invisible, '')
    .replaceAll(_spaces, ' ')
    .trim();
