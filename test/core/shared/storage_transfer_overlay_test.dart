// 클립을 기기·서버·Drive 사이로 옮기는 동안 화면 전체를 덮는 창(정리 잡 반복 403).
//
// 옮기는 상태 자체는 clip_provider_transfer_test가 본다. 이 창은 그 값을
// **그리기만** 하는데 화면 테스트가 없었다. 창은 아래 조작을 다 막으므로,
// 오류 때 '확인'이 닫지 못하면 사용자는 앱을 끌 때까지 갇힌다.
//
// 실행: flutter test test/core/shared/storage_transfer_overlay_test.dart
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:parrokit/core/shared/widgets/storage_transfer_overlay.dart';
import 'package:parrokit/core/state/provider/clip_provider.dart';
import 'package:provider/provider.dart';

class _Clips extends ChangeNotifier implements ClipProvider {
  @override
  bool shouldShowStorageTransferOverlay = true;
  @override
  bool isStorageTransferRunning = true;
  @override
  bool storageTransferSucceeded = false;
  @override
  int storageTransferProgress = 0;
  @override
  int storageTransferTotal = 0;
  @override
  String storageTransferTitle = '서버에 백업하는 중';
  @override
  String storageTransferMessage = '잠시만 기다려 주세요.';
  @override
  String? storageTransferError;

  int dismissed = 0;

  @override
  void dismissStorageTransferError() {
    dismissed++;
    storageTransferError = null;
    shouldShowStorageTransferOverlay = false;
    notifyListeners();
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  late _Clips clips;
  late int behindTaps;

  setUp(() {
    clips = _Clips();
    behindTaps = 0;
  });

  Future<void> pump(WidgetTester tester) async {
    await tester.pumpWidget(ChangeNotifierProvider<ClipProvider>.value(
      value: clips,
      child: MaterialApp(
        home: Scaffold(
          body: Stack(children: [
            Center(
              child: TextButton(
                onPressed: () => behindTaps++,
                child: const Text('아래 단추'),
              ),
            ),
            const StorageTransferOverlay(),
          ]),
        ),
      ),
    ));
  }

  LinearProgressIndicator bar(WidgetTester tester) =>
      tester.widget(find.byType(LinearProgressIndicator));

  testWidgets('보일 때가 아니면 아무것도 덮지 않는다', (tester) async {
    clips.shouldShowStorageTransferOverlay = false;
    await pump(tester);

    expect(find.text('서버에 백업하는 중'), findsNothing);
    await tester.tap(find.text('아래 단추'));
    expect(behindTaps, 1);
  });

  testWidgets('옮기는 동안 아래 조작을 막는다', (tester) async {
    await pump(tester);

    await tester.tap(find.text('아래 단추'), warnIfMissed: false);
    expect(behindTaps, 0);
  });

  testWidgets('몇 개 중 몇 개인지 알면 막대와 퍼센트를 보인다', (tester) async {
    clips
      ..storageTransferProgress = 1
      ..storageTransferTotal = 4;
    await pump(tester);

    expect(find.text('서버에 백업하는 중'), findsOneWidget);
    expect(find.text('잠시만 기다려 주세요.'), findsOneWidget);
    expect(bar(tester).value, 0.25);
    expect(find.text('25%'), findsOneWidget);
    expect(
        tester
            .widget<CircularProgressIndicator>(
                find.byType(CircularProgressIndicator))
            .value,
        0.25);
  });

  testWidgets('넘친 값은 100%에서 멈춘다', (tester) async {
    clips
      ..storageTransferProgress = 5
      ..storageTransferTotal = 4;
    await pump(tester);

    expect(bar(tester).value, 1.0);
    expect(find.text('100%'), findsOneWidget);
  });

  testWidgets('전체 수를 모르면 도는 표시만, 퍼센트는 없다', (tester) async {
    await pump(tester);

    expect(
        tester
            .widget<CircularProgressIndicator>(
                find.byType(CircularProgressIndicator))
            .value,
        isNull);
    expect(find.byType(LinearProgressIndicator), findsNothing);
    expect(find.textContaining('%'), findsNothing);
  });

  testWidgets('다 옮기면 확인 표시로 바뀌고 막대는 없다', (tester) async {
    clips
      ..isStorageTransferRunning = false
      ..storageTransferSucceeded = true
      ..storageTransferProgress = 4
      ..storageTransferTotal = 4
      ..storageTransferTitle = '지우는 중'
      ..storageTransferMessage = '지웠어요';
    await pump(tester);

    expect(find.byIcon(Icons.check_circle_rounded), findsOneWidget);
    expect(find.text('지웠어요'), findsOneWidget);
    // 확인 표시 아래에 '지우는 중'이 남아 있으면 끝난 건지 알 수 없다(12-29).
    expect(find.text('지우는 중'), findsNothing);
    expect(find.byType(LinearProgressIndicator), findsNothing);
    expect(find.byType(CircularProgressIndicator), findsNothing);
  });

  testWidgets('문제가 생기면 그 까닭과 확인을 보이고, 확인은 창을 닫는다', (tester) async {
    clips
      ..isStorageTransferRunning = false
      ..storageTransferProgress = 2
      ..storageTransferTotal = 4
      ..storageTransferError = '서버에 저장하지 못했어요.';
    await pump(tester);

    expect(find.byIcon(Icons.error_outline_rounded), findsOneWidget);
    expect(find.text('문제가 생겼어요'), findsOneWidget);
    expect(find.text('서버에 저장하지 못했어요.'), findsOneWidget);
    // 오류일 때는 옮기던 제목·말·막대를 보이지 않는다.
    expect(find.text('서버에 백업하는 중'), findsNothing);
    expect(find.text('잠시만 기다려 주세요.'), findsNothing);
    expect(find.byType(LinearProgressIndicator), findsNothing);

    await tester.tap(find.widgetWithText(FilledButton, '확인'));
    await tester.pump();

    expect(clips.dismissed, 1);
    expect(find.text('문제가 생겼어요'), findsNothing);
    await tester.tap(find.text('아래 단추'));
    expect(behindTaps, 1);
  });

  testWidgets('옮기는 중에는 확인 단추가 없다', (tester) async {
    await pump(tester);
    expect(find.widgetWithText(FilledButton, '확인'), findsNothing);
  });
}
