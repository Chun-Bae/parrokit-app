// 긴 영상에서 쓸 부분 고르기(손님 눈 목록 49 '즈3', 12-27).
//
// 5분이 넘는 영상은 물리치고 사진 앱에서 잘라 오라고 했다. 영상 하나에서 클립을
// 여러 개 만들려면 자르고 고르기를 클립마다 되풀이해야 했다.
//
// 실행: flutter test test/features/content_studio/video_part_test.dart
import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:parrokit/core/shared/theme/app_theme.dart';
import 'package:parrokit/features/content-studio/captioning/data/services/video_cut_service.dart';
import 'package:parrokit/features/content-studio/captioning/domain/models/video_part.dart';
import 'package:parrokit/features/content-studio/captioning/presentation/screens/video_part_screen.dart';
import 'package:plugin_platform_interface/plugin_platform_interface.dart';
import 'package:video_player_platform_interface/video_player_platform_interface.dart';

const _minute = 60000;

VideoSource _source({String path = '/s/long.mp4', bool isAudio = false}) =>
    VideoSource(
        path: path,
        name: 'long',
        size: 1,
        lengthMs: 60 * _minute,
        isAudio: isAudio);

/// 틀고 멈추고 옮긴 것을 적는 한 시간짜리 영상.
class _Player extends VideoPlayerPlatform with MockPlatformInterfaceMixin {
  final events = StreamController<VideoEvent>.broadcast();
  Duration position = Duration.zero;
  bool playing = false;
  bool broken = false;

  @override
  Future<void> init() async {}
  @override
  Future<void> setMixWithOthers(bool mixWithOthers) async {}
  @override
  Future<int?> createWithOptions(VideoCreationOptions options) async => 1;
  @override
  Stream<VideoEvent> videoEventsFor(int playerId) async* {
    if (broken) throw PlatformException(code: 'VideoError', message: '못 여는 파일');
    yield VideoEvent(
      eventType: VideoEventType.initialized,
      duration: const Duration(hours: 1),
      size: const Size(640, 360),
    );
    yield* events.stream;
  }

  @override
  Future<void> play(int playerId) async => playing = true;
  @override
  Future<void> pause(int playerId) async => playing = false;
  @override
  Future<void> setLooping(int playerId, bool looping) async {}
  @override
  Future<void> setVolume(int playerId, double volume) async {}
  @override
  Future<void> setPlaybackSpeed(int playerId, double speed) async {}
  @override
  Future<void> seekTo(int playerId, Duration to) async => position = to;
  @override
  Future<Duration> getPosition(int playerId) async => position;
  @override
  Future<void> dispose(int playerId) async {}
  @override
  Widget buildViewWithOptions(VideoViewOptions options) => const SizedBox();
}

