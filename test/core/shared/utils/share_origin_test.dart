// 공유 창이 뜰 자리(12-29).
//
// 아이패드의 share_plus는 자리가 비었거나 화면 밖으로 나가면 창을 띄우지 않고
// 실패한다. 문장 파일·문장과 단어 파일·자막 영상을 보낼 때 자리를 안 넘겨서
// 아이패드에서는 늘 실패했다.
//
// 실행: flutter test test/core/shared/utils/share_origin_test.dart
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:parrokit/core/shared/utils/study_share.dart';

void main() {
  const screen = Size(1024, 1366);

  Future<Rect> originOf(WidgetTester tester, Rect where) async {
    tester.view.physicalSize = screen;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final key = GlobalKey();
    await tester.pumpWidget(MaterialApp(
      home: Stack(clipBehavior: Clip.none, children: [
        Positioned.fromRect(rect: where, child: SizedBox(key: key)),
      ]),
    ));
    return shareOriginOf(key.currentContext!);
  }

  testWidgets('단추면 그 자리', (tester) async {
    const button = Rect.fromLTWH(100, 200, 120, 48);
    expect(await originOf(tester, button), button);
  });

  testWidgets('화면 밖으로 나간 쪽은 자른다', (tester) async {
    expect(await originOf(tester, const Rect.fromLTWH(900, 1300, 300, 200)),
        const Rect.fromLTRB(900, 1300, 1024, 1366));
  });

  testWidgets('화면만 하거나, 안 보이거나, 크기가 없으면 한가운데', (tester) async {
    for (final where in [
      Offset.zero & screen,
      const Rect.fromLTWH(0, 2000, 300, 100),
      const Rect.fromLTWH(10, 10, 0, 0),
    ]) {
      final origin = await originOf(tester, where);
      expect(origin.center, screen.center(Offset.zero), reason: '$where');
      expect(origin.isEmpty, isFalse, reason: '$where');
    }
  });

  test('공유 창을 여는 곳은 모두 자리를 넘긴다', () {
    for (final file in Directory('lib')
        .listSync(recursive: true)
        .whereType<File>()
        .where((f) => f.path.endsWith('.dart'))) {
      final code = file.readAsStringSync();
      final calls = 'ShareParams('.allMatches(code).length;
      if (calls == 0) continue;
      expect('sharePositionOrigin: shareOriginOf(context)'.allMatches(code),
          hasLength(calls),
          reason: file.path);
    }
  });
}
