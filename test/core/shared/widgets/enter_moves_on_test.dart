// 연결한 자판의 Enter로 다음 칸에 간다(EnterMovesOn).
//
// 아이폰·아이패드에서는 iOS가 Enter를 '다음'·'완료'로 바꿔 글자 차례대로 넘겨준다.
// 우리가 먼저 받으면 아직 안 들어온 글자를 잃는다 - 'aa'를 치고 바로 Enter를 누르면
// 'a'만 남았다(12-29 아이패드 시뮬레이터).
//
// 실행: flutter test test/core/shared/widgets/enter_moves_on_test.dart
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:parrokit/core/shared/widgets/enter_moves_on.dart';

void main() {
  final first = FocusNode();
  final second = FocusNode();

  Future<void> open(WidgetTester tester) async {
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: Column(children: [
          EnterMovesOn(
            child: TextField(
                focusNode: first,
                maxLines: 3,
                textInputAction: TextInputAction.next),
          ),
          EnterMovesOn(
            last: true,
            child: TextField(
                focusNode: second,
                maxLines: 3,
                textInputAction: TextInputAction.done),
          ),
        ]),
      ),
    ));
    first.requestFocus();
    await tester.pump();
    expect(first.hasFocus, isTrue);
  }

  testWidgets('안드로이드에서는 Enter를 받아 다음 칸으로, 마지막 칸에서는 끝낸다', (tester) async {
    await open(tester);
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pump();
    expect(second.hasFocus, isTrue);
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pump();
    expect(second.hasFocus, isFalse);
  }, variant: TargetPlatformVariant.only(TargetPlatform.android));

  testWidgets('iOS에서는 Enter를 가로채지 않고, iOS가 넘겨준 다음·완료를 따른다', (tester) async {
    await open(tester);
    // 가로채지 않아야 iOS가 앞 글자를 다 넣고 나서 '다음'을 보낸다.
    expect(await tester.sendKeyEvent(LogicalKeyboardKey.enter), isFalse);
    await tester.pump();
    expect(first.hasFocus, isTrue);

    await tester.testTextInput.receiveAction(TextInputAction.next);
    await tester.pump();
    expect(second.hasFocus, isTrue);
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pump();
    expect(second.hasFocus, isFalse);
  }, variant: TargetPlatformVariant.only(TargetPlatform.iOS));

  test('감싼 칸에는 늘 다음이나 완료가 있다', () {
    // iOS에서는 이 값이 없으면 Enter가 줄바꿈으로 들어온다.
    final uses = <String>[];
    for (final file in Directory('lib').listSync(recursive: true)) {
      if (file is! File || !file.path.endsWith('.dart')) continue;
      if (file.path.endsWith('enter_moves_on.dart')) continue;
      final source = file.readAsStringSync();
      for (final m in RegExp(r'EnterMovesOn\(').allMatches(source)) {
        var depth = 1;
        var end = m.end;
        while (depth > 0) {
          final c = source[end++];
          if ('([{'.contains(c)) depth++;
          if (')]}'.contains(c)) depth--;
        }
        final body = source.substring(m.start, end);
        final line = source.substring(0, m.start).split('\n').length;
        expect(body, contains('textInputAction:'),
            reason: '${file.path}:$line');
        uses.add('${file.path}:$line');
      }
    }
    expect(uses, isNotEmpty);
  });
}
