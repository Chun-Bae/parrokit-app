// 쇼츠 화면은 지금 보는 장 하나만 틀고, 그 클립만 최근 본 클립에 남긴다(반복 716).
//
// `ShortsScreen`을 띄우는 테스트가 없어, 아래를 `==`↔`!=`로 바꿔도 통과했다.
// - `isActive: index == current` — 뒤집으면 지금 장은 안 틀고 다른 장을 튼다
// - `_logCurrentClip`의 `_loggedClipId == clipId`면 그만 — 뒤집으면 최근 본
//   클립에 아무것도 안 남는다
//
// 테스트에선 영상 파일이 없어 한 장이 불러오기를 시도하면 보관함에 그 클립을
// 묻는다(`fetchClipById`). 물은 클립이 곧 튼 장이다.
//
// 실행: flutter test test/features/collection/shorts_screen_current_test.dart
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:google_mobile_ads/google_mobile_ads.dart';
import 'package:google_mobile_ads/src/ad_instance_manager.dart';
import 'package:parrokit/core/app/router/app_routes.dart';
import 'package:parrokit/core/domain/collection_clip/data/constants/clip_storage_constants.dart';
import 'package:parrokit/core/infrastructure/services/ad_service.dart';
import 'package:parrokit/core/shared/utils/audio_focus.dart';
import 'package:parrokit/core/state/provider/clip_activity_provider.dart';
import 'package:parrokit/core/state/provider/clip_provider.dart';
import 'package:parrokit/data/local/app_database.dart';
import 'package:parrokit/data/models/clip_item.dart';
import 'package:parrokit/data/models/clip_view.dart';
import 'package:parrokit/features/collection/clip/shorts/presentation/providers/ad_provider.dart';
import 'package:parrokit/features/collection/clip/shorts/presentation/providers/shorts_provider.dart';
import 'package:parrokit/features/collection/clip/shorts/presentation/shorts_screen.dart';
import 'package:parrokit/core/shared/widgets/shell_cover.dart';
import 'package:parrokit/features/collection/clip/shorts/presentation/widgets/action_icon.dart';
import 'package:parrokit/features/collection/clip/shorts/presentation/widgets/progress_bar.dart';
import 'package:parrokit/features/collection/clip/shorts/presentation/widgets/shorts_page.dart';
import 'package:provider/provider.dart';

ClipItem _item(int id) => ClipItem(
      clip: Clip(
        id: id,
        title: '클립 $id',
        filePath: '/no/such/$id.mp4',
        ownerScope: 'device',
        storageMode: 'local',
        storageBytes: 0,
        durationMs: 6000,
      ),
      tags: const [],
      segments: const [],
    );

class _Shorts extends ChangeNotifier implements ShortsProvider {
  @override
  List<ClipItem> shorts = [_item(1), _item(2), _item(3)];
  @override
  bool get loading => false;
  @override
  bool autoNext = false;
  @override
  void setAutoNext(bool value) {}
  @override
  Future<void> open() async {}
  @override
  int at = 0;
  @override
  Duration leftAt = Duration.zero;

  /// 다 받은 뒤 다시 읽으면 나올 클립.
  List<ClipItem> arrived = const [];
  @override
  Future<void> refresh() async {
    shorts = arrived;
    notifyListeners();
  }

  @override
  Future<void> prefetchNextBatch(int currentIndex) async {}

