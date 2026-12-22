// 파형 위 구간 칸: 고르기·풀기, 끌어 옮기기, 손잡이로 늘이기(반복 730).
//
// `audio_waveform_bar`에서 `==`↔`!=`를 바꿔도 통과한 자리:
// - 칸을 누르면 그 칸을 고르고(`_selected != next`면 바꿈), 빈 곳을 누르면
//   푼다(`_selected != null`이면 비움). 뒤집으면 눌러도 안 골라지고, 빈 곳을
//   눌러도 손잡이가 남는다
// - 끌어 옮기기·손잡이 늘이기는 움직인 만큼(ms)이 0이면 그만둔다
//   (`deltaMs == 0`). 뒤집으면 끌어도 아무 일이 없다
// - 칸은 고치기나 고르기 중 하나라도 받으면 누를 수 있다(`canInteract`).
//   뒤집으면 고치기를 안 받는 칸은 눌러도 고름을 알리지 않는다
//
// 창은 5분 영상 전체(확대 1), 폭 400이라 1px = 750ms다. 창은 처음부터 영상
// 자리를 가운데에 두므로(안드로이드 점검 183) 영상 자리를 2분 30초로 두어 창을
// 0~5분에 맞춘다. 0번 칸은 60~120초, 그래서 x 80~160 자리에 있다.
//
// 실행: flutter test test/features/content_studio/waveform_overlay_test.dart
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:parrokit/core/shared/theme/app_theme.dart';
import 'package:parrokit/features/content-studio/captioning/presentation/widgets/audio_waveform_bar.dart';
import 'package:video_player/video_player.dart';

class _Player implements VideoPlayerController {
  @override
  VideoPlayerValue value = const VideoPlayerValue(
    duration: Duration(minutes: 5),
    position: Duration(seconds: 150),
    isInitialized: true,
  );

  @override
  Future<void> seekTo(Duration position) async {}
  @override
  void addListener(VoidCallback listener) {}
  @override
  void removeListener(VoidCallback listener) {}

  @override
  dynamic noSuchMethod(Invocation i) =>
      throw UnsupportedError('${i.memberName}');
}

const _range = WaveformOverlayRange(
    segmentIndex: 0, startMs: 60000, endMs: 120000, color: Colors.orange);

void main() {
  late List<WaveformOverlayRange> changes;
  late List<int?> selections;
  late List<int> picked;

  setUp(() {
    changes = [];
    selections = [];
    picked = [];
  });

  Future<void> pump(WidgetTester tester,
      {bool editable = true, int? selected}) async {
    await tester.pumpWidget(MaterialApp(
      theme: AppTheme.light,
      home: Scaffold(
        body: Align(
          alignment: Alignment.topLeft,
          child: SizedBox(
            width: 400,
            child: AudioWaveformBar(
              videoController: _Player(),
              waveformData: List.filled(200, 0.5),
              overlayRanges: const [_range],
              onOverlayRangeChanged: editable ? changes.add : null,
              onOverlaySelected: picked.add,
              onOverlaySelectionChanged: selections.add,
              initialSelectedOverlaySegmentIndex: selected,
            ),
          ),
        ),
      ),
    ));
    await tester.pump();
  }

  Offset at(WidgetTester tester, double x) =>
      tester.getTopLeft(find.byType(AudioWaveformBar)) + Offset(x, 20);

  /// 고른 칸에만 양쪽 손잡이가 붙는다. 그 수로 골랐는지 본다.
  int handles(WidgetTester tester) => find
      .byWidgetPredicate((w) => w.runtimeType.toString() == '_OverlayHandle')
      .evaluate()
      .length;

  testWidgets('칸을 누르면 고르고, 빈 곳을 누르면 푼다', (tester) async {
    await pump(tester, editable: false);
    expect(handles(tester), 0);

    await tester.tapAt(at(tester, 120));
    await tester.pump();
    expect(handles(tester), 2);
    expect(selections.last, 0);
    // 고치기를 안 받는 칸도 눌림은 알린다(`canInteract`는 고치기 또는 고르기).
    expect(picked, contains(0));

    await tester.tapAt(at(tester, 320));
    await tester.pump();
    expect(handles(tester), 0);
    expect(selections.last, isNull);
  });

  // 지금 동작: 칸을 옆으로만 끌면 파형 자체의 가로 끌기(보는 자리 옮기기)가
  // 먼저 이겨 칸은 안 움직인다(가로 끌기는 18px, 칸의 끌기는 36px에서 정해진다).
  // 먼저 세로로 36px 넘게 끌어 칸의 끌기가 이긴 뒤 옆으로 옮긴다.
  testWidgets('고르지 않은 칸을 끌면 끈 만큼 옮긴다', (tester) async {
    await pump(tester);
    final gesture = await tester.startGesture(at(tester, 120));
    await gesture.moveBy(const Offset(0, 40));
    await gesture.moveBy(const Offset(20, 0));
    await gesture.up();
    await tester.pump();

    expect(changes, isNotEmpty);
    final moved = changes.last;
    expect(moved.startMs, _range.startMs + 15000, reason: '20px = 15초');
    expect(moved.endMs, _range.endMs + 15000, reason: '길이는 그대로');
  });

  testWidgets('고른 칸은 오른쪽 손잡이를 끌어 끝만 늘인다', (tester) async {
    await pump(tester, selected: 0);
    expect(handles(tester), 2);

    final right = find
        .byWidgetPredicate((w) => w.runtimeType.toString() == '_OverlayHandle')
        .last;
    await tester.drag(right, const Offset(40, 0));

    expect(changes, isNotEmpty);
    expect(changes.last.startMs, _range.startMs);
    expect(changes.last.endMs, greaterThan(_range.endMs));
  });

  // 반복 731: 고른 칸이 목록에서 빠지면 고름을 푼다(`_selected != null`이고
  // 그 칸이 더는 없으면). 두 조건을 `==`↔`!=`로 바꿔도 통과했다. 그러면 지운
  // 구간의 번호가 고른 채 남아, 같은 번호 칸이 다시 생기면 저절로 골라진다.
  testWidgets('고른 칸이 빠지면 고름을 풀어, 다시 생겨도 안 골라져 있다', (tester) async {
    const other = WaveformOverlayRange(
        segmentIndex: 1, startMs: 200000, endMs: 240000, color: Colors.blue);
    final ranges = ValueNotifier<List<WaveformOverlayRange>>([_range, other]);
    await tester.pumpWidget(MaterialApp(
      theme: AppTheme.light,
      home: Scaffold(
        body: SizedBox(
          width: 400,
          child: ValueListenableBuilder<List<WaveformOverlayRange>>(
            valueListenable: ranges,
            builder: (_, value, __) => AudioWaveformBar(
              videoController: _Player(),
              waveformData: List.filled(200, 0.5),
              overlayRanges: value,
              onOverlayRangeChanged: changes.add,
              initialSelectedOverlaySegmentIndex: 0,
            ),
          ),
        ),
      ),
    ));
    await tester.pump();
    expect(handles(tester), 2);

    ranges.value = [other];
    await tester.pump();
    ranges.value = [_range, other];
    await tester.pump();

    expect(handles(tester), 0);
  });
}
