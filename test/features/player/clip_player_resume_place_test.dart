// 보던 클립을 나중에 다시 열면 보던 줄에서 이어지는지(손님 눈 목록 40 '자3', 12-26).
//
// 전에는 두 번째 줄을 연습하다 나가면 '최근 본 클립'에서 다시 열어도 늘 첫
// 줄이었다. 다 봤으면 처음부터, 열 줄을 골라 왔으면(쇼츠 '연습', 찾은 문장) 그
// 줄부터다.
//
// 실행: flutter test test/features/player/clip_player_resume_place_test.dart
import 'dart:io';

import 'package:drift/drift.dart' show Value;
import 'package:drift/native.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:parrokit/core/app/config/app_config.dart';
import 'package:parrokit/core/content/clip_places.dart';
import 'package:parrokit/core/state/provider/clip_provider.dart';
import 'package:parrokit/data/local/app_database.dart';
import 'package:parrokit/features/collection/clip/player/domain/segment_lines.dart';
import 'package:parrokit/features/collection/clip/player/presentation/clip_player_view_model.dart';
import 'package:parrokit/features/collection/clip/player/presentation/engine/clip_player_engine.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// 자리를 진짜로 옮기는 가짜 플레이어.
class _Engine extends ChangeNotifier implements ClipPlayerEngine {
  _Engine({this.pos = Duration.zero});
  bool playing = false;
  Duration pos;

  void playTo(int ms) {
    playing = true;
    notifyListeners();
    pos = Duration(milliseconds: ms);
    notifyListeners();
  }

  @override
  bool get keepsPlayingInBackground => true;
  @override
  bool get handlesClipRange => true;
  @override
  bool get isReady => true;
  @override
  bool get isPlaying => playing;
  @override
  Duration get position => pos;
  @override
  Duration get duration => const Duration(seconds: 60);
  @override
  double get aspectRatio => 16 / 9;
  @override
  Size get size => const Size(1280, 720);
  @override
  String get title => '';
  @override
  Future<void> open(String absolutePath,
      {double speed = 1.0, String title = ''}) async {}
  @override
  Future<void> play() async {
    playing = true;
    notifyListeners();
  }

  @override
  Future<void> pause() async {
    playing = false;
    notifyListeners();
  }

  @override
  Future<void> seekTo(Duration position) async {
    pos = position;
    notifyListeners();
  }

