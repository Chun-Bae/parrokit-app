// 자막 만들기에서 영상을 고른 뒤 화면(`picked_state`, 정리 잡 반복 465).
//
// 455줄이 한 줄도 안 돌았다(영상 플레이어가 있어야 뜬다며 넘겨 왔다). 반복
// 452의 가짜 `VideoPlayerController`로 띄워, 파형 확대·축소의 한계와 고른 영상
// 지우기 확인을 묶는다. 깨지면 확대가 3초 창 아래로 내려가거나, 묻지 않고
// 고른 영상을 지운다.
//
// 실행: flutter test test/features/content_studio/picked_state_test.dart
import 'package:file_picker/file_picker.dart';
import 'package:flutter/cupertino.dart' show CupertinoPicker;
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:parrokit/core/shared/theme/app_theme.dart';
import 'package:parrokit/core/shared/utils/show_toast.dart';
import 'package:parrokit/features/content-studio/captioning/presentation/models/edit_state.dart';
import 'package:parrokit/features/content-studio/captioning/presentation/widgets/audio_waveform_bar.dart';
import 'package:parrokit/features/content-studio/captioning/presentation/widgets/picked_state.dart';
import 'package:video_player/video_player.dart';

/// 멈춤·자리 옮기기만 적는 플레이어.
class _Player implements VideoPlayerController {
  _Player(Duration duration, {Size size = Size.zero, this.playerId = 1})
      : value = VideoPlayerValue(
            duration: duration,
            position: Duration.zero,
            size: size,
            isInitialized: true);

  final calls = <String>[];

  @override
  VideoPlayerValue value;

  @override
  Future<void> pause() async => calls.add('pause');
  @override
  Future<void> seekTo(Duration position) async => calls.add('seek');
  @override
  Future<void> setPlaybackSpeed(double speed) async {
    calls.add('speed ${speed.toStringAsFixed(2)}');
    value = value.copyWith(playbackSpeed: speed);
  }

  @override
  void addListener(VoidCallback listener) {}
  @override
  void removeListener(VoidCallback listener) {}
  @override
  final int playerId;

  @override
  dynamic noSuchMethod(Invocation i) =>
      throw UnsupportedError('${i.memberName}');
}

