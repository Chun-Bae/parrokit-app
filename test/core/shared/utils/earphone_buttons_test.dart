// 앱을 보고 있을 때의 이어폰 단추와, 이어폰이 빠진 순간(손님 눈 목록 27 '조2', 12-26).
//
// 실행: flutter test test/core/shared/utils/earphone_buttons_test.dart
import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:parrokit/core/shared/utils/earphone_buttons.dart';

class _Screen implements EarphoneTarget {
  @override
  bool earphonePlaying = false;
  final skips = <int>[];

  @override
  void earphoneToggle() => earphonePlaying = !earphonePlaying;

  @override
  void earphoneSkip(int step) => skips.add(step);
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(EarphoneButtons.reset);
  tearDown(() {
    EarphoneButtons.reset();
    debugDefaultTargetPlatformOverride = null;
  });

  test('한 번 누르면 멈추고 다시 누르면 잇는다', () {
    final screen = _Screen()..earphonePlaying = true;
    EarphoneButtons.add(screen);
    EarphoneButtons.toggle();
    expect(screen.earphonePlaying, isFalse);
    EarphoneButtons.toggle();
    expect(screen.earphonePlaying, isTrue);
  });

  test('소리를 내는 화면이 먼저 받고, 없으면 나중에 연 화면이 받는다', () {
    final under = _Screen()..earphonePlaying = true;
    final over = _Screen();
    EarphoneButtons.add(under);
    EarphoneButtons.add(over);
    EarphoneButtons.toggle();
    expect((under.earphonePlaying, over.earphonePlaying), (false, false));
    EarphoneButtons.skip(1);
    expect(under.skips, isEmpty);
    expect(over.skips, [1]);
  });

  test('받을 화면이 없으면 아무 일도 없다', () {
    EarphoneButtons.toggle();
    EarphoneButtons.skip(-1);
  });

  test('이어폰이 빠지면 내던 소리만 멈추고, 멈춰 있던 것은 그대로 둔다', () async {
    debugDefaultTargetPlatformOverride = TargetPlatform.android;
    final playing = _Screen()..earphonePlaying = true;
    final paused = _Screen();
    EarphoneButtons.add(playing);
    EarphoneButtons.add(paused);
    final before = EarphoneButtons.unplugged.value;

    // 안드로이드가 보내는 그대로(EarphoneUnplug.kt).
    await TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .handlePlatformMessage(
            'parrokit/earphone',
            const StandardMethodCodec()
                .encodeMethodCall(const MethodCall('unplugged')),
            (_) {});

    expect((playing.earphonePlaying, paused.earphonePlaying), (false, false));
    expect(EarphoneButtons.unplugged.value, before + 1);
  });

  // 아이폰은 영상만 시스템이 멈춘다. 홈 앵무새는 이어폰이 빠져도 스피커로 다음
  // 문장을 계속 말했다(12-29).
  test('아이폰도 이어폰이 빠지면 알린다. 영상은 시스템이 멈추니 건드리지 않는다', () async {
    debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
    final gone = StreamController<void>.broadcast();
    addTearDown(gone.close);
    var asked = 0;
    EarphoneButtons.iosUnplugged = () async {
      asked++;
      return gone.stream;
    };
    final video = _Screen()..earphonePlaying = true;
    EarphoneButtons.add(video);
    EarphoneButtons.start();
    await pumpEventQueue();
    expect(asked, 1, reason: '여러 번 불러도 한 번만 듣는다');

    final before = EarphoneButtons.unplugged.value;
    gone.add(null);
    await pumpEventQueue();
    expect(EarphoneButtons.unplugged.value, before + 1);
    expect(video.earphonePlaying, isTrue);
  });

  test('아이폰에서 들을 길이 없어도 앱은 그대로 돈다', () async {
    debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
    EarphoneButtons.iosUnplugged = () async => throw StateError('no session');
    EarphoneButtons.start();
    await pumpEventQueue();
  });
}
