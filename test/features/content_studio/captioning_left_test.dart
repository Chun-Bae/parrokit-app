// 자동 자막을 만드는 중에 화면을 나가도 끝까지 만든다(12-29).
//
// 전에는 다 만들 때까지 뒤로를 막았다. 이제 묻지 않고 나가고, 다 만들면 알림의
// '보기'로 자막이 채워진 그 화면에 돌아온다.
//
// 실행: flutter test test/features/content_studio/captioning_left_test.dart
import 'dart:async';
import 'dart:io';

import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:parrokit/core/app/router/app_router.dart';
import 'package:parrokit/core/shared/theme/app_theme.dart';
import 'package:parrokit/core/shared/utils/show_toast.dart';
import 'package:parrokit/core/state/provider/clip_provider.dart';
import 'package:parrokit/core/state/provider/user_provider.dart';
import 'package:parrokit/data/local/app_database.dart';
import 'package:parrokit/data/models/user.dart';
import 'package:parrokit/features/content-studio/captioning/data/adapters/asr_engine.dart';
import 'package:parrokit/features/content-studio/captioning/data/constants/edit_strings.dart';
import 'package:parrokit/features/content-studio/captioning/data/ports/caption_draft_port.dart';
import 'package:parrokit/features/content-studio/captioning/data/usecases/generate_draft_usecase.dart';
import 'package:parrokit/features/content-studio/captioning/domain/models/clip_form_data.dart';
import 'package:parrokit/features/content-studio/captioning/presentation/providers/captioning_provider.dart';
import 'package:parrokit/features/content-studio/captioning/presentation/screens/captioning_screen.dart';
import 'package:parrokit/features/content-studio/captioning/presentation/sections/file_section.dart';
import 'package:parrokit/features/content-studio/captioning/presentation/widgets/stt_progress_card.dart';
import 'package:path_provider_platform_interface/path_provider_platform_interface.dart';
import 'package:plugin_platform_interface/plugin_platform_interface.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:video_player_platform_interface/video_player_platform_interface.dart';

import '../../support/delete_busy_folder.dart';

class _User extends ChangeNotifier implements UserProvider {
  @override
  AppUser? get currentUser => const AppUser(id: 'me', parrots: 12);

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

/// [done]이 끝날 때 끝나는 자동 자막.
class _Later implements CaptionDraftGenerator {
  final done = Completer<DraftResult>();