  void poke() => notifyListeners();

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _Activity extends ChangeNotifier implements ClipActivityProvider {
  final logged = <int>[];

  @override
  Future<void> logRecent(int clipId, {bool prune = false}) async =>
      logged.add(clipId);

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _Clips extends ChangeNotifier implements ClipProvider {
  final asked = <int>[];

  @override
  ServerClipsPull serverClipsPull = ServerClipsPull.done;
  void pull(ServerClipsPull next) {
    serverClipsPull = next;
    notifyListeners();
  }

  @override
  Future<ClipView?> fetchClipById(int clipId) async {
    asked.add(clipId);
    return null;
  }

  /// Google Drive에만 남은 클립.
  List<ClipItem> onDrive = const [];
  @override
  Future<List<ClipItem>> fetchClipItemsByStorageMode(
          String storageMode) async =>
      storageMode == ClipStorageConstants.storageModeGoogleDrive
          ? onDrive
          : const [];

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _Ads extends ChangeNotifier implements AdProvider {
  @override
  bool premium = false;

  /// 넘겨도 광고를 띄우지 않는다.
  bool ignore = false;

  @override
  bool incrementBy(int delta) =>
      ignore ? false : throw StateError('넘기지 않아야 한다');

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  late _Shorts shorts;
  late _Activity activity;
  late _Clips clips;
  late _Ads ads;

  setUp(() {
    AudioFocus.instance.prepareSession = () async {};
    shorts = _Shorts();
    activity = _Activity();
    clips = _Clips();
    ads = _Ads();
  });

  // 파일 있는지 보기는 진짜 입출력이라 가짜 시계 안에선 끝나지 않는다.
  Future<void> settle(WidgetTester tester) async {
    await tester
        .runAsync(() => Future<void>.delayed(const Duration(milliseconds: 50)));
    await tester.pump();
  }

  Future<void> open(WidgetTester tester, {bool covered = false}) async {
    await tester.pumpWidget(MultiProvider(
      providers: [
        ChangeNotifierProvider<ShortsProvider>.value(value: shorts),
        ChangeNotifierProvider<ClipActivityProvider>.value(value: activity),
        ChangeNotifierProvider<ClipProvider>.value(value: clips),
        ChangeNotifierProvider<AdProvider>.value(value: ads),
      ],
      child: MaterialApp(
          home: ShellCover(covered: covered, child: const ShortsScreen())),
    ));
    await tester.pump();
    await settle(tester);
  }

  testWidgets('떠날 때 보던 클립에서 연다', (tester) async {
    shorts.at = 1;
    await open(tester);
    expect(clips.asked, [2]);
    expect(activity.logged, [2]);
    expect(find.text('클립 2'), findsOneWidget);
  });

  // 못 트는 클립에서 자동 넘김이 멈춰 섰다(손님 눈 목록 29 '수2', 12-26).
  Future<void> waitFailed(WidgetTester tester) async {
    await tester.pump(shortsFailedWait);
    // 불러오는 동안 도는 그림이 있어 다 멎기를 기다릴 수 없다.
    await tester.pump(const Duration(milliseconds: 400));
    await tester.pump(const Duration(milliseconds: 400));
    await settle(tester);
  }

  testWidgets('자동 넘김은 못 트는 클립을 넘어가되, 다 못 틀면 선다', (tester) async {
    ads.ignore = true;
    shorts
      ..autoNext = true
      ..shorts = [_item(1), _item(2), _item(3), _item(1), _item(2)];
    await open(tester);
    expect(clips.asked, [1]);
    await waitFailed(tester);
    expect(clips.asked, [1, 2]);
    await waitFailed(tester);
    expect(clips.asked, [1, 2, 3]);
    // 셋을 다 못 틀었다. 뒤에 또 실려 있어도 오류만 보이며 돌지 않는다.
    await waitFailed(tester);
    await waitFailed(tester);
    expect(clips.asked, [1, 2, 3]);
  });

  // 새 폰에서 로그인하고 바로 쇼츠를 연 사람(손님 눈 목록 38 '테2', 12-26).
  testWidgets('서버 클립을 받는 동안은 없다고 하지 않고, 다 받으면 바로 튼다', (tester) async {
    shorts
      ..shorts = const []
      ..arrived = [_item(7)];
    clips.serverClipsPull = ServerClipsPull.receiving;
    await open(tester);
    expect(find.text('쇼츠로 볼 클립이 없어요'), findsNothing);
    expect(find.byType(CircularProgressIndicator), findsOneWidget);

    clips.pull(ServerClipsPull.failed);
    await tester.pump();
    expect(find.text('백업한 클립을 아직 못 받았어요'), findsOneWidget);
    expect(find.text('다시 받기'), findsOneWidget);

    clips.pull(ServerClipsPull.done);
    await tester.pump();
    await settle(tester);
    expect(clips.asked, [7]);
  });

  testWidgets('받을 것도 없으면 그때 없다고 하고, 설명 없이 클립 추가 단추만 둔다', (tester) async {
    shorts.shorts = const [];
    await open(tester);
    expect(find.text('쇼츠로 볼 클립이 없어요'), findsOneWidget);
    // 클립이 아예 없는 사람에게 '기기나 서버에…'는 군말이었다(12-28).
    expect(find.textContaining('기기나 서버'), findsNothing);
    expect(find.widgetWithText(FilledButton, '클립 추가'), findsOneWidget);
    // 아래 탭 막대가 쇼츠에서는 늘 어둡다. 빈 화면만 희면 색이 끊긴다(12-29).
    final title = tester.element(find.text('쇼츠로 볼 클립이 없어요'));
    expect(Theme.of(title).brightness, Brightness.dark);
    expect(
        tester
            .widget<Scaffold>(find
                .ancestor(
                    of: find.text('쇼츠로 볼 클립이 없어요'),
                    matching: find.byType(Scaffold))
                .first)
            .backgroundColor,
        Colors.black);
  });

  testWidgets('Drive에만 남은 클립이 있으면 왜 안 나오는지 알린다', (tester) async {
    shorts.shorts = const [];
    clips.onDrive = [_item(9)];
    await open(tester);
    expect(find.text('쇼츠로 볼 클립이 없어요'), findsOneWidget);
    expect(find.text('기기나 서버에 저장한 클립만 나와요'), findsOneWidget);
  });

  testWidgets('자동 넘김을 끄면 못 트는 클립에 머물고, 켜면 넘어간다', (tester) async {
    ads.ignore = true;
    await open(tester);
    await waitFailed(tester);
    expect(clips.asked, [1]);
    shorts
      ..autoNext = true
      ..poke();
    await tester.pump();
    await waitFailed(tester);
    expect(clips.asked, [1, 2]);
  });

  testWidgets('클립이 하나뿐이면 자동 넘김이어도 되풀이해 튼다', (tester) async {
    shorts
      ..autoNext = true
      ..shorts = [_item(1)];
    await open(tester);
    expect(tester.widget<ShortsPage>(find.byType(ShortsPage)).autoNextEnabled,
        isFalse);
  });

  testWidgets('지금 보는 첫 장만 튼다', (tester) async {
    await open(tester);
    expect(clips.asked, [1]);
  });

  // 화면을 위아래로 나누면 '자동 넘김'이 화면 밖으로 잘리고 진행 띠가 '자막' 단추를
  // 가로질렀다(손님 눈 목록 28 '구2', 12-26).
  for (final (name, size) in [
    ('반으로 나눈 화면', const Size(411, 452)),
    ('눕힌 폰', const Size(800, 360)),
    ('세워 든 폰', const Size(360, 640)),
  ]) {
    testWidgets('$name에서 단추 셋이 다 보이고 진행 띠·이름과 겹치지 않는다', (tester) async {
      tester.view
        ..physicalSize = size
        ..devicePixelRatio = 1
        ..padding = const FakeViewPadding(top: 24, bottom: 125);
      addTearDown(tester.view.reset);
      await open(tester);

      final bar = tester.getRect(find.byType(ProgressBar));
      final title = tester.getRect(find.text('클립 1'));
      final buttons = [
        for (final e in find.byType(ActionIcon).evaluate())
          tester.getRect(find.byWidget(e.widget))
      ];
      expect(buttons, hasLength(3));
      for (final button in buttons) {
        expect(button.top, greaterThan(bar.bottom));
        expect(button.bottom, lessThan(size.height - 125));
        expect(button.right, lessThanOrEqualTo(size.width));
        expect(button.overlaps(title), isFalse);
      }
      expect(tester.takeException(), isNull);
    });
  }

  // 앱을 켤 때 부르던 것을 여기로 옮겼다(안드로이드 점검 215번).
  testWidgets('쇼츠에 들어오면 전면 광고를 부르고, 구독자면 안 부른다', (tester) async {
    AdService.adUnitIdForTest = 'unit';
    addTearDown(() => AdService.adUnitIdForTest = null);
    final calls = <String>[];
    tester.binding.defaultBinaryMessenger
        .setMockMethodCallHandler(instanceManager.channel, (call) async {
      calls.add(call.method);
      return call.method == 'MobileAds#initialize'
          ? InitializationStatus(const {})
          : null;
    });

    ads.premium = true;
    await open(tester);
    expect(calls, isEmpty);

    await tester.pumpWidget(const SizedBox());
    ads = _Ads();
    await open(tester);
    expect(calls, contains('loadInterstitialAd'));
    expect(calls, isNot(contains('loadRewardedAd')));
  });

  testWidgets('지금 보는 클립을 최근 본 클립에 한 번만 남긴다', (tester) async {
    await open(tester);
    expect(activity.logged, [1]);

    // 다시 그려도 또 남기지 않는다.
    shorts.poke();
    await tester.pump();
    await tester.pump();
    expect(activity.logged, [1]);
  });

  // 그린 뒤 다음 프레임 콜백에서 목록을 다시 읽었다. 그 사이 목록이 비면
  // (새로고침·지우기) 빈 목록의 [0]을 읽어 RangeError로 넘어졌다(아이폰
  // 시뮬레이터 실행 기록에서 봄, 안드로이드 점검 175). 그릴 때의 클립을 쓴다.
  testWidgets('그린 뒤 목록이 비어도 지금 클립을 남기다 넘어지지 않는다', (tester) async {
    await open(tester);
    expect(activity.logged, [1]);

    // 다음 프레임의 쇼츠 콜백보다 먼저 목록을 비운다.
    WidgetsBinding.instance.addPostFrameCallback((_) => shorts.shorts.clear());
    shorts.poke();
    await tester.pump();
    expect(tester.takeException(), isNull);

    await tester.pumpWidget(const SizedBox());
  });

  // 다른 앱에서 공유한 글이 오면 문장 추가 창이 쇼츠 위에 뜬다. 전에는 그 뒤에서
  // 소리가 나고 다음 클립으로 넘어갔다(손님 눈 목록 18 '고', 12-25 에뮬레이터).
  testWidgets('위에 창이 뜨면 멈추고, 닫히면 다시 튼다', (tester) async {
    bool paused() => tester
        .widget<ShortsPage>(find.byType(ShortsPage).first)
        .pauseSignal
        .value;
    await open(tester);
    expect(paused(), isFalse);
    await open(tester, covered: true);
    expect(paused(), isTrue);
    await open(tester);
    expect(paused(), isFalse);
  });

  // 늘 클립 맨 처음이 열려, 모르는 말이 나와 '연습'을 누르면 그 줄을 다시 찾아야
  // 했다(손님 눈 목록 35 '키2', 12-26).
  testWidgets("'연습'은 보던 줄에서 연다. 다음 클립은 첫 줄부터다", (tester) async {
    ads.ignore = true;
    final opened = <Map<String, String>>[];
    final router = GoRouter(routes: [
      GoRoute(path: '/', builder: (_, __) => const ShortsScreen()),
      GoRoute(
        path: '/play',
        name: AppRoutes.clipsPlay,
        builder: (_, state) {
          opened.add(state.uri.queryParameters);
          return const Scaffold(body: Text('플레이어'));
        },
      ),
    ]);
    addTearDown(router.dispose);
    await tester.pumpWidget(MultiProvider(
      providers: [
        ChangeNotifierProvider<ShortsProvider>.value(value: shorts),
        ChangeNotifierProvider<ClipActivityProvider>.value(value: activity),
        ChangeNotifierProvider<ClipProvider>.value(value: clips),
        ChangeNotifierProvider<AdProvider>.value(value: ads),
      ],
      child: MaterialApp.router(routerConfig: router),
    ));
    await tester.pump();
    await settle(tester);
    Future<void> practice() async {
      await tester.tap(find.widgetWithText(ActionIcon, '연습'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));
    }

    tester.widget<ShortsPage>(find.byType(ShortsPage)).line!.value = 4;
    await practice();
    expect(opened.last, {'clipId': '1', 'segment': '4'});
    router.pop();
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));

    await tester.fling(find.byType(PageView), const Offset(0, -500), 3000);
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    await settle(tester);
    await practice();
    expect(opened.last, {'clipId': '2', 'segment': '0'});
  });
}