  @override
  Future<void> setSpeed(double speed) async {}
  @override
  Future<void> setLooping(bool value) async {}
  @override
  Future<void> setRange(
      {Duration? clipBegin, Duration? clipEnd, bool loop = false}) async {}
  @override
  Future<void> close() async {}
  @override
  Widget surface() => const SizedBox();
  @override
  Future<void> dispose() async => super.dispose();
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late AppDatabase db;
  late String videoPath;
  late int clipId;

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    AppConfig.playWholeClip = true;
    AppConfig.loopSegment = false;
    AppConfig.pauseEachLine = false;
    final file =
        File('${Directory.systemTemp.path}/parrokit_resume_place_test.mp4');
    file.writeAsBytesSync(<int>[0]);
    videoPath = file.path;
    db = AppDatabase.withExecutor(NativeDatabase.memory());
    clipId = await db.into(db.clips).insert(ClipsCompanion.insert(
          title: '여행',
          filePath: videoPath,
          durationMs: 60000,
          collectionId: const Value(null),
        ));
    // 셋째 줄은 40초짜리다. 둘째와 셋째 사이는 말이 없다.
    for (final (s, e) in [(0, 3000), (3000, 6000), (10000, 50000)]) {
      await db.into(db.segments).insert(SegmentsCompanion.insert(
          clipId: clipId,
          startMs: s,
          endMs: e,
          original: '',
          pron: '',
          trans: ''));
    }
  });
  tearDown(() async {
    AppConfig.playWholeClip = false;
    AppConfig.pauseEachLine = false;
    await db.close();
  });

  Future<ClipPlayerViewModel> open(_Engine engine,
      {int? line, bool loaded = false}) async {
    final vm = ClipPlayerViewModel(
        clipId: clipId,
        clipProvider: ClipProvider(db),
        engine: engine,
        engineAlreadyLoaded: loaded,
        initialIndex: line);
    for (var i = 0; i < 100 && vm.isLoading; i++) {
      await Future<void>.delayed(const Duration(milliseconds: 20));
    }
    expect(vm.errorMessage, isNull);
    return vm;
  }

  /// 화면을 나가고, 적는 것까지 기다린다.
  Future<void> leave(ClipPlayerViewModel vm) async {
    vm.dispose();
    await pumpEventQueue();
  }

  /// 다시 열어 보이는 줄과 자리를 본다.
  Future<(int, int)> reopened({int? line}) async {
    final engine = _Engine();
    final vm = await open(engine, line: line);
    final seen = (vm.segIndex, engine.pos.inMilliseconds);
    await leave(vm);
    return seen;
  }

  test('처음 여는 클립은 첫 줄부터다', () async {
    expect(await reopened(), (0, 0));
  });

  test('둘째 줄로 옮겨 놓고 나갔으면 둘째 줄에서 열린다', () async {
    final vm = await open(_Engine());
    await vm.nextSegment();
    await leave(vm);
    expect(await reopened(), (1, 3000));
  });

  test('줄 중간에서 멈췄으면 그 줄 처음에서 잇는다', () async {
    final engine = _Engine();
    final vm = await open(engine);
    engine.playTo(4700);
    await engine.pause();
    // 화면을 안 나가고 앱이 꺼져도 멈춘 자리는 남아 있다.
    await pumpEventQueue();
    expect(await reopened(), (1, 3000));
    await leave(vm);
  });

  test('틀고 있는 채로 나가도 기억한다', () async {
    final engine = _Engine();
    final vm = await open(engine);
    engine.playTo(4000);
    await leave(vm);
    expect(await reopened(), (1, 3000));
  });

  test('앱을 내릴 때도 적는다', () async {
    final engine = _Engine();
    final vm = await open(engine);
    engine.playTo(4000);
    await vm.handleAppLifecycleChange(AppLifecycleState.paused);
    await pumpEventQueue();
    expect(await ClipPlaces.of(clipId, length: const Duration(seconds: 60)),
        const Duration(seconds: 4));
    await leave(vm);
  });

  test('긴 줄은 듣던 자리에서, 말 없는 사이에서 나갔으면 다음 줄에서 잇는다', () async {
    var engine = _Engine();
    var vm = await open(engine);
    engine.playTo(35000);
    await leave(vm);
    expect(await reopened(), (2, 35000));

    engine = _Engine();
    vm = await open(engine, line: 0);
    engine.playTo(8000);
    await leave(vm);
    expect(await reopened(), (2, 10000));
  });

  test('마지막 줄까지 다 봤으면 처음부터 연다', () async {
    final engine = _Engine();
    final vm = await open(engine);
    engine.playTo(60000);
    await engine.pause();
    await leave(vm);
    expect(await reopened(), (0, 0));
  });

  test("'구간'으로 둘째 줄 끝에서 멈췄으면 셋째가 아니라 둘째 줄이다", () async {
    AppConfig.playWholeClip = false;
    final engine = _Engine();
    final vm = await open(engine);
    await vm.jumpToSegment(1, autoplay: true);
    engine.playTo(5950);
    await engine.pause();
    await leave(vm);
    expect(await reopened(), (1, 3000));

    // 마지막 줄을 끝까지 들었으면 처음부터.
    final last = _Engine();
    final again = await open(last);
    await again.jumpToSegment(2, autoplay: true);
    last.playTo(50000);
    await last.pause();
    await leave(again);
    expect(await reopened(), (0, 0));
  });

  test('고른 줄이 있으면 그 줄이 먼저고, 열어만 봤으면 보던 자리는 그대로다', () async {
    final vm = await open(_Engine());
    await vm.nextSegment();
    await leave(vm);

    expect(await reopened(line: 0), (0, 0), reason: '첫 줄을 골라도 첫 줄');
    expect(await reopened(line: 2), (2, 10000));
    expect(await reopened(), (1, 3000));
  });

  test('편집하고 돌아오면 듣던 줄에 그대로 있는다', () async {
    final engine = _Engine();
    final vm = await open(engine);
    await vm.nextSegment();
    await vm.nextSegment();
    await vm.reloadAfterEdit();
    expect(vm.segIndex, 2);
    expect(engine.pos.inMilliseconds, 10000);
    await leave(vm);
  });

  // 아이폰은 플레이어를 앱이 들고 있다. 멈춰 둔 채 나갔다 오면 자리는 그대로인데
  // 고른 줄은 첫 줄로 보였다.
  test('들고 있던 플레이어로 돌아오면 줄도 그 자리의 것이다', () async {
    final held = _Engine(pos: const Duration(milliseconds: 4000));
    final vm = await open(held, loaded: true);
    expect(vm.segIndex, 1);
    expect(held.pos.inMilliseconds, 4000, reason: '듣던 자리를 옮기지 않는다');
    await leave(vm);

    final picked = await open(held, loaded: true, line: 2);
    expect((picked.segIndex, held.pos.inMilliseconds), (2, 10000));
    await leave(picked);
  });

  test('줄을 지워 보던 줄이 없어졌으면 남은 줄로 연다', () {
    Segment line(int start, int end) => Segment(
        id: start,
        clipId: 1,
        startMs: start,
        endMs: end,
        original: '',
        pron: '',
        trans: '');
    const at = Duration(seconds: 30);
    expect(resumePoint(const [], at), isNull);
    expect(resumePoint([line(0, 5000)], at), isNull);
    expect(resumePoint([line(0, 5000), line(40000, 45000)], at),
        (index: 1, at: const Duration(seconds: 40)));
  });
}
