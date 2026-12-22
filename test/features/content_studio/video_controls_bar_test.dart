// 자막 만들기 영상 아래 조작 줄(`video_controls_bar`, 정리 잡 반복 466).
//
// 129줄이 한 줄도 안 돌았다(반복 465에서 확대·축소 단추만 돌았다). 앞뒤로
// 몇 초 옮기기·처음으로·재생 단추를 가짜 플레이어로 묶는다. 깨지면 영상 앞이나
// 끝을 넘어 옮기려 하거나, 영상을 열기 전에 재생을 눌러도 아무 일이 없다.
//
// 실행: flutter test test/features/content_studio/video_controls_bar_test.dart
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:parrokit/core/shared/theme/app_theme.dart';
import 'package:parrokit/features/content-studio/captioning/presentation/widgets/video_controls_bar.dart';
import 'package:video_player/video_player.dart';

/// 옮겨 달라는 자리만 적는 플레이어.
class _Player implements VideoPlayerController {
  _Player(this.value);

  final seeks = <int>[];

  @override
  VideoPlayerValue value;

  @override
  Future<void> seekTo(Duration position) async =>
      seeks.add(position.inMilliseconds);
  @override
  void addListener(VoidCallback listener) {}
  @override
  void removeListener(VoidCallback listener) {}

  @override
  dynamic noSuchMethod(Invocation i) =>
      throw UnsupportedError('${i.memberName}');
}

VideoPlayerValue _at(int positionMs,
        {bool ready = true, bool playing = false}) =>
    VideoPlayerValue(
      duration: const Duration(seconds: 10),
      position: Duration(milliseconds: positionMs),
      isInitialized: ready,
      isPlaying: playing,
    );

