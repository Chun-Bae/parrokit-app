// 자막 파형 막대를 끌어 보는 자리 옮기기(정리 잡 반복 452).
//
// 끌기가 끝나면(놓거나 취소) '끄는 중'을 풀고 창을 영상의 지금 자리로
// 되돌린다. 안 풀면 영상이 움직여도 파형이 따라가지 않고, 누른 자리가 끌던
// 자리 기준으로 엉뚱하게 옮겨 간다. 이 위젯은 테스트가 없었고, 끝내는 함수가
// 쓰지도 않는 `[dynamic details]`를 받았다 - 그것을 빼며 이 테스트로 묶는다.
//
// 실행: flutter test test/features/content_studio/waveform_drag_test.dart
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:parrokit/core/shared/theme/app_theme.dart';
import 'package:parrokit/features/content-studio/captioning/presentation/widgets/audio_waveform_bar.dart';
import 'package:video_player/video_player.dart';

/// 자리를 옮겨 달라는 것만 적는 플레이어. 자리는 그대로 1분이다.
class _Player implements VideoPlayerController {
  final seeks = <int>[];

  @override
  VideoPlayerValue value = const VideoPlayerValue(
    duration: Duration(minutes: 5),
    position: Duration(minutes: 1),
    isInitialized: true,
  );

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

void main() {
  late _Player player;

  setUp(() => player = _Player());

  Future<void> pump(WidgetTester tester, {double zoom = 1}) async {
    await tester.pumpWidget(MaterialApp(
      theme: AppTheme.light,
      home: Scaffold(
        body: SizedBox(
          width: 400,
          child: AudioWaveformBar(
            videoController: player,
            waveformData: List.filled(200, 0.5),
            zoomFactor: zoom,
          ),
        ),
      ),
    ));
    await tester.pump();
  }

  Future<int> dragLeft(WidgetTester tester) async {
    player.seeks.clear();
    await tester.drag(find.byType(AudioWaveformBar), const Offset(-120, 0));
    await tester.pump();
    expect(player.seeks, isNotEmpty);
    return player.seeks.last;
  }

  testWidgets('왼쪽으로 끌면 뒤쪽(미래)으로 옮긴다', (tester) async {
    await pump(tester);
    final target = await dragLeft(tester);
    expect(target, greaterThan(60000));
    expect(player.seeks, orderedEquals([...player.seeks]..sort()),
        reason: '끄는 동안 한쪽으로만 간다');
  });

  testWidgets('놓으면 창이 영상 자리로 돌아와, 가운데를 누르면 지금 자리다', (tester) async {
    await pump(tester);
    await dragLeft(tester);
    player.seeks.clear();
    await tester.tap(find.byType(AudioWaveformBar));
    await tester.pump();
    // 창이 끌던 자리에 남아 있으면 끌던 끝으로 옮겨 간다.
    expect(player.seeks.single, closeTo(60000, 750));
  });

  // 창의 왼쪽 끝 시각 글로 본다. 10배 확대면 창은 30초, 가운데가 1분이라
  // 왼쪽 끝은 45초다. 창은 처음부터 영상 자리에 맞춰 둔다(안드로이드 점검 183).
  // 누르기는 끌기 인식을 '취소'로 끝내 같은 되돌리기를 한 번 더 부르므로,
  // 놓기만 따로 보려면 누르지 않고 본다.
  testWidgets('끄는 동안 창이 따라 움직이고, 놓으면 영상 자리로 돌아온다', (tester) async {
    await pump(tester, zoom: 10);
    expect(find.text('00:45.0'), findsOneWidget);

    final gesture = await tester
        .startGesture(tester.getCenter(find.byType(AudioWaveformBar)));
    for (var i = 0; i < 6; i++) {
      await gesture.moveBy(const Offset(-20, 0));
      await tester.pump();
    }
    expect(find.text('00:45.0'), findsNothing, reason: '끄는 동안 창이 따라 움직인다');

    await gesture.up();
    await tester.pump();
    expect(find.text('00:45.0'), findsOneWidget);
  });

  // 준비가 끝난 컨트롤러를 받고 아직 소식이 없어도 창은 영상 자리에 맞는다.
  // 전에는 창이 0부터라 끝 시각이 영상 끝(05:00.0)으로 보였다(안드로이드 점검 183).
  testWidgets('처음 그릴 때부터 창이 영상 자리에 맞는다', (tester) async {
    await pump(tester);
    expect(find.text('02:30.0'), findsNothing);
    expect(find.text('05:00.0'), findsNothing);
    // 확대 없이 창은 5분, 가운데가 1분이라 오른쪽 끝은 3분 30초다.
    expect(find.text('03:30.0'), findsOneWidget);
  });

  testWidgets('다시 끌면 영상의 지금 자리에서 새로 센다', (tester) async {
    await pump(tester);
    final first = await dragLeft(tester);
    final second = await dragLeft(tester);
    // 플레이어 자리는 그대로 1분이다. 지난 끌기의 끝에서 이어 가면 두 배로 간다.
    expect(second, first);
  });
}
