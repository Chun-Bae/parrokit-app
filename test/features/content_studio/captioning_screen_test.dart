// 클립 만들기 화면: 제목, 저장이 막힌 까닭, 나가기(정리 잡 반복 398).
//
// 화면 테스트가 없었다(`captioning_screen` 104줄 안 돎). 틀리면 조용하다:
// - 적어 둔 것이 있는데 묻지 않고 나간다(적은 것이 사라진다)
// - 아무것도 안 했는데 '그만둘까요?'를 묻는다
// - 저장 단추가 왜 꺼졌는지 모른다
//
// 진짜 `CaptioningProvider`(진짜 ClipProvider·메모리 DB)로 띄운다.
//
// 실행: flutter test test/features/content_studio/captioning_screen_test.dart
import 'dart:async';
import 'dart:io';

import 'package:drift/drift.dart' show Value;
import 'package:drift/native.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path_provider_platform_interface/path_provider_platform_interface.dart';
import 'package:plugin_platform_interface/plugin_platform_interface.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:video_player_platform_interface/video_player_platform_interface.dart';

import 'package:parrokit/core/shared/theme/app_theme.dart';
import 'package:parrokit/core/shared/utils/show_toast.dart';
import 'package:parrokit/core/state/provider/clip_provider.dart';
import 'package:parrokit/core/state/provider/user_provider.dart';
import 'package:parrokit/data/models/user.dart';
import 'package:parrokit/data/local/app_database.dart';
import 'package:parrokit/features/content-studio/captioning/domain/validators/clip_validator.dart';
import 'package:parrokit/features/content-studio/captioning/presentation/providers/captioning_provider.dart';
import 'package:parrokit/features/content-studio/captioning/presentation/screens/captioning_screen.dart';
import 'package:parrokit/features/content-studio/captioning/presentation/sections/file_section.dart';
import 'package:parrokit/features/content-studio/hub/presentation/studio_hub_provider.dart';

import '../../support/delete_busy_folder.dart';

class _Wallet extends ChangeNotifier implements UserProvider {
  @override
  AppUser? get currentUser => null;

  @override
  int coins = 12;

  @override
  dynamic noSuchMethod(Invocation i) =>
      throw UnsupportedError('${i.memberName}');
}

/// [until]이 끝나면 아무것도 고르지 않고 닫는 고르기 창.
class _Waits extends FilePicker {
  _Waits(this.until);
  final Future<void> until;

  @override
  Future<FilePickerResult?> pickFiles({
    String? dialogTitle,
    String? initialDirectory,
    FileType type = FileType.any,
    List<String>? allowedExtensions,
    Function(FilePickerStatus)? onFileLoading,
    bool allowCompression = false,
    int compressionQuality = 0,
    bool allowMultiple = false,
    bool withData = false,
    bool withReadStream = false,
    bool lockParentWindow = false,
    bool readSequential = false,
  }) async {
    await until;
    return null;
  }

  @override
  Future<bool?> clearTemporaryFiles() async => true;
}

class _Paths extends PathProviderPlatform with MockPlatformInterfaceMixin {
  _Paths(this.root);
  final Directory root;

  @override
  Future<String?> getApplicationDocumentsPath() async => root.path;
  @override
  Future<String?> getApplicationSupportPath() async => root.path;
  @override
  Future<String?> getTemporaryPath() async => root.path;
}

/// 영상은 여는 중에 머문다. 여기서는 재생하지 않는다.
class _NeverOpens extends VideoPlayerPlatform with MockPlatformInterfaceMixin {
  @override
  Future<void> init() async {}
  @override
  Future<void> setMixWithOthers(bool mixWithOthers) async {}
  @override
  Future<int?> createWithOptions(VideoCreationOptions options) =>
      Completer<int?>().future;
}

