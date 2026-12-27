import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:parrokit/core/content/text_language.dart';
import 'package:parrokit/core/content/word_split.dart';

/// 문장을 순서 맞추기에 쓸 조각으로 나눈다(손님 눈 목록 45 '호3', 12-27). 이으면
/// 문장 그대로고, 문장부호는 앞말에 붙는다. 많으면 이웃끼리 묶어 [most]개로 줄인다.
///
/// 기기가 일본어·중국어를 나누지 못하면 한 조각이다 - 맞출 것이 없다.
Future<List<String>> sentencePieces(
  String text, {
  required String language,
  int most = 8,
}) async {
  if (!needsWordSplit(text)) return spacedPieces(text, most: most);
  final japanese = countLetters(text).kana > 0 || language == '일본어';
  try {
    final parts = await wordSplitChannel.invokeListMethod<String>(
        'split', {'text': text, 'language': japanese ? 'ja' : 'zh'});
    if (parts != null && parts.isNotEmpty) {
      return groupPieces(
          sliceAtWords(parts, text: text.trim(), japanese: japanese),
          most: most);
    }
  } on PlatformException catch (e) {
    debugPrint('[sentencePieces] ${e.code}');
  } on MissingPluginException {/* 테스트나 나누지 못하는 기기. */}
  return [text.trim()];
}

final _word = RegExp(r'[\p{L}\p{N}]', unicode: true);
final _opening = RegExp(r'^[\p{Ps}\p{Pi}¿¡]+$', unicode: true);

/// 띄어 쓰는 글의 조각. 기기에 묻지 않아 바로 나온다.
List<String> spacedPieces(String text, {int most = 8}) =>
    groupPieces(_attachMarks(text.trim().split(RegExp(r'\s+'))),
        most: most, between: ' ');

/// 글자가 없는 조각은 앞말에, 여는 괄호·따옴표는 뒷말에 붙인다.
List<String> _attachMarks(List<String> parts) {
  final out = <String>[];
  var before = '';
  for (final part in parts) {
    if (_word.hasMatch(part)) {
      out.add('$before$part');
      before = '';
    } else if (out.isEmpty || _opening.hasMatch(part)) {
      before += '$part ';
    } else {
      out.last += ' $part';
    }
  }
  before = before.trimRight();
  if (before.isNotEmpty) {
    out.isEmpty ? out.add(before) : out.last += ' $before';
  }
  return out;
}

/// 이웃한 조각을 고르게 묶어 [most]개까지 줄인다. 긴 문장의 낱말 서른 개를 하나씩
/// 누르게 하지 않는다.
List<String> groupPieces(List<String> parts,
    {required int most, String between = ''}) {
  if (parts.length <= most) return parts;
  return [
    for (var i = 0; i < most; i++)
      parts
          .sublist(i * parts.length ~/ most, (i + 1) * parts.length ~/ most)
          .join(between)
  ];
}
