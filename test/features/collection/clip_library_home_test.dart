// 보관함의 클립 탭(새 화면): 폴더 드나들기, 거르기, 새 폴더, 폴더 이름
// 바꾸기·지우기, Drive에 남은 클립 가져오기(정리 잡 반복 377).
//
// 반복 375·376이 묶은 `LibraryFolderSection`은 재 보니 앱에서 가는 길이
// 끊긴 예전 화면이었다. 사람이 실제로 보는 것은 이 화면
// (`clip_library_home` 747줄)인데 화면 테스트가 하나도 없었다. 틀리면:
// - 취소했는데 폴더가 지워진다 / 클립이 든 폴더가 지워진다
// - 이름을 바꿨는데 안의 폴더가 딸려 가지 않는다
// - 다른 폴더의 클립이 섞여 보인다 / 다른 클립이 재생된다
// - Drive에 없는 클립까지 옮기려 든다
//
// 가짜 없이 진짜 `ClipProvider`와 메모리 DB로 돌려 DB에 남은 것을 본다.
//
// 실행: flutter test test/features/collection/clip_library_home_test.dart

import 'dart:async';

import 'package:drift/drift.dart' show Value;
import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:parrokit/features/collection/library/presentation/widgets/clip_storage_chip.dart';
import 'package:parrokit/core/app/router/app_routes.dart';
import 'package:parrokit/core/content/recent_clips_label.dart';
import 'package:parrokit/core/domain/collection_clip/data/constants/clip_storage_constants.dart';
import 'package:parrokit/core/domain/collection_clip/domain/repositories/clip_migration_repository.dart';
import 'package:parrokit/core/infrastructure/services/cloud/google_drive_storage_service.dart';
import 'package:parrokit/core/shared/theme/app_theme.dart';
import 'package:parrokit/core/shared/utils/show_toast.dart';
import 'package:parrokit/core/state/provider/clip_activity_provider.dart';
import 'package:parrokit/core/state/provider/clip_provider.dart';
import 'package:parrokit/data/local/app_database.dart';
import 'package:parrokit/features/collection/library/presentation/clip_library_home.dart';
import 'package:parrokit/features/collection/library/presentation/providers/tag_filter_provider.dart';
import 'package:parrokit/features/collection/library/presentation/widgets/drive_migration_notice.dart';
import 'package:parrokit/features/collection/library/presentation/widgets/swipe_action_tile.dart';

const _driveKey = 'g-key';

/// Drive 계정이 이어져 있다고만 답한다(그래야 Drive 클립이 보인다).
///
/// 클립을 읽을 때마다 자리 하나에 한 번씩 묻는다. 그 횟수로 화면이 몇 번
/// 다시 읽었는지 센다.
class _Drive extends GoogleDriveStorageService {
  int keyReads = 0;

  @override
  Future<String?> currentAccountKey() async {
    keyReads++;
    return _driveKey;
  }
}

/// 기기로 옮기기만 받는다. 옮긴 것은 DB에서 기기 클립으로 바꿔 둔다.
class _Migration implements ClipMigrationRepository {
  late AppDatabase db;

  /// 서버 클립 받기를 붙들어 둔다. 비우면 못 받는다.
  Completer<int>? pull;

  Future<int> _pull() =>
      pull?.future ?? Future.error(StateError('서버가 답하지 않는다'));
  @override
  Future<int> pullServerLibraryStructureForCurrentAccount() => _pull();
  @override
  Future<int> pullServerClipsForCurrentAccount() => _pull();
  @override
  Future<int> reconcileServerLibraryStructureForCurrentAccount() => _pull();

  final moved = <int>[];
  final failing = <int>{};

  @override
  Future<void> moveClipToLocal(int clipId,
      {ClipMigrationProgressCallback? onProgress}) async {
    moved.add(clipId);
    if (failing.contains(clipId)) throw StateError('INTERNAL 못 옮김');
    await (db.update(db.clips)..where((c) => c.id.equals(clipId))).write(
        const ClipsCompanion(
            storageMode: Value(ClipStorageConstants.storageModeLocal),
            ownerScope: Value(ClipStorageConstants.ownerScopeDevice),
            ownerKey: Value(null)));
  }

  @override
  dynamic noSuchMethod(Invocation i) =>
      throw UnsupportedError('${i.memberName}');
}

/// 켜 두면 폴더 읽기가 넘어지는 ClipProvider.
class _FlakyClips extends ClipProvider {
  _FlakyClips(super.db,
      {required super.googleDriveStorageService,
      required super.clipMigrationRepository})
      : super(currentUid: () => null);

  bool fail = true;

  @override
  Future<List<Collection>> fetchVisibleCollectionsFor(String storageMode) {
    if (fail) throw StateError('INTERNAL 못 읽음');
    return super.fetchVisibleCollectionsFor(storageMode);
  }
}

class _Activity extends ChangeNotifier implements ClipActivityProvider {
  @override
  List<(int, Uint8List?, String?, String?)> recent6 = const [];

  @override
  dynamic noSuchMethod(Invocation i) =>
      throw UnsupportedError('${i.memberName}');
}

