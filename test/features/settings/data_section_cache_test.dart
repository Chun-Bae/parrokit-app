// 저장 용량 창의 임시 파일 정리(정리 잡 반복 345, 12-28에 자리를 옮김).
//
// 전에는 더보기 '데이터' 칸의 '임시 파일' 칸이 했다. 같은 숫자가 저장 용량 창
// 에도 있어 정리를 그 창으로 모았다(군더더기 덜기, 12-28). 이 단추는 앱의 임시
// 폴더를 **비운다.** 깨지면 조용하다 - 취소했는데 지워지거나, 못 지운 것이
// 남았는데 '정리했어요'라고 하거나(용량이 그대로라 고장으로 보인다, 5차 566),
// 정리하는 동안 또 눌린다.
//
// 재고 지우는 일은 진짜 `CacheService`가 가짜 임시 폴더에서 한다.
//
// 실행: flutter test test/features/settings/data_section_cache_test.dart
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:parrokit/core/infrastructure/services/cache_service.dart';
import 'package:parrokit/core/shared/theme/app_theme.dart';
import 'package:parrokit/core/shared/utils/format_bytes.dart';
import 'package:parrokit/core/shared/utils/show_toast.dart';
import 'package:parrokit/core/state/provider/clip_provider.dart';
import 'package:parrokit/features/settings/more/presentation/sections/data_section.dart';
import 'package:parrokit/features/settings/more/presentation/sections/remote_storage_section.dart';
import 'package:parrokit/features/settings/subscription/domain/subscription_tier.dart';
import 'package:parrokit/features/settings/subscription/presentation/providers/subscription_provider.dart';
import 'package:path_provider_platform_interface/path_provider_platform_interface.dart';
import 'package:plugin_platform_interface/plugin_platform_interface.dart';
import 'package:provider/provider.dart';

class _Paths extends PathProviderPlatform with MockPlatformInterfaceMixin {
  _Paths(this.temp);
  final String temp;
  @override
  Future<String?> getTemporaryPath() async => temp;
}

class _Clips extends ChangeNotifier implements ClipProvider {
  int usageRefreshes = 0;

