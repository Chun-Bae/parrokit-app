import 'package:flutter/services.dart';
import 'package:parrokit/core/content/pasted_text.dart';

/// 입력칸에 들어온 줄바꿈을 그 자리에서 잇는다(손님 눈 목록 3 '러', 12-24).
///
/// 문장 칸은 긴 글이 여러 줄로 보이게 여러 줄 칸으로 두었다. 그래서 웹에서
/// 복사한 글의 줄바꿈이나 자판의 Enter가 그대로 들어가 문장이 두 줄로 끊겨
/// 저장됐다. 줄바꿈이 없으면 아무것도 건드리지 않는다.
class PastedLineJoiner extends TextInputFormatter {
  const PastedLineJoiner({this.join = joinPastedLines});

  /// 줄을 잇는 법. 뜻 칸은 쉼표로 잇는다([joinPastedMeanings]).
  final String Function(String text) join;

  @override
  TextEditingValue formatEditUpdate(
    TextEditingValue oldValue,
    TextEditingValue newValue,
  ) {
    final text = newValue.text;
    if (!text.contains('\n') && !text.contains('\r')) return newValue;
    final joined = join(text);
    // 커서는 그 앞 글이 줄어든 만큼 당긴다.
    final end = newValue.selection.end;
    final cursor = end < 0 || end > text.length
        ? joined.length
        : join(text.substring(0, end)).length;
    return TextEditingValue(
      text: joined,
      selection: TextSelection.collapsed(
          offset: cursor > joined.length ? joined.length : cursor),
    );
  }
}
