// 전체 화면에서 안드로이드 뒤로(안드로이드 점검 44번·79번, 12-21).
//
// 전에는 뒤로가 전체 화면이 아니라 플레이어까지 닫아 보관함으로 나갔다. 이제
// 전체 화면이면 전체 화면만 닫고, 아니면 평소대로 화면을 닫는다.
//
// 실행: flutter test test/features/player/fullscreen_back_guard_test.dart
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:parrokit/features/collection/clip/player/presentation/widgets/fullscreen_back_guard.dart';

void main() {
  late ValueNotifier<bool> fullscreen;
  late int exits;

  setUp(() {
    fullscreen = ValueNotifier(false);
    exits = 0;
  });

  /// 목록 → 플레이어로 들어간 상태를 만든다.
  Future<void> openPlayer(WidgetTester tester) async {
    await tester.pumpWidget(MaterialApp(
      home: Builder(
        builder: (context) => TextButton(
          onPressed: () => Navigator.of(context).push(MaterialPageRoute<void>(
            builder: (_) => ValueListenableBuilder<bool>(
              valueListenable: fullscreen,
              builder: (_, isFull, __) => FullscreenBackGuard(
                fullscreen: isFull,
                onExitFullscreen: () {
                  exits++;
                  fullscreen.value = false;
                },
                child: const Scaffold(body: Text('플레이어')),
              ),
            ),
          )),
          child: const Text('목록'),
        ),
      ),
    ));
    await tester.tap(find.text('목록'));
    await tester.pumpAndSettle();
    expect(find.text('플레이어'), findsOneWidget);
  }

  /// 안드로이드 뒤로.
  Future<void> back(WidgetTester tester) async {
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
  }

  testWidgets('전체 화면이면 뒤로는 전체 화면만 닫고 플레이어에 남는다', (tester) async {
    await openPlayer(tester);
    fullscreen.value = true;
    await tester.pump();

    await back(tester);
    expect(exits, 1);
    expect(fullscreen.value, isFalse);
    expect(find.text('플레이어'), findsOneWidget, reason: '플레이어까지 닫히면 안 된다');
  });

  testWidgets('전체 화면이 아니면 뒤로는 플레이어를 닫는다', (tester) async {
    await openPlayer(tester);

    await back(tester);
    expect(exits, 0);
    expect(find.text('플레이어'), findsNothing);
    expect(find.text('목록'), findsOneWidget);
  });
}
