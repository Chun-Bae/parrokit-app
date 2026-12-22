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
import 'package:flutter_test/flutter_test.dart';
import 'package:parrokit/core/state/provider/clip_provider.dart';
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

  int _make() {
    final id = _next++;
    final events = StreamController<VideoEvent>();
    _events[id] = events;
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
  Future<void> seekTo(int playerId, Duration position) async {}
  @override
  Future<void> setPlaybackSpeed(int playerId, double speed) async {}
  @override
  Future<Duration> getPosition(int playerId) async => Duration.zero;
  @override
  Future<void> dispose(int playerId) async => calls.add('dispose');
  @override
  Future<void> setMixWithOthers(bool mixWithOthers) async {}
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

  Future<void> pumpPage(WidgetTester tester) async {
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
              segments: const [],
              onEnded: () {},
              autoNextEnabled: false,
              isActive: isActive,
              pauseSignal: paused,
              showSubtilte: true,
            ),
          ),
        ),
      ),
    ));
    await settle(tester);
  }

  testWidgets('보통은 보이게 되면 바로 튼다', (tester) async {
    await pumpPage(tester);
    active.value = true;
    await tester.pump();
    await settle(tester);
    expect(player.calls, contains('play'));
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
}