void main() {
  group('부분 셈', () {
    const total = 60 * _minute;

    test('처음에는 담을 수 있는 만큼, 이어 고를 때는 앞 클립의 끝부터', () {
      expect(
          VideoPart.from(0, totalMs: total), const VideoPart(0, 5 * _minute));
      expect(VideoPart.from(12 * _minute, totalMs: total),
          const VideoPart(12 * _minute, 17 * _minute));
      expect(VideoPart.from(58 * _minute, totalMs: total),
          const VideoPart(58 * _minute, total));
      expect(VideoPart.from(total - 500, totalMs: total),
          const VideoPart(0, 5 * _minute),
          reason: '남은 것이 없으면 처음부터');
    });

    test('시작을 옮기면 끝은 두되, 5분을 넘거나 뒤집히면 따라 옮긴다', () {
      const part = VideoPart(10 * _minute, 12 * _minute);
      expect(part.withStart(11 * _minute, totalMs: total),
          const VideoPart(11 * _minute, 12 * _minute));
      expect(part.withStart(20 * _minute, totalMs: total),
          const VideoPart(20 * _minute, 25 * _minute));
      expect(part.withStart(1 * _minute, totalMs: total),
          const VideoPart(1 * _minute, 6 * _minute));
      expect(part.withStart(-5, totalMs: total).startMs, 0);
      expect(part.withStart(total, totalMs: total),
          const VideoPart(total - 1000, total));
    });

    test('끝을 옮기면 시작은 두되, 5분을 넘거나 뒤집히면 따라 옮긴다', () {
      const part = VideoPart(10 * _minute, 12 * _minute);
      expect(part.withEnd(14 * _minute, totalMs: total),
          const VideoPart(10 * _minute, 14 * _minute));
      expect(part.withEnd(20 * _minute, totalMs: total),
          const VideoPart(15 * _minute, 20 * _minute));
      expect(part.withEnd(9 * _minute, totalMs: total),
          const VideoPart(4 * _minute, 9 * _minute));
      expect(part.withEnd(total + 5000, totalMs: total).endMs, total);
    });

    test('통째인지와 길이 글', () {
      expect(const VideoPart(0, 4000).covers(4000), isTrue);
      expect(const VideoPart(1, 4000).covers(4000), isFalse);
      expect(partLengthText(40000), '40초');
      expect(partLengthText(5 * _minute), '5분');
      expect(partLengthText(100000), '1분 40초');
    });
  });

  group('자르기', () {
    late List<List<String>> ran;
    late List<int?> lengths;
    late VideoCutService cutter;
    var ok = true;

    /// ffmpeg가 적어 준 첫 조각들. 없으면 못 적은 것.
    String? first;

    setUp(() {
      first = null;
      ran = [];
      lengths = [];
      ok = true;
      cutter = VideoCutService(run: (arguments) async {
        if (arguments.contains('framecrc')) {
          final list = first;
          if (list == null) return (ok: false, detail: 'Unknown format');
          File(arguments.last).writeAsStringSync(list);
          return (ok: true, detail: '');
        }
        ran.add(arguments);
        return (ok: ok, detail: 'No space left on device');
      });
    });

    Future<({String path, int fromMs})> cut(
            VideoSource source, VideoPart part) =>
        cutter.cut(source, part,
            durationOf: (path) async => lengths.removeAt(0));

    String after(List<String> arguments, String flag) =>
        arguments[arguments.indexOf(flag) + 1];

    test('다시 굽지 않고 고른 자리만, 같은 폴더에 같은 종류로 남긴다', () async {
      lengths = [2 * _minute + 3000];
      final (:path, :fromMs) = await cut(
          _source(path: '/s/long.mov'), const VideoPart(123400, 243400));
      expect(fromMs, 120400, reason: '3초 더 들었으면 3초 앞에서 시작한 것');
      final arguments = ran.single;
      expect(after(arguments, '-ss'), '123.400');
      expect(after(arguments, '-t'), '120.000');
      expect(after(arguments, '-c'), 'copy');
      expect(arguments.last, path);
      expect(path, allOf(startsWith('/s/'), endsWith('_part.mov')));
      expect(arguments.indexOf('-ss'), lessThan(arguments.indexOf('-i')),
          reason: '앞에 두어야 긴 영상도 바로 그 자리로 간다');
      expect(arguments, contains('0:v:0?'));
    });

    test('음성은 표지 그림을 빼고 소리만 옮긴다', () async {
      lengths = [1000];
      await cut(
          _source(path: '/s/a.mp3', isAudio: true), const VideoPart(0, 1000));
      expect(ran.single, isNot(contains('0:v:0?')));
      expect(ran.single, contains('0:a:0?'));
    });

    test('앞이 늘어나 5분을 넘으면 넘은 만큼 줄여 다시 자른다', () async {
      lengths = [5 * _minute + 3400];
      final made = await cut(_source(), const VideoPart(_minute, 6 * _minute));
      expect(made.fromMs, _minute - 3400);
      expect(ran, hasLength(2));
      expect(after(ran[1], '-ss'), '60.000');
      expect(after(ran[1], '-t'), '296.500');
    });

    test('어디서 시작했는지 적힌 것을 읽고, 목록은 치운다', () async {
      final dir = Directory.systemTemp.createTempSync('cut_start');
      addTearDown(() => dir.deleteSync(recursive: true));
      first = '#software: Lavf\n#tb 0: 1/12800\n#tb 1: 1/44100\n'
          '1,    -105182,    -105182,     1024,      197, 0x7ab65d8c\n'
          '0,     -30464,     -29440,      512,     3140, 0x6bc52f3a\n';
      lengths = [12485];
      final made = await cut(
          _source(path: '${dir.path}/long.mp4'), const VideoPart(12300, 22300));
      expect(made.fromMs, 12300 - 2385);
      expect(dir.listSync(), isEmpty);
      expect(VideoCutService.firstPacketMs('from 12'), isNull);
    });

    test('못 자르면 까닭을 던진다', () async {
      ok = false;
      await expectLater(cut(_source(), const VideoPart(0, 1000)),
          throwsA(predicate((e) => '$e'.contains('No space left'))));
    });

    test('진짜 ffmpeg로 잘라 본다', () async {
      final dir = Directory.systemTemp.createTempSync('cut');
      addTearDown(() => dir.deleteSync(recursive: true));
      Future<ProcessResult> ffmpeg(List<String> arguments) =>
          Process.run('ffmpeg', ['-loglevel', 'error', ...arguments]);
      Future<int?> length(String path) async {
        final r = await Process.run('ffprobe', [
          '-v', 'error', '-show_entries', 'format=duration', //
          '-of', 'default=nk=1:nw=1', path
        ]);
        return (double.parse('${r.stdout}'.trim()) * 1000).round();
      }

      final long = '${dir.path}/long.mp4';
      // 그림이 온전한 자리가 10초마다 하나뿐인 영상.
      final made = await ffmpeg([
        '-f', 'lavfi', '-i', 'testsrc2=s=160x90:r=10', //
        '-f', 'lavfi', '-i', 'sine=f=440:r=22050',
        '-t', '400', '-c:v', 'libx264', '-preset', 'ultrafast',
        '-g', '100', '-sc_threshold', '0', '-c:a', 'aac', long
      ]);
      expect(made.exitCode, 0, reason: '${made.stderr}');

      final real = VideoCutService(run: (arguments) async {
        final r = await ffmpeg(arguments);
        return (ok: r.exitCode == 0, detail: '${r.stderr}');
      });
      final source = VideoSource(
          path: long, name: 'long.mp4', size: 1, lengthMs: await length(long));
      final short = await real.cut(source, const VideoPart(63000, 83000),
          durationOf: length);
      expect(await length(short.path), inInclusiveRange(20000, 30500));
      expect(short.fromMs, inInclusiveRange(59900, 60000),
          reason: '1분에 온전한 그림이 있다');

      final full = await real.cut(source, const VideoPart(63000, 363000),
          durationOf: length);
      expect(
          await length(full.path), inInclusiveRange(290000, VideoPart.maxMs));
      expect(full.fromMs, short.fromMs);
      expect(dir.listSync(), hasLength(3), reason: '원래 것과 자른 둘뿐');
    }, skip: !_hasFfmpeg ? 'ffmpeg가 없는 컴퓨터' : false);
  });

  group('고르는 화면', () {
    late _Player player;

    setUp(() => VideoPlayerPlatform.instance = player = _Player());

    Future<Future<VideoPart?>> open(WidgetTester tester,
        {int fromMs = 0,
        VideoPart? now,
        Size size = const Size(411, 914)}) async {
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      late BuildContext context;
      await tester.pumpWidget(MaterialApp(
        theme: AppTheme.light,
        home: Builder(builder: (c) {
          context = c;
          return const SizedBox();
        }),
      ));
      final answer = openVideoPart(context, _source(), fromMs, now: now);
      await tester.pumpAndSettle();
      return answer;
    }

    Finder use(String length) => find.text('이 부분 쓰기 · $length');

    testWidgets('바로 누르면 앞 5분, 이어 열면 앞 클립의 끝부터', (tester) async {
      final first = await open(tester);
      expect(find.text(videoPartTitle), findsOneWidget);
      await tester.tap(use('5분'));
      await tester.pumpAndSettle();
      expect(await first, const VideoPart(0, 5 * _minute));

      final second = await open(tester, fromMs: 5 * _minute);
      expect(player.position, const Duration(minutes: 5));
      await tester.tap(use('5분'));
      await tester.pumpAndSettle();
      expect(await second, const VideoPart(5 * _minute, 10 * _minute));
    });

    testWidgets('고쳐 고를 때는 쓰던 시작과 끝이 찍혀 있다', (tester) async {
      final answer = await open(tester,
          fromMs: 9 * _minute, now: const VideoPart(9 * _minute, 570000));
      expect(player.position, const Duration(minutes: 9));
      await tester.tap(find.byTooltip('시작 1초 앞으로'));
      await tester.pumpAndSettle();
      await tester.tap(use('31초'));
      await tester.pumpAndSettle();
      expect(await answer, const VideoPart(9 * _minute - 1000, 570000));
    });

    testWidgets('훑다가 여기부터·여기까지를 찍고 1초씩 다듬는다', (tester) async {
      final answer = await open(tester);
      final slider = find.byKey(const ValueKey('video-part-seek'));

      await tester.tapAt(tester.getCenter(slider));
      await tester.pumpAndSettle();
      expect(player.position, const Duration(minutes: 30));
      await tester.tap(find.text('여기부터'));
      await tester.pump();
      expect(find.text('35:00'), findsOneWidget, reason: '끝은 시작에서 5분');
      // 화면을 못 보는 사람에게도 바뀐 시각을 말해 준다.
      expect(tester.getSemantics(find.bySemanticsLabel('시작 30:00')),
          containsSemantics(isLiveRegion: true));

      await tester.tap(find.byTooltip('10초 후'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('여기까지'));
      await tester.pump();
      expect(use('10초'), findsOneWidget);

      await tester.tap(find.byTooltip('시작 1초 앞으로'));
      await tester.pumpAndSettle();
      expect(player.position, const Duration(minutes: 29, seconds: 59),
          reason: '옮긴 자리의 그림을 보인다');
      await tester.tap(find.byTooltip('끝 1초 뒤로'));
      await tester.pumpAndSettle();
      expect(player.position, const Duration(minutes: 30, seconds: 11));

      await tester.tap(use('12초'));
      await tester.pumpAndSettle();
      expect(await answer, const VideoPart(1799000, 1811000));
    });

    testWidgets('틀어 두면 고른 끝에서 멈추고, 더 누르면 이어진다', (tester) async {
      await open(tester);
      final play = find.byKey(const ValueKey('video-part-play'));
      player.position = const Duration(minutes: 4, seconds: 59);
      await tester.tap(find.byTooltip('10초 후'));
      await tester.pumpAndSettle();
      player.position = const Duration(minutes: 4, seconds: 59);
      await tester.tap(play);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 600));
      expect(player.playing, isTrue);

      player.position = const Duration(minutes: 5, milliseconds: 100);
      await tester.pump(const Duration(milliseconds: 600));
      await tester.pump();
      expect(player.playing, isFalse);

      await tester.tap(play);
      await tester.pump();
      player.position = const Duration(minutes: 5, milliseconds: 700);
      await tester.pump(const Duration(milliseconds: 600));
      expect(player.playing, isTrue);
      await tester.tap(play);
      await tester.pumpAndSettle();
    });

    // 손잡이가 화면 끝에 붙어, 처음에서 끌면 폰의 '뒤로'가 먼저 먹었다.
    testWidgets('처음 자리의 손잡이도 화면 끝 뒤로 밀기 자리 밖에 있다', (tester) async {
      tester.view.systemGestureInsets =
          const FakeViewPadding(left: 32, right: 32);
      await open(tester);
      final slider =
          tester.getRect(find.byKey(const ValueKey('video-part-seek')));
      final band =
          tester.getRect(find.byKey(const ValueKey('video-part-band')));
      expect(slider.left, greaterThanOrEqualTo(32));
      expect(slider.right, lessThanOrEqualTo(411 - 32));
      expect(band.left, slider.left + 20, reason: '띠와 막대의 줄이 나란하다');
    });

    testWidgets('그냥 나가면 아무것도 안 고른 것', (tester) async {
      final answer = await open(tester);
      await tester.pageBack();
      await tester.pumpAndSettle();
      expect(await answer, isNull);
    });

    testWidgets('못 여는 파일이면 까닭을 적는다', (tester) async {
      player.broken = true;
      await open(tester);
      expect(find.text('이 파일은 재생할 수 없어요.'), findsOneWidget);
      expect(find.byType(ElevatedButton), findsNothing);
    });

    for (final (name, size, scale) in [
      ('작은 폰 큰 글씨', const Size(320, 640), 1.3),
      ('눕힌 폰', const Size(640, 320), 1.0),
    ]) {
      testWidgets('$name에서도 넘치지 않고 쓰기 단추가 보인다', (tester) async {
        tester.platformDispatcher.textScaleFactorTestValue = scale;
        addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
        await open(tester, size: size, fromMs: 55 * _minute);
        expect(tester.takeException(), isNull);
        expect(use('5분').hitTestable(), findsOneWidget);
        await tester.scrollUntilVisible(find.text('여기까지'), 60,
            scrollable: find.byType(Scrollable).first);
        expect(find.text('여기까지').hitTestable(), findsOneWidget);
        expect(tester.takeException(), isNull);
      });
    }
  });
}

final bool _hasFfmpeg = () {
  try {
    return Process.runSync('ffmpeg', ['-version']).exitCode == 0 &&
        Process.runSync('ffprobe', ['-version']).exitCode == 0;
  } catch (_) {
    return false;
  }
}();
