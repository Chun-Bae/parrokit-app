// 자막은 남았는데 영상 파일이 없는 클립을 열었을 때(손님 눈 목록 29 '부2', 12-26).
//
// 새 폰에 구글 백업으로 옮기면 이렇게 된다. 전에는 '로컬 파일을 찾을 수 없습니다'
// 한 줄뿐이고 누를 것이 없었다. 이제 영상을 다시 골라 자막을 이어 쓴다.
//
// 실행: flutter test test/features/player/player_video_missing_test.dart
import 'package:drift/drift.dart' show Value;
import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:parrokit/core/app/router/app_routes.dart';
import 'package:parrokit/core/shared/theme/app_theme.dart';
import 'package:parrokit/core/state/provider/background_playback_provider.dart';
import 'package:parrokit/core/state/provider/clip_activity_provider.dart';
import 'package:parrokit/core/state/provider/clip_provider.dart';
import 'package:parrokit/data/local/app_database.dart';
import 'package:parrokit/features/collection/clip/player/presentation/clip_player_screen.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _Activity extends ChangeNotifier implements ClipActivityProvider {
  @override
  Future<void> logRecent(int clipId, {bool prune = false}) async {}
  @override
  dynamic noSuchMethod(Invocation i) => super.noSuchMethod(i);
}

void main() {
  late AppDatabase db;
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    db = AppDatabase.withExecutor(NativeDatabase.memory());
  });

  /// 화면을 띄우고, '고치기'로 간 주소를 적는다.
  Future<List<String>> open(WidgetTester tester, int clipId) async {
    final edited = <String>[];
    await tester.pumpWidget(MultiProvider(
      providers: [
        ChangeNotifierProvider<ClipProvider>(
            create: (_) => ClipProvider(db, currentUid: () => null)),
        ChangeNotifierProvider<ClipActivityProvider>(
            create: (_) => _Activity()),
        ChangeNotifierProvider(
            create: (_) => BackgroundPlaybackProvider(
                handler: () async => throw UnsupportedError('소리'))),
      ],
      child: MaterialApp.router(
        theme: AppTheme.light,
        routerConfig: GoRouter(routes: [
          GoRoute(
              path: '/', builder: (_, __) => ClipPlayerScreen(clipId: clipId)),
          GoRoute(
              path: '${AppRoutes.clipsPath}/${AppRoutes.clipsEditPath}',
              builder: (_, state) {
                edited.add('${state.uri}');
                return const Scaffold(body: Text('고치기'));
              }),
        ]),
      ),
    ));
    for (var i = 0; i < 5; i++) {
      await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 20)));
      await tester.pump(const Duration(milliseconds: 100));
    }
    addTearDown(() async {
      await tester.pumpWidget(const SizedBox());
      await tester.runAsync(() async {
        await pumpEventQueue();
        await db.close();
      });
    });
    return edited;
  }

  testWidgets('영상만 없으면 까닭과 함께 다시 고르는 단추를 두고, 고치기를 연다', (tester) async {
    final id = (await tester.runAsync(() => db.into(db.clips).insert(
        ClipsCompanion.insert(
            title: '여행',
            filePath: '/없는/a.mp4',
            durationMs: 1000,
            collectionId: const Value(null)))))!;
    final edited = await open(tester, id);

    expect(find.text('이 기기에 영상 파일이 없어요.'), findsOneWidget);
    await tester.tap(find.text('영상 다시 고르기'));
    await tester.pumpAndSettle();
    expect(edited, [AppRoutes.clipsEditPathOf(id)]);
  });

  testWidgets('클립이 아예 없으면 단추를 두지 않는다', (tester) async {
    await open(tester, 999);
    expect(find.text('클립을 찾을 수 없어요.'), findsOneWidget);
    expect(find.text('영상 다시 고르기'), findsNothing);
  });
}
