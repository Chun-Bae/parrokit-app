// 서버에만 있는 클립을 여는 동안의 화면(12-29).
//
// 전에는 이름도 없는 화면에 도는 표시만 있어, 몇십 초가 걸려도 받는 중인지 멈춘
// 것인지 알 수 없었다.
//
// 실행: flutter test test/features/collection/clip_opening_test.dart
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:parrokit/core/domain/collection_clip/data/utils/clip_downloads.dart';
import 'package:parrokit/features/collection/clip/clip_opening.dart';

void main() {
  tearDown(() => clipDownloads.value = const {});

  testWidgets('받는 중이면 얼마나 받았는지, 아니면 도는 표시를 보인다', (tester) async {
    await tester.pumpWidget(
        const MaterialApp(home: Scaffold(body: ClipOpening(clipId: 1))));
    expect(find.byType(CircularProgressIndicator), findsOneWidget);
    expect(find.byType(Text), findsNothing);

    // 다른 클립을 받는 것은 상관없다.
    reportClipDownload(2, '다른 클립', 0.9);
    await tester.pump();
    expect(find.byType(CircularProgressIndicator), findsOneWidget);

    reportClipDownload(1, '내 클립');
    await tester.pump();
    expect(find.text('영상을 받는 중'), findsOneWidget);
    expect(find.byType(CircularProgressIndicator), findsNothing);

    reportClipDownload(1, '내 클립', 0.38);
    await tester.pump();
    expect(find.text('영상을 받는 중 · 38%'), findsOneWidget);
    expect(
        tester
            .widget<LinearProgressIndicator>(
                find.byType(LinearProgressIndicator))
            .value,
        0.38);

    endClipDownload(1);
    await tester.pump();
    expect(find.byType(CircularProgressIndicator), findsOneWidget);
  });

  test('화면의 숫자가 바뀔 때만 알린다', () {
    var told = 0;
    void count() => told++;
    clipDownloads.addListener(count);
    addTearDown(() => clipDownloads.removeListener(count));
    for (var i = 0; i <= 1000; i++) {
      reportClipDownload(1, '내 클립', i / 1000);
    }
    expect(told, 101);
  });
}