void main() {
  late Directory root;
  late AppDatabase db;
  late ClipProvider clips;

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    root = Directory.systemTemp.createTempSync('captioning_screen');
    PathProviderPlatform.instance = _Paths(root);
    VideoPlayerPlatform.instance = _NeverOpens();
    db = AppDatabase.withExecutor(NativeDatabase.memory());
    clips = ClipProvider(db, currentUid: () => null);
  });

  tearDown(() => deleteBusyFolder(root));

  /// 화면을 띄우고 닫을 때 돌려받은 것을 적는다.
  Future<List<Object?>> open(
    WidgetTester tester, {
    bool showAppBar = true,
    String? folder,
    int? clipId,
    StudioHubProvider? hub,
    bool withOnClose = true,
  }) async {
    tester.view.physicalSize = const Size(440, 2400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final closed = <Object?>[];
    await tester.pumpWidget(MultiProvider(
      providers: [
        Provider<AppDatabase>.value(value: db),
        ChangeNotifierProvider<ClipProvider>.value(value: clips),
        ChangeNotifierProvider<UserProvider>.value(value: _Wallet()),
        if (hub != null)
          ChangeNotifierProvider<StudioHubProvider>.value(value: hub),
      ],
      child: MaterialApp(
        theme: AppTheme.light,
        scaffoldMessengerKey: scaffoldMessengerKey,
        home: CaptioningScreen(
          showAppBar: showAppBar,
          initialCollectionName: folder,
          clipId: clipId,
          onClose: withOnClose ? (result) async => closed.add(result) : null,
        ),
      ),
    ));
    for (var i = 0; i < 4; i++) {
      await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 20)));
      await tester.pump(const Duration(milliseconds: 100));
    }
    addTearDown(() async {
      await tester.pumpWidget(const SizedBox());
      await tester.runAsync(() async {
        await pumpEventQueue();
        clips.dispose();
        await db.close();
      });
    });
    return closed;
  }

  ElevatedButton saveButton(WidgetTester tester) =>
      tester.widget<ElevatedButton>(find.ancestor(
          of: find.text('저장'), matching: find.byType(ElevatedButton)));

  String? blockedReason(WidgetTester tester) {
    final found = find.byKey(const ValueKey('save-blocked-reason'));
    return found.evaluate().isEmpty ? null : tester.widget<Text>(found).data;
  }

  Future<void> back(WidgetTester tester) async {
    await tester.tap(find.byTooltip('뒤로'));
    await tester.pumpAndSettle();
  }

  CaptioningProvider provider(WidgetTester tester) =>
      tester.element(find.byType(FileSection)).read<CaptioningProvider>();

  Future<void> settle(WidgetTester tester) async {
    for (var i = 0; i < 6; i++) {
      await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 20)));
      await tester.pump(const Duration(milliseconds: 100));
    }
  }

  Future<void> pickVideo(WidgetTester tester) async {
    // 파형을 뽑는 ffmpeg는 테스트에 없다. 듣는 것까지만 받아 준다.
    tester.binding.defaultBinaryMessenger.setMockStreamHandler(
        const EventChannel('flutter.arthenica.com/ffmpeg_kit_event'),
        MockStreamHandler.inline(onListen: (_, __) {}));
    final video = File('${root.path}/v.mp4')..writeAsBytesSync([0, 1, 2]);
    final vm = provider(tester);
    await tester.runAsync(() async {
      unawaited(vm.setExistingFile(video.path));
      await Future<void>.delayed(const Duration(milliseconds: 100));
    });
    await settle(tester);
    expect(vm.picked, isNotNull);
  }

  /// 영상을 골랐다 빼서 적는 칸만 남긴다.
  Future<void> showForm(WidgetTester tester) async {
    await pickVideo(tester);
    provider(tester).removePicked();
    await settle(tester);
    expect(provider(tester).picked, isNull);
  }

  Future<void> typeTitle(WidgetTester tester, String title) async {
    final field = find.descendant(
        of: find
            .ancestor(of: find.text('클립 제목 *'), matching: find.byType(Row))
            .first,
        matching: find.byType(TextField));
    await tester.enterText(field, title);
    await tester.pump();
  }

  group('처음 열었을 때', () {
    testWidgets('새 클립 제목과 남은 패롯이 보인다', (tester) async {
      await open(tester);

      expect(find.text('새 클립'), findsOneWidget);
      expect(find.text('12'), findsOneWidget);
      expect(find.text('영상 고르기'), findsOneWidget);
    });

    // 전에는 폴더·제목·태그 칸과 꺼진 저장이 처음부터 다 보여, 무엇부터 할지
    // 몰랐다(12-29).
    testWidgets('영상을 고르기 전에는 고르는 단추만 있고, 고르면 적는 칸이 나온다', (tester) async {
      await open(tester);
      expect(find.text('사진에서 고르기'), findsOneWidget);
      expect(find.text('파일에서 고르기'), findsOneWidget);
      for (final later in ['클립 제목 *', '폴더 *', '태그', '저장']) {
        expect(find.text(later), findsNothing, reason: later);
      }

      await pickVideo(tester);
      for (final later in ['클립 제목 *', '폴더 *', '태그', '저장']) {
        expect(find.text(later), findsOneWidget, reason: later);
      }
    });

    testWidgets('영상을 빼도 적던 칸은 남고, 아무것도 안 적었으면 묻지 않는다', (tester) async {
      final closed = await open(tester);
      await showForm(tester);
      expect(find.text('클립 제목 *'), findsOneWidget);

      await back(tester);
      expect(find.text('편집을 그만둘까요?'), findsNothing);
      expect(closed, [null]);
    });

    // 큰 영상은 폰이 베끼는 데 한참 걸린다. 그동안 제목을 적을 수 있어야 한다.
    testWidgets('영상을 불러오는 동안에도 적을 수 있다', (tester) async {
      await open(tester);
      final slow = Completer<void>();
      final vm = provider(tester);
      FilePicker.platform = _Waits(slow.future);
      unawaited(vm.pickFromSandbox());
      tester.binding
        ..handleAppLifecycleStateChanged(AppLifecycleState.inactive)
        ..handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await settle(tester);
      expect(vm.isVideoLoading, isTrue);
      expect(find.text('클립 제목 *'), findsOneWidget);

      // 고르지 않고 돌아오면 처음 모습으로 돌아간다.
      slow.complete();
      await settle(tester);
      expect(vm.isVideoLoading, isFalse);
      expect(find.text('클립 제목 *'), findsNothing);
    });

    testWidgets('영상이 없어 저장이 꺼져 있고, 단추 아래에 까닭을 적는다', (tester) async {
      await open(tester);
      await showForm(tester);

      expect(saveButton(tester).onPressed, isNull);
      expect(blockedReason(tester), ClipValidator.noFileMessage);
    });

    testWidgets('허브 안에서는 화면의 앱바를 그리지 않는다', (tester) async {
      await open(tester, showAppBar: false);

      expect(find.text('새 클립'), findsNothing);
      expect(find.byTooltip('뒤로'), findsNothing);
      expect(find.text('영상 고르기'), findsOneWidget);
    });
  });

  // 전에는 '저장'이 맨 아래에만 있어, 자막 한 글자를 고쳐도 폴더와 태그를 지나
  // 끝까지 내려가야 했다(12-29 아이폰).
  group('고치러 들어온 클립의 저장', () {
    Future<int> seedClip(WidgetTester tester, {bool inFolder = true}) async {
      tester.binding.defaultBinaryMessenger.setMockStreamHandler(
          const EventChannel('flutter.arthenica.com/ffmpeg_kit_event'),
          MockStreamHandler.inline(onListen: (_, __) {}));
      final video = File('${root.path}/v.mp4')..writeAsBytesSync([0, 1, 2]);
      return (await tester.runAsync(() async {
        final folder = inFolder
            ? await db
                .into(db.collections)
                .insert(CollectionsCompanion.insert(name: '여행'))
            : null;
        final id = await db.into(db.clips).insert(ClipsCompanion.insert(
            title: '도쿄',
            filePath: video.path,
            durationMs: 3000,
            collectionId: Value(folder)));
        await db.into(db.segments).insert(SegmentsCompanion.insert(
            clipId: id,
            startMs: 0,
            endMs: 1000,
            original: 'hi',
            pron: '',
            trans: '안녕'));
        return id;
      }))!;
    }

    VoidCallback? topSave(WidgetTester tester) => tester
        .widget<TextButton>(find.descendant(
            of: find.byType(AppBar), matching: find.byType(TextButton)))
        .onPressed;

    /// 영상까지 다 불러올 때까지 기다린다. 컴퓨터가 바쁘면 늦고, 그동안은 화면이
    /// 짧아 폴더 칸이 이미 보인다.
    Future<List<Object?>> openEdit(WidgetTester tester, int clipId) async {
      final closed = await open(tester, clipId: clipId);
      final vm = provider(tester);
      for (var i = 0; i < 40; i++) {
        await settle(tester);
        if (vm.picked != null && !vm.isLoadingForEdit) break;
      }
      expect(vm.picked, isNotNull);
      return closed;
    }

    testWidgets('위쪽에 하나만 있고, 바꾼 것이 있을 때만 켜진다', (tester) async {
      final closed = await openEdit(tester, await seedClip(tester));
      expect(find.text('클립 편집'), findsOneWidget);
      expect(find.text('저장'), findsOneWidget);
      expect(find.text('12'), findsNothing, reason: '남은 패롯은 자동 자막 창에서');
      expect(topSave(tester), isNull);

      final vm = provider(tester);
      vm.segmentForms.first.koCtl.text = '안녕하세요';
      await tester.pump();
      expect(topSave(tester), isNotNull);
      vm.segmentForms.first.koCtl.text = '안녕';
      await tester.pump();
      expect(topSave(tester), isNull);
      // '추가'를 안 누른 태그도 저장된다.
      vm.tagsCtl.text = '여름';
      await tester.pump();
      expect(topSave(tester), isNotNull);

      await tester.tap(find.text('저장'));
      // 컴퓨터가 바쁘면 저장이 오래 걸린다. 끝나면 바로 나온다.
      for (var i = 0; i < 40 && closed.isEmpty; i++) {
        await settle(tester);
      }
      expect(closed, [true]);
      final tags = await tester.runAsync(() => db.select(db.tags).get());
      expect(tags!.single.name, '여름');
    });

    testWidgets('막히면 까닭을 말하고 적을 칸으로 데려간다', (tester) async {
      final closed =
          await openEdit(tester, await seedClip(tester, inFolder: false));
      tester.view.physicalSize = const Size(440, 500);
      await settle(tester);
      provider(tester).segmentForms.first.koCtl.text = '안녕하세요';
      await tester.pump();
      // 위의 영상 칸이 다 자라야 폴더 칸이 화면 밖으로 밀린다. 컴퓨터가 바쁘면
      // 늦다.
      final folder = find.text('폴더 *').hitTestable();
      for (var i = 0; i < 40 && folder.evaluate().isNotEmpty; i++) {
        await settle(tester);
      }
      expect(folder, findsNothing);

      await tester.tap(find.text('저장'));
      await settle(tester);
      expect(closed, isEmpty);
      expect(find.text(ClipValidator.noFolderMessage), findsOneWidget);
      expect(find.text('폴더 *').hitTestable(), findsOneWidget);
    });
  });

  group('나가기', () {
    testWidgets('아무것도 안 했으면 묻지 않고 닫는다', (tester) async {
      final closed = await open(tester);
      await back(tester);

      expect(find.text('편집을 그만둘까요?'), findsNothing);
      expect(closed, [null]);
    });

    testWidgets('영상만 골랐으면 묻지 않고 닫는다', (tester) async {
      final closed = await open(tester);
      await pickVideo(tester);
      await back(tester);

      expect(find.text('편집을 그만둘까요?'), findsNothing);
      expect(closed, [null]);
    });

    // 닫을 몫(onClose)이 없고 더 돌아갈 화면도 없으면(맨 아래 화면) 아무것도
    // 하지 않는다. `context.mounted && canPop()`을 `||`로 바꿔도 통과했다(정리
    // 잡 반복 676) - 그러면 맨 아래 화면을 꺼내 빈 화면이 된다.
    testWidgets('돌아갈 화면이 없으면 닫지 않는다', (tester) async {
      await open(tester, withOnClose: false);
      await back(tester);

      expect(find.text('새 클립'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('정해 두고 들어온 폴더는 건드린 것으로 치지 않는다', (tester) async {
      final closed = await open(tester, folder: '여행');
      await back(tester);

      expect(find.text('편집을 그만둘까요?'), findsNothing);
      expect(closed, [null]);
    });

    testWidgets('제목을 적었으면 묻고, 계속 편집을 고르면 머문다', (tester) async {
      final closed = await open(tester);
      await showForm(tester);
      await typeTitle(tester, '도쿄 여행');
      await back(tester);

      expect(find.text('편집을 그만둘까요?'), findsOneWidget);
      expect(find.text('지금 나가면 적은 내용이 모두 사라져요.'), findsOneWidget);
      await tester.tap(find.text('계속 편집'));
      await tester.pumpAndSettle();

      expect(closed, isEmpty);
      expect(find.text('도쿄 여행'), findsOneWidget);
    });

    testWidgets('물음에 나가기를 고르면 닫는다', (tester) async {
      final closed = await open(tester);
      await showForm(tester);
      await typeTitle(tester, '도쿄 여행');
      await back(tester);
      await tester.tap(find.text('나가기'));
      await tester.pumpAndSettle();

      expect(closed, [null]);
    });

    testWidgets('물음을 그냥 닫으면 머문다', (tester) async {
      final closed = await open(tester);
      await showForm(tester);
      await typeTitle(tester, '도쿄 여행');
      await back(tester);
      await tester.tapAt(const Offset(20, 20));
      await tester.pumpAndSettle();

      expect(closed, isEmpty);
    });

    testWidgets('시스템 뒤로가기도 같은 물음을 거친다', (tester) async {
      final closed = await open(tester);
      await showForm(tester);
      await typeTitle(tester, '도쿄 여행');
      final popped = await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();

      expect(popped, isTrue, reason: '화면이 뒤로가기를 받아 직접 처리한다');
      expect(find.text('편집을 그만둘까요?'), findsOneWidget);
      expect(closed, isEmpty);
    });
  });

  // 허브(스튜디오 탭) 안에서 열리면, 허브가 나갈 때 물을지 정하도록 '만든 것이
  // 있는지'를 알려 준다(정리 잡 반복 485). 깨지면 적어 둔 것이 있는데 허브를
  // 묻지 않고 나가거나, 아무것도 안 했는데 묻는다.
  group('허브에 알리기', () {
    testWidgets('아무것도 안 했으면 없다고, 제목을 적으면 있다고 알린다', (tester) async {
      final hub = StudioHubProvider();
      addTearDown(hub.dispose);
      await open(tester, showAppBar: false, hub: hub);
      expect(hub.hasUnsavedWork, isFalse);

      await showForm(tester);
      expect(hub.hasUnsavedWork, isFalse);
      await typeTitle(tester, '첫 클립');
      expect(hub.hasUnsavedWork, isTrue);
    });
  });
}