void main() {
  late List<String> calls;

  setUp(() => calls = []);

  Future<void> pump(WidgetTester tester, _Player? player,
      {double skipSeconds = 3}) async {
    tester.view.physicalSize = const Size(600, 300);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(MaterialApp(
      theme: AppTheme.light,
      home: Scaffold(
        body: VideoControlsBar(
          controller: player,
          onPlayInline: () => calls.add('play-inline'),
          onToggleInline: () => calls.add('toggle'),
          onStopInline: () => calls.add('stop'),
          skipSeconds: skipSeconds,
        ),
      ),
    ));
  }

  /// 이름표 위의 아이콘 단추를 누른다(이름표 글자는 단추 밖이다).
  Future<void> tapLabel(WidgetTester tester, String label) async {
    final column = find
        .ancestor(of: find.text(label), matching: find.byType(Column))
        .first;
    await tester.tap(find.descendant(of: column, matching: find.byType(Icon)));
    await tester.pump(const Duration(milliseconds: 300));
  }

  // 안드로이드 '디스플레이 크기'를 가장 크게 하면 폭이 약 320dp다. 그때 줄이
  // 넘쳐 '처음으로'가 잘리고 '설정'은 화면 밖이었다(안드로이드 점검 68번).
  testWidgets('좁은 폭에서도 넘치지 않고 설정까지 화면 안에 있다', (tester) async {
    tester.view.physicalSize = const Size(300, 300);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(MaterialApp(
      theme: AppTheme.light,
      home: Scaffold(
        body: VideoControlsBar(
          controller: null,
          onPlayInline: () {},
          onToggleInline: () {},
          onStopInline: () {},
          skipSeconds: 3,
        ),
      ),
    ));
    expect(tester.takeException(), isNull);
    final settings = tester.getRect(find.text('설정'));
    expect(settings.right, lessThanOrEqualTo(300));
    expect(settings.left, greaterThanOrEqualTo(0));
  });

  testWidgets('앞뒤로 옮기기는 지금 자리에서 그만큼, 처음으로는 0', (tester) async {
    final player = _Player(_at(5000));
    await pump(tester, player);
    await tapLabel(tester, '3초 후');
    await tapLabel(tester, '3초 전');
    await tapLabel(tester, '처음으로');
    expect(player.seeks, [8000, 2000, 0]);
  });

  testWidgets('영상 앞·끝을 넘지 않는다', (tester) async {
    final early = _Player(_at(1000));
    await pump(tester, early);
    await tapLabel(tester, '3초 전');
    expect(early.seeks, [0]);

    final late = _Player(_at(9000));
    await pump(tester, late);
    await tapLabel(tester, '3초 후');
    expect(late.seeks, [10000]);
  });

  testWidgets('옮기는 초는 받은 값, 소수면 한 자리까지 적는다', (tester) async {
    final player = _Player(_at(5000));
    await pump(tester, player, skipSeconds: 1.5);
    expect(find.text('1.5초 전'), findsOneWidget);
    await tapLabel(tester, '1.5초 후');
    expect(player.seeks, [6500]);
  });

  testWidgets('영상을 열기 전: 옮기기·처음으로는 꺼지고, 재생은 영상을 연다', (tester) async {
    final player = _Player(_at(0, ready: false));
    await pump(tester, player);
    await tapLabel(tester, '3초 후');
    await tapLabel(tester, '처음으로');
    expect(player.seeks, isEmpty);

    await tester.tap(find.byIcon(Icons.play_arrow_rounded));
    await tester.pump(const Duration(milliseconds: 300));
    expect(calls, ['play-inline']);
  });

  testWidgets('연 뒤에는 재생 단추가 틀기·멈추기를 바꾸고, 모양이 상태를 따른다', (tester) async {
    await pump(tester, _Player(_at(5000, playing: true)));
    expect(find.byIcon(Icons.pause_rounded), findsOneWidget);
    await tester.tap(find.byIcon(Icons.pause_rounded));
    await tester.pump(const Duration(milliseconds: 300));
    expect(calls, ['toggle']);

    await pump(tester, _Player(_at(10000)));
    expect(find.byIcon(Icons.replay_rounded), findsOneWidget, reason: '끝이면 다시');

    await pump(tester, _Player(_at(4000)));
    expect(find.byIcon(Icons.play_arrow_rounded), findsOneWidget);
  });

  // 반복 729: 꺼진 단추 모양(`onTap != null`이면 켜진 색)과 누를 때 살짝
  // 줄어드는 움직임(켜진 단추만)을 `==`로 바꿔도 통과했다. 그러면 꺼진
  // 단추가 켜진 색으로 보이고, 눌러도 안 되는 단추가 눌리는 듯 움직인다.
  group('켜짐·꺼짐 모양', () {
    Finder iconOf(String label) => find.descendant(
        of: find
            .ancestor(of: find.text(label), matching: find.byType(Column))
            .first,
        matching: find.byType(Icon));
    double alphaOf(WidgetTester tester, String label) =>
        tester.widget<Icon>(iconOf(label)).color!.a;
    double scaleOf(WidgetTester tester, String label) => tester
        .widget<ScaleTransition>(find
            .ancestor(of: iconOf(label), matching: find.byType(ScaleTransition))
            .first)
        .scale
        .value;

    testWidgets('영상을 열기 전엔 옮기기 단추가 흐리고, 열면 진하다', (tester) async {
      await pump(tester, _Player(_at(0, ready: false)));
      expect(alphaOf(tester, '처음으로'), closeTo(0.3, 0.01));

      await pump(tester, _Player(_at(4000)));
      expect(alphaOf(tester, '처음으로'), greaterThan(0.9));
    });

    testWidgets('켜진 단추만 누르는 동안 줄었다가 떼면 돌아온다', (tester) async {
      await pump(tester, _Player(_at(4000)));
      var press = await tester.startGesture(tester.getCenter(iconOf('처음으로')));
      // 누름은 잠깐(100ms) 뒤에 알려지고, 움직임은 그다음 장면부터 흐른다.
      await tester.pump(const Duration(milliseconds: 150));
      await tester.pump(const Duration(milliseconds: 50));
      expect(scaleOf(tester, '처음으로'), lessThan(1));
      await press.up();
      await tester.pumpAndSettle();
      expect(scaleOf(tester, '처음으로'), 1);

      // 누르다가 밖으로 끌어 취소해도 돌아온다.
      press = await tester.startGesture(tester.getCenter(iconOf('처음으로')));
      await tester.pump(const Duration(milliseconds: 150));
      await press.moveBy(const Offset(0, 200));
      await press.cancel();
      await tester.pumpAndSettle();
      expect(scaleOf(tester, '처음으로'), 1);

      await pump(tester, _Player(_at(0, ready: false)));
      press = await tester.startGesture(tester.getCenter(iconOf('처음으로')));
      await tester.pump(const Duration(milliseconds: 150));
      await tester.pump(const Duration(milliseconds: 50));
      expect(scaleOf(tester, '처음으로'), 1, reason: '꺼진 단추');
      await press.up();
    });
  });

  // 건너뛸 초 이름표는 한 곳에서 만든다(정리 잡 반복 469).
  group('skipSecondsText', () {
    test('정수 초는 소수점 없이, 소수는 한 자리', () {
      expect(skipSecondsText(3), '3초');
      expect(skipSecondsText(10), '10초');
      expect(skipSecondsText(0.5), '0.5초');
      expect(skipSecondsText(3.5), '3.5초');
    });

    test('네 자리가 이것을 쓰고 식을 따로 적지 않는다', () {
      String code(String path) => File(path)
          .readAsLinesSync()
          .where((l) => !l.trimLeft().startsWith('//'))
          .join('\n');
      const dir = 'lib/features/content-studio/captioning/presentation/widgets';
      final bar = code('$dir/video_controls_bar.dart');
      final picked = code('$dir/picked_state.dart');
      expect('skipSecondsText(widget.skipSeconds)'.allMatches(bar).length, 2);
      expect('skipSecondsText('.allMatches(picked).length, 2);
      // 식은 함수 안 한 번뿐이다.
      final pattern = RegExp(r'truncateToDouble\(\) \? 0 : 1');
      expect(pattern.allMatches(bar).length, 1);
      expect(pattern.allMatches(picked), isEmpty);
    });
  });
}
