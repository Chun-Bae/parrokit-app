// 받아 둔 영상 화면: 목록, 기기에서 지우기(정리 잡 반복 344).
//
// `storage_cache_management_screen.dart`는 178줄 중 1줄만 돌았다(글만 보는
// 테스트뿐이었다). 이 화면은 기기에 받아 둔 파일을 **지운다.** 깨지면 조용하다 -
// 취소했는데 지워지거나, 못 지웠는데 '지웠어요'라고 하거나, 지운 줄이 목록에
// 그대로 남는다.
//
// 실행: flutter test test/features/settings/storage_cache_management_screen_test.dart
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:parrokit/core/app/router/app_routes.dart';
import 'package:parrokit/core/shared/theme/app_theme.dart';
import 'package:parrokit/core/shared/utils/action_failed_text.dart';
import 'package:parrokit/core/shared/utils/format_bytes.dart';
import 'package:parrokit/core/shared/utils/show_toast.dart';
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

  /// 목록 읽기가 끝나는 때를 테스트가 정하고 싶을 때.
  Completer<void>? loadGate;

  @override
  Future<List<ClipItem>> fetchCachedRemoteClipItems() async {
    calls.add('fetch');
    await loadGate?.future;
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

  Future<void> open(WidgetTester tester, {bool settle = true}) async {
    tester.view.physicalSize = const Size(800, 1600);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final router = GoRouter(
      initialLocation: '/cache',
      routes: [
        GoRoute(
          path: '/cache',
          builder: (_, __) => const StorageCacheManagementScreen(),
        ),
        GoRoute(
          path: AppRoutes.collectionPath,
          builder: (_, __) => const Scaffold(body: Text('보관함 화면')),
        ),
      ],
    );
    addTearDown(router.dispose);
    await tester.pumpWidget(ChangeNotifierProvider<ClipProvider>.value(
      value: clips,
      child: MaterialApp.router(
        theme: AppTheme.light,
        scaffoldMessengerKey: scaffoldMessengerKey,
        routerConfig: router,
      ),
    ));
    if (settle) {
      await tester.pumpAndSettle();
    } else {
      await tester.pump();
    }
  }

  /// 목록에서 [index]번째 줄의 '기기에서 지우기' 단추(위에서부터 0).
  Finder clearButton(int index) =>
      find.widgetWithText(OutlinedButton, '기기에서 지우기').at(index);

  group('목록', () {
    testWidgets('받아 둔 것의 제목·크기·원본 자리와, 개수·용량을 보여 준다', (tester) async {
      clips.items = [
        _item(1, '여행 영상'),
        _item(2, '드라이브 영상', storageMode: 'gdrive', bytes: 3 * 1024 * 1024),
      ];
      await open(tester);

      expect(find.text('여행 영상'), findsOneWidget);
      expect(find.text('드라이브 영상'), findsOneWidget);
      expect(find.text('서버'), findsOneWidget);
      expect(find.text('Google Drive'), findsOneWidget);
      expect(find.text(formatBytes(2 * 1024 * 1024)), findsOneWidget);
      expect(find.text(formatBytes(3 * 1024 * 1024)), findsOneWidget);
      // 더보기와 같은 값(받아 둔 파일의 크기)을 쓴다(5차 363). 개수와 용량은 한
      // 줄에 적는다(12-28).
      expect(find.text('2개 · ${formatBytes(5 * 1024 * 1024)}'), findsOneWidget);
      // 지우기 설명은 '기기에서 지우기'를 누르면 뜨는 창이 한다.
      expect(find.textContaining('원본은 그대로'), findsNothing);
      expect(find.textContaining('여기 없어요'), findsNothing);
      expect(find.textContaining('받아 둔 용량'), findsNothing);
      // 목록을 읽은 뒤 용량도 다시 잰다.
      expect(clips.calls, ['fetch', 'usage']);
    });

    // 처음 읽을 때 가운데 도는 표시 밑에 '목록을 다시 불러오는 중'이 같이 떴다.
    // 처음인데 '다시'였고, 같은 것을 두 번 알렸다(12-28).
    testWidgets('처음 읽는 동안에는 도는 표시만 있다', (tester) async {
      clips.loadGate = Completer<void>();
      await open(tester, settle: false);

      expect(find.byType(CircularProgressIndicator), findsOneWidget);
      expect(find.text('목록을 다시 불러오는 중'), findsNothing);

      clips.loadGate!.complete();
      await tester.pumpAndSettle();
      expect(find.byType(CircularProgressIndicator), findsNothing);
      expect(find.text(cachedEmptyTitle), findsOneWidget);
    });

    testWidgets('하나도 없으면 어떻게 하면 생기는지 적고 보관함으로 보낸다', (tester) async {
      await open(tester);
      expect(find.text(cachedEmptyTitle), findsOneWidget);
      expect(find.text(cachedEmptyBody), findsOneWidget);
      expect(find.textContaining('0개 · '), findsOneWidget);
      expect(find.text('기기에서 지우기'), findsNothing);

      await tester.tap(find.byKey(const ValueKey('cached-empty-open-library')));
      await tester.pumpAndSettle();
      expect(find.text('보관함 화면'), findsOneWidget);
    });

    // 내부 오류 글을 그대로 보여 주지 않는다(5차).
    testWidgets('못 읽으면 사람 말로 알리고 빈 안내는 띄우지 않는다', (tester) async {
      clips.loadFails = true;
      await open(tester);
      expect(find.text('목록을 불러오지 못했어요.'), findsOneWidget);
      expect(find.text('다시 불러오기'), findsOneWidget);
      expect(find.text(cachedEmptyTitle), findsNothing);
      expect(find.textContaining('DB를 못 읽었다'), findsNothing);
    });
  });

  group('모두 받기', () {
    testWidgets('안 받은 것의 개수와 용량을 보이고, 누르면 다 받고 목록이 바뀐다', (tester) async {
      clips.notKept = [_item(7, '새 폰 영상'), _item(8, '여행')];
      await open(tester);
      expect(find.text(notKeptTitle), findsOneWidget);
      expect(find.text('2개 · ${formatBytes(4 * 1024 * 1024)}'), findsOneWidget);
      expect(find.text(cachedEmptyTitle), findsNothing);

      await tester.tap(find.text('모두 받기'));
      await tester.pump();
      expect(clips.calls, contains('keep 7,8'));
      expect(find.text('0 / 2'), findsOneWidget);

      clips.finishKeeping();
      await tester.pumpAndSettle();
      expect(find.text(notKeptTitle), findsNothing);
      expect(find.text('모두 받기'), findsNothing);
      expect(find.text('새 폰 영상'), findsOneWidget);
    });

    testWidgets('받는 중에 멈출 수 있고, 멈추는 동안은 또 못 누른다', (tester) async {
      clips.notKept = [_item(7, '새 폰 영상'), _item(8, '여행')];
      await open(tester);
      await tester.tap(find.text('모두 받기'));
      await tester.pump();
      await tester.tap(find.text('멈추기'));
      await tester.pump();
      expect(clips.calls, contains('stop'));
      expect(
          tester
              .widget<OutlinedButton>(find.byKey(const ValueKey('keep-stop')))
              .onPressed,
          isNull);
    });

    testWidgets('다 받아 두었으면 이 칸은 없다', (tester) async {
      clips.items = [_item(1, '여행 영상')];
      await open(tester);
      expect(find.text(notKeptTitle), findsNothing);
    });
  });

  group('기기에서 지우기', () {
    setUp(() => clips.items = [_item(1, '여행 영상'), _item(2, '공부 영상')]);

    Future<void> ask(WidgetTester tester, int index) async {
      await tester.tap(clearButton(index));
      await tester.pumpAndSettle();
    }

    testWidgets('원본은 남는다고 묻고, 취소하면 지우지 않는다', (tester) async {
      await open(tester);
      await ask(tester, 0);
      expect(find.text('기기에서 지울까요?'), findsOneWidget);
      expect(find.text('원본은 그대로 있고, 기기에 받아 둔 파일만 지워요. 다음에 볼 때 다시 받아요.'),
          findsOneWidget);

      await tester.tap(find.text('취소'));
      await tester.pumpAndSettle();

      expect(clips.calls, isNot(contains('clear 1')));
      expect(find.text('여행 영상'), findsOneWidget);
    });

    testWidgets('지우기를 누르면 그 클립만 지우고, 목록을 다시 읽고, 알린다', (tester) async {
      await open(tester);
      clips.calls.clear();
      await ask(tester, 1);
      await tester.tap(find.byKey(const ValueKey('clear-clip-cache-confirm')));
      await tester.pumpAndSettle();

      expect(clips.calls, ['clear 2', 'fetch', 'usage']);
      expect(find.text('공부 영상'), findsNothing);
      expect(find.text('여행 영상'), findsOneWidget);
      expect(find.textContaining('1개 · '), findsOneWidget);
      expect(find.text('기기에서 지웠어요.'), findsOneWidget);
    });

    testWidgets('못 지웠으면 지웠다고 하지 않고 목록을 그대로 둔다', (tester) async {
      clips.clearSucceeds = false;
      await open(tester);
      clips.calls.clear();
      await ask(tester, 0);
      await tester.tap(find.byKey(const ValueKey('clear-clip-cache-confirm')));
      await tester.pumpAndSettle();

      expect(clips.calls, ['clear 1'], reason: '목록을 다시 읽지 않는다');
      expect(find.text(deleteFailedShortMessage), findsOneWidget);
      expect(find.text('기기에서 지웠어요.'), findsNothing);
      expect(find.text('여행 영상'), findsOneWidget);
    });

    // 두 번 누르면 같은 파일을 두 번 지우려 든다.
    testWidgets('지우는 동안 그 줄의 단추만 꺼진다', (tester) async {
      clips.hold = Completer<bool>();
      await open(tester);
      await ask(tester, 0);
      await tester.tap(find.byKey(const ValueKey('clear-clip-cache-confirm')));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));

      expect(tester.widget<OutlinedButton>(clearButton(0)).onPressed, isNull);
      expect(
          tester.widget<OutlinedButton>(clearButton(1)).onPressed, isNotNull);

      clips.hold!.complete(true);
      await tester.pumpAndSettle();
      expect(find.text('여행 영상'), findsNothing);
    });
  });
}
