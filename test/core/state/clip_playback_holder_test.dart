// 새 플레이어를 화면 밖에서 들고 있는 곳(5차 4단계).

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:parrokit/core/content/clip_places.dart';
import 'package:parrokit/core/shared/player/native_player.dart';
import 'package:parrokit/core/shared/utils/audio_focus.dart';
import 'package:parrokit/core/state/provider/clip_playback_holder.dart';
import 'package:parrokit/features/collection/clip/player/presentation/engine/native_clip_player_engine.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late List<String> calls;
  late ClipPlaybackHolder holder;

  /// 네이티브 플레이어가 보내는 상태 소식. 기본은 아무것도 안 보낸다.
  late StreamController<dynamic> events;

  NativeClipPlayerEngine makeEngine() {
    const channel = MethodChannel('test/holder_player');
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, (call) async {
      calls.add(call.method);
      if (call.method == 'create') return {'textureId': 1};
      return null;
    });
    return NativeClipPlayerEngine(
      player: NativePlayerController(
        channel: channel,
        eventsOf: (_) => events.stream,
      ),
    );
  }

  setUp(() {
    calls = [];
    events = StreamController<dynamic>.broadcast();
    holder = ClipPlaybackHolder(engineOf: makeEngine);
  });

  tearDown(() async {
    holder.dispose();
    await events.close();
  });

  /// 네이티브가 '지금 이렇다'고 알린 것처럼 한다.
  Future<void> report({required bool playing}) async {
    events.add({'event': 'state', 'ready': true, 'playing': playing});
    await pumpEventQueue();
  }

  test('아무것도 안 들고 있으면 줄을 띄우지 않는다', () {
    expect(holder.isActive, isFalse);
    expect(holder.clipId, isNull);
  });

  test('열기만 하고 안 틀었으면 줄을 띄우지 않는다', () {
    // 플레이어를 열기만 해도 '듣는 중' 줄이 떴다(5차 4단계).
    holder.engineFor(clipId: 7, title: '카페에서');

    expect(holder.isActive, isFalse);
    expect(holder.clipId, 7, reason: '들고는 있다');
  });

  // 한 번이라도 소리가 나야 '듣는 중' 줄을 띄운다. 그 뒤 멈춰도 줄은 남는다
  // (닫기는 줄의 닫기 단추가 한다). 정리 잡 반복 461.
  test('한 번 틀어야 줄을 띄우고, 멈춰도 줄은 남는다', () async {
    final opened = holder.engineFor(clipId: 7, title: '카페에서');
    await opened.engine.open('/v.mp4', title: '카페에서');
    expect(holder.isActive, isFalse);
    expect(holder.isPlaying, isFalse);

    await report(playing: true);
    expect(holder.isActive, isTrue);
    expect(holder.isPlaying, isTrue);

    await report(playing: false);
    expect(holder.isActive, isTrue, reason: '멈춰도 줄은 남는다');
    expect(holder.isPlaying, isFalse);
  });

  test('다른 클립으로 바꾸면 다시 안 튼 것으로 센다', () async {
    final first = holder.engineFor(clipId: 7, title: '카페에서');
    await first.engine.open('/a.mp4');
    await report(playing: true);
    expect(holder.isActive, isTrue);

    holder.engineFor(clipId: 8, title: '공항에서');
    expect(holder.isActive, isFalse);
  });

  test('줄 이름은 플레이어가 읽어 둔 이름을 먼저, 없으면 받은 이름', () async {
    final opened = holder.engineFor(clipId: 7, title: '받은 이름');
    expect(holder.title, '받은 이름');
    await opened.engine.open('/v.mp4', title: '플레이어 이름');
    expect(holder.title, '플레이어 이름');
  });

  test('멈춤·이어 틀기는 들고 있는 플레이어에 그대로 보낸다', () async {
    await holder.pause(); // 들고 있는 것이 없으면 아무 일도 없다
    expect(calls, isEmpty);

    final opened = holder.engineFor(clipId: 7, title: '카페에서');
    await opened.engine.open('/v.mp4');
    calls.clear();
    await holder.pause();
    await holder.resume();
    expect(calls, ['pause', 'play']);
  });

  test('같은 클립이면 쓰던 플레이어를 그대로 준다', () {
    final first = holder.engineFor(clipId: 7, title: '카페에서');
    final again = holder.engineFor(clipId: 7, title: '카페에서');

    expect(identical(first.engine, again.engine), isTrue);
    expect(first.loaded, isFalse, reason: '처음에는 읽은 것이 없다');
    expect(holder.clipId, 7);
  });

  test('다른 클립이면 새로 만든다', () {
    final first = holder.engineFor(clipId: 7, title: '하나');
    final second = holder.engineFor(clipId: 8, title: '둘');

    expect(identical(first.engine, second.engine), isFalse);
    expect(holder.clipId, 8);
  });

  test('닫으면 들고 있던 것을 놓는다', () async {
    holder.engineFor(clipId: 7, title: '카페에서');

    await holder.stop();

    expect(holder.clipId, isNull);
    expect(holder.engine, isNull);
  });

  test('바뀌면 알린다', () {
    var notified = 0;
    holder.addListener(() => notified++);

    holder.engineFor(clipId: 7, title: '카페에서');

    expect(notified, greaterThan(0));
  });

  // ClipPlayerScreen.build가 engineFor를 부른다(5차 565). 그 자리에서 바로
  // 알리면 이 Provider를 듣고 있는 위젯에 markNeedsBuild가 걸려
  // 'setState() or markNeedsBuild() called during build'가 난다. 클립을
  // 열 때마다 났다.
  testWidgets('그리는 중에 불러도 터지지 않는다', (tester) async {
    var notified = 0;
    holder.addListener(() => notified++);

    // ClipPlayerScreen과 같은 모양: Provider가 위에 있고, 그 아래 위젯의
    // build가 engineFor를 부른다. 바로 알리면 이미 지어진 Provider
    // 자리에 markNeedsBuild가 걸린다.
    await tester.pumpWidget(
      ChangeNotifierProvider<ClipPlaybackHolder>.value(
        value: holder,
        child: Builder(
          builder: (context) {
            context.watch<ClipPlaybackHolder>();
            return Builder(
              builder: (inner) {
                inner.read<ClipPlaybackHolder>().engineFor(
                      clipId: 7,
                      title: '카페에서',
                    );
                return const SizedBox.shrink();
              },
            );
          },
        ),
      ),
    );

    expect(tester.takeException(), isNull);
    await tester.pump();
    expect(notified, greaterThan(0), reason: '미뤘어도 알리기는 한다');
  });

  test('다른 소리가 나면 들고 있던 것을 놓는다', () async {
    // 쇼츠나 문장 소리와 겹쳐 울리면 안 된다(5차).
    holder.engineFor(clipId: 7, title: '카페에서');

    await AudioFocus.instance.claim();

    expect(holder.engine, isNull);
  });

  // 아이폰은 화면을 나가도 이 플레이어가 계속 돈다(손님 눈 목록 40 '자3').
  test('화면 밖에서 듣다 멈추거나 닫은 자리를 적는다', () async {
    SharedPreferences.setMockInitialValues({});
    const length = Duration(minutes: 1);
    Future<void> at(int seconds, {required bool playing}) async {
      events.add({
        'event': 'state',
        'ready': true,
        'playing': playing,
        'positionMs': seconds * 1000,
      });
      await pumpEventQueue();
    }

    final opened = holder.engineFor(clipId: 7, title: '카페에서');
    await opened.engine.open('/v.mp4', title: '카페에서');
    await at(0, playing: false);
    expect(await ClipPlaces.of(7, length: length), isNull);

    await at(5, playing: true);
    await at(9, playing: false);
    expect(await ClipPlaces.of(7, length: length), const Duration(seconds: 9));

    await at(14, playing: true);
    await holder.stop();
    await pumpEventQueue();
    expect(await ClipPlaces.of(7, length: length), const Duration(seconds: 14));
  });

  test('들고 있는 것이 없으면 아무 일도 없다', () async {
    await AudioFocus.instance.claim();

    expect(holder.isActive, isFalse);
  });
}
