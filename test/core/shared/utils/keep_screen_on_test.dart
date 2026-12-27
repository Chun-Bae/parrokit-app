// 영상을 트는 동안 화면을 켜 두기(손님 눈 목록 29 '수2', 12-26).
//
// 실행: flutter test test/core/shared/utils/keep_screen_on_test.dart
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:parrokit/core/shared/utils/keep_screen_on.dart';

void main() {
  final sent = <bool>[];
  const channel = MethodChannel('parrokit/screen_on');

  void listen(WidgetTester tester) {
    sent.clear();
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(channel,
        (call) async {
      sent.add(call.arguments as bool);
      return null;
    });
    addTearDown(KeepScreenOn.reset);
  }

  testWidgets('트는 동안만 켜 두고, 같은 말은 한 번만 보낸다', (tester) async {
    listen(tester);
    KeepScreenOn.start();
    final clip = Object();
    KeepScreenOn.set(clip, true);
    KeepScreenOn.set(clip, true);
    expect(sent, [true]);
    KeepScreenOn.set(clip, false);
    KeepScreenOn.set(clip, false);
    expect(sent, [true, false]);
    KeepScreenOn.reset();
  });

  testWidgets('둘 중 하나가 멈춰도 다른 하나가 트는 동안은 켜 둔다', (tester) async {
    listen(tester);
    KeepScreenOn.start();
    final before = Object(), next = Object();
    KeepScreenOn.set(before, true);
    KeepScreenOn.set(next, true);
    KeepScreenOn.set(before, false);
    expect(sent, [true]);
    KeepScreenOn.reset();
  });

  testWidgets('오래 안 만지면 놓고, 다음 클립으로 넘어가도 다시 켜지 않는다', (tester) async {
    listen(tester);
    await tester.pumpWidget(const SizedBox.expand());
    KeepScreenOn.start();
    KeepScreenOn.set('a', true);
    await tester.pump(KeepScreenOn.untouched - const Duration(seconds: 1));
    expect(sent, [true]);
    await tester.pump(const Duration(seconds: 2));
    expect(sent, [true, false], reason: '틀어 둔 채 잠든 사람');
    KeepScreenOn.set('b', true);
    KeepScreenOn.set('a', false);
    expect(sent, [true, false]);

    await tester.tapAt(const Offset(10, 10));
    expect(sent, [true, false, true], reason: '다시 만지면 이어서 켜 둔다');
    KeepScreenOn.reset();
  });

  testWidgets('만질 때마다 처음부터 다시 센다', (tester) async {
    listen(tester);
    await tester.pumpWidget(const SizedBox.expand());
    KeepScreenOn.start();
    KeepScreenOn.set('a', true);
    for (var i = 0; i < 3; i++) {
      await tester.pump(KeepScreenOn.untouched - const Duration(minutes: 1));
      await tester.tapAt(const Offset(10, 10));
    }
    expect(sent, [true]);
    KeepScreenOn.reset();
  });

  testWidgets('화면은 안 만져도 따라 말하고 있으면 놓지 않는다', (tester) async {
    listen(tester);
    KeepScreenOn.start();
    KeepScreenOn.set('a', true);
    for (var i = 0; i < 3; i++) {
      await tester.pump(KeepScreenOn.untouched - const Duration(minutes: 1));
      KeepScreenOn.someoneIsHere();
    }
    expect(sent, [true]);
    KeepScreenOn.reset();
  });

  testWidgets('아이폰에서도 켜 두고, 맥에서는 아무것도 안 한다', (tester) async {
    listen(tester);
    debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
    KeepScreenOn.start();
    KeepScreenOn.set('a', true);
    expect(sent, [true]);
    KeepScreenOn.reset();

    sent.clear();
    debugDefaultTargetPlatformOverride = TargetPlatform.macOS;
    KeepScreenOn.start();
    KeepScreenOn.set('a', true);
    debugDefaultTargetPlatformOverride = null;
    expect(sent, isEmpty);
  });

  test('앱을 켤 때 시작하고, 안드로이드와 아이폰이 그 말을 알아듣는다', () {
    expect(File('lib/core/app/app.dart').readAsStringSync(),
        contains('KeepScreenOn.start();'));
    final activity =
        File('android/app/src/main/kotlin/com/bull/parrokit/MainActivity.kt')
            .readAsStringSync();
    expect(activity, contains('"parrokit/screen_on"'));
    expect(activity, contains('FLAG_KEEP_SCREEN_ON'));
    final delegate = File('ios/Runner/AppDelegate.swift').readAsStringSync();
    expect(delegate, contains('"parrokit/screen_on"'));
    expect(delegate, contains('isIdleTimerDisabled'));
  });
}
