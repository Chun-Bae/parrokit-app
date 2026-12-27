// 이어 듣기의 '미리 읽기'와 소리 쪽이 안 올라올 때(정리 잡 반복 513).
//
// 넘겨받기·멈추기·돌아가기는 `background_playback_provider_test`가 본다.
// 남은 것: 미리 읽어 둔 것과 **같은 소리인지**는 길·빠르기·시작·끝·반복을
// 모두 본다(하나라도 다르면 다시 읽는다 - 안 그러면 나갈 때 다른 빠르기로
// 이어진다). 미리 읽기가 실패하면 '읽어 둠'을 지워 다음에 다시 읽는다.
// 소리 쪽을 아예 못 부르면 멈추기·이어 틀기·돌아가기가 터지지 않고 넘어간다.
//
// 실행: flutter test test/features/collection/clip/player/background_playback_prepare_test.dart
import 'package:audio_service/audio_service.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:parrokit/core/shared/utils/audio_bg.dart';
import 'package:parrokit/core/shared/utils/clip_lines.dart';
import 'package:parrokit/core/state/provider/background_playback_provider.dart';

class _Handler extends BaseAudioHandler implements LocalSourceAudioHandler {
  final calls = <String>[];
  bool prepareFails = false;

  @override
  Duration get position => const Duration(seconds: 7);

  @override
  Future<void> prepareSourceLocal({
    required String absolutePath,
    double speed = 1.0,
    Duration? clipBegin,
    Duration? clipEnd,
    bool loop = false,
  }) async {
    calls.add('prepare');
    if (prepareFails) throw StateError('못 읽음');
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
  }) async =>
      calls.add('load ready=$sourceReady');

  @override
  Future<void> play() async => calls.add('play');
  @override
  Future<void> pause() async => calls.add('pause');
  @override
  Duration? clipBegin;

  @override
  Future<void> seekInFile(Duration position) async => calls.add('seek');
  @override
  Future<void> stop() async => calls.add('stop');
}

void main() {
  late _Handler handler;
  late bool handlerBroken;
  late BackgroundPlaybackProvider provider;

  setUp(() {
    handler = _Handler();
    handlerBroken = false;
    provider = BackgroundPlaybackProvider(handler: () async {
      if (handlerBroken) throw StateError('소리 쪽이 없다');
      return handler;
    });
  });
  tearDown(() => provider.dispose());

  Future<void> prepare({
    String path = '/tmp/a.mp4',
    double speed = 1.0,
    Duration? begin,
    Duration? end,
    bool loop = false,
  }) =>
      provider.prepare(
          absolutePath: path,
          speed: speed,
          clipBegin: begin,
          clipEnd: end,
          loop: loop);

  int prepares() => handler.calls.where((c) => c == 'prepare').length;

  test('같은 소리를 또 미리 읽으라고 하면 한 번만 읽는다', () async {
    await prepare();
    await prepare();
    expect(prepares(), 1);
  });

  group('하나라도 다르면 다시 읽는다', () {
    final cases = <String, Future<void> Function()>{
      '길': () => prepare(path: '/tmp/b.mp4'),
      '빠르기': () => prepare(speed: 1.25),
      '시작': () => prepare(begin: const Duration(seconds: 2)),
      '끝': () => prepare(end: const Duration(seconds: 9)),
      '반복': () => prepare(loop: true),
    };
    for (final MapEntry(key: label, value: other) in cases.entries) {
      test(label, () async {
        await prepare();
        await other();
        expect(prepares(), 2);
      });
    }
  });

  test('미리 읽기가 실패하면 다음에 다시 읽고, 나갈 때도 새로 읽는다', () async {
    handler.prepareFails = true;
    await prepare();
    handler.prepareFails = false;
    await prepare();
    expect(prepares(), 2, reason: '실패한 것을 읽어 둔 것으로 치지 않는다');

    handler.prepareFails = true;
    await prepare(speed: 2);
    await provider.takeOver(
      clipId: 1,
      title: '카페에서',
      absolutePath: '/tmp/a.mp4',
      position: Duration.zero,
      speed: 2,
    );
    expect(handler.calls, contains('load ready=false'));
  });

  test('A를 읽어 둔 뒤 B 읽기가 실패하면 A로 나가도 새로 읽는다', () async {
    // 실패한 B가 소리 쪽 자리를 반쯤 바꿨을 수 있다. A를 '읽어 둠'으로 남기면
    // 나갈 때 다시 안 읽어 엉뚱한 소리가 이어진다.
    await prepare();
    handler.prepareFails = true;
    await prepare(path: '/tmp/b.mp4');
    await provider.takeOver(
      clipId: 1,
      title: '카페에서',
      absolutePath: '/tmp/a.mp4',
      position: Duration.zero,
      speed: 1,
    );
    expect(handler.calls, contains('load ready=false'));
  });

  test('소리 쪽을 못 부르면 멈추기·이어 틀기·돌아가기가 터지지 않고 줄을 치운다', () async {
    await provider.takeOver(
      clipId: 1,
      title: '카페에서',
      absolutePath: '/tmp/a.mp4',
      position: Duration.zero,
      speed: 1,
    );
    expect(provider.isActive, isTrue);
    handler.calls.clear();

    handlerBroken = true;
    await provider.pause();
    await provider.resume();
    expect(handler.calls, isEmpty);
    expect(provider.current!.playing, isTrue, reason: '못 멈췄으면 그대로 둔다');

    expect(await provider.handBack(), Duration.zero, reason: '들은 자리를 모르면 처음부터');
    expect(provider.isActive, isFalse);
  });
}