void main() {
  late int removed;

  setUp(() => removed = 0);

  Future<_Player> pump(WidgetTester tester,
      {Duration duration = const Duration(minutes: 1),
      List<SegmentFormData> segmentForms = const [],
      void Function(int index, int deltaMs)? onStartAdjusted,
      void Function(int index, int deltaMs)? onEndAdjusted,
      Size videoSize = Size.zero,
      Size screen = const Size(600, 1600),
      Widget segments = const Text('줄 칸'),
      bool playing = false}) async {
    // 조작 줄이 소수 초('3.5초 전')면 좁은 폭에서 넘친다(테스트 글꼴 기준,
    // 반복 467). 그 넘침은 결정 거리로 적고 여기서는 넓게 띄운다.
    tester.view.physicalSize = screen;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    // 아직 안 만든 번호면 VideoPlayer가 빈 칸만 그린다(가짜 플랫폼이 필요 없다).
    final player = _Player(duration,
        size: videoSize,
        playerId: playing ? VideoPlayerController.kUninitializedPlayerId : 1);
    await tester.pumpWidget(MaterialApp(
      theme: AppTheme.light,
      scaffoldMessengerKey: scaffoldMessengerKey,
      home: Scaffold(
        body: PickedState(
          picked: PlatformFile(name: 'a.mp4', size: 1024, path: '/a.mp4'),
          onReplace: () {},
          onPickFromPhotos: () {},
          onRemove: () => removed++,
          isPlayingInline: playing,
          playerController: player,
          onPlayInline: () {},
          onToggleInline: () {},
          onStopInline: () {},
          segmentsWidget: segments,
          segmentForms: segmentForms,
          onOverlayStartAdjusted: onStartAdjusted,
          onOverlayEndAdjusted: onEndAdjusted,
        ),
      ),
    ));
    await tester.pump();
    return player;
  }

  double zoom(WidgetTester tester) =>
      tester.widget<AudioWaveformBar>(find.byType(AudioWaveformBar)).zoomFactor;

  Future<void> tapText(WidgetTester tester, String text) async {
    await tester.tap(find.text(text));
    await tester.pump(const Duration(milliseconds: 300));
  }

  Future<void> openOption(WidgetTester tester, String title) async {
    await tester.tap(find.text('설정'));
    await tester.pumpAndSettle();
    await tester.tap(find.text(title));
    await tester.pumpAndSettle();
  }

  // 재생을 누르면 영상 칸이 영상 비율로 바뀌어, 세로 영상이 화면을 다 차지하고
  // 일시 정지·A·B 단추를 화면 밖으로 밀어냈다(손님 눈 목록 26 허2, 12-25).
  for (final size in const [Size(720, 1280), Size(1280, 720), Size.zero]) {
    testWidgets('$size 파일을 재생해도 조작 단추가 제자리에 있다', (tester) async {
      await pump(tester, videoSize: size);
      final before = tester.getTopLeft(find.text('확대'));
      await pump(tester, videoSize: size, playing: true);
      await tester.pumpAndSettle();
      expect(tester.getTopLeft(find.text('확대')), before);

      // 소리만 있는 파일은 그림 칸 대신 전과 같은 그림표를 둔다.
      if (size.isEmpty) {
        expect(find.byType(VideoPlayer), findsNothing);
      } else {
        expect(tester.getSize(find.byType(VideoPlayer)).aspectRatio,
            closeTo(size.aspectRatio, .01));
      }
    });
  }

  // 영상이 폭을 다 채워 재생 단추와 자막 칸이 화면 밖이었다(12-29 아이패드).
  testWidgets('눕힌 화면은 영상 옆에 자막 칸을 두고, 돌려도 치던 것이 남는다', (tester) async {
    const lines = TextField(key: Key('lines'));
    await pump(tester,
        videoSize: const Size(720, 1280),
        playing: true,
        screen: const Size(820, 1180),
        segments: lines);
    await tester.enterText(find.byKey(const Key('lines')), '치던 줄');
    expect(tester.getTopLeft(find.byKey(const Key('lines'))).dy,
        greaterThan(tester.getBottomLeft(find.text('확대')).dy));

    await pump(tester,
        videoSize: const Size(720, 1280),
        playing: true,
        screen: const Size(1180, 820),
        segments: lines);
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    final field = tester.getRect(find.byKey(const Key('lines')));
    expect((field.left, field.right), (591, 1180), reason: '오른쪽 절반');
    expect(field.top, lessThan(10));
    expect(tester.getBottomLeft(find.text('확대')).dy, lessThan(820));
    expect(find.text('치던 줄'), findsOneWidget);
    expect(tester.testTextInput.isVisible, isTrue, reason: '자판도 그대로');
  });

  testWidgets('눕힌 폰에서도 조작 줄과 자막 칸이 넘치지 않는다', (tester) async {
    await pump(tester,
        videoSize: const Size(1280, 720),
        playing: true,
        screen: const Size(844, 390));
    expect(tester.takeException(), isNull);
    expect(tester.getTopLeft(find.text('줄 칸')).dx, greaterThan(421));
    expect(tester.getBottomLeft(find.text('확대')).dy, lessThan(390));
  });

  group('파형 확대·축소', () {
    testWidgets('한 번에 1.25배씩, 창이 3초가 되면 더 못 키운다고 알린다', (tester) async {
      await pump(tester); // 1분 영상: 최대 20배(60초 / 3초)
      expect(zoom(tester), 1.0);
      await tapText(tester, '확대');
      expect(zoom(tester), 1.25);

      for (var i = 0; i < 30 && zoom(tester) < 20; i++) {
        await tapText(tester, '확대');
      }
      expect(zoom(tester), 20.0, reason: '한도에서 멈춘다(넘지 않는다)');
      await tapText(tester, '확대');
      expect(zoom(tester), 20.0);
      expect(find.text('더 이상 확대할 수 없어요.'), findsOneWidget);
    });

    testWidgets('기본 크기에서 축소하면 더 못 줄인다고 알리고, 키운 뒤에는 줄인다', (tester) async {
      await pump(tester);
      await tapText(tester, '축소');
      expect(zoom(tester), 1.0);
      expect(find.text('더 이상 축소할 수 없어요.'), findsOneWidget);

      await tapText(tester, '확대');
      await tapText(tester, '확대');
      await tapText(tester, '축소');
      expect(zoom(tester), 1.25);
    });

    testWidgets('3초 이하 영상은 확대하지 않고 그렇다고 알린다', (tester) async {
      await pump(tester, duration: const Duration(milliseconds: 2500));
      await tapText(tester, '확대');
      expect(zoom(tester), 1.0);
      expect(find.text('이 영상은 3초 미만이라 더 이상 확대할 수 없어요.'), findsOneWidget);
    });
  });

  group('고른 영상 지우기', () {
    Future<void> openDelete(WidgetTester tester) =>
        openOption(tester, '영상 지우기');

    testWidgets('먼저 묻고(영상은 멈춘다), 취소하면 안 지운다', (tester) async {
      final player = await pump(tester);
      await openDelete(tester);
      expect(find.text('지금 고른 영상을 지울까요?'), findsOneWidget);
      expect(player.calls, contains('pause'), reason: '묻는 동안 소리를 멈춘다');
      expect(removed, 0);

      await tester.tap(find.widgetWithText(TextButton, '취소'));
      await tester.pumpAndSettle();
      expect(find.byType(AlertDialog), findsNothing);
      expect(removed, 0);
    });

    testWidgets('지우기를 누르면 창을 닫고 한 번 지운다', (tester) async {
      await pump(tester);
      await openDelete(tester);
      await tester.tap(find.widgetWithText(FilledButton, '지우기'));
      await tester.pumpAndSettle();
      expect(find.byType(AlertDialog), findsNothing);
      expect(removed, 1);
    });
  });

  // 전에는 '파일 정보'를 펴야 보였고, 화면 밖 아래에 열려 눌러도 아무 일도 없어
  // 보였다(12-29 아이폰).
  for (final (duration, shown) in [
    (const Duration(seconds: 65), '01:05'),
    (const Duration(hours: 1, minutes: 2, seconds: 3), '1:02:03'),
  ]) {
    testWidgets('설정 창 제목 아래에 파일 이름과 길이 $shown', (tester) async {
      await pump(tester, duration: duration);
      await tester.tap(find.text('설정'));
      await tester.pumpAndSettle();
      expect(find.text('a.mp4 · $shown'), findsOneWidget);
    });
  }

  group('영상 설정 고르개', () {
    /// 고르개를 한 칸(32) 아래로 넘긴다.
    Future<void> nextItem(WidgetTester tester) async {
      await tester.drag(find.byType(CupertinoPicker), const Offset(0, -32));
      await tester.pumpAndSettle();
    }

    testWidgets('건너뛰기: 3초에서 한 칸 넘기면 3.5초, 위 조작 줄도 따른다', (tester) async {
      final player = await pump(tester);
      await openOption(tester, '건너뛰기');
      expect(find.text('몇 초씩 건너뛸까요?'), findsOneWidget);
      expect(player.calls, contains('pause'));
      await nextItem(tester);
      Navigator.of(tester.element(find.text('몇 초씩 건너뛸까요?'))).pop();
      await tester.pumpAndSettle();
      expect(find.text('3.5초 전'), findsOneWidget);
      await tester.tap(find.text('설정'));
      await tester.pumpAndSettle();
      expect(find.text('3.5초'), findsOneWidget, reason: '설정 창의 값');
    });

    testWidgets('속도: 1배에서 한 칸 넘기면 1.05배로 플레이어에 건다', (tester) async {
      final player = await pump(tester);
      await openOption(tester, '속도');
      expect(find.text('재생 속도'), findsOneWidget);
      await nextItem(tester);
      expect(player.calls, contains('speed 1.05'));
    });

    // 반복 728: 고르개는 지금 값에서 연다. 지금 값을 못 찾을 때만 기본값
    // (건너뛰기 3초·속도 1배)으로 둔다(`initialIndex == -1`). `!=`로 바꿔도
    // 통과했다 - 기존 테스트는 늘 기본값에서 열었다. 그러면 늘 기본값에서 열린다.
    int pickerStart(WidgetTester tester) => tester
        .widget<CupertinoPicker>(find.byType(CupertinoPicker))
        .scrollController!
        .initialItem;

    testWidgets('건너뛰기를 바꾼 뒤 다시 열면 바꾼 값에서 연다', (tester) async {
      await pump(tester);
      await openOption(tester, '건너뛰기');
      expect(pickerStart(tester), 5, reason: '3초');
      await nextItem(tester);
      Navigator.of(tester.element(find.text('몇 초씩 건너뛸까요?'))).pop();
      await tester.pumpAndSettle();

      await openOption(tester, '건너뛰기');
      expect(pickerStart(tester), 6, reason: '3.5초');
    });

    testWidgets('속도는 플레이어의 지금 속도에서 연다', (tester) async {
      final player = await pump(tester);
      player.value = player.value.copyWith(playbackSpeed: 1.5);
      await openOption(tester, '속도');
      expect(pickerStart(tester), 24, reason: '1.5배');
    });
  });

  // 파형에서 고른 구간의 A·B를 끌어 미세하게 옮긴다(정리 잡 반복 468).
  // 끈 픽셀을 ms로 바꾸는 비율은 파형 창 길이 / (화면 폭 - 32)다. 창 길이는
  // 파형과 같은 waveformWindowMs로 센다 - 다르게 세면 끈 만큼과 옮겨 가는
  // 만큼이 어긋난다.
  group('고른 구간 미세 조정', () {
    late List<SegmentFormData> forms;
    late List<(String, int, int)> moves;

    setUp(() {
      forms = [
        SegmentFormData.empty()
          ..startCtl.text = '00:01.000'
          ..endCtl.text = '00:02.500',
      ];
      moves = [];
    });
    tearDown(() {
      for (final f in forms) {
        f.dispose();
      }
    });

    Future<void> pumpWithSegment(WidgetTester tester) => pump(tester,
        segmentForms: forms,
        onStartAdjusted: (i, d) => moves.add(('A', i, d)),
        onEndAdjusted: (i, d) => moves.add(('B', i, d)));

    Future<void> select(WidgetTester tester, int? index) async {
      tester
          .widget<AudioWaveformBar>(find.byType(AudioWaveformBar))
          .onOverlaySelectionChanged!(index);
      await tester.pumpAndSettle(); // 막대가 자라며 나온다
    }

    int sum(String side) =>
        moves.where((m) => m.$1 == side).fold(0, (a, m) => a + m.$3);

    testWidgets('고르기 전에는 막대가 없고, 고르면 구간 번호와 시각을 보인다', (tester) async {
      await pumpWithSegment(tester);
      expect(find.text('구간 #1'), findsNothing);
      await select(tester, 0);
      expect(find.text('구간 #1'), findsOneWidget);
      expect(find.text('00:01.000  -  00:02.500'), findsOneWidget);
      await select(tester, null);
      expect(find.text('구간 #1'), findsNothing);
    });

    // 고른 구간이 지워져 번호가 목록 밖이 되면 막대를 거둔다(정리 잡 반복 807,
    // `&&`·`||` 바꾸기). 고른 번호는 구간을 지워도 따로 비우지 않아서 이
    // 범위 검사가 유일한 막이다. 목록이 줄어드는 테스트가 없어서
    // `index < 0 || index >= 길이`를 `&&`로 바꿔도 통과했다 - 그러면 지운
    // 구간을 읽으려다 화면이 넘어진다(RangeError).
    testWidgets('고른 구간이 지워지면 막대를 거두고 넘어지지 않는다', (tester) async {
      await pumpWithSegment(tester);
      await select(tester, 0);
      expect(find.text('구간 #1'), findsOneWidget);

      await pump(tester, segmentForms: const []);
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(find.text('구간 #1'), findsNothing);
    });

    testWidgets('A를 끌면 시작, B를 끌면 끝을 끈 만큼(창 길이 / (폭-32)) 옮긴다', (tester) async {
      await pumpWithSegment(tester);
      await select(tester, 0);
      // 1분 영상, 기본 크기: 창 60초, 폭 600 → 60000 / 568 ≈ 105.6ms/px
      await tester.drag(find.text('A'), const Offset(100, 0));
      await tester.drag(find.text('B'), const Offset(-50, 0));
      expect(moves.every((m) => m.$2 == 0), isTrue);
      expect(sum('A'), closeTo(100 * 60000 / 568, 200));
      expect(sum('B'), closeTo(-50 * 60000 / 568, 200));
    });

    testWidgets('확대하면 같은 거리를 끌어도 덜 옮긴다(파형 창을 따른다)', (tester) async {
      await pumpWithSegment(tester);
      // 20배까지 키운다(1분 영상의 창 하한 3초).
      final column = find
          .ancestor(of: find.text('확대'), matching: find.byType(Column))
          .first;
      for (var i = 0; i < 30; i++) {
        await tester
            .tap(find.descendant(of: column, matching: find.byType(Icon)));
        await tester.pump(const Duration(milliseconds: 300));
      }
      await select(tester, 0);
      await tester.drag(find.text('A'), const Offset(100, 0));
      // 창 3초 → 3000 / 568 ≈ 5.3ms/px
      expect(sum('A'), closeTo(100 * 3000 / 568, 30));
    });
  });

  // 전에는 '설정'이 자막 칸까지 통째로 접었다. 적던 자막이 사라진 것처럼 보였다.
  testWidgets('설정을 열고 닫아도 자막 칸은 그대로 있다', (tester) async {
    await pump(tester);
    expect(find.text('줄 칸'), findsOneWidget);
    await tester.tap(find.text('설정'));
    await tester.pumpAndSettle();
    expect(find.text('영상 설정'), findsOneWidget);
    Navigator.of(tester.element(find.text('영상 설정'))).pop();
    await tester.pumpAndSettle();
    expect(find.text('영상 설정'), findsNothing);
    expect(find.text('줄 칸'), findsOneWidget);
  });

  // 전에는 손잡이를 끌어야만 영상이 접히고 펴졌다(손님 눈 목록 32 '으2').
  testWidgets('손잡이를 눌러도 영상이 접히고, 다시 누르면 펴진다', (tester) async {
    final semantics = tester.ensureSemantics();
    await pump(tester);
    final video = find.byIcon(Icons.video_file_rounded);
    expect(video, findsOneWidget);

    await tester.tap(find.bySemanticsLabel('영상 접기'));
    await tester.pumpAndSettle();
    expect(video, findsNothing);

    await tester.tap(find.bySemanticsLabel('영상 펴기'));
    await tester.pumpAndSettle();
    expect(video, findsOneWidget);
    semantics.dispose();
  });
}
