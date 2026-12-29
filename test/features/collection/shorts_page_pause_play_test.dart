// 광고가 떠 있는 사이 활성이 된 쇼츠 장(안드로이드 점검 45번·79번, 12-21).
//
// 넘기자마자 전면 광고가 뜨면 새 장은 광고가 떠 있는 동안 활성이 된다. 전에는
// 그때 멈춤 신호를 무시하고 광고 뒤에서 틀기 시작했고, 안드로이드에선 광고가
// 소리를 가져가 멈춘 채로 남아 광고를 닫아도 재생 단추만 보였다. 이제 멈춤
// 신호 중엔 만들어만 두고, 신호가 풀릴 때 튼다.
//
// 영상 재생기 플랫폼 층을 가짜로 바꿔 '재생'·'멈춤' 부름을 센다.
//
// 실행: flutter test test/features/collection/shorts_page_pause_play_test.dart
import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:parrokit/core/shared/utils/call_state.dart';
import 'package:parrokit/core/shared/utils/earphone_buttons.dart';
import 'package:parrokit/core/shared/utils/keep_screen_on.dart';
import 'package:parrokit/core/state/provider/clip_provider.dart';
import 'package:parrokit/data/local/app_database.dart';
import 'package:parrokit/data/models/clip_view.dart';
import 'package:parrokit/features/collection/clip/shorts/presentation/widgets/shorts_page.dart';
import 'package:plugin_platform_interface/plugin_platform_interface.dart';
import 'package:provider/provider.dart';
import 'package:video_player_platform_interface/video_player_platform_interface.dart';

