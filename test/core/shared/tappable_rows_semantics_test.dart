// 누르는 줄은 화면 읽기에 단추로 알린다(손님 눈 목록 43 '고3', 12-27 아이폰).
//
// 아이폰의 화면 읽기는 `InkWell`만으로는 단추라고 읽지 않는다. 더보기의 '구독'·'패롯
// 충전', 음성 만들기의 목소리 고르기가 그냥 글로 읽혀 누를 수 있는 줄 알 수 없었다.
//
// 실행: flutter test test/core/shared/tappable_rows_semantics_test.dart
import 'dart:ui' show Tristate;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:parrokit/features/content-studio/tts/domain/repositories/tts_generation_repository.dart';
import 'package:parrokit/features/content-studio/tts/presentation/sections/tts_provider_selector.dart';
import 'package:parrokit/features/settings/more/presentation/widgets/nav_tile.dart';

void main() {
  Future<void> pump(WidgetTester tester, Widget child) => tester
      .pumpWidget(MaterialApp(home: Scaffold(body: Center(child: child))));

  testWidgets('더보기의 줄은 단추로 읽고, 누를 수 없는 줄은 글로 읽는다', (tester) async {
    final handle = tester.ensureSemantics();
    await pump(
        tester,
        Column(children: [
          NavTile(
              icon: Icons.star, title: '구독', subtitle: '광고 없이', onTap: () {}),
          const NavTile(icon: Icons.star, title: '버전'),
        ]));
    expect(tester.getSemantics(find.text('구독')),
        containsSemantics(isButton: true, hasTapAction: true));
    expect(tester.getSemantics(find.text('버전')),
        isNot(containsSemantics(isButton: true)));
    handle.dispose();
  });

  testWidgets('음성 만들기의 목소리 고르기는 고른 것까지 읽는다', (tester) async {
    final handle = tester.ensureSemantics();
    await pump(
        tester,
        TtsProviderSelector(
            selectedType: TtsProviderType.google, onTypeChanged: (_) {}));
    final flags = [
      for (var i = 0; i < 3; i++)
        tester
            .getSemantics(find.descendant(
                of: find.byType(GestureDetector).at(i),
                matching: find.byType(Text)))
            .flagsCollection
    ];
    expect(flags.map((f) => f.isButton), everyElement(isTrue));
    expect([for (final f in flags) f.isSelected == Tristate.isTrue],
        [true, false, false]);
    handle.dispose();
  });
}
