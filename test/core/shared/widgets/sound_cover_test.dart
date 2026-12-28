// 소리로 만든 클립의 까만 표지(아이폰, 12-28).
//
// 음성 만들기·mp3로 만든 클립은 까만 영상이라 표지도 까맣다. 보관함에 까만 네모만
// 줄지어 서서 표지를 못 불러온 것처럼 보였다.
//
// 실행: flutter test test/core/shared/widgets/sound_cover_test.dart
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:parrokit/core/shared/widgets/sound_cover.dart';
import 'package:parrokit/features/collection/library/presentation/widgets/episode_thumbnail.dart';

/// 바탕 위에 네모 하나를 그린 표지. 영상 표지처럼 가로로 길다.
Future<Uint8List> cover(Color back, {Color? box}) async {
  final recorder = ui.PictureRecorder();
  final canvas = Canvas(recorder)
    ..drawRect(const Rect.fromLTWH(0, 0, 320, 180), Paint()..color = back);
  if (box != null) {
    canvas.drawRect(const Rect.fromLTWH(120, 60, 60, 40), Paint()..color = box);
  }
  final image = await recorder.endRecording().toImage(320, 180);
  final data = await image.toByteData(format: ui.ImageByteFormat.png);
  return data!.buffer.asUint8List();
}

void main() {
  testWidgets('온통 까만 것만 소리 표지로 본다', (tester) async {
    await tester.runAsync(() async {
      Future<bool> black(Color back, {Color? box}) async =>
          isBlackCover(await cover(back, box: box));
      expect(await black(Colors.black), isTrue);
      expect(await black(Colors.white), isFalse);
      expect(await black(const Color(0xFF141414)), isFalse,
          reason: '어두운 장면은 영상이다');
      expect(await black(Colors.black, box: const Color(0xFF303030)), isFalse,
          reason: '까만 바탕에 무엇이 있으면 영상이다');
      expect(await black(Colors.transparent), isFalse);
      expect(await isBlackCover(Uint8List.fromList([1, 2, 3])), isFalse,
          reason: '못 푸는 그림은 그대로 둔다');
    });
  });

  Future<void> show(WidgetTester tester, Uint8List bytes) async {
    await tester.pumpWidget(MaterialApp(
        home: Scaffold(
            body: EpisodeThumbnail(
                imageProvider: MemoryImage(bytes), duration: '0:02'))));
    await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 200)));
    await tester.pump();
  }

  testWidgets('보관함 줄은 까만 네모 대신 소리 그림을 그리고, 영상이면 표지를 그린다', (tester) async {
    late Uint8List sound, video;
    await tester.runAsync(() async {
      sound = await cover(Colors.black);
      video = await cover(Colors.teal);
    });
    await show(tester, sound);
    expect(find.byType(SoundCover), findsOneWidget);
    expect(find.byType(Image), findsNothing);
    expect(tester.getSize(find.byType(SoundCover)), const Size(64, 48));
    expect(find.text('0:02'), findsOneWidget);

    // 같은 줄이 다른 클립으로 바뀌었다.
    await show(tester, video);
    expect(find.byType(SoundCover), findsNothing);
    expect(find.byType(Image), findsOneWidget);

    // 한 번 본 표지는 다시 볼 때 까맣게 번쩍이지 않는다.
    await tester.pumpWidget(MaterialApp(
        home: Scaffold(
            body: EpisodeThumbnail(
                imageProvider: MemoryImage(sound), duration: '0:02'))));
    expect(find.byType(SoundCover), findsOneWidget);
  });
}
