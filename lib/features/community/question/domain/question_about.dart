import 'package:flutter/widgets.dart';

/// 질문 쓰기 화면을 열 때 미리 적어 둘 문장이나 단어. 상세의 '물어보기'가 준다.
class QuestionAbout {
  const QuestionAbout({
    required this.text,
    this.translation = '',
    this.pronunciation = '',
    this.more = const [],
    this.question,
  });

  final String text;
  final String translation;
  final String pronunciation;

  /// 뜻 아래에 이어 적을 줄. 단어의 예문.
  final List<String> more;

  /// 제목에 적을 물음. 없으면 뜻이 있는지 보고 정한다.
  final String? question;

  /// 제목에 넣는 문장의 길이. 목록에서 한두 줄에 읽히는 만큼만 넣는다.
  static const int titleTextLength = 60;

  String get title {
    final line = text.trim();
    final short = line.characters.length > titleTextLength
        ? '${line.characters.take(titleTextLength)}…'
        : line;
    final ask =
        question ?? (translation.trim().isEmpty ? '무슨 뜻이에요?' : '왜 이런 뜻이에요?');
    return "'$short' $ask";
  }

  /// 문장·발음·뜻을 적고 줄을 비워 둔다. 이어서 궁금한 것을 적으면 된다.
  String get content => [
        for (final line in [text, pronunciation, translation])
          if (line.trim().isNotEmpty) line.trim(),
        ...more,
        '',
        '',
      ].join('\n');
}