class _Clips extends ChangeNotifier implements ClipProvider {
  @override
  Future<ClipView?> fetchClipById(int clipId) async => null;

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _Player extends VideoPlayerPlatform with MockPlatformInterfaceMixin {
  final calls = <String>[];
  final _events = <int, StreamController<VideoEvent>>{};
  int _next = 1;

  /// 지금 재생 자리.
  Duration at = Duration.zero;

  /// 폰의 재생기가 답이 없는 때.
  bool silent = false;

  int _make() {
    final id = _next++;
    final events = StreamController<VideoEvent>();
    _events[id] = events;
    if (silent) return id;
    scheduleMicrotask(() => events.add(VideoEvent(
          eventType: VideoEventType.initialized,
          duration: const Duration(seconds: 5),
          size: const Size(16, 9),
        )));
    return id;
  }

  @override
  Future<void> init() async {}
  @override
  Future<int?> create(DataSource dataSource) async => _make();
  @override
  Future<int?> createWithOptions(VideoCreationOptions options) async => _make();
  @override
  Stream<VideoEvent> videoEventsFor(int playerId) => _events[playerId]!.stream;
  @override
  Future<void> play(int playerId) async => calls.add('play');
  @override
  Future<void> pause(int playerId) async => calls.add('pause');
  @override
  Future<void> setLooping(int playerId, bool looping) async {}
  @override
  Future<void> setVolume(int playerId, double volume) async {}
  @override
  Future<void> seekTo(int playerId, Duration position) async =>
      calls.add('seek ${position.inSeconds}');
  @override
  Future<void> setPlaybackSpeed(int playerId, double speed) async {}
  @override
  Future<Duration> getPosition(int playerId) async => at;
  @override
  Future<void> dispose(int playerId) async => calls.add('dispose');
  @override
  Future<void> setMixWithOthers(bool mixWithOthers) async =>
      calls.add('mix $mixWithOthers');
  @override
  Widget buildView(int playerId) => const SizedBox();
  @override
  Widget buildViewWithOptions(VideoViewOptions options) => const SizedBox();
}

void main() {
  late _Player player;
  late Directory tmp;
  late File clip;
  late ValueNotifier<bool> active;
  late ValueNotifier<bool> paused;

  setUp(() {
    player = _Player();
    VideoPlayerPlatform.instance = player;
    tmp = Directory.systemTemp.createTempSync('shorts');
    clip = File('${tmp.path}/clip.mp4')..writeAsBytesSync([1, 2, 3]);
    active = ValueNotifier(false);
    paused = ValueNotifier(false);
    CallState.reset();
  });
  tearDown(() => tmp.deleteSync(recursive: true));

  // 파일 보기·초기화는 진짜 비동기라 가짜 시계 밖에서 기다린다.
  Future<void> settle(WidgetTester tester) async {
    for (var i = 0; i < 5; i++) {
      await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 30)));
      await tester.pump();
    }
  }

  Future<void> pumpPage(WidgetTester tester,
      {List<Segment> segments = const [],
      ValueNotifier<int>? line,
      Duration startAt = Duration.zero,
      ValueChanged<Duration>? onLeave}) async {
    await tester.pumpWidget(ChangeNotifierProvider<ClipProvider>.value(
      value: _Clips(),
      child: MaterialApp(
        home: Scaffold(
          body: ValueListenableBuilder<bool>(
            valueListenable: active,
            builder: (_, isActive, __) => ShortsPage(
              clipId: 7,
              filePath: clip.path,
              durationMs: 5000,
              segments: segments,
              onEnded: () {},
              autoNextEnabled: false,
              isActive: isActive,
              pauseSignal: paused,
              showSubtilte: true,
              line: line,
              startAt: startAt,
              onLeave: onLeave,
            ),
          ),
        ),
      ),
    ));
    await settle(tester);
  }

  testWidgets('재생기가 답이 없으면 못 열었다고 하고 놓는다', (tester) async {
    player.silent = true;
    await pumpPage(tester);
    active.value = true;
    await tester.pump();
    await settle(tester);
    expect(find.byType(CircularProgressIndicator), findsOneWidget);

    await tester.pump(shortsOpenWait);
    await settle(tester);
    expect(find.text('영상을 다시 불러오지 못했어요.'), findsOneWidget);
    expect(player.calls, contains('dispose'));
  });

  testWidgets('답을 기다리다 넘어가면 재생기만 놓고 오류는 안 띄운다', (tester) async {
    player.silent = true;
    await pumpPage(tester);
    active.value = true;
    await tester.pump();
    await settle(tester);
    active.value = false;
    await tester.pump();
    await tester.pump(shortsOpenWait);
    await settle(tester);
    expect(player.calls, contains('dispose'));
    expect(find.text('영상을 다시 불러오지 못했어요.'), findsNothing);
  });

  testWidgets('보통은 보이게 되면 바로 튼다', (tester) async {
    await pumpPage(tester);
    active.value = true;
    await tester.pump();
    await settle(tester);
    expect(player.calls, contains('play'));
  });

  // 전에는 홈에 갔다 오거나 '연습'에서 돌아오면 늘 처음부터 틀었다(12-29).
  testWidgets('떠날 때 어디까지 봤는지 알리고, 그 자리부터 튼다', (tester) async {
    Duration? left;
    active.value = true;
    await pumpPage(tester,
        startAt: const Duration(seconds: 2), onLeave: (at) => left = at);
    expect(player.calls.indexOf('seek 2'), isNonNegative);
    expect(
        player.calls.indexOf('seek 2'), lessThan(player.calls.indexOf('play')));

    player.at = const Duration(seconds: 3);
    await tester.pump(const Duration(milliseconds: 600));
    await settle(tester);
    await tester.pumpWidget(const SizedBox());
    expect(left, const Duration(seconds: 3));
  });

  testWidgets("'연습'에서 돌아오면 보던 자리부터, 넘겼다 오면 처음부터", (tester) async {
    active.value = true;
    await pumpPage(tester);
    player.at = const Duration(seconds: 3);
    await tester.pump(const Duration(milliseconds: 600));
    await settle(tester);
    paused.value = true;
    await settle(tester);
    player.calls.clear();
    paused.value = false;
    await settle(tester);
    expect(player.calls, contains('seek 3'));

    await tester.pump(const Duration(milliseconds: 600));
    await settle(tester);
    active.value = false;
    await tester.pump();
    await settle(tester);
    player.calls.clear();
    active.value = true;
    await tester.pump();
    await settle(tester);
    expect(player.calls, contains('play'));
    expect(player.calls.where((c) => c.startsWith('seek')), isEmpty);
  });

  testWidgets('거의 다 보고 떠났으면 처음부터 튼다', (tester) async {
    active.value = true;
    await pumpPage(tester, startAt: const Duration(milliseconds: 4500));
    expect(player.calls, contains('play'));
    expect(player.calls.where((c) => c.startsWith('seek')), isEmpty);
  });

  // 재생 중인 화면은 화면 읽기에 이름 없는 칸이라 멈출 길을 몰랐다(고3, 12-27).
  testWidgets('화면 읽기로도 멈추고 다시 튼다', (tester) async {
    final handle = tester.ensureSemantics();
    await pumpPage(tester);
    active.value = true;
    await tester.pump();
    await settle(tester);
    expect(find.bySemanticsLabel('재생'), findsNothing);
    expect(find.bySemanticsLabel('재생 위치'), findsOneWidget);
    tester.semantics.tap(find.semantics.byLabel('일시정지'));
    await settle(tester);
    expect(player.calls.last, 'pause');
    expect(find.bySemanticsLabel('일시정지'), findsNothing);
    tester.semantics.tap(find.semantics.byLabel('재생'));
    await settle(tester);
    expect(find.bySemanticsLabel('일시정지'), findsOneWidget);
    handle.dispose();
  });

  // '연습'이 보던 줄에서 열리게 지금 줄을 알린다(손님 눈 목록 35 '키2', 12-26).
  testWidgets('보는 동안 지금 자막 줄 번호를 알린다', (tester) async {
    final line = ValueNotifier(0);
    addTearDown(line.dispose);
    await pumpPage(tester, line: line, segments: const [
      Segment(
          id: 1,
          clipId: 7,
          startMs: 0,
          endMs: 900,
          original: 'One',
          pron: '',
          trans: ''),
      Segment(
          id: 2,
          clipId: 7,
          startMs: 2000,
          endMs: 2500,
          original: 'Two',
          pron: '',
          trans: ''),
    ]);
    player.at = const Duration(milliseconds: 1500);
    active.value = true;
    await tester.pump();
    await settle(tester);
    expect(line.value, 0, reason: '줄 사이의 빈 때는 바로 앞 줄이다');
    player.at = const Duration(milliseconds: 2100);
    await tester.pump(const Duration(milliseconds: 600));
    await settle(tester);
    expect(line.value, 1);

    // 안 보이는 장은 적지 않는다.
    active.value = false;
    await tester.pump();
    player.at = Duration.zero;
    await tester.pump(const Duration(milliseconds: 600));
    await settle(tester);
    expect(line.value, 1);
  });

  // 안드로이드는 정해 주지 않으면 영상을 트는 순간 다른 앱의 음악을 아주 멈춘다.
  // 쇼츠에 한 번 들렀다 나오면 음악이 다시 나오지 않았다(손님 눈 목록 30 '추2',
  // 12-26 에뮬레이터). 플러그인이 값을 기억하므로 클립 플레이어는 반대로 적는다.
  testWidgets('다른 앱의 음악을 멈추지 않고 겹쳐 낸다', (tester) async {
    await pumpPage(tester);
    active.value = true;
    await tester.pump();
    await settle(tester);
    expect(player.calls, contains('mix true'));
    expect(player.calls, isNot(contains('mix false')));
  });

  // 차례를 안 잡으니 전화가 와도 시스템이 멈춰 주지 않는다. 벨과 통화 위로 계속
  // 나지 않게 스스로 멈추고, 끝나면 그 자리부터 잇는다.
  group('전화', () {
    Future<void> ring(WidgetTester tester, int mode) async {
      CallState.take(mode);
      await settle(tester);
    }

    testWidgets('울리면 멈추고, 끝나면 이 영상을 이어 튼다', (tester) async {
      await pumpPage(tester);
      active.value = true;
      await tester.pump();
      await settle(tester);
      player.calls.clear();
      await ring(tester, 1);
      expect(player.calls, ['pause']);
      await ring(tester, 2);
      expect(player.calls, ['pause']);
      await ring(tester, 0);
      expect(player.calls, ['pause', 'play'], reason: '처음부터 다시 만들지 않는다');
    });

    testWidgets('사람이 멈춰 둔 영상은 끝나도 틀지 않는다', (tester) async {
      await pumpPage(tester);
      active.value = true;
      await tester.pump();
      await settle(tester);
      EarphoneButtons.toggle();
      await settle(tester);
      player.calls.clear();
      await ring(tester, 1);
      await ring(tester, 0);
      expect(player.calls, isEmpty);
    });

    testWidgets('통화 중에 넘긴 영상은 끝난 뒤에 튼다', (tester) async {
      await pumpPage(tester);
      await ring(tester, 2);
      active.value = true;
      await tester.pump();
      await settle(tester);
      expect(player.calls, isNot(contains('play')));
      await ring(tester, 0);
      expect(player.calls, contains('play'));
    });

    testWidgets('통화 화면에 가 있는 동안 끝났으면 돌아왔을 때 튼다', (tester) async {
      await pumpPage(tester);
      active.value = true;
      await tester.pump();
      await settle(tester);
      await ring(tester, 1);
      const away = [
        AppLifecycleState.inactive,
        AppLifecycleState.hidden,
        AppLifecycleState.paused,
      ];
      for (final s in away) {
        tester.binding.handleAppLifecycleStateChanged(s);
      }
      player.calls.clear();
      await ring(tester, 0);
      expect(player.calls, isNot(contains('play')), reason: '앱이 뒤에 있다');
      for (final s in [
        AppLifecycleState.hidden,
        AppLifecycleState.inactive,
        AppLifecycleState.resumed,
      ]) {
        tester.binding.handleAppLifecycleStateChanged(s);
      }
      await settle(tester);
      expect(player.calls, contains('play'));
    });
  });

  // 손을 안 대고 보면 폰이 정한 시간에 화면이 꺼지고 거기서 멈췄다(손님 눈 목록
  // 29 '수2', 12-26).
  testWidgets('트는 동안 화면을 켜 두고, 멈추거나 떠나면 놓는다', (tester) async {
    final sent = <Object?>[];
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        const MethodChannel('parrokit/screen_on'), (call) async {
      sent.add(call.arguments);
      return null;
    });
    addTearDown(KeepScreenOn.reset);
    KeepScreenOn.start();
    await pumpPage(tester);
    expect(sent, isEmpty);

    active.value = true;
    await tester.pump();
    await settle(tester);
    expect(sent, [true]);

    await tester.tapAt(const Offset(40, 40)); // 멈춤
    await settle(tester);
    expect(sent, [true, false]);
    await tester.tapAt(const Offset(40, 40)); // 다시 재생
    await settle(tester);
    expect(sent, [true, false, true]);

    active.value = false; // 다른 장으로 넘김
    await tester.pump();
    await settle(tester);
    expect(sent, [true, false, true, false]);
    KeepScreenOn.reset();
  });

  testWidgets('광고가 떠 있는 사이 활성이 되면 틀지 않고, 광고가 닫히면 튼다', (tester) async {
    await pumpPage(tester);
    // 넘기자마자 광고가 떴다(멈춤 신호), 그 사이 이 장이 활성이 된다.
    paused.value = true;
    await settle(tester);
    active.value = true;
    await tester.pump();
    await settle(tester);
    expect(player.calls, isNot(contains('play')), reason: '광고 뒤에서 틀면 안 된다');

    // 광고가 닫혔다.
    paused.value = false;
    await settle(tester);
    expect(player.calls, contains('play'), reason: '광고가 닫히면 이어서 튼다');
  });

  // 화면을 위아래로 나누면 한가운데의 재생 단추가 자막을 덮었다(손님 눈 목록 28
  // '구2', 12-26).
  testWidgets('반으로 나눈 화면에서 멈추면 재생 단추가 자막을 덮지 않는다', (tester) async {
    tester.view
      ..physicalSize = const Size(411, 452)
      ..devicePixelRatio = 1
      ..padding = const FakeViewPadding(bottom: 125);
    addTearDown(tester.view.reset);
    await pumpPage(tester, segments: const [
      Segment(
          id: 1,
          clipId: 7,
          startMs: 0,
          endMs: 5000,
          original: 'Morning',
          pron: '',
          trans: '아침'),
    ]);
    active.value = true;
    await tester.pump();
    await settle(tester);
    await tester.tapAt(const Offset(40, 40));
    await settle(tester);

    final button = tester.getRect(find
        .ancestor(
            of: find.byIcon(Icons.play_arrow_rounded),
            matching: find.byType(InkWell))
        .first);
    expect(button.overlaps(tester.getRect(find.text('Morning'))), isFalse);
    expect(button.overlaps(tester.getRect(find.text('아침'))), isFalse);
    expect(button.top, greaterThan(0));
  });

  // 전에는 쇼츠를 보며 이어폰 단추를 누르면 멈추기만 하고 다시 눌러도 이어지지
  // 않았다(손님 눈 목록 27 '조2', 12-26).
  testWidgets('이어폰 단추로 멈추고 잇는다. 안 보이면 받지 않는다', (tester) async {
    await pumpPage(tester);
    active.value = true;
    await tester.pump();
    await settle(tester);

    player.calls.clear();
    EarphoneButtons.toggle();
    await settle(tester);
    expect(player.calls, ['pause']);
    EarphoneButtons.toggle();
    await settle(tester);
    expect(player.calls, ['pause', 'play']);

    active.value = false;
    await tester.pump();
    await settle(tester);
    player.calls.clear();
    EarphoneButtons.toggle();
    await settle(tester);
    expect(player.calls, isEmpty);
  });

  // 앱을 내린 뒤 이어폰 단추를 누르면 안 보이는 화면에서 소리만 났다(손님 눈 목록
  // 28 '토2', 12-26).
  testWidgets('앱을 내린 뒤에는 이어폰 단추로 새로 틀지 않는다', (tester) async {
    await pumpPage(tester);
    active.value = true;
    await tester.pump();
    await settle(tester);
    EarphoneButtons.toggle();
    await settle(tester);

    player.calls.clear();
    // 진짜 폰처럼 차례를 밟는다.
    void go(List<AppLifecycleState> states) =>
        states.forEach(tester.binding.handleAppLifecycleStateChanged);
    go([
      AppLifecycleState.inactive,
      AppLifecycleState.hidden,
      AppLifecycleState.paused
    ]);
    expect(EarphoneButtons.appAway, isTrue);
    EarphoneButtons.toggle();
    EarphoneButtons.skip(-1);
    await settle(tester);
    expect(player.calls, isNot(contains('play')));

    go([
      AppLifecycleState.hidden,
      AppLifecycleState.inactive,
      AppLifecycleState.resumed
    ]);
    expect(EarphoneButtons.appAway, isFalse);
    EarphoneButtons.toggle();
    await settle(tester);
    expect(player.calls, contains('play'));
  });
}
