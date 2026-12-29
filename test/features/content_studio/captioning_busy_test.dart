// 자동 자막이 도는 동안 진행 창을 닫아 둔 사람(손님 눈 목록 36 '피2', 12-26).
//
// 진행 창은 닫을 수 있어서, 그 뒤의 편집 화면이 틀리면 조용하다:
// - 뒤로를 눌러도 아무 일이 없거나, 나가면 만들던 자막이 사라진다
// - 영상을 바꾸거나 지우면 앞 영상의 자막이 새 영상에 들어간다(패롯은 들었다)
//
// 실행: flutter test test/features/content_studio/captioning_busy_test.dart
import 'dart:async';
import 'dart:io';

import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path_provider_platform_interface/path_provider_platform_interface.dart';
import 'package:plugin_platform_interface/plugin_platform_interface.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:video_player_platform_interface/video_player_platform_interface.dart';

import 'package:parrokit/core/shared/theme/app_theme.dart';
import 'package:parrokit/core/state/provider/clip_provider.dart';
import 'package:parrokit/core/state/provider/user_provider.dart';
import 'package:parrokit/data/local/app_database.dart';
import 'package:parrokit/data/models/user.dart';
import 'package:parrokit/features/content-studio/captioning/data/adapters/asr_engine.dart';
import 'package:parrokit/features/content-studio/captioning/data/ports/caption_draft_port.dart';
import 'package:parrokit/features/content-studio/captioning/data/usecases/generate_draft_usecase.dart';
import 'package:parrokit/features/content-studio/captioning/presentation/providers/captioning_provider.dart';
import 'package:parrokit/features/content-studio/captioning/presentation/screens/captioning_screen.dart';
import 'package:parrokit/features/content-studio/captioning/presentation/sections/file_section.dart';
import 'package:parrokit/features/content-studio/captioning/presentation/widgets/file_hero_card.dart';
import 'package:parrokit/features/content-studio/captioning/presentation/widgets/stt_progress_card.dart';

class _Wallet extends ChangeNotifier implements UserProvider {
  @override
  AppUser? get currentUser => null;

  @override
  int coins = 12;

  @override
  dynamic noSuchMethod(Invocation i) =>
      throw UnsupportedError('${i.memberName}');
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

/// 끝나지 않는 자동 자막.
class _Endless implements CaptionDraftGenerator {
  @override
  Future<DraftResult> generate({
    required String filePath,
    required int durationMs,
    void Function(int current, int total, String message)? onProgress,
  }) =>
      Completer<DraftResult>().future;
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
  @override
  Future<int?> create(DataSource dataSource) => Completer<int?>().future;
  @override
  dynamic noSuchMethod(Invocation i) => super.noSuchMethod(i);
}

void main() {
  late Directory root;
  late AppDatabase db;
  late ClipProvider clips;

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    CaptioningProvider.forgetLeft();
    root = Directory.systemTemp.createTempSync('captioning_busy');
    PathProviderPlatform.instance = _Paths(root);
    VideoPlayerPlatform.instance = _NeverOpens();
    db = AppDatabase.withExecutor(NativeDatabase.memory());
    clips = ClipProvider(db, currentUid: () => null);
  });

  tearDown(() async {
    try {
      root.deleteSync(recursive: true);
    } on FileSystemException {
      // 뒤에서 쓰던 파일이 지우는 사이에 생길 수 있다. 임시 폴더라 둔다.
    }
  });

  Future<void> settle(WidgetTester tester) async {
    for (var i = 0; i < 6; i++) {
      await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 20)));
      await tester.pump(const Duration(milliseconds: 100));
    }
  }

  /// 화면을 띄워 영상을 고르고 자동 자막을 돌려 둔다. 닫힌 횟수도 센다.
  Future<(CaptioningProvider, List<Object?>)> openBusy(
      WidgetTester tester) async {
    tester.view.physicalSize = const Size(440, 2400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    // 파형을 뽑는 ffmpeg는 테스트에 없다. 듣는 것까지만 받아 준다.
    tester.binding.defaultBinaryMessenger.setMockStreamHandler(
        const EventChannel('flutter.arthenica.com/ffmpeg_kit_event'),
        MockStreamHandler.inline(onListen: (_, __) {}));
    final closed = <Object?>[];
    await tester.pumpWidget(MultiProvider(
      providers: [
        Provider<AppDatabase>.value(value: db),
        ChangeNotifierProvider<ClipProvider>.value(value: clips),
        ChangeNotifierProvider<UserProvider>.value(value: _Wallet()),
      ],
      child: MaterialApp(
        theme: AppTheme.light,
        home: CaptioningScreen(
          onClose: (result) async => closed.add(result),
          generateDraftByEngine: {
            AsrEngine.whisper: GenerateDraftUseCase(service: _Endless()),
          },
        ),
      ),
    ));
    await settle(tester);
    addTearDown(() async {
      await tester.pumpWidget(const SizedBox());
      await tester.runAsync(() async {
        await pumpEventQueue();
        clips.dispose();
        await db.close();
      });
    });

    final vm =
        tester.element(find.byType(FileSection)).read<CaptioningProvider>();
    final video = File('${root.path}/v.mp4')..writeAsBytesSync([0, 1, 2]);
    await tester.runAsync(() async {
      unawaited(vm.setExistingFile(video.path));
      await Future<void>.delayed(const Duration(milliseconds: 100));
    });
    await settle(tester);
    expect(vm.picked, isNotNull);
    vm.durationCtl.text = '6000';
    unawaited(vm.startStt(AsrEngine.whisper));
    await settle(tester);
    expect(vm.isSttProcessing, isTrue);
    return (vm, closed);
  }

  // 전에는 나가지 않고 진행 창을 다시 보여 줬다. 긴 영상이면 다 만들 때까지 이
  // 화면에 있어야 했다. 이제 나가도 끝까지 만든다(12-29, captioning_left_test).
  testWidgets('뒤로를 누르면 묻지 않고 나간다', (tester) async {
    final (_, closed) = await openBusy(tester);

    await tester.tap(find.byTooltip('뒤로'));
    await settle(tester);

    expect(find.text('편집을 그만둘까요?'), findsNothing);
    expect(closed, [null]);
  });

  testWidgets("'자동 자막'을 다시 누르면 진행 창이 열리고, 자막 파일은 막힌다", (tester) async {
    await openBusy(tester);
    OutlinedButton button(String label) => tester.widget(find.ancestor(
        of: find.text(label),
        matching: find.byWidgetPredicate((w) => w is OutlinedButton)));
    expect(button('자막 파일').onPressed, isNull);

    await tester.ensureVisible(find.text('자동 자막'));
    await tester.tap(find.text('자동 자막'));
    await settle(tester);

    expect(find.byType(SttProgressCard), findsOneWidget);
  });

  testWidgets('영상을 지우거나 바꾸지 않는다', (tester) async {
    final (vm, _) = await openBusy(tester);
    final path = vm.picked!.path;
    final card = tester.widget<FileHeroCard>(find.byType(FileHeroCard));

    card.onRemove();
    await settle(tester);
    expect(vm.picked?.path, path);

    for (final change in [card.onPick, card.onPickFromPhotos]) {
      change();
      await settle(tester);
      expect(vm.isVideoLoading, isFalse);
      expect(vm.picked?.path, path);
    }
    expect(tester.takeException(), isNull);
  });
}
