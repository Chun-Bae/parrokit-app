// 아이폰에서 글을 치다 빈 곳을 누르면 자판이 내려간다(12-29).
//
// 실행: flutter test test/core/shared/widgets/keyboard_away_test.dart
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:parrokit/core/shared/widgets/keyboard_away.dart';

void main() {
  tearDown(() => debugDefaultTargetPlatformOverride = null);

  void on(TargetPlatform platform, String name,
          Future<void> Function(WidgetTester tester) body) =>
      testWidgets(name, (tester) async {
        debugDefaultTargetPlatformOverride = platform;
        await body(tester);
        debugDefaultTargetPlatformOverride = null;
      });

  Future<void> show(WidgetTester tester, Widget body) =>
      tester.pumpWidget(MaterialApp(
        builder: (_, child) => KeyboardAway(child: child!),
        home: Scaffold(body: body),
      ));

  bool keyboard(WidgetTester tester) => tester.testTextInput.isVisible;

  on(TargetPlatform.iOS, '빈 곳을 누르면 자판이 내려간다', (tester) async {
    await show(
        tester,
        const Column(children: [
          TextField(keyboardType: TextInputType.number),
          Text('설명 글'),
        ]));
    for (final spot in [
      const Offset(400, 500),
      tester.getCenter(find.text('설명 글'))
    ]) {
      await tester.showKeyboard(find.byType(TextField));
      expect(keyboard(tester), isTrue);
      await tester.tapAt(spot);
      await tester.pumpAndSettle();
      expect(keyboard(tester), isFalse);
    }
  });

  on(TargetPlatform.iOS, '단추와 다른 칸은 전처럼 눌리고 자판이 그대로다', (tester) async {
    var taps = 0;
    final second = FocusNode();
    addTearDown(second.dispose);
    await show(
        tester,
        Column(children: [
          const TextField(key: ValueKey('a')),
          TextField(focusNode: second),
          TextButton(onPressed: () => taps++, child: const Text('단추')),
        ]));
    await tester.showKeyboard(find.byKey(const ValueKey('a')));
    await tester.tap(find.text('단추'));
    await tester.pumpAndSettle();
    expect((taps, keyboard(tester)), (1, true));
    await tester.tap(find.byType(TextField).last);
    await tester.pumpAndSettle();
    expect((second.hasFocus, keyboard(tester)), (true, true));
  });

  on(TargetPlatform.iOS, '바닥 창의 빈 곳을 누르면 창은 두고 자판만 내린다', (tester) async {
    await show(tester, const SizedBox());
    showModalBottomSheet<void>(
        context: tester.element(find.byType(SizedBox).first),
        builder: (_) => const SizedBox(
            height: 300, child: Column(children: [TextField(), Text('창')])));
    await tester.pumpAndSettle();
    await tester.showKeyboard(find.byType(TextField));
    await tester.tapAt(const Offset(400, 560));
    await tester.pumpAndSettle();
    expect((keyboard(tester), find.text('창').evaluate().length), (false, 1));
  });

  on(TargetPlatform.iOS, '글을 치지 않을 때는 끌기가 전처럼 바로 시작된다', (tester) async {
    var moved = 0.0;
    await show(
        tester,
        Column(children: [
          const TextField(),
          Expanded(
              child: GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onHorizontalDragUpdate: (d) => moved += d.delta.dx,
                  child: const SizedBox.expand())),
        ]));
    final finger = await tester.startGesture(const Offset(400, 400));
    await finger.moveBy(const Offset(4, 0));
    await finger.up();
    expect(moved, 4);
  });

  on(TargetPlatform.android, '안드로이드는 그대로다', (tester) async {
    await show(tester, const Column(children: [TextField()]));
    await tester.showKeyboard(find.byType(TextField));
    await tester.tapAt(const Offset(400, 500));
    await tester.pumpAndSettle();
    expect(keyboard(tester), isTrue);
  });
}