  @override
  int localStorageUsedBytes = 0;
  @override
  int cachedRemoteClipCount = 3;
  @override
  int cachedRemoteStorageUsedBytes = 5 * 1024 * 1024;
  @override
  int get serverStorageUsedBytes => 0;
  @override
  bool get hasGoogleDriveLinked => false;
  @override
  Future<void> refreshStorageUsage() async => usageRefreshes++;

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _Sub extends ChangeNotifier implements SubscriptionProvider {
  @override
  SubscriptionTier get tier => SubscriptionTier.free;
  @override
  int? get storageUsedBytes => null;

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  late Directory root;
  late Directory temp;
  late _Clips clips;

  setUp(() async {
    root = await Directory.systemTemp.createTemp('data_section');
    temp = Directory('${root.path}/Caches')..createSync();
    PathProviderPlatform.instance = _Paths(temp.path);
    CacheService.instance.sizeBytes.value = null;
    clips = _Clips();
  });

  tearDown(() async {
    CacheService.instance.sizeBytes.value = null;
    // 못 지우게 막아 둔 폴더가 있으면 풀고 치운다.
    Process.runSync('chmod', ['-R', 'u+w', root.path]);
    await root.delete(recursive: true);
  });

  void file(String rel, int bytes) => File('${temp.path}/$rel')
    ..createSync(recursive: true)
    ..writeAsBytesSync(List.filled(bytes, 1));

  /// 진짜 파일 일을 기다린다. 위젯 테스트의 가짜 시계 안에서 시작한 파일 일은
  /// 진짜 시계를 잠깐 돌려야 끝나고, 그 뒤를 잇는 코드는 pump에서 돈다. 재고
  /// 지우는 일은 그런 걸음이 여럿이라 [done]이 참이 될 때까지 번갈아 돌린다
  /// (기계가 바쁘면 오래 걸리므로 횟수가 아니라 끝났는지를 본다).
  Future<void> settleIo(WidgetTester tester, bool Function() done) async {
    for (var i = 0; i < 400 && !done(); i++) {
      await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 10)));
      await tester.pump();
    }
    expect(done(), isTrue, reason: '파일 일이 끝나지 않았다');
    // 끝난 것을 듣고 다시 그리라고 한 것은 다음 pump에서 그려진다.
    await tester.pump();
  }

  /// 임시 파일 크기를 다 쟀는지.
  bool measured() => CacheService.instance.sizeBytes.value != null;

  Future<void> open(WidgetTester tester) async {
    tester.view.physicalSize = const Size(800, 1400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(MultiProvider(
      providers: [
        ChangeNotifierProvider<ClipProvider>.value(value: clips),
        ChangeNotifierProvider<SubscriptionProvider>.value(value: _Sub()),
      ],
      child: MaterialApp(
        theme: AppTheme.light,
        scaffoldMessengerKey: scaffoldMessengerKey,
        home: const Scaffold(
            body: SingleChildScrollView(child: RemoteStorageDetails())),
      ),
    ));
    await settleIo(tester, measured);
  }

  final clearButton = find.byKey(const ValueKey('storage-clear-cache'));

  /// '임시 파일 정리'를 누르고 묻는 창에서 정리까지 누른다. 묻는 창이 다 닫힌
  /// 데까지(0.25초) 간다 - 그 뒤 0.5초 기다림은 아직 안 끝났다.
  Future<void> confirmClear(WidgetTester tester) async {
    await tester.tap(clearButton);
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('clear-cache-confirm')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 250));
  }

  /// 누른 뒤의 0.5초 기다림과 파일 지우기가 끝날 때까지.
  Future<void> finishClear(WidgetTester tester) async {
    await tester.pump(const Duration(milliseconds: 400));
    await settleIo(tester, () => find.text('정리 중').evaluate().isEmpty);
    await tester.pump();
  }

  testWidgets('열면 임시 파일을 재서 칩에 적고, 받아 둔 영상의 용량도 적는다', (tester) async {
    file('a.wav', 1024);
    file('stt/b.mp4', 2048);
    await open(tester);

    expect(find.text('임시 파일 ${formatBytes(3072)}'), findsOneWidget);
    expect(
        find.text('받아 둔 영상 ${formatBytes(5 * 1024 * 1024)}'), findsOneWidget);
    // 기기 숫자는 칩 셋을 더한 것이다.
    expect(find.text(formatBytes(5 * 1024 * 1024 + 3072)), findsOneWidget);
  });

  // 받아 둔 영상이 없으면 그 화면에는 볼 것이 없다.
  testWidgets('받아 둔 영상이 있을 때만 보러 가는 단추를 둔다', (tester) async {
    await open(tester);
    expect(find.byKey(const ValueKey('storage-open-cached')), findsOneWidget);

    clips
      ..cachedRemoteClipCount = 0
      ..cachedRemoteStorageUsedBytes = 0
      ..notifyListeners();
    await tester.pump();
    expect(find.byKey(const ValueKey('storage-open-cached')), findsNothing);
    expect(clearButton, findsOneWidget);
  });

  // 더보기 '데이터' 칸에는 '받아 둔 영상'과 '임시 파일' 칸이 따로 있었다. 같은
  // 숫자가 저장 용량 창에도 있어 뺐다(군더더기 덜기, 12-28).
  testWidgets('더보기 데이터 칸에는 그 두 칸이 없고, 보일 때 용량을 다시 재게 한다', (tester) async {
    await tester.pumpWidget(ChangeNotifierProvider<ClipProvider>.value(
      value: clips,
      child: MaterialApp(
        theme: AppTheme.light,
        home: const Scaffold(body: DataSection()),
      ),
    ));
    await tester.pump();

    expect(find.text('백업'), findsOneWidget);
    expect(find.text('불러오기'), findsOneWidget);
    expect(find.text('저장 용량'), findsOneWidget);
    expect(find.text('받아 둔 영상'), findsNothing);
    expect(find.text('임시 파일'), findsNothing);
    expect(clips.usageRefreshes, 1);
  });

  testWidgets('얼마를 정리하는지 묻고, 취소하면 지우지 않는다', (tester) async {
    file('a.wav', 1024);
    await open(tester);
    await tester.tap(clearButton);
    await tester.pumpAndSettle();

    expect(find.textContaining('정리할 용량: ${formatBytes(1024)}'), findsOneWidget);

    await tester.tap(find.text('취소'));
    await tester.pumpAndSettle();
    // 지우는 일이 뒤늦게라도 시작되지 않았는지 본다. 0.5초 기다림을 넘기고,
    // 시작됐다면 파일이 지워질 만큼 진짜 시계와 pump를 번갈아 돌린다.
    await tester.pump(const Duration(seconds: 1));
    for (var i = 0; i < 40; i++) {
      await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 10)));
      await tester.pump();
    }

    expect(File('${temp.path}/a.wav').existsSync(), isTrue);
    expect(find.text(cacheClearedMessage), findsNothing);
  });

  testWidgets('정리를 누르면 임시 폴더를 비우고 정리했다고 알린다', (tester) async {
    file('a.wav', 1024);
    file('stt/b.mp4', 2048);
    await open(tester);
    await confirmClear(tester);
    await finishClear(tester);

    expect(temp.listSync(), isEmpty);
    expect(temp.existsSync(), isTrue, reason: '폴더 자체는 남긴다');
    expect(find.text(cacheClearedMessage), findsOneWidget);
    // 알림이 창에 가려도 줄어든 숫자로 알 수 있다.
    expect(find.text('임시 파일 ${formatBytes(0)}'), findsOneWidget);
    // 더 지울 것이 없으니 단추는 꺼진다.
    expect(tester.widget<TextButton>(clearButton).onPressed, isNull);
  });

  // 다 못 지웠는데 '정리했어요'만 띄우면 용량이 그대로인 것을 보고 고장으로
  // 여긴다(5차 566).
  testWidgets('못 지운 것이 남으면 정리했다고 하지 않고 남겼다고 알린다', (tester) async {
    file('a.wav', 1024);
    file('busy/in-use.pcm', 4096);
    // 폴더를 읽기 전용으로 두면 안의 파일을 지울 수 없다(쓰는 중인 파일 흉내).
    // (위젯 테스트 안에서는 기다리는 Process.run이 끝나지 않아 runSync를 쓴다.)
    Process.runSync('chmod', ['555', '${temp.path}/busy']);
    await open(tester);
    await confirmClear(tester);
    await finishClear(tester);

    expect(File('${temp.path}/a.wav').existsSync(), isFalse);
    expect(File('${temp.path}/busy/in-use.pcm').existsSync(), isTrue);
    // 알림과 기기 칸의 설명 자리, 두 곳에 적는다. 알림은 진짜 화면에서는 이 창
    // 뒤에 깔려 안 보인다(12-28).
    expect(find.text(cacheClearPartialMessage), findsNWidgets(2));
    expect(find.text(cacheClearedMessage), findsNothing);
    expect(find.text('임시 파일 ${formatBytes(4096)}'), findsOneWidget);
    expect(tester.widget<TextButton>(clearButton).onPressed, isNotNull,
        reason: '남은 것이 있으니 다시 누를 수 있다');
  });

  testWidgets('정리하는 동안에는 "정리 중"이라 적고 다시 눌리지 않는다', (tester) async {
    file('a.wav', 1024);
    await open(tester);
    await confirmClear(tester);

    expect(find.text('정리 중'), findsOneWidget);
    expect(tester.widget<TextButton>(clearButton).onPressed, isNull);
    await tester.tap(clearButton, warnIfMissed: false);
    await tester.pump();
    expect(find.textContaining('정리할 용량'), findsNothing,
        reason: '묻는 창이 또 뜨지 않는다');

    await finishClear(tester);
    expect(find.text('정리 중'), findsNothing);
    expect(find.text('임시 파일 정리'), findsOneWidget);
  });

  // 전에는 지울 것이 없어도 눌리고 '정리할 용량: 0 B'라고 물었다(12-28).
  testWidgets('임시 파일이 없으면 정리 단추가 꺼져 있다', (tester) async {
    await open(tester);
    expect(find.text('임시 파일 ${formatBytes(0)}'), findsOneWidget);
    expect(tester.widget<TextButton>(clearButton).onPressed, isNull);
  });
}
