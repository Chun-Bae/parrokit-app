// 클립 플레이어의 동그란 단추(정리 잡 반복 438).
//
// 재생·앞뒤 구간 같은 조작이 이 단추를 쓴다. 강조(재생)·밝은/어두운 바탕·
// 직접 준 색을 가르고, 안내 글이 있으면 길게 눌렀을 때 읽힌다. 테스트 파일이
// 없었다.
//
// 실행: flutter test test/features/collection/player/circle_icon_button_test.dart
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:parrokit/features/collection/clip/player/presentation/widgets/circle_icon_button.dart';

void main() {
  late int taps;
  setUp(() => taps = 0);

  final scheme = ColorScheme.fromSeed(seedColor: Colors.blue);

  Future<void> pump(WidgetTester tester, CircleIconButton button) =>
      tester.pumpWidget(MaterialApp(
        theme: ThemeData(colorScheme: scheme),
        home: Scaffold(body: Center(child: button)),
      ));

  BoxDecoration circle(WidgetTester tester) => tester
      .widget<Container>(find.descendant(
          of: find.byType(InkWell), matching: find.byType(Container)))
      .decoration! as BoxDecoration;

  Icon icon(WidgetTester tester) => tester.widget<Icon>(find.byType(Icon));

  testWidgets('누르면 알리고, 정한 크기의 동그라미다', (tester) async {
    await pump(
        tester,
        CircleIconButton(
            icon: Icons.skip_next_rounded, onTap: () => taps++, size: 50));
    await tester.tap(find.byType(CircleIconButton));
    expect(taps, 1);
    expect(tester.getSize(find.byType(InkWell)), const Size(50, 50));
    expect(circle(tester).shape, BoxShape.circle);
  });

  testWidgets('안내 글이 있을 때만 툴팁으로 감싼다', (tester) async {
    await pump(tester,
        CircleIconButton(icon: Icons.replay, onTap: () {}, tooltip: '다시'));
    expect(find.byTooltip('다시'), findsOneWidget);

    await pump(tester, CircleIconButton(icon: Icons.replay, onTap: () {}));
    expect(find.byType(Tooltip), findsNothing);
  });

  testWidgets('강조하면 흰 바탕에 주 색, 아이콘을 키운다', (tester) async {
    await pump(
        tester,
        CircleIconButton(
            icon: Icons.play_arrow_rounded, onTap: () {}, emphasized: true));
    expect(circle(tester).color, Colors.white);
    expect(icon(tester).color, scheme.primary);
    expect(icon(tester).size, 26);
  });

  testWidgets('밝은 바탕과 어두운 바탕(영상 위)을 가른다', (tester) async {
    await pump(tester, CircleIconButton(icon: Icons.replay, onTap: () {}));
    expect(circle(tester).color, scheme.surface.withValues(alpha: 0.9));
    expect(icon(tester).color, scheme.onSurface);
    expect(icon(tester).size, 22);

    await pump(tester,
        CircleIconButton(icon: Icons.replay, onTap: () {}, isLight: false));
    expect(circle(tester).color, Colors.white12);
    expect(icon(tester).color, Colors.white);
  });

  testWidgets('직접 준 색이 먼저다', (tester) async {
    await pump(
        tester,
        CircleIconButton(
            icon: Icons.replay,
            onTap: () {},
            emphasized: true,
            bg: Colors.red,
            fg: Colors.green));
    expect(circle(tester).color, Colors.red);
    expect(icon(tester).color, Colors.green);
  });

  testWidgets('화면 읽기가 단추로 읽는다', (tester) async {
    final handle = tester.ensureSemantics();
    await pump(
        tester,
        CircleIconButton(
            icon: Icons.play_arrow_rounded, onTap: () {}, tooltip: '재생'));
    final node = tester.getSemantics(find.byType(CircleIconButton));
    expect(node.tooltip, '재생');
    expect(node.flagsCollection.isButton, isTrue);
    handle.dispose();
  });
}
