// 받아 둔 영상 화면의 당겨서 다시 읽기·썸네일·모르는 저장 자리(정리 잡 반복 531).
//
// 목록·지우기는 `storage_cache_management_screen_test`가 본다. 남은 것:
// - 못 읽었을 때 '다시 불러오기' 단추를 누르거나 당기면 정말 다시 읽어 목록을
//   보인다. 전에는 "아래로 당겨 다시 해 주세요"라고 손짓을 글로 시켰다(12-28)
// - 썸네일이 있으면 그 그림, 없으면 재생 그림
// - 서버·Drive가 아닌 자리는 '원격'으로 적는다
//
// 실행: flutter test test/features/settings/storage_cache_refresh_test.dart
import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:parrokit/core/shared/theme/app_theme.dart';
import 'package:parrokit/core/state/provider/clip_provider.dart';
import 'package:parrokit/data/local/app_database.dart';
import 'package:parrokit/data/models/clip_item.dart';
import 'package:parrokit/features/settings/more/presentation/storage_cache_management_screen.dart';
import 'package:provider/provider.dart';

ClipItem _item(int id, String title,
        {String storageMode = 'server', int bytes = 2 * 1024 * 1024}) =>
    ClipItem(
      clip: Clip(
        id: id,
        title: title,
        filePath: 'cache/$id.mp4',
        ownerScope: 'app_account',
        storageMode: storageMode,
        storageBytes: bytes,
        durationMs: 1000,
      ),
      tags: const [],
      segments: const [],
    );

class _Clips extends ChangeNotifier implements ClipProvider {
  List<ClipItem> items = [];
  final calls = <String>[];
  bool clearSucceeds = true;
  bool loadFails = false;

  /// 지우기가 끝나는 때를 테스트가 정하고 싶을 때.
  Completer<bool>? hold;

  @override
  int cachedRemoteStorageUsedBytes = 5 * 1024 * 1024;

  @override
  Future<List<ClipItem>> fetchCachedRemoteClipItems() async {
    calls.add('fetch');
    if (loadFails) throw StateError('DB를 못 읽었다');
    return [...items];
  }

  /// 서버에만 있고 아직 안 받은 것.
  List<ClipItem> notKept = [];

  @override
  ({int done, int total})? keepProgress;

  @override
  bool isKeepStopping = false;

  @override
  Future<List<ClipItem>> fetchServerOnlyClips() async => notKept;

  @override
  Future<void> keepOnDevice(Iterable<int> clipIds) async {
    calls.add('keep ${clipIds.join(',')}');
    keepProgress = (done: 0, total: clipIds.length);
    notifyListeners();
  }

  @override
  void stopKeeping() {
    calls.add('stop');
    isKeepStopping = true;
    notifyListeners();
  }

  void finishKeeping() {
    items = [...items, ...notKept];
    notKept = [];
    keepProgress = null;
    isKeepStopping = false;
    notifyListeners();
  }

  @override
  Future<void> refreshStorageUsage() async => calls.add('usage');

  @override
  Future<bool> clearRemoteClipCache(int clipId) async {
    calls.add('clear $clipId');
    final ok = await (hold?.future ?? Future.value(clearSucceeds));
    if (ok) {
      items = [
        for (final it in items)
          if (it.clip.id != clipId) it,
      ];
    }
    return ok;
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  late _Clips clips;

  setUp(() => clips = _Clips());

  Future<void> open(WidgetTester tester) async {
    tester.view.physicalSize = const Size(800, 1600);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(ChangeNotifierProvider<ClipProvider>.value(
      value: clips,
      child: MaterialApp(
          theme: AppTheme.light, home: const StorageCacheManagementScreen()),
    ));
    await tester.pumpAndSettle();
  }

  Future<void> pull(WidgetTester tester) async {
    await tester.fling(find.byType(ListView), const Offset(0, 400), 1000);
    await tester.pumpAndSettle();
  }

  testWidgets('못 읽었으면 당겨서 다시 읽고, 그러면 목록이 나온다', (tester) async {
    clips.loadFails = true;
    await open(tester);
    expect(find.text('목록을 불러오지 못했어요.'), findsOneWidget);
    expect(find.textContaining('당겨'), findsNothing);

    clips
      ..loadFails = false
      ..items = [_item(1, '여행 영상')];
    await pull(tester);
    expect(clips.calls.where((c) => c == 'fetch'), hasLength(2));
    expect(find.text('여행 영상'), findsOneWidget);
    expect(find.text('목록을 불러오지 못했어요.'), findsNothing);
  });

  testWidgets('못 읽었으면 단추로 다시 읽고, 그러면 목록이 나온다', (tester) async {
    clips.loadFails = true;
    await open(tester);

    clips
      ..loadFails = false
      ..items = [_item(1, '여행 영상')];
    await tester.tap(find.byKey(const ValueKey('cached-retry')));
    await tester.pumpAndSettle();
    expect(clips.calls.where((c) => c == 'fetch'), hasLength(2));
    expect(find.text('여행 영상'), findsOneWidget);
    expect(find.text('목록을 불러오지 못했어요.'), findsNothing);
    expect(find.byKey(const ValueKey('cached-retry')), findsNothing);
  });

  testWidgets('다시 읽어도 못 읽으면 단추가 그대로 있다', (tester) async {
    clips.loadFails = true;
    await open(tester);
    await tester.tap(find.byKey(const ValueKey('cached-retry')));
    await tester.pumpAndSettle();
    expect(clips.calls.where((c) => c == 'fetch'), hasLength(2));
    expect(find.text('목록을 불러오지 못했어요.'), findsOneWidget);
    expect(find.byKey(const ValueKey('cached-retry')), findsOneWidget);
  });

  testWidgets('목록이 있어도 당기면 다시 읽는다', (tester) async {
    clips.items = [_item(1, '여행 영상')];
    await open(tester);
    clips.items = [_item(1, '여행 영상'), _item(2, '새 영상')];
    await pull(tester);
    expect(find.text('새 영상'), findsOneWidget);
  });

  testWidgets('썸네일이 있으면 그 그림, 없으면 재생 그림', (tester) async {
    // 가로세로 1점짜리 PNG.
    final png = base64Decode(
        'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mNkYPhfDwAChwGA60e6kgAAAABJRU5ErkJggg==');
    final withThumb = _item(1, '그림 있음');
    clips.items = [
      ClipItem(
          clip: withThumb.clip,
          tags: const [],
          segments: const [],
          thumbnail: png),
      _item(2, '그림 없음'),
    ];
    await open(tester);
    final image = tester.widget<Image>(find.byType(Image));
    expect((image.image as MemoryImage).bytes, png);
    expect(find.byIcon(Icons.play_circle_outline_rounded), findsOneWidget);
  });

  testWidgets('서버·Drive가 아닌 자리는 원격으로 적는다', (tester) async {
    clips.items = [_item(1, '다른 자리', storageMode: 'somewhere')];
    await open(tester);
    expect(find.text('원격'), findsOneWidget);
  });
}
