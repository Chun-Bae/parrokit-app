// 보관함의 표지는 화면에 보이는 줄만 읽는다(손님 눈 목록 31 '드2', 12-26).
//
// 전에는 보관함을 열 때 모든 클립의 표지를 한꺼번에 읽었다. 삼백 개면 69MB였고,
// 서버에 둔 클립이면 다 내려받을 때까지 목록이 안 떴다.
//
// 실행: flutter test test/features/collection/lazy_clip_thumbnail_test.dart
import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:parrokit/core/shared/theme/app_theme.dart';
import 'package:parrokit/core/state/provider/clip_provider.dart';
import 'package:parrokit/data/local/app_database.dart';
import 'package:parrokit/features/collection/library/presentation/widgets/episode_thumbnail.dart';
import 'package:parrokit/features/collection/library/presentation/widgets/lazy_clip_thumbnail.dart';
import 'package:provider/provider.dart';

final _png = base64Decode(
    'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mNkYPhfDwAChwGA60e6kgAAAABJRU5ErkJggg==');

class _Clips extends ChangeNotifier implements ClipProvider {
  final asked = <int>[];

  /// 있으면 부를 때까지 답하지 않는다.
  List<Completer<Uint8List?>>? held;
  Uint8List? answer = _png;

  @override
  Future<Uint8List?> loadThumbnail(int clipId) {
    asked.add(clipId);
    final held = this.held;
    if (held == null) return Future.value(answer);
    final wait = Completer<Uint8List?>();
    held.add(wait);
    return wait.future;
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

Clip _clip(int id, {String? video}) => Clip(
      id: id,
      title: 'c$id',
      filePath: video ?? 'media/$id.mp4',
      durationMs: 1000,
      storageMode: 'local',
      ownerScope: 'device',
      storageBytes: 0,
    );

void main() {
  late _Clips clips;
  final scroll = ScrollController();

  setUp(() {
    clips = _Clips();
    clipCovers.clear();
  });

  Future<void> pump(WidgetTester tester, List<Clip> rows) async {
    await tester.pumpWidget(ChangeNotifierProvider<ClipProvider>.value(
      value: clips,
      child: MaterialApp(
        theme: AppTheme.light,
        home: Scaffold(
          body: ListView.builder(
            controller: scroll,
            itemExtent: 100,
            itemCount: rows.length,
            itemBuilder: (_, i) =>
                LazyClipThumbnail(clip: rows[i], duration: '0:01'),
          ),
        ),
      ),
    ));
    await tester.pumpAndSettle();
  }

  int withPicture(WidgetTester tester) => tester
      .widgetList<EpisodeThumbnail>(find.byType(EpisodeThumbnail))
      .where((t) => t.imageProvider != null)
      .length;

  testWidgets('클립이 삼백 개여도 보이는 줄만 읽고, 되돌아오면 다시 읽지 않는다', (tester) async {
    await pump(tester, [for (var i = 1; i <= 300; i++) _clip(i)]);
    expect(clips.asked.length, lessThan(15));
    expect(withPicture(tester), greaterThan(4));

    final first = clips.asked.length;
    scroll.jumpTo(1000);
    await tester.pumpAndSettle();
    expect(clips.asked.length, greaterThan(first));
    final after = clips.asked.length;
    scroll.jumpTo(0);
    await tester.pumpAndSettle();
    expect(clips.asked.length, after);
    expect(withPicture(tester), greaterThan(4));
  });

  testWidgets('한꺼번에 셋까지만 읽고, 지나간 줄은 건너뛴다', (tester) async {
    clips.held = [];
    await pump(tester, [for (var i = 1; i <= 300; i++) _clip(i)]);
    expect(clips.asked, [1, 2, 3]);

    scroll.jumpTo(20000);
    await tester.pumpAndSettle();
    expect(clips.asked, [1, 2, 3], reason: '앞의 셋이 끝나야 다음');
    for (final wait in [...clips.held!]) {
      wait.complete(_png);
    }
    await tester.pumpAndSettle();
    expect(clips.asked.skip(3), everyElement(greaterThan(150)),
        reason: '지나간 4~8번은 읽지 않는다');

    // 남은 것을 끝내 두어야 다음 테스트의 차례가 막히지 않는다.
    while (clips.held!.any((w) => !w.isCompleted)) {
      for (final wait in [...clips.held!]) {
        if (!wait.isCompleted) wait.complete(_png);
      }
      await tester.pumpAndSettle();
    }
    expect(withPicture(tester), greaterThan(4));
  });

  testWidgets('영상을 바꾸면 새 표지를 읽는다', (tester) async {
    await pump(tester, [_clip(1)]);
    await pump(tester, [_clip(1)]);
    expect(clips.asked, [1]);
    await pump(tester, [_clip(1, video: 'media/new.mp4')]);
    expect(clips.asked, [1, 1]);
  });

  testWidgets('표지가 없는 클립은 재생 그림만 보인다', (tester) async {
    clips.answer = null;
    await pump(tester, [_clip(1)]);
    expect(withPicture(tester), 0);
    expect(tester.takeException(), isNull);
  });
}