void main() {
  late AppDatabase db;
  late ClipProvider provider;
  late TagFilterProvider tagFilter;
  late _Migration migration;
  late _Drive drive;
  late _Activity activity;
  late GoRouter router;

  /// 로그인한 앱 계정.
  String? uid;

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    uid = null;
    db = AppDatabase.withExecutor(NativeDatabase.memory());
    migration = _Migration()..db = db;
    drive = _Drive();
    provider = ClipProvider(db,
        currentUid: () => uid,
        googleDriveStorageService: drive,
        clipMigrationRepository: migration);
    tagFilter = TagFilterProvider(db);
    activity = _Activity();
  });

  tearDown(() async {
    await pumpEventQueue();
    tagFilter.dispose();
    provider.dispose();
    await db.close();
  });

  Future<T> io<T>(WidgetTester tester, Future<T> Function() body) async =>
      (await tester.runAsync(body)) as T;

  /// 화면이 시킨 DB 일이 끝나도록 넘긴다.
  Future<void> settle(WidgetTester tester, {int rounds = 10}) async {
    for (var i = 0; i < rounds; i++) {
      await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 10)));
      await tester.pump(const Duration(milliseconds: 60));
    }
    await tester.pump(const Duration(seconds: 1));
  }

  final tagIds = <String, int>{};
  Future<int> addClip(String title,
      {int? folder, List<String> tags = const [], bool onDrive = false}) async {
    final id = await db.into(db.clips).insert(ClipsCompanion.insert(
        title: title,
        filePath: '/none/$title.mp4',
        durationMs: 6000,
        collectionId: Value(folder),
        storageMode: Value(onDrive
            ? ClipStorageConstants.storageModeGoogleDrive
            : ClipStorageConstants.storageModeLocal),
        ownerScope: Value(onDrive
            ? ClipStorageConstants.ownerScopeCloudAccount
            : ClipStorageConstants.ownerScopeDevice),
        ownerKey: Value(onDrive ? _driveKey : null)));
    for (final name in tags) {
      final tagId = tagIds[name] ??=
          await db.into(db.tags).insert(TagsCompanion.insert(name: name));
      await db
          .into(db.clipTags)
          .insert(ClipTagsCompanion.insert(clipId: id, tagId: tagId));
    }
    return id;
  }

  Future<List<String>> folderNames() async =>
      [for (final c in await db.select(db.collections).get()) c.name]..sort();

  Future<List<String>> clipTitles() async =>
      [for (final c in await db.select(db.clips).get()) c.title]..sort();

  /// '여행'(클립 둘) > '일본'(클립 하나), '빈 폴더', 폴더 없는 클립 하나.
  late int travelId;
  late int japanId;
  late int tokyoClipId;
  Future<void> open(WidgetTester tester,
      {Future<void> Function()? more, bool empty = false}) async {
    tester.view.physicalSize = const Size(440, 1800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    tagIds.clear();
    await io(tester, () async {
      if (empty) return;
      Future<int> folder(String name) => db
          .into(db.collections)
          .insert(CollectionsCompanion.insert(name: name));
      travelId = await folder('여행');
      japanId = await folder('여행/일본');
      await folder('빈 폴더');
      tokyoClipId = await addClip('도쿄 타워', folder: travelId, tags: ['풍경']);
      await addClip('교토 골목', folder: travelId);
      await addClip('오사카 성', folder: japanId, tags: ['성']);
      await addClip('혼자 본 것', tags: ['풍경']);
      await more?.call();
    });

    GoRoute stub(String path, String Function(GoRouterState) label) => GoRoute(
        path: path,
        builder: (context, state) => Scaffold(body: Text(label(state))));
    String q(GoRouterState s, String key) => s.uri.queryParameters[key] ?? '-';

    router = GoRouter(routes: [
      GoRoute(
          path: '/',
          builder: (context, state) => const Scaffold(body: ClipLibraryHome())),
      stub('${AppRoutes.clipsPath}/${AppRoutes.clipsPlayPath}',
          (s) => '재생 ${q(s, AppRoutes.clipIdQuery)}'),
      stub('${AppRoutes.clipsPath}/${AppRoutes.clipsCreatePath}',
          (s) => '만들기 ${q(s, AppRoutes.collectionNameQuery)}'),
      GoRoute(
          path: AppRoutes.storageCacheManagementPath,
          name: AppRoutes.storageCacheManagement,
          builder: (context, state) =>
              const Scaffold(body: Text('받아 둔 영상 화면'))),
    ]);
    addTearDown(router.dispose);
    await tester.pumpWidget(MultiProvider(
      providers: [
        ChangeNotifierProvider<ClipProvider>.value(value: provider),
        ChangeNotifierProvider<TagFilterProvider>.value(value: tagFilter),
        ChangeNotifierProvider<ClipActivityProvider>.value(value: activity),
      ],
      child: MaterialApp.router(
        theme: AppTheme.light,
        scaffoldMessengerKey: scaffoldMessengerKey,
        routerConfig: router,
      ),
    ));
    // 클립마다 썸네일 파일을 찾아보느라 첫 읽기가 길다. 다 읽을 때까지 넘긴다.
    for (var i = 0;
        i < 80 && find.byType(CircularProgressIndicator).evaluate().isNotEmpty;
        i++) {
      await settle(tester, rounds: 1);
    }
  }

  Future<void> tapText(WidgetTester tester, String text) async {
    await tester.tap(find.text(text).first);
    await settle(tester, rounds: 3);
  }

  Future<void> tapKey(WidgetTester tester, String key, {int rounds = 3}) async {
    await tester.tap(find.byKey(ValueKey(key)));
    await settle(tester, rounds: rounds);
  }

  Finder chip(String label) => find.widgetWithText(ChoiceChip, label);

  Future<void> tapChip(WidgetTester tester, String label) async {
    await tester.tap(chip(label));
    await settle(tester, rounds: 2);
  }

  /// 목록에 뜬 클립 제목(위에서부터).
  List<String> shownClips(WidgetTester tester) {
    const all = [
      '도쿄 타워',
      '교토 골목',
      '오사카 성',
      '혼자 본 것',
      'Drive 하나',
      'Drive 둘',
      '백업한 것',
      '남의 것',
    ];
    final found = [
      for (final title in all)
        if (find
            .descendant(
                of: find.byType(SwipeActionTile), matching: find.text(title))
            .evaluate()
            .isNotEmpty)
          title
    ];
    double y(String title) => tester
        .getTopLeft(find.descendant(
            of: find.byType(SwipeActionTile), matching: find.text(title)))
        .dy;
    return found..sort((a, b) => y(a).compareTo(y(b)));
  }

  /// 화면이 DB를 다시 읽을 때까지(클립마다 썸네일 파일을 찾아본다).
  const reloadRounds = 40;

  /// 새 폴더·이름 바꾸기 창에 이름을 적고 누른다.
  Future<void> typeFolderName(WidgetTester tester, String name) async {
    await tester.enterText(find.byKey(const ValueKey('new-folder-name')), name);
    await tester.pump();
    await tapKey(tester, 'confirm-new-folder', rounds: reloadRounds);
  }

  testWidgets('서버에만 있는 클립이 있으면 몇 개인지 말하고 한꺼번에 받는 화면으로 간다', (tester) async {
    uid = 'u1';
    await open(tester, more: () async {
      for (final title in ['서버 1', '서버 2']) {
        await db.into(db.clips).insert(ClipsCompanion.insert(
            title: title,
            filePath: '',
            durationMs: 6000,
            storageMode: const Value(ClipStorageConstants.storageModeServer),
            ownerScope: const Value(ClipStorageConstants.ownerScopeAppAccount),
            ownerKey: const Value('u1')));
      }
    });
    expect(find.text('서버에만'), findsNWidgets(2));
    await tester.tap(find.text('서버에만 있는 클립 2개'));
    await tester.pumpAndSettle();
    expect(find.text('받아 둔 영상 화면'), findsOneWidget);
  });

  // 새 폰에서 로그인한 사람은 서버 클립을 받는 동안 '아직 클립이 없어요'를 봤다
  // (손님 눈 목록 38 '테2', 12-26).
  testWidgets('서버 클립을 받는 동안은 없다고 하지 않고, 다 받으면 그때 말한다', (tester) async {
    uid = 'u1';
    final pull = migration.pull = Completer<int>();
    provider.syncRemoteClipsOnLogin('u1');
    await open(tester, empty: true);
    await settle(tester);
    expect(find.text('아직 클립이 없어요'), findsNothing);
    expect(find.byType(CircularProgressIndicator), findsOneWidget);

    pull.complete(0);
    await settle(tester, rounds: reloadRounds);
    expect(find.byType(CircularProgressIndicator), findsNothing);
    expect(find.text('아직 클립이 없어요'), findsOneWidget);
  });

  testWidgets('서버 클립을 못 받았으면 그렇게 말한다', (tester) async {
    uid = 'u1';
    provider.syncRemoteClipsOnLogin('u1');
    await open(tester, empty: true);
    await settle(tester, rounds: reloadRounds);
    expect(find.text('백업한 클립을 아직 못 받았어요'), findsOneWidget);
    expect(find.text('0개'), findsNothing);
    expect(find.text('아직 클립이 없어요'), findsNothing);
  });

  // 전에는 "화면을 아래로 당겨 주세요"라고 손짓을 글로 시켰다(12-28).
  testWidgets('못 받았으면 단추로 다시 받는다', (tester) async {
    uid = 'u1';
    provider.syncRemoteClipsOnLogin('u1');
    await open(tester, empty: true);
    await settle(tester, rounds: reloadRounds);
    expect(find.textContaining('당겨'), findsNothing);

    final pull = migration.pull = Completer<int>();
    await tester.tap(find.widgetWithText(FilledButton, '다시 받기'));
    await settle(tester);
    expect(find.text('백업한 클립을 아직 못 받았어요'), findsNothing);
    expect(find.byType(CircularProgressIndicator), findsOneWidget);

    pull.complete(0);
    await settle(tester, rounds: reloadRounds);
    expect(find.byType(CircularProgressIndicator), findsNothing);
    expect(find.text('아직 클립이 없어요'), findsOneWidget);
  });

  testWidgets('다 이 기기에 있으면 그 줄은 없다', (tester) async {
    await open(tester);
    expect(find.byKey(const ValueKey('server-only-clips')), findsNothing);
  });

  group('보기', () {
    testWidgets('맨 위에는 맨 위 폴더와 모든 클립이 새것부터 보인다', (tester) async {
      await open(tester);

      // 폴더 칸: 안의 폴더('일본')는 맨 위에 따로 나오지 않는다.
      expect(find.text('여행'), findsOneWidget);
      expect(find.text('3개 · 폴더 1'), findsOneWidget);
      expect(find.text('빈 폴더'), findsOneWidget);
      expect(find.text('0개'), findsOneWidget);
      expect(find.text('일본'), findsNothing);

      expect(find.text('모든 클립'), findsOneWidget);
      expect(find.text('4개'), findsOneWidget);
      expect(shownClips(tester), ['혼자 본 것', '오사카 성', '교토 골목', '도쿄 타워']);

      // 기기 클립뿐이면 위치 칩도, Drive 알림도, 최근 줄도 없다.
      expect(chip('이 기기에만'), findsNothing);
      // 넷이 다 같은 자리라 줄마다 적지 않고 제목 옆에 한 번만 적는다(12-28).
      expect(find.byType(ClipStorageChip), findsOneWidget);
      expect(find.text('이 기기에만'), findsOneWidget);
      expect(
          (tester.getCenter(find.byType(ClipStorageChip)).dy -
                  tester.getCenter(find.text('모든 클립')).dy)
              .abs(),
          lessThan(4));
      expect(
          find.byKey(const ValueKey('drive-migration-notice')), findsNothing);
      expect(find.text(recentClipsTitle), findsNothing);
    });

    testWidgets('폴더를 누르면 그 폴더에 바로 든 클립과 안의 폴더만 보인다', (tester) async {
      await open(tester);
      await tapText(tester, '여행');

      expect(find.text('이 폴더의 클립'), findsOneWidget);
      expect(find.text('2개'), findsOneWidget);
      expect(shownClips(tester), ['교토 골목', '도쿄 타워']);
      // 안의 폴더는 칸으로.
      expect(find.text('일본'), findsOneWidget);
      expect(find.text('1개'), findsOneWidget);
      expect(find.text('빈 폴더'), findsNothing);
      // 맨 위 폴더라 지나온 길은 적지 않는다.
      expect(find.text('클립'), findsNothing);
    });

    testWidgets('안의 폴더는 지나온 길을 적고, 길을 눌러 그 단계로 간다', (tester) async {
      await open(tester);
      await tapText(tester, '여행');
      await tapText(tester, '일본');

      expect(shownClips(tester), ['오사카 성']);
      // 제목과 길 끝에 한 번씩.
      expect(find.text('일본'), findsNWidgets(2));
      expect(find.text('클립'), findsOneWidget);

      await tapText(tester, '여행');
      expect(shownClips(tester), ['교토 골목', '도쿄 타워']);

      await tapText(tester, '일본');
      await tapText(tester, '클립');
      expect(find.text('모든 클립'), findsOneWidget);
      expect(shownClips(tester), hasLength(4));
    });

    testWidgets('뒤로 단추는 한 단계씩 올라가고 어디로 가는지 적는다', (tester) async {
      await open(tester);
      await tapText(tester, '여행');
      await tapText(tester, '일본');

      IconButton up() =>
          tester.widget<IconButton>(find.byKey(const ValueKey('folder-up')));
      expect(up().tooltip, '여행으로');
      await tapKey(tester, 'folder-up');
      expect(find.text('이 폴더의 클립'), findsOneWidget);
      expect(shownClips(tester), ['교토 골목', '도쿄 타워']);

      expect(up().tooltip, '모든 클립으로');
      await tapKey(tester, 'folder-up');
      expect(find.text('모든 클립'), findsOneWidget);
      expect(find.byKey(const ValueKey('folder-up')), findsNothing);
    });

    // 보관함 오른쪽 위 '+'의 '클립 추가'가 같은 폴더로 열리게, 열어 둔 폴더를
    // 알린다(손님 눈 목록 5 '터', 12-24: 폴더 안에서 그 단추로 만들면 폴더가 안
    // 골라져 있었다).
    testWidgets('열어 둔 폴더를 알리고, 맨 위로 나오면 비운다', (tester) async {
      await open(tester);
      expect(openClipFolderPath.value, isNull);

      await tapText(tester, '여행');
      expect(openClipFolderPath.value, '여행');
      await tapText(tester, '일본');
      expect(openClipFolderPath.value, '여행/일본');

      await tapKey(tester, 'folder-up');
      expect(openClipFolderPath.value, '여행');
      await tapKey(tester, 'folder-up');
      expect(openClipFolderPath.value, isNull);

      // 화면이 사라지면 남겨 두지 않는다.
      await tapText(tester, '여행');
      await tester.pumpWidget(const SizedBox.shrink());
      expect(openClipFolderPath.value, isNull);
    });

    // 폴더는 화면 안 상태라, 전엔 안드로이드 뒤로가 폴더를 건너뛰고 홈 탭으로 갔다(12-20).
    testWidgets('안드로이드 뒤로도 폴더를 한 단계씩 올라간다', (tester) async {
      await open(tester);
      await tapText(tester, '여행');
      await tapText(tester, '일본');

      Future<void> systemBack() async {
        await tester.binding.defaultBinaryMessenger.handlePlatformMessage(
          'flutter/navigation',
          const JSONMethodCodec()
              .encodeMethodCall(const MethodCall('popRoute')),
          (_) {},
        );
        await settle(tester, rounds: 3);
      }

      await systemBack();
      expect(find.text('이 폴더의 클립'), findsOneWidget);
      expect(shownClips(tester), ['교토 골목', '도쿄 타워']);

      await systemBack();
      expect(find.text('모든 클립'), findsOneWidget);
      expect(find.byKey(const ValueKey('folder-up')), findsNothing);
    });
  });

  group('거르기', () {
    testWidgets('태그 칩을 누르면 그 태그의 클립만 보이고 몇 개 중 몇 개인지 적는다', (tester) async {
      await open(tester);
      expect(chip('#성'), findsOneWidget);

      await tapChip(tester, '#풍경');
      expect(shownClips(tester), ['혼자 본 것', '도쿄 타워']);
      expect(find.text('2 / 4개'), findsOneWidget);

      // 다시 누르면 풀린다.
      await tapChip(tester, '#풍경');
      expect(shownClips(tester), hasLength(4));
      expect(find.text('4개'), findsOneWidget);
    });

    // 고른 칩은 없어졌는데 목록만 '고른 조건에 맞는 클립이 없어요.'로 비어
    // 있었다(손님 눈 목록 39 '라3').
    testWidgets('고른 태그가 어느 클립에도 안 남으면 전체로 돌아간다', (tester) async {
      await open(tester);
      await tapChip(tester, '#성');
      expect(shownClips(tester), ['오사카 성']);

      await io(tester, () => db.delete(db.clipTags).go());
      // ignore: invalid_use_of_protected_member, invalid_use_of_visible_for_testing_member
      provider.notifyListeners();
      await settle(tester, rounds: reloadRounds);

      expect(shownClips(tester), hasLength(4));
      expect(find.text('4개'), findsOneWidget);
      // 태그가 하나도 안 남으면 고를 것이 '전체'뿐이라 칩 줄이 없다(12-28).
      expect(chip('전체'), findsNothing);
    });

    testWidgets('고른 위치의 클립이 다 사라져도 전체로 돌아간다', (tester) async {
      late int id;
      await open(tester,
          more: () async => id = await addClip('Drive 하나', onDrive: true));
      await tapChip(tester, 'Drive에 있음');
      expect(shownClips(tester), ['Drive 하나']);

      await io(tester,
          () => (db.delete(db.clips)..where((c) => c.id.equals(id))).go());
      // ignore: invalid_use_of_protected_member, invalid_use_of_visible_for_testing_member
      provider.notifyListeners();
      await settle(tester, rounds: reloadRounds);

      expect(shownClips(tester), hasLength(4));
      expect(tester.widget<ChoiceChip>(chip('전체')).selected, isTrue);
    });

    testWidgets('대소문자만 다른 태그는 칩 하나로 묶고, 순서도 대소문자를 안 본다', (tester) async {
      await open(tester, more: () async {
        await addClip('a', tags: ['trip']);
        await addClip('b', tags: ['Trip', '#zoo']);
        await addClip('c', tags: ['Bus']);
      });
      expect([
        for (final c in tester.widgetList<ChoiceChip>(find.byType(ChoiceChip)))
          (((c.label as ConstrainedBox).child!) as Text).data
      ], [
        '전체', '#Bus', '#Trip', '#zoo', '#성', //
      ]);
      await tapChip(tester, '#Trip');
      expect(find.text('2 / 7개'), findsOneWidget);
    });

    testWidgets('아주 긴 태그도 칩 하나가 줄을 다 차지하지 않는다', (tester) async {
      final long = '아주 긴 태그 ' * 8;
      await open(tester, more: () => addClip('긴 것', tags: [long.trim()]));
      expect(tester.getSize(chip('#${long.trim()}')).width, lessThan(260));
      expect(tester.takeException(), isNull);
    });

    testWidgets("'전체'를 누르면 태그가 풀린다", (tester) async {
      await open(tester);
      await tapChip(tester, '#성');
      expect(shownClips(tester), ['오사카 성']);
      expect(find.text('1 / 4개'), findsOneWidget);

      await tapChip(tester, '전체');
      expect(shownClips(tester), hasLength(4));
    });

    // '전체' 칩은 위치·태그 어느 것도 안 골랐을 때만 켜진다(정리 잡 반복 803).
    // 켜짐을 아무도 안 봐서 `&&`를 `||`로 바꿔도 통과했다 - 그러면 태그를
    // 골라도 '전체'가 함께 켜져 무엇으로 거르는지 헷갈린다.
    testWidgets("태그를 고르면 '전체' 칩이 꺼지고, 풀면 다시 켜진다", (tester) async {
      bool selected(String label) => tester
          .widget<ChoiceChip>(find.ancestor(
              of: find.text(label), matching: find.byType(ChoiceChip)))
          .selected;
      await open(tester);
      expect(selected('전체'), isTrue);

      await tapChip(tester, '#성');
      expect(selected('전체'), isFalse);
      expect(selected('#성'), isTrue);

      await tapChip(tester, '전체');
      expect(selected('전체'), isTrue);
      expect(selected('#성'), isFalse);
    });

    testWidgets('폴더 안에서는 그 폴더 클립의 태그만 칩으로 나오고, 폴더를 옮기면 풀린다', (tester) async {
      await open(tester);
      await tapText(tester, '여행');
      // '성'은 안의 폴더('일본') 클립의 태그다.
      expect(chip('#풍경'), findsOneWidget);
      expect(chip('#성'), findsNothing);

      await tapChip(tester, '#풍경');
      expect(shownClips(tester), ['도쿄 타워']);
      expect(find.text('1 / 2개'), findsOneWidget);

      await tapKey(tester, 'folder-up');
      expect(shownClips(tester), hasLength(4));
      expect(find.text('4개'), findsOneWidget);
    });

    testWidgets('다른 자리의 클립이 있으면 위치 칩이 생기고 누르면 그 자리 것만 보인다', (tester) async {
      await open(tester, more: () => addClip('Drive 하나', onDrive: true));

      expect(chip('이 기기에만'), findsOneWidget);
      expect(chip('Drive에 있음'), findsOneWidget);
      // 자리가 섞였으면 줄마다 적는다.
      expect(find.byType(ClipStorageChip), findsNWidgets(5));
      // 클립이 없는 자리(서버)는 칩으로 나오지 않는다.
      expect(chip('백업됨'), findsNothing);

      await tapChip(tester, 'Drive에 있음');
      expect(shownClips(tester), ['Drive 하나']);
      // 위치로 걸러도 '몇 개 중 몇 개'로 적는다(전에는 전체 수만, 반복 377에서 찾음).
      expect(find.text('1 / 5개'), findsOneWidget);

      await tapChip(tester, 'Drive에 있음');
      expect(shownClips(tester), hasLength(5));
      expect(find.text('5개'), findsOneWidget);

      await tapChip(tester, '이 기기에만');
      expect(shownClips(tester), hasLength(4));
      expect(shownClips(tester), isNot(contains('Drive 하나')));
    });
  });

  group('열기', () {
    testWidgets('클립을 누르면 그 클립의 재생 화면으로 간다', (tester) async {
      await open(tester);
      await tester.tap(find.text('도쿄 타워'));
      await tester.pumpAndSettle();

      expect(find.text('재생 $tokyoClipId'), findsOneWidget);
    });

    testWidgets('최근 본 클립은 맨 위에만 줄로 나오고 누르면 그 클립이 열린다', (tester) async {
      activity.recent6 = [(tokyoClipId + 100, null, '어제 본 것', null)];
      await open(tester, more: () async {
        for (var i = 0; i < 3; i++) {
          await addClip('더한 것 $i');
        }
      });

      expect(find.text(recentClipsTitle), findsOneWidget);
      expect(find.text('어제 본 것'), findsOneWidget);

      // 폴더 안에는 없다.
      await tapText(tester, '여행');
      expect(find.text(recentClipsTitle), findsNothing);
      await tapKey(tester, 'folder-up');

      await tester.tap(find.text('어제 본 것'));
      await tester.pumpAndSettle();
      expect(find.text('재생 ${tokyoClipId + 100}'), findsOneWidget);
    });

    // 클립이 몇 개뿐이면 그 줄과 '모든 클립'이 같은 클립을 두 번 보여 줬다
    // (12-29 아이폰, 클립 3개).
    testWidgets('클립이 여섯 개까지면 최근 본 클립 줄을 그리지 않는다', (tester) async {
      activity.recent6 = [(1, null, '어제 본 것', null)];
      await open(tester, more: () async {
        await addClip('더한 것 0');
        await addClip('더한 것 1');
      });

      expect(find.text('$recentClipsMax개'), findsOneWidget);
      expect(find.text(recentClipsTitle), findsNothing);
      expect(find.text('어제 본 것'), findsNothing);
    });

    testWidgets('폴더의 클립 추가는 그 폴더 길을 실어 만들기 화면으로 간다', (tester) async {
      await open(tester);
      await tapText(tester, '여행');
      await tapText(tester, '일본');
      await tester.tap(find.byKey(const ValueKey('folder-add-clip')));
      await tester.pumpAndSettle();

      expect(find.text('만들기 여행/일본'), findsOneWidget);
    });

    // 빈 화면은 "오른쪽 위 + 단추로…"라며 다른 곳의 단추를 가리켰고 거기서는 두 번
    // 눌러야 했다. 그 자리에 단추를 둔다(12-28).
    testWidgets('클립이 하나도 없으면 가운데 단추로 바로 만들기 화면에 간다', (tester) async {
      await open(tester, empty: true);
      // 같은 말을 하는 머리('모든 클립 0개')는 그리지 않는다.
      expect(find.text('모든 클립'), findsNothing);
      expect(find.text('0개'), findsNothing);
      expect(find.textContaining('오른쪽 위'), findsNothing);
      // 폴더부터 만드는 길은 그대로 있다.
      expect(find.byKey(const ValueKey('new-clip-folder')), findsOneWidget);

      await tester.tap(find.widgetWithText(FilledButton, '클립 추가'));
      await tester.pumpAndSettle();
      expect(find.text('만들기 -'), findsOneWidget);
    });

    testWidgets('빈 폴더 안의 단추는 그 폴더 길을 싣고, 머리의 추가 단추와 겹치지 않는다', (tester) async {
      await open(tester);
      await tapText(tester, '빈 폴더');
      expect(find.byKey(const ValueKey('folder-add-clip')), findsNothing);
      expect(find.text('이 폴더의 클립'), findsNothing);
      expect(find.byKey(const ValueKey('folder-manage')), findsOneWidget);

      await tester.tap(find.widgetWithText(FilledButton, '클립 추가'));
      await tester.pumpAndSettle();
      expect(find.text('만들기 빈 폴더'), findsOneWidget);
    });

    testWidgets('클립이 있으면 가운데 단추는 없고 폴더 머리의 추가 단추가 있다', (tester) async {
      await open(tester);
      expect(find.widgetWithText(FilledButton, '클립 추가'), findsNothing);
      expect(find.text('모든 클립'), findsOneWidget);
      await tapText(tester, '여행');
      expect(find.widgetWithText(FilledButton, '클립 추가'), findsNothing);
      expect(find.byKey(const ValueKey('folder-add-clip')), findsOneWidget);
      expect(find.text('이 폴더의 클립'), findsOneWidget);
    });
  });

  group('새 폴더', () {
    testWidgets('맨 위에서 만들면 그 이름의 기기 폴더가 바로 생긴다', (tester) async {
      await open(tester);
      await tapKey(tester, 'new-clip-folder');
      expect(find.text('새 폴더'), findsNWidgets(2)); // 단추와 창 제목
      await typeFolderName(tester, '드라마');

      final made = await io(
          tester,
          () async => (await db.select(db.collections).get())
              .singleWhere((c) => c.name == '드라마'));
      expect(made.storageMode, ClipStorageConstants.storageModeLocal);
      expect(find.text('드라마').hitTestable(), findsOneWidget);
      // 눈앞에 떴으니 따로 말하지 않는다.
      expect(find.byType(SnackBar), findsNothing);
      expect(await io(tester, clipTitles), hasLength(4));
    });

    testWidgets('폴더 안에서 만들면 그 폴더 아래에 생긴다', (tester) async {
      await open(tester);
      await tapText(tester, '여행');
      await tapKey(tester, 'new-clip-folder');
      expect(find.text("'여행' 안에 새 폴더"), findsOneWidget);
      await typeFolderName(tester, '유럽');

      expect(await io(tester, folderNames), ['빈 폴더', '여행', '여행/유럽', '여행/일본']);
      // 열어 둔 폴더에 그대로 있고 새 폴더가 칸에 뜬다.
      expect(find.text('이 폴더의 클립'), findsOneWidget);
      expect(find.text('유럽'), findsOneWidget);
    });

    testWidgets('이미 있는 이름이면 만들지 않고 알린다', (tester) async {
      await open(tester);
      await tapKey(tester, 'new-clip-folder');
      await typeFolderName(tester, '여행');

      expect(find.text("'여행' 폴더가 이미 있어요."), findsOneWidget);
      // 적은 이름을 고칠 수 있게 창이 그대로 있다.
      expect(find.byType(AlertDialog), findsOneWidget);
      expect(await io(tester, folderNames), ['빈 폴더', '여행', '여행/일본']);
    });

    testWidgets('이름이 비면 까닭을 적고 창을 닫지 않으며, 취소하면 만들지 않는다', (tester) async {
      await open(tester);
      await tapKey(tester, 'new-clip-folder');
      await typeFolderName(tester, '   ');

      expect(find.byKey(const ValueKey('folder-name-hint')), findsOneWidget);
      expect(find.text('폴더 이름을 적어 주세요.'), findsOneWidget);
      expect(find.byType(AlertDialog), findsOneWidget);

      await tester.enterText(
          find.byKey(const ValueKey('new-folder-name')), '적다 만 것');
      await tapText(tester, '취소');
      expect(find.byType(AlertDialog), findsNothing);
      expect(await io(tester, folderNames), ['빈 폴더', '여행', '여행/일본']);
    });
  });

  group('폴더 관리', () {
    Future<void> manage(WidgetTester tester) async {
      await tapKey(tester, 'folder-manage');
    }

    testWidgets('클립이 든 폴더는 지우기가 꺼져 있고 까닭을 적는다', (tester) async {
      await open(tester);
      await tapText(tester, '여행');
      await manage(tester);

      // 안의 폴더의 클립까지 센다.
      expect(find.text('클립 3개를 먼저 옮기거나 지워야 해요'), findsOneWidget);
      final delete =
          tester.widget<ListTile>(find.byKey(const ValueKey('folder-delete')));
      expect(delete.enabled, isFalse);

      await tester.tap(find.byKey(const ValueKey('folder-delete')));
      await settle(tester, rounds: 4);
      expect(find.byType(AlertDialog), findsNothing);
      expect(await io(tester, folderNames), ['빈 폴더', '여행', '여행/일본']);
    });

    // 빈 폴더라 잃을 것이 이름뿐인데 묻는 창을 한 번 더 거쳤다(12-29).
    testWidgets('빈 폴더는 묻지 않고 지우고, 되돌리면 다시 생긴다', (tester) async {
      await open(tester);
      await tapText(tester, '빈 폴더');
      await manage(tester);
      await tapKey(tester, 'folder-delete', rounds: reloadRounds);
      expect(find.byType(AlertDialog), findsNothing);
      expect(await io(tester, folderNames), ['여행', '여행/일본']);
      expect(find.text('빈 폴더'), findsNothing);

      await tapText(tester, '되돌리기');
      await settle(tester, rounds: reloadRounds);
      expect(await io(tester, folderNames), ['빈 폴더', '여행', '여행/일본']);
      expect(find.text('빈 폴더'), findsOneWidget);
    });

    // 안의 폴더까지 지우면서 창은 '빈 폴더'라고만 했다(손님 눈 목록 39 '나3').
    testWidgets('가운데 폴더를 지울 때 안의 폴더도 사라진다고 미리 말한다', (tester) async {
      await open(tester, more: () async {
        for (final name in ['빈 폴더/봄', '빈 폴더/봄/오월']) {
          await db
              .into(db.collections)
              .insert(CollectionsCompanion.insert(name: name));
        }
      });
      await tapText(tester, '빈 폴더');
      await manage(tester);
      expect(find.text('안의 빈 폴더 2개도 함께 지워져요'), findsOneWidget);

      await tapKey(tester, 'folder-delete', rounds: reloadRounds);
      expect(await io(tester, folderNames), ['여행', '여행/일본']);
      await tapText(tester, '되돌리기');
      await settle(tester, rounds: reloadRounds);
      expect(await io(tester, folderNames),
          ['빈 폴더', '빈 폴더/봄', '빈 폴더/봄/오월', '여행', '여행/일본']);
    });

    testWidgets('클립이 안의 폴더에만 있으면 클립이 없다고 하지 않는다', (tester) async {
      await open(tester, more: () async {
        final inner = await db
            .into(db.collections)
            .insert(CollectionsCompanion.insert(name: '빈 폴더/봄'));
        await addClip('벚꽃', folder: inner);
      });
      await tapText(tester, '빈 폴더');
      expect(find.text('봄'), findsOneWidget);
      expect(find.text('0개'), findsOneWidget);
      expect(find.text('아직 클립이 없어요'), findsNothing);
    });

    testWidgets('지우기를 누르면 그 폴더만 지우고 위로 올라간다', (tester) async {
      await open(tester);
      await tapText(tester, '빈 폴더');
      await manage(tester);
      await tapKey(tester, 'folder-delete', rounds: reloadRounds);

      expect(await io(tester, folderNames), ['여행', '여행/일본']);
      expect(await io(tester, clipTitles), hasLength(4));
      expect(find.text("'빈 폴더' 폴더를 지웠어요."), findsOneWidget);
      expect(find.text('모든 클립'), findsOneWidget);
      expect(find.text('빈 폴더'), findsNothing);
    });

    testWidgets('이름을 바꾸면 안의 폴더도 함께 옮겨지고 그 폴더에 머문다', (tester) async {
      await open(tester);
      await tapText(tester, '여행');
      await manage(tester);
      await tapKey(tester, 'folder-rename');

      expect(find.text('폴더 이름 바꾸기'), findsOneWidget);
      // 지금 이름을 채워 연다.
      expect(
          tester
              .widget<TextField>(find.byKey(const ValueKey('new-folder-name')))
              .controller!
              .text,
          '여행');
      await typeFolderName(tester, '출장');

      expect(await io(tester, folderNames), ['빈 폴더', '출장', '출장/일본']);
      expect(find.byType(SnackBar), findsNothing);
      // 바뀐 이름의 폴더가 열려 있고 클립은 그대로다.
      expect(find.text('출장'), findsOneWidget);
      expect(find.text('이 폴더의 클립'), findsOneWidget);
      expect(shownClips(tester), ['교토 골목', '도쿄 타워']);
      expect(find.text('일본'), findsOneWidget);
    });

    testWidgets('안의 폴더 이름을 바꾸면 부모 아래에 그대로 있다', (tester) async {
      await open(tester);
      await tapText(tester, '여행');
      await tapText(tester, '일본');
      await manage(tester);
      await tapKey(tester, 'folder-rename');
      await typeFolderName(tester, '간사이');

      expect(await io(tester, folderNames), ['빈 폴더', '여행', '여행/간사이']);
      expect(shownClips(tester), ['오사카 성']);
      // 제목과 길 끝.
      expect(find.text('간사이'), findsNWidgets(2));
    });

    testWidgets('이미 있는 이름으로는 바꾸지 않고 알린다', (tester) async {
      await open(tester);
      await tapText(tester, '여행');
      await manage(tester);
      await tapKey(tester, 'folder-rename');
      await typeFolderName(tester, '빈 폴더');

      expect(find.text("'빈 폴더' 폴더가 이미 있어요."), findsOneWidget);
      expect(find.byType(AlertDialog), findsOneWidget);
      expect(await io(tester, folderNames), ['빈 폴더', '여행', '여행/일본']);
    });

    testWidgets('이름이 그대로면 까닭을 적고 닫지 않는다', (tester) async {
      await open(tester);
      await tapText(tester, '여행');
      await manage(tester);
      await tapKey(tester, 'folder-rename');
      await tapKey(tester, 'confirm-new-folder');

      expect(find.text('이름이 그대로예요. 바꿀 이름을 적어 주세요.'), findsOneWidget);
      expect(find.byType(AlertDialog), findsOneWidget);
      expect(await io(tester, folderNames), ['빈 폴더', '여행', '여행/일본']);
    });
  });

  // 전에는 하나씩만 지우고 옮길 수 있었다(12-29).
  group('여러 개 고르기', () {
    Future<Map<String, String?>> folderOfClips() async {
      final folders = {
        for (final c in await db.select(db.collections).get()) c.id: c.name
      };
      return {
        for (final c in await db.select(db.clips).get())
          c.title: folders[c.collectionId]
      };
    }

    Future<void> menu(WidgetTester tester, String item) async {
      await tapKey(tester, 'clip-manage');
      await tapKey(tester, item);
    }

    Future<void> pick(WidgetTester tester, String title) async {
      await tester.tap(find.widgetWithText(CheckboxListTile, title));
      await tester.pump();
    }

    testWidgets('골라서 지우면 그것만 지우고, 비는 폴더를 미리 말한다', (tester) async {
      await open(tester);
      await menu(tester, 'clip-pick-delete');
      expect(find.text('클립을 골라 주세요'), findsOneWidget);
      expect(find.text('그 전'), findsNothing, reason: '클립은 넣은 날을 모른다');

      await pick(tester, '오사카 성');
      await pick(tester, '혼자 본 것');
      await tapText(tester, '2개 지우기');
      expect(find.text('클립 2개를 지울까요?'), findsOneWidget);
      expect(find.textContaining("'일본' 폴더도 비어서 함께 사라져요."), findsOneWidget);
      expect(find.textContaining('지우면 되돌릴 수 없어요.'), findsOneWidget);

      // 취소하면 아무것도 안 지우고 고른 것이 그대로다.
      await tapText(tester, '취소');
      expect(find.text('2개 지우기'), findsOneWidget);
      expect(await io(tester, clipTitles), hasLength(4));

      await tapText(tester, '2개 지우기');
      await tapKey(tester, 'clip-delete-ok', rounds: reloadRounds);
      expect(await io(tester, clipTitles), ['교토 골목', '도쿄 타워']);
      expect(shownClips(tester), ['교토 골목', '도쿄 타워']);
      expect(provider.storageTransferMessage, '2개 클립을 모두 지웠어요');
    });

    testWidgets('골라서 폴더로 옮기고, 되돌리면 저마다 있던 곳으로 간다', (tester) async {
      await open(tester);
      final before = await io(tester, folderOfClips);
      await menu(tester, 'clip-pick-move');
      expect(find.text('0:06 · 여행'), findsNWidgets(2));
      await pick(tester, '도쿄 타워');
      await pick(tester, '오사카 성');
      await pick(tester, '혼자 본 것');
      await tapText(tester, '3개 옮길 폴더 고르기');

      // 폴더를 안 고르고 닫아도 골라 둔 클립은 그대로다.
      Navigator.of(tester.element(find.text('폴더 고르기'))).pop();
      await settle(tester, rounds: 3);
      expect(await io(tester, folderOfClips), before);

      await tapText(tester, '3개 옮길 폴더 고르기');
      await tapKey(tester, 'pick-folder-빈 폴더', rounds: reloadRounds);

      expect(await io(tester, folderOfClips), {
        ...before,
        '도쿄 타워': '빈 폴더',
        '오사카 성': '빈 폴더',
        '혼자 본 것': '빈 폴더',
      });
      expect(await io(tester, folderNames), ['빈 폴더', '여행', '여행/일본'],
          reason: '비어도 사람이 만든 폴더라 남긴다');
      expect(find.text("클립 3개를 '빈 폴더' 폴더로 옮겼어요."), findsOneWidget);

      await tapText(tester, '되돌리기');
      await settle(tester, rounds: reloadRounds);
      expect(await io(tester, folderOfClips), before);
    });

    testWidgets('폴더 안에서는 폴더 메뉴에 있고, 그 폴더의 클립만 고른다', (tester) async {
      await open(tester);
      await tapText(tester, '여행');
      expect(find.byKey(const ValueKey('clip-manage')), findsNothing);
      await tapKey(tester, 'folder-manage');
      await tapKey(tester, 'folder-move-clips');
      expect(find.byType(CheckboxListTile), findsNWidgets(2));
      expect(find.text('0:06'), findsWidgets, reason: '다 같은 폴더라 이름을 안 적는다');

      // 지금 폴더를 고르면 옮길 것이 없다.
      await tapText(tester, '전체 선택');
      await tapText(tester, '2개 옮길 폴더 고르기');
      await tapKey(tester, 'pick-folder-여행', rounds: 4);
      expect(find.text("이미 '여행' 폴더에 있어요."), findsOneWidget);
    });

    testWidgets('폴더 메뉴에서 다 지우면 폴더째 비운다', (tester) async {
      await open(tester);
      await tapText(tester, '여행');
      await tapText(tester, '일본');
      await tapKey(tester, 'folder-manage');
      await tapKey(tester, 'folder-delete-clips');
      await tapText(tester, '전체 선택');
      await tapText(tester, '1개 지우기');
      expect(find.text('클립을 지울까요?'), findsOneWidget);
      await tapKey(tester, 'clip-delete-ok', rounds: reloadRounds);
      expect(await io(tester, clipTitles), hasLength(3));
      expect(await io(tester, folderNames), ['빈 폴더', '여행']);
      expect(shownClips(tester), ['교토 골목', '도쿄 타워'], reason: '위 폴더로 간다');
    });

    testWidgets('빈 폴더의 메뉴에는 클립을 고르는 줄이 없다', (tester) async {
      await open(tester);
      await tapText(tester, '빈 폴더');
      await tapKey(tester, 'folder-manage');
      expect(find.byKey(const ValueKey('folder-move-clips')), findsNothing);
      expect(find.byKey(const ValueKey('folder-delete-clips')), findsNothing);
    });

    testWidgets('거르는 중이면 거른 것만 고른다', (tester) async {
      await open(tester);
      await tapChip(tester, '#풍경');
      await menu(tester, 'clip-pick-delete');
      expect(find.byType(CheckboxListTile), findsNWidgets(2));
    });

    // 하나는 밀어서 지운다. '여러 개'를 고를 것이 없다(12-29).
    testWidgets("하나뿐이면 메뉴에 '여러 개 지우기'가 없다", (tester) async {
      await open(tester);
      await tapChip(tester, '#성');
      await tapKey(tester, 'clip-manage');
      expect(find.byKey(const ValueKey('clip-pick-move')), findsOneWidget);
      expect(find.byKey(const ValueKey('clip-pick-delete')), findsNothing);
    });
  });

  group('다시 읽기', () {
    testWidgets('클립이 바뀌었다는 알림이 몰려 와도 잠깐 모았다가 한 번만 다시 읽는다', (tester) async {
      await open(tester);
      await io(tester, () => addClip('교토 골목 2'));
      final before = drive.keyReads;

      // 0.2초 간격으로 세 번. 마지막 알림에서 0.3초가 지났을 뿐이다.
      for (final wait in [200, 200, 300]) {
        // ignore: invalid_use_of_protected_member, invalid_use_of_visible_for_testing_member
        provider.notifyListeners();
        await tester.pump(Duration(milliseconds: wait));
        await tester.runAsync(
            () => Future<void>.delayed(const Duration(milliseconds: 30)));
      }
      await tester.pump();
      expect(drive.keyReads, before, reason: '아직 읽기 시작하지 않는다');
      expect(find.text('교토 골목 2'), findsNothing);

      await settle(tester, rounds: reloadRounds);
      expect(find.text('교토 골목 2'), findsOneWidget);
      expect(find.text('5개'), findsOneWidget);
      // 한 번 읽을 때 자리 셋(기기·서버·Drive)을 본다.
      expect(drive.keyReads, before + 3, reason: '세 번 알려도 한 번만 읽는다');
    });

    // 구독이 끝나면 서버에 백업해 둔 클립이 목록에서 말없이 빠졌다. 서버에는
    // 그대로 있고 쇼츠·검색에는 나오는데 보관함만 비어서, 영상이 지워진 줄
    // 안다(손님 눈 목록 30 '쿠2', 12-26). 구독은 새로 백업하는 것만 정한다.
    testWidgets('백업해 둔 클립은 구독이 끝나도 보관함에 남는다', (tester) async {
      uid = 'me';
      await open(tester, more: () async {
        final folder = await db.into(db.collections).insert(
            CollectionsCompanion.insert(
                name: '백업 폴더',
                storageMode:
                    const Value(ClipStorageConstants.storageModeServer)));
        await db.into(db.clips).insert(ClipsCompanion.insert(
            title: '백업한 것',
            filePath: '',
            durationMs: 6000,
            collectionId: Value(folder),
            storageMode: const Value(ClipStorageConstants.storageModeServer),
            ownerScope: const Value(ClipStorageConstants.ownerScopeAppAccount),
            ownerKey: const Value('me')));
        // 이 기기를 함께 쓰는 다른 계정이 백업한 것은 안 보인다.
        await db.into(db.clips).insert(ClipsCompanion.insert(
            title: '남의 것',
            filePath: '',
            durationMs: 6000,
            storageMode: const Value(ClipStorageConstants.storageModeServer),
            ownerScope: const Value(ClipStorageConstants.ownerScopeAppAccount),
            ownerKey: const Value('other')));
      });
      expect(shownClips(tester), contains('백업한 것'));
      expect(shownClips(tester), isNot(contains('남의 것')));
      expect(find.text('백업 폴더'), findsOneWidget);

      await tapChip(tester, '백업됨');
      expect(shownClips(tester), ['백업한 것']);

      // 거른 채로 폴더에 들어가 하나도 안 남으면 거른 탓이라고 말한다.
      await tapText(tester, '여행');
      expect(shownClips(tester), isEmpty);
      expect(find.text('고른 조건에 맞는 클립이 없어요.'), findsOneWidget);
      expect(find.text('아직 클립이 없어요'), findsNothing);
    });

    testWidgets('열어 둔 폴더가 사라지면 남아 있는 가장 가까운 위로 간다', (tester) async {
      await open(tester);
      await tapText(tester, '여행');
      await tapText(tester, '일본');

      await io(tester, () async {
        await (db.delete(db.clips)
              ..where((c) => c.collectionId.equals(japanId)))
            .go();
        await (db.delete(db.collections)..where((c) => c.id.equals(japanId)))
            .go();
      });
      // ignore: invalid_use_of_protected_member, invalid_use_of_visible_for_testing_member
      provider.notifyListeners();
      await settle(tester, rounds: reloadRounds);

      // '여행'이 열려 있다.
      expect(find.text('이 폴더의 클립'), findsOneWidget);
      expect(find.text('일본'), findsNothing);
      expect(shownClips(tester), ['교토 골목', '도쿄 타워']);
      expect(
          tester
              .widget<IconButton>(find.byKey(const ValueKey('folder-up')))
              .tooltip,
          '모든 클립으로');
    });
  });

  // 전에는 읽다 넘어지면 말없이 빈 보관함을 보였다(반복 377에서 찾음,
  // 2026-12-03 고침).
  testWidgets('읽다 넘어지면 까닭과 다시 불러오기를 보이고, 누르면 다시 읽는다', (tester) async {
    final flaky = _FlakyClips(db,
        googleDriveStorageService: drive, clipMigrationRepository: migration);
    final original = provider;
    provider = flaky;
    addTearDown(original.dispose);
    await open(tester);

    expect(
        find.byKey(const ValueKey('library-home-load-failed')), findsOneWidget);
    expect(find.text('모든 클립'), findsNothing);
    expect(find.text('다시 불러오기'), findsOneWidget);

    flaky.fail = false;
    await tester.tap(find.text('다시 불러오기'));
    await settle(tester, rounds: reloadRounds);

    expect(
        find.byKey(const ValueKey('library-home-load-failed')), findsNothing);
    expect(find.text('모든 클립'), findsOneWidget);
    expect(shownClips(tester), hasLength(4));
  });

  // 실패 화면은 '실패했고 읽은 것도 없을 때'만이다(정리 잡 반복 803, `&&`·`||`
  // 바꾸기). 성공한 빈 보관함이나 폴더 없이 클립만 있는 보관함을 열어 보는
  // 테스트가 없어서 `_loadFailed && 클립 없음 && 폴더 없음`의 `&&`를 `||`로
  // 바꿔도 통과했다 - 그러면 처음 쓰는 사람의 빈 보관함에 '불러오지 못했어요'가 뜬다.
  testWidgets('읽기에 성공했으면 폴더가 없어도 실패 화면이 아니다', (tester) async {
    await open(tester, more: () async {
      await db
          .update(db.clips)
          .write(const ClipsCompanion(collectionId: Value(null)));
      await db.delete(db.collections).go();
    });
    expect(
        find.byKey(const ValueKey('library-home-load-failed')), findsNothing);
    expect(shownClips(tester), hasLength(4));
  });

  testWidgets('읽기에 성공한 빈 보관함도 실패 화면이 아니다', (tester) async {
    await open(tester, more: () async {
      await db.delete(db.clipTags).go();
      await db.delete(db.clips).go();
      await db.delete(db.collections).go();
    });
    expect(
        find.byKey(const ValueKey('library-home-load-failed')), findsNothing);
    expect(shownClips(tester), isEmpty);
  });

  group('Drive에 남은 클립', () {
    late int driveA;
    late int driveB;
    Future<void> openWithDrive(WidgetTester tester) =>
        open(tester, more: () async {
          driveA = await addClip('Drive 하나', onDrive: true);
          driveB = await addClip('Drive 둘', onDrive: true);
        });

    testWidgets('몇 개가 남았는지 알리고, 가져오기는 먼저 묻는다', (tester) async {
      await openWithDrive(tester);

      expect(find.text(driveNoticeTitle), findsOneWidget);
      expect(find.text(driveNoticeBody(2)), findsOneWidget);

      await tapKey(tester, 'drive-migration-import');
      expect(find.text(driveNoticeConfirmBody(2)), findsOneWidget);
      expect(migration.moved, isEmpty);

      await tapText(tester, '취소');
      await settle(tester, rounds: 4);
      expect(migration.moved, isEmpty);
      expect(find.text(driveNoticeBody(2)), findsOneWidget);
    });

    testWidgets('확인하면 Drive에 있는 클립만 옮기고 알린다', (tester) async {
      await openWithDrive(tester);
      await tapKey(tester, 'drive-migration-import');
      await tapKey(tester, 'confirm-drive-import', rounds: reloadRounds);

      expect(migration.moved.toSet(), {driveA, driveB});
      expect(migration.moved, hasLength(2));
      expect(find.text(driveNoticeDoneToast), findsOneWidget);
      // 다 옮겼으니 알림도, 위치 칩도 사라진다.
      expect(
          find.byKey(const ValueKey('drive-migration-notice')), findsNothing);
      expect(chip('Drive에 있음'), findsNothing);
      expect(shownClips(tester), hasLength(6));
    });

    testWidgets('하나라도 못 옮기면 못 옮겼다고 알리고 나머지는 옮긴다', (tester) async {
      await openWithDrive(tester);
      migration.failing.add(driveB);
      await tapKey(tester, 'drive-migration-import');
      await tapKey(tester, 'confirm-drive-import', rounds: reloadRounds);

      expect(migration.moved.toSet(), {driveA, driveB});
      expect(find.text(driveNoticeFailToast), findsOneWidget);
      // 못 옮긴 하나가 남았다고 다시 알린다.
      expect(find.text(driveNoticeBody(1)), findsOneWidget);
    });
  });

  // 태블릿(가로 800)에서 폴더 카드가 두 칸에 380×146으로 커져 폴더 셋이 화면
  // 절반을 차지했다(손님 눈 목록 7 '초', 12-24 에뮬레이터).
  group('폴더 카드 칸', () {
    SliverGridRegularTileLayout layoutOf(double width, {double scale = 1}) =>
        clipFolderGrid(textScale: scale).getLayout(SliverConstraints(
          axisDirection: AxisDirection.down,
          growthDirection: GrowthDirection.forward,
          userScrollDirection: ScrollDirection.idle,
          scrollOffset: 0,
          precedingScrollExtent: 0,
          overlap: 0,
          remainingPaintExtent: 1000,
          crossAxisExtent: width,
          crossAxisDirection: AxisDirection.right,
          viewportMainAxisExtent: 1000,
          remainingCacheExtent: 1000,
          cacheOrigin: 0,
        )) as SliverGridRegularTileLayout;

    test('폰에서는 전처럼 두 칸이다', () {
      // 화면 너비에서 양옆 16씩을 뺀 너비.
      for (final width in [320.0 - 32, 360.0 - 32, 411.0 - 32]) {
        expect(layoutOf(width).crossAxisCount, 2, reason: '$width');
      }
      expect(layoutOf(411.0 - 32).childMainAxisExtent, 72);
    });

    test('넓은 화면에서는 칸이 늘고 카드가 커지지 않는다', () {
      final tablet = layoutOf(800.0 - 32);
      expect(tablet.crossAxisCount, 3);
      expect(tablet.childCrossAxisExtent, lessThanOrEqualTo(260));
      expect(tablet.childMainAxisExtent, 72);
      expect(layoutOf(914.0 - 32).crossAxisCount, 4, reason: '눕힌 폰');
    });

    test('글씨를 키우면 그만큼 높아진다', () {
      expect(layoutOf(379, scale: 2).childMainAxisExtent, 108);
      expect(layoutOf(379, scale: 0.85).childMainAxisExtent, 72);
    });
  });
}
