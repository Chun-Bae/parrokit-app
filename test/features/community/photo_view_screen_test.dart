// 글에 붙은 사진을 크게 보는 화면(손님 눈 목록 43 '커3').
//
// 글 안에서는 정사각형으로 잘려 세로로 긴 사진의 위아래를 볼 수 없었다.
//
// 실행: flutter test test/features/community/photo_view_screen_test.dart
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:parrokit/core/shared/theme/app_theme.dart';
import 'package:parrokit/features/community/shared/presentation/photo_view_screen.dart';

Future<ImageProvider> _photo(int width, int height) async {
  final recorder = ui.PictureRecorder();
  Canvas(recorder).drawColor(Colors.red, BlendMode.src);
  final image = await recorder.endRecording().toImage(width, height);
  final png = await image.toByteData(format: ui.ImageByteFormat.png);
  return MemoryImage(Uint8List.sublistView(png!));
}

void main() {
  late List<ImageProvider> photos;

  Future<void> open(WidgetTester tester, List<(int, int)> sizes,
      {int index = 0}) async {
    tester.view.physicalSize = const Size(400, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.runAsync(() async {
      photos = [for (final (w, h) in sizes) await _photo(w, h)];
    });
    await tester.pumpWidget(MaterialApp(
      theme: AppTheme.light,
      home: Builder(
        builder: (context) => TextButton(
          onPressed: () => openPhotos(context, photos, index: index),
          child: const Text('열기'),
        ),
      ),
    ));
    await tester.runAsync(() async {
      final context = tester.element(find.text('열기'));
      for (final photo in photos) {
        await precacheImage(ResizeImage(photo, width: 2048), context);
      }
    });
    await tester.tap(find.text('열기'));
    await tester.pumpAndSettle();
  }

  Rect image(WidgetTester tester) => tester.getRect(find.byType(Image).first);

  testWidgets('세로로 긴 사진은 폭에 맞춰 위부터 보이고, 밀면 끝까지 내려간다', (tester) async {
    await open(tester, [(100, 600)]);
    expect(image(tester), const Rect.fromLTWH(0, 0, 400, 2400));

    await tester.drag(find.byType(PhotoViewScreen), const Offset(0, -700));
    await tester.drag(find.byType(PhotoViewScreen), const Offset(0, -700));
    await tester.drag(find.byType(PhotoViewScreen), const Offset(0, -700));
    await tester.pumpAndSettle();
    expect(image(tester).bottom, 800);
  });

  testWidgets('가로 사진은 가운데에 통째로 보인다', (tester) async {
    await open(tester, [(200, 100)]);
    expect(image(tester), const Rect.fromLTWH(0, 300, 400, 200));
    expect(find.textContaining('/'), findsNothing, reason: '한 장이면 차례를 세지 않는다');
  });

  testWidgets('누른 사진부터 열리고 옆으로 밀면 다음 사진, 닫기로 돌아온다', (tester) async {
    await open(tester, [(100, 100), (100, 100), (100, 100)], index: 1);
    expect(find.text('2 / 3'), findsOneWidget);

    await tester.fling(
        find.byType(PhotoViewScreen), const Offset(-300, 0), 1000);
    await tester.pumpAndSettle();
    expect(find.text('3 / 3'), findsOneWidget);

    await tester.tap(find.byTooltip('닫기'));
    await tester.pumpAndSettle();
    expect(find.text('열기'), findsOneWidget);
  });

  testWidgets('두 번 누르면 확대되고, 확대한 동안 밀면 다음 사진으로 안 넘어간다', (tester) async {
    await open(tester, [(100, 100), (100, 100)]);
    Future<void> doubleTap() async {
      await tester.tapAt(const Offset(200, 400));
      await tester.pump(const Duration(milliseconds: 60));
      await tester.tapAt(const Offset(200, 400));
      await tester.pumpAndSettle();
    }

    await doubleTap();
    expect(image(tester).width, 1000);
    await tester.drag(find.byType(PhotoViewScreen), const Offset(-150, 0));
    await tester.pumpAndSettle();
    expect(find.text('1 / 2'), findsOneWidget);
    expect(image(tester).left, lessThan(-300));

    await doubleTap();
    expect(image(tester), const Rect.fromLTWH(0, 200, 400, 400));
  });

  testWidgets('못 여는 사진은 깨진 그림으로 알린다', (tester) async {
    await tester.pumpWidget(MaterialApp(
      home: PhotoViewScreen(photos: [
        MemoryImage(Uint8List.fromList([1, 2]))
      ]),
    ));
    await tester
        .runAsync(() => Future<void>.delayed(const Duration(milliseconds: 50)));
    await tester.pump();
    expect(find.byIcon(Icons.broken_image), findsOneWidget);
  });
}