  @override
  Future<DraftResult> generate({
    required String filePath,
    required int durationMs,
    void Function(int current, int total, String message)? onProgress,
  }) =>
      done.future;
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
  late _Later draft;

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    CaptioningProvider.forgetLeft();
    root = Directory.systemTemp.createTempSync('captioning_left');
    PathProviderPlatform.instance = _Paths(root);
    VideoPlayerPlatform.instance = _NeverOpens();
    db = AppDatabase.withExecutor(NativeDatabase.memory());
    clips = ClipProvider(db, currentUid: () => null);
  });

  tearDown(() async {
    CaptioningProvider.forgetLeft();
    await deleteBusyFolder(root);
  });

  Future<void> settle(WidgetTester tester) async {
    for (var i = 0; i < 8; i++) {
      await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 20)));
      await tester.pump(const Duration(milliseconds: 100));
    }
  }

  /// 앞 알림이 내려가고 새 알림이 다 올라올 때까지. 진행 상태도 2초 뒤에 처음으로
  /// 돌아간다.
  Future<void> finished(WidgetTester tester) async {
    for (var i = 0; i < 3; i++) {
      await settle(tester);
    }
  }

  CaptioningProvider provider(WidgetTester tester) =>
      tester.element(find.byType(FileSection)).read<CaptioningProvider>();

  bool making() => find.byType(CaptioningScreen).evaluate().isNotEmpty;

  /// 영상을 골라 자동 자막을 돌리고 뒤로 나온 데까지.
  Future<CaptioningProvider> leaveWhileMaking(WidgetTester tester) async {
    tester.view.physicalSize = const Size(440, 2400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    // 파형을 뽑는 ffmpeg는 테스트에 없다. 듣는 것까지만 받아 준다.
    tester.binding.defaultBinaryMessenger.setMockStreamHandler(
        const EventChannel('flutter.arthenica.com/ffmpeg_kit_event'),
        MockStreamHandler.inline(onListen: (_, __) {}));
    draft = _Later();
    final router = GoRouter(navigatorKey: rootNavigatorKey, routes: [
      GoRoute(
        path: '/',
        builder: (_, __) => Scaffold(
          body: Builder(
            builder: (context) => TextButton(
              onPressed: () => context.push('/clips/create'),
              child: const Text('새로'),
            ),
          ),
        ),
      ),
      GoRoute(
        path: '/clips/create',
        builder: (_, __) => CaptioningScreen(generateDraftByEngine: {
          AsrEngine.whisper: GenerateDraftUseCase(service: draft),
        }),
      ),
    ]);
    await tester.pumpWidget(MultiProvider(
      providers: [
        Provider<AppDatabase>.value(value: db),
        ChangeNotifierProvider<ClipProvider>.value(value: clips),
        ChangeNotifierProvider<UserProvider>.value(value: _User()),
      ],
      child: MaterialApp.router(
        theme: AppTheme.light,
        scaffoldMessengerKey: scaffoldMessengerKey,
        routerConfig: router,
      ),
    ));
    addTearDown(() async {
      await tester.pumpWidget(const SizedBox());
      await tester.runAsync(() async {
        await pumpEventQueue();
        clips.dispose();
        await db.close();
      });
      router.dispose();
    });
    await tester.tap(find.text('새로'));
    await settle(tester);

    final vm = provider(tester);
    final video = File('${root.path}/v.mp4')..writeAsBytesSync([0, 1, 2]);
    await tester.runAsync(() async {
      unawaited(vm.setExistingFile(video.path));
      await Future<void>.delayed(const Duration(milliseconds: 100));
    });
    await settle(tester);
    vm.durationCtl.text = '6000';
    unawaited(vm.startStt(AsrEngine.whisper));
    await settle(tester);
    expect(vm.isSttProcessing, isTrue);

    await tester.tap(find.byTooltip('뒤로'));
    await settle(tester);
    expect(making(), isFalse);
    return vm;
  }

  DraftResult made() => const DraftResult(segments: [
        SegmentInput(
            start: '00:00.000',
            end: '00:02.000',
            original: 'Hello.',
            pron: '',
            ko: '안녕'),
      ], coinCost: 1);

  testWidgets('나갈 때 알리고, 다 되면 보기로 자막이 채워진 화면에 온다', (tester) async {
    final vm = await leaveWhileMaking(tester);
    expect(find.text('편집을 그만둘까요?'), findsNothing);
    expect(find.text(captionsKeepGoingMessage), findsOneWidget);

    draft.done.complete(made());
    await finished(tester);
    expect(find.text('자막 생성 완료! (1패롯 소모)'), findsOneWidget);
    await tester.tap(find.text('보기'));
    await settle(tester);

    expect(tester.takeException(), isNull);
    expect(making(), isTrue);
    expect(identical(provider(tester), vm), isTrue);
    expect(vm.picked, isNotNull);
    expect(vm.segmentForms.single.originalCtl.text, 'Hello.');
    expect(find.byType(SttProgressCard), findsNothing);

    // 패롯을 쓴 자막이 있으니 이제는 나갈 때 묻는다.
    await tester.tap(find.byTooltip('뒤로'));
    await settle(tester);
    expect(find.text('편집을 그만둘까요?'), findsOneWidget);
    await tester.tap(find.text('나가기'));
    await settle(tester);
    expect(making(), isFalse);

    await tester.tap(find.text('새로'));
    await settle(tester);
    expect(identical(provider(tester), vm), isFalse, reason: '버린 것은 안 나온다');
    expect(provider(tester).picked, isNull);
  });

  testWidgets('다 되기 전에 다시 열면 진행 창이 보이고, 되면 닫힌다', (tester) async {
    final vm = await leaveWhileMaking(tester);
    await tester.tap(find.text('새로'));
    await settle(tester);
    expect(identical(provider(tester), vm), isTrue);
    expect(find.byType(SttProgressCard), findsOneWidget);

    draft.done.complete(made());
    await finished(tester);
    expect(find.byType(SttProgressCard), findsNothing);
    expect(find.text('보기'), findsNothing, reason: '이미 그 화면이다');
    expect(vm.segmentForms.single.koCtl.text, '안녕');
    expect(making(), isTrue);
  });

  testWidgets('못 만들었으면 까닭을 알리고, 열기로 고른 영상이 그대로인 화면에 온다', (tester) async {
    final vm = await leaveWhileMaking(tester);
    draft.done.completeError(StateError('x'));
    await finished(tester);
    expect(find.text(EditStrings.sttFailedMessage), findsOneWidget);
    await tester.tap(find.text('열기'));
    await settle(tester);
    expect(identical(provider(tester), vm), isTrue);
    expect(vm.picked, isNotNull);
  });

  testWidgets('다른 계정이나 다른 클립에는 이어 쓰지 않는다', (tester) async {
    final vm = await leaveWhileMaking(tester);
    expect(CaptioningProvider.takeLeft(null, 'other'), isNull);
    expect(CaptioningProvider.takeLeft(7, 'me'), isNull);
    expect(identical(CaptioningProvider.takeLeft(null, 'me'), vm), isTrue);
    expect(CaptioningProvider.takeLeft(null, 'me'), isNull);
  });
}
