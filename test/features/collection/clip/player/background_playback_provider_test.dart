// 플레이어를 나가도 이어 듣기(5차, 사용자 요청).

import 'dart:async';
import 'dart:io';

import 'package:audio_service/audio_service.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:parrokit/core/shared/utils/audio_bg.dart';
import 'package:parrokit/core/shared/utils/clip_lines.dart';
import 'package:parrokit/core/shared/utils/audio_focus.dart';
import 'package:parrokit/core/content/clip_places.dart';
import 'package:parrokit/core/state/provider/background_playback_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// 실제 소리를 내지 않고 부른 것만 적어 두는 가짜 핸들러.
class _FakeHandler extends BaseAudioHandler implements LocalSourceAudioHandler {
  final calls = <String>[];
  @override
  Duration position = const Duration(seconds: 7);
  bool loadFails = false;

  /// 읽기를 일부러 늦추고 싶을 때.
  Completer<void>? loadGate;

  @override
  Future<void> prepareSourceLocal({
    required String absolutePath,
    double speed = 1.0,
    Duration? clipBegin,
    Duration? clipEnd,
    bool loop = false,
  }) async {
    if (loadFails) throw StateError('못 읽음');
    calls.add('prepare:$absolutePath speed=$speed loop=$loop');
  }

  @override
  Future<void> loadSourceLocal({
    required String absolutePath,
    double speed = 1.0,
    Duration? clipBegin,
    Duration? clipEnd,
    bool loop = false,
    String? title,
    String? subtitle,
    Uri? artUri,
    bool sourceReady = false,
    List<ClipLine> lines = const [],
  }) async {
    if (loadFails) throw StateError('못 읽음');
    if (loadGate != null) await loadGate!.future;
    calls.add('load:$absolutePath speed=$speed loop=$loop title=$title '
        'ready=$sourceReady');
  }

  /// just_audio처럼 '재생이 끝날 때'까지 안 끝나는 Future를 주는 흉내.
  bool playNeverReturns = false;
  final _playForever = Completer<void>();

  @override
  Future<void> play() {
    calls.add('play');
    playbackState.add(PlaybackState(
        playing: true, processingState: AudioProcessingState.ready));
    if (playNeverReturns) return _playForever.future;
    return Future<void>.value();
  }

  /// false면 멈춰도 상태 소식을 안 보낸다(소식이 늦게 오는 기기 흉내).
  bool reportsPause = true;

  @override
  Future<void> pause() async {
    calls.add('pause');
    if (reportsPause) {
      playbackState.add(PlaybackState(
          playing: false, processingState: AudioProcessingState.ready));
    }
  }

  @override
  Duration? clipBegin;

  @override
  Future<void> seekInFile(Duration p) async => calls.add('seek:${p.inSeconds}');

  @override
  Future<void> stop() async {
    calls.add('stop');
    playbackState.add(PlaybackState(
        playing: false, processingState: AudioProcessingState.idle));
  }

  /// 끝까지 들었을 때 플레이어가 알리는 것과 같은 상태.
  void finish() => playbackState.add(PlaybackState(
      playing: false, processingState: AudioProcessingState.completed));
}

