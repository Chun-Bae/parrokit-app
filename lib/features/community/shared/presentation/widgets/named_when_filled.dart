import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

/// 글을 적은 칸에 이름을 붙인다. 화면 읽기만 듣는다.
///
/// 빈 칸은 안내 글('제목을 적어 주세요')이 읽힌다. 한 글자라도 적으면 안내 글이
/// 사라져, 적은 글만 읽히고 그것이 제목인지 본문인지는 알 수 없었다(손님 눈 목록
/// 31 '므2', 12-26).
Widget namedWhenFilled(
        String name, TextEditingController controller, Widget field) =>
    Semantics(label: controller.text.isEmpty ? null : name, child: field);

/// 제목·투표 항목처럼 줄을 바꿔 적지 않는 칸. 길면 아래로 접혀 다 보이고, 줄바꿈
/// 글자만 뺀다.
///
/// 한 줄로 두었더니 긴 제목은 앞부분이 왼쪽으로 밀려 나가, 올리기 전에 무엇을
/// 적었는지 다시 읽을 수 없었다(손님 눈 목록 42 '머3', 12-27 에뮬레이터).
final List<TextInputFormatter> wrappedLineFormatters = [
  FilteringTextInputFormatter.singleLineFormatter,
];