void main() {
  late _FakeHandler handler;
  late BackgroundPlaybackProvider provider;
  late int handlerCalls;

  setUp(() {
    handler = _FakeHandler();
    handlerCalls = 0;
    provider = BackgroundPlaybackProvider(handler: () async {
      handlerCalls++;
      return handler;
    });
  });

  tearDown(() => provider.dispose());

  Future<void> takeOver({int clipId = 1, String title = '카페에서'}) =>
      provider.takeOver(
        clipId: clipId,
        title: title,
        absolutePath: '/tmp/a.mp4',
        position: const Duration(seconds: 3),
        speed: 1.5,
        loop: true,
      );

  test('나갈 때 넘기면 그 자리부터 이어서 튼다', () async {
    await takeOver();

    expect(handler.calls, contains('seek:3'));
    expect(handler.calls, contains('play'));
    expect(handler.calls.first, contains('speed=1.5'));
    expect(handler.calls.first, contains('loop=true'));
    expect(provider.isActive, isTrue);
    expect(provider.current!.title, '카페에서');
    expect(provider.current!.playing, isTrue);
  });

  test('멈추고 다시 이어 들을 수 있다', () async {
    await takeOver();

    await provider.pause();
    expect(provider.current!.playing, isFalse);

    await provider.resume();
    expect(provider.current!.playing, isTrue);
  });

  // 반복 691: 같음 검사 셋을 뒤집어도 위 테스트가 통과했다 - 멈춤은 늘 소리
  // 쪽 소식으로도 반영돼서, 둘 중 하나만 고장 나도 몰랐다.
  test('잠금 화면에서 멈추면(소리 쪽 소식만 와도) 줄도 멈춤이 된다', () async {
    await takeOver();
    handler.playbackState.add(PlaybackState(
        playing: false, processingState: AudioProcessingState.ready));
    await pumpEventQueue();
    expect(provider.current!.playing, isFalse);
    // 한 번 받은 뒤에도 계속 듣는다(줄을 바꿀 때 구독을 끊지 않는다).
    handler.playbackState.add(PlaybackState(
        playing: true, processingState: AudioProcessingState.ready));
    await pumpEventQueue();
    expect(provider.current!.playing, isTrue);
  });

  test('소리 쪽 소식이 없어도 멈추기를 누르면 바로 멈춤으로 보인다', () async {
    handler.reportsPause = false;
    await takeOver();
    await provider.pause();
    expect(provider.current!.playing, isFalse);
  });

  test('돌아가면 소리를 멈추고 들은 자리를 돌려준다', () async {
    await takeOver();

    final at = await provider.handBack();

    expect(at, const Duration(seconds: 7));
    expect(handler.calls, contains('stop'));
    expect(provider.isActive, isFalse, reason: '줄도 사라진다');
  });

  test('닫으면 멈추고 줄이 사라진다', () async {
    await takeOver();

    await provider.stop();

    expect(handler.calls, contains('stop'));
    expect(provider.isActive, isFalse);
  });

  // 듣는 쪽(아래 '듣는 중' 줄)은 알림을 받아야 다시 그린다. 알리는 갈래가
  // 뒤집히면 줄이 뜨지도, 멈춤으로 바뀌지도, 사라지지도 않는다(정리 잡
  // 반복 765, 부정 빼기).
  test('줄이 뜨고 멈추고 사라질 때마다 듣는 쪽에 알린다', () async {
    var notified = 0;
    provider.addListener(() => notified++);

    await takeOver();
    expect(notified, greaterThan(0), reason: '줄이 뜬다');

    final beforePause = notified;
    await provider.pause();
    expect(notified, greaterThan(beforePause), reason: '멈춤으로 바뀐다');

    final beforeStop = notified;
    await provider.stop();
    expect(notified, greaterThan(beforeStop), reason: '줄이 사라진다');
  });

  test('소리를 못 틀면 줄을 띄우지 않는다', () async {
    handler.loadFails = true;

    await takeOver();

    expect(provider.isActive, isFalse);
  });

  test('경로가 없으면 아무 일도 하지 않는다', () async {
    await provider.takeOver(
      clipId: 1,
      title: '제목',
      absolutePath: '',
      position: Duration.zero,
      speed: 1,
    );

    expect(handler.calls, isEmpty);
    expect(provider.isActive, isFalse);
  });

  // 알림에서 끈 뒤에도 줄이 남아, 눌러도 소리가 안 나는 줄이 됐다.
  test('알림에서 끄면 줄도 사라진다', () async {
    await takeOver();
    await handler.stop();
    await Future<void>.delayed(Duration.zero);
    expect(provider.current, isNull);
  });

  test('한 줄만 듣다 돌아가면 그 줄이 어디였는지도 알려 준다', () async {
    await takeOver();
    handler.clipBegin = const Duration(seconds: 6);
    await provider.handBack();
    expect(provider.heardFrom, const Duration(seconds: 6));
    handler.clipBegin = null;
    await provider.handBack();
    expect(provider.heardFrom, isNull);
  });

  test('끝까지 들으면 줄이 알아서 사라진다', () async {
    await takeOver();

    handler.finish();
    // 상태 알림이 한 바퀴 돌 때까지 기다린다.
    await Future<void>.delayed(const Duration(milliseconds: 20));

    expect(provider.isActive, isFalse, reason: '눌러도 소리가 안 나는 줄이 남으면 안 된다');
    expect(handler.calls, contains('stop'));
  });

  test('재생 시작을 기다리느라 줄이 늦게 뜨지 않는다', () async {
    // just_audio의 play()는 재생이 끝나야 Future가 끝난다. 그것을 기다렸더니
    // 소리는 나는데 줄을 띄우는 코드까지 못 가서, 첫 진입에는 줄이 안 뜨고
    // 다음에 들어가 멈출 때에야 뒤늦게 떴다(5차, 사용자 신고).
    handler.playNeverReturns = true;

    await takeOver().timeout(const Duration(seconds: 2));

    expect(handler.calls, contains('play'));
    expect(provider.isActive, isTrue, reason: '첫 진입에서 바로 줄이 떠야 한다');
  });

  test('플레이어가 열릴 때 소리를 미리 읽어 둔다', () async {
    await provider.prepare(absolutePath: '/tmp/a.mp4', speed: 1.5, loop: true);

    expect(handlerCalls, 1);
    expect(handler.calls, ['prepare:/tmp/a.mp4 speed=1.5 loop=true']);
    expect(provider.isActive, isFalse, reason: '읽어만 두고 틀지는 않는다');
  });

  test('미리 읽어 둔 그대로 나가면 다시 읽지 않는다', () async {
    await provider.prepare(absolutePath: '/tmp/a.mp4', speed: 1.5, loop: true);
    await takeOver();

    expect(handler.calls.last, isNot(contains('load')));
    expect(handler.calls.firstWhere((c) => c.startsWith('load:')),
        contains('ready=true'));
  });

  test('보던 것과 다르면 나갈 때 읽는다', () async {
    await provider.prepare(absolutePath: '/tmp/a.mp4', speed: 1.0, loop: false);
    await takeOver(); // speed=1.5, loop=true

    expect(handler.calls.firstWhere((c) => c.startsWith('load:')),
        contains('ready=false'));
  });

  test('이어 듣는 중에는 미리 읽기가 소리를 건드리지 않는다', () async {
    await takeOver();
    handler.calls.clear();

    await provider.prepare(absolutePath: '/tmp/b.mp4', speed: 1.0, loop: false);

    expect(handler.calls, isEmpty);
    expect(provider.current!.title, '카페에서');
  });

  test('소리를 읽는 동안에도 줄은 이미 떠 있다', () async {
    // 다 읽은 뒤에 띄웠더니 한 템포 늦게 생겼다(5차, 사용자 신고).
    handler.loadGate = Completer<void>();
    final pending = takeOver();

    await Future<void>.delayed(const Duration(milliseconds: 10));
    expect(provider.isActive, isTrue, reason: '기다리는 동안에도 줄은 떠 있다');
    expect(provider.current!.playing, isTrue);

    handler.loadGate!.complete();
    await pending;
    expect(provider.isActive, isTrue);
  });

  test('다른 소리가 나면 듣던 것이 멈춘다', () async {
    // 이어 듣는 동안 쇼츠나 문장 소리가 겹쳐 울렸다(5차, 사용자 요청).
    await takeOver();

    await AudioFocus.instance.claim();

    expect(provider.isActive, isFalse);
    expect(handler.calls, contains('stop'));
  });

  test('듣는 중이 아니면 소리 쪽을 괜히 깨우지 않는다', () async {
    await AudioFocus.instance.claim();

    expect(handlerCalls, 0);
    expect(handler.calls, isEmpty);
  });

  test('소리 쪽이 늦게 올라와도 한 번 더 해 본다', () async {
    var tries = 0;
    final late_ = BackgroundPlaybackProvider(handler: () async {
      tries++;
      if (tries == 1) throw StateError('아직 안 올라옴');
      return handler;
    });
    addTearDown(late_.dispose);

    await late_.takeOver(
      clipId: 1,
      title: '카페에서',
      absolutePath: '/tmp/a.mp4',
      position: Duration.zero,
      speed: 1,
    );

    expect(tries, 2);
    expect(late_.isActive, isTrue, reason: '첫 진입에서도 줄이 떠야 한다');
  });

  // 나갈 때 자리만 적으면, 소리로 더 들은 만큼이 사라진다(손님 눈 목록 40 '자3').
  group('소리로 이어 듣던 자리도 적는다', () {
    const length = Duration(minutes: 1);
    setUp(() => SharedPreferences.setMockInitialValues({}));

    test('멈추거나, 끝까지 듣거나, 닫을 때', () async {
      await takeOver(clipId: 5);
      handler.position = const Duration(seconds: 20);
      await handler.pause();
      await pumpEventQueue();
      expect(
          await ClipPlaces.of(5, length: length), const Duration(seconds: 20));

      handler.position = const Duration(seconds: 33);
      await provider.stop();
      await pumpEventQueue();
      expect(
          await ClipPlaces.of(5, length: length), const Duration(seconds: 33));

      await takeOver(clipId: 5);
      handler.position = const Duration(seconds: 58);
      handler.finish();
      await pumpEventQueue();
      expect(
          await ClipPlaces.of(5, length: length), const Duration(seconds: 58));
    });

    test('아직 못 읽었으면 앞에 듣던 것의 자리를 적지 않는다', () async {
      handler.loadGate = Completer<void>();
      final taking = takeOver(clipId: 5);
      await pumpEventQueue();
      await provider.stop();
      await pumpEventQueue();
      expect(await ClipPlaces.of(5, length: length), isNull);
      handler.loadGate!.complete();
      await taking;
    });
  });

  // 핸들러에만 있는 것(미리 읽기·읽기·위치)은 타입을 거쳐 부른다(정리 잡 반복 450).
  // `as dynamic`으로 부르면 이름을 틀려도 컴파일이 못 잡고, 실행 중 오류는
  // 넓은 catch에 묻혀 소리만 조용히 안 난다.
  test('lib는 소리 핸들러를 dynamic으로 부르지 않는다', () {
    final offenders = <String>[];
    for (final file in Directory('lib').listSync(recursive: true)) {
      if (file is! File || !file.path.endsWith('.dart')) continue;
      final lines = file.readAsLinesSync();
      for (var i = 0; i < lines.length; i++) {
        final line = lines[i].trimLeft();
        if (line.startsWith('//')) continue;
        if (line.contains('as dynamic)')) {
          offenders.add('${file.path}:${i + 1}');
        }
      }
    }
    expect(offenders, isEmpty);
    final handler =
        File('lib/core/shared/utils/audio_bg.dart').readAsStringSync();
    expect(handler, contains('implements LocalSourceAudioHandler'),
        reason: '진짜 핸들러가 그 타입을 따라야 캐스팅이 산다');
  });
}
