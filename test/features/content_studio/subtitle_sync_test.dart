// 다른 앱에서 잘라 온 영상에 영화 전체의 자막 파일을 넣는 사람(손님 눈 목록 50
// '티3', 12-27).
//
// 앱은 그 영상이 영화의 어디였는지 몰라, 영화의 처음 몇 초의 말이 들어갔다. 이미
// 넣은 자막이 1초 늦어도 줄마다 시각을 고쳐야 했다. 틀리면
// - 엉뚱한 말이 말없이 들어간다
// - 해석 파일을 넣을 때 또 처음부터 맞춰야 한다
// - 밀었다가 되돌려도 빼 둔 줄이 안 돌아온다
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:parrokit/core/shared/theme/app_theme.dart';
import 'package:parrokit/features/content-studio/captioning/domain/utils/subtitle_file.dart';
import 'package:parrokit/features/content-studio/captioning/presentation/providers/mixins/edit_segment_mixin.dart';
import 'package:parrokit/features/content-studio/captioning/presentation/screens/subtitle_sync_screen.dart';
import 'package:video_player/video_player.dart';

class _Vm extends ChangeNotifier with EditSegmentMixin {
  @override
  final durationCtl = TextEditingController(text: '10000');
}

/// 30초마다 한 줄, 한 시간짜리 영화.
String _srt(String Function(int i) text) => [
      for (var i = 0; i < 120; i++)
        '${i + 1}\n${_clock(i * 30)} --> ${_clock(i * 30 + 2)}\n${text(i)}\n',
    ].join('\n');
String _clock(int s) =>
    '00:${'${s ~/ 60}'.padLeft(2, '0')}:${'${s % 60}'.padLeft(2, '0')},000';

final _english = _srt((i) => 'Line $i.');

class _Player extends ValueNotifier<VideoPlayerValue>
    implements VideoPlayerController {
  _Player()
      : super(const VideoPlayerValue(
            duration: Duration(seconds: 10), isInitialized: true));

  int plays = 0;
  void at(int ms) =>
      value = value.copyWith(position: Duration(milliseconds: ms));

  @override
  Future<void> seekTo(Duration position) async => at(position.inMilliseconds);
  @override
  Future<void> play() async {
    plays++;
    value = value.copyWith(isPlaying: true);
  }

  @override
  // ignore: must_call_super
  Future<void> dispose() async {}
  @override
  Future<void> pause() async => value = value.copyWith(isPlaying: false);
  @override
  dynamic noSuchMethod(Invocation i) =>
      throw UnsupportedError('${i.memberName}');
}

void main() {
  group('구간', () {
    late _Vm vm;
    setUp(() => vm = _Vm()..initSegmentForms());

    List<String> rows() => [
          for (final f in vm.segmentForms)
            '${f.startCtl.text} ${f.originalCtl.text}|${f.koCtl.text}',
        ];

    test('영상보다 훨씬 긴 자막이면 묻고, 이 영상의 자막이면 안 묻는다', () {
      expect(vm.askWhere(_english), hasLength(120));
      expect(vm.askWhere('1\n00:00:01,000 --> 00:00:02,000\nHi.\n'), isNull);
      expect(vm.askWhere('자막이 아닌 글'), isNull);
      // 시각이 하나도 안 맞아도 묻는다.
      expect(
          vm.askWhere('1\n01:00:01,000 --> 01:00:02,000\nHi.\n'), hasLength(1));
    });

    test('맞춘 만큼 옮겨 넣고, 해석 파일도 그만큼 옮긴다', () {
      // 'Line 24.'(12:00)가 영상의 3초에서 나온다.
      vm.placeSubtitle(_english, toClipMs: 3000 - 720000);
      expect(rows(), ['00:03.000 Line 24.|']);
      expect(vm.placeSubtitle(_srt((i) => '줄 $i.')), '해석 1개를 넣었어요.');
      expect(rows(), ['00:03.000 Line 24.|줄 24.']);
    });

    test('다시 밀면 빼 둔 줄이 들어오고, 되돌리면 그대로다', () {
      vm.placeSubtitle(_english, toClipMs: 3000 - 720000);
      final lines = vm.linesInFile;
      expect(lines, hasLength(120));
      expect(lines.first.original, 'Line 0.');
      expect(lines.first.startMs, 0);

      expect(vm.shiftLines(3000 - 750000), '자막 1개를 넣었어요. 영상 밖의 자막 1개는 뺐어요.');
      expect(rows(), ['00:03.000 Line 25.|']);
      vm.undoSegments();
      expect(rows(), ['00:03.000 Line 24.|']);
      expect(vm.fileToClipMs, 3000 - 720000);
      expect(vm.linesInFile, hasLength(120));
    });

    test('손으로 적은 구간을 민 것은 자막 파일에 안 옮겨붙는다', () {
      vm.setSegmentAt(0,
          start: '00:01.000',
          end: '00:02.000',
          original: 'Typed.',
          pron: '',
          ko: '');
      expect(vm.shiftLines(500), isNull);
      expect(rows(), ['00:01.500 Typed.|']);
      expect(vm.fileToClipMs, 0);
      expect(vm.shiftLines(0), isNull);
      // 모두 영상 밖으로 나가면 밀지 않는다.
      expect(vm.shiftLines(-60000), isNull);
      expect(rows(), ['00:01.500 Typed.|']);
    });
  });

  group('화면', () {
    late _Player player;
    int? result;
    setUp(() {
      player = _Player();
      result = null;
    });

    Future<void> open(WidgetTester tester,
        {int toClipMs = 0, int? take}) async {
      await tester.pumpWidget(MaterialApp(
        theme: AppTheme.light,
        home: Builder(
          builder: (context) => TextButton(
            onPressed: () async => result = await openSubtitleSync(context,
                player: player,
                lines: take == null
                    ? readSubtitle(_english)
                    : readSubtitle(_english).take(take).toList(),
                toClipMs: toClipMs,
                lengthMs: 10000),
            child: const Text('열기'),
          ),
        ),
      ));
      await tester.tap(find.text('열기'));
      await tester.pumpAndSettle();
    }

    String? caption() => find
        .descendant(
            of: find.byKey(const ValueKey('subtitle-sync-now')),
            matching: find.byType(Text))
        .evaluate()
        .map((e) => (e.widget as Text).data)
        .firstOrNull;

    Future<void> use(WidgetTester tester) async {
      await tester.tap(find.byKey(const ValueKey('subtitle-sync-use')));
      await tester.pumpAndSettle();
    }

    testWidgets('들리는 말로 찾아 누르면, 조금 앞부터 들려주고 그 줄이 그 자리에 뜬다', (tester) async {
      await open(tester);
      expect(caption(), 'Line 0.');
      player.at(3000);
      await tester.enterText(find.byType(TextField), 'line 24');
      await tester.pumpAndSettle();
      await tester.tap(find.text('Line 24.'));
      await tester.pump();
      expect(player.value.position.inMilliseconds, 2000);
      expect(player.value.isPlaying, isTrue);
      expect(caption(), isNull);
      player.at(3000);
      await tester.pump();
      expect(caption(), 'Line 24.');
      // 찾기는 지워지고 그 줄부터 보인다.
      expect(find.widgetWithText(ListTile, 'Line 24.'), findsOneWidget);
      expect(find.widgetWithText(ListTile, 'Line 25.'), findsOneWidget);
      expect(find.widgetWithText(ListTile, 'Line 0.'), findsNothing);

      // 0.2초씩 다듬을 때마다 같은 줄을 다시 들려준다.
      await tester.tap(find.byKey(const ValueKey('subtitle-sync-earlier')));
      await tester.pump();
      expect(player.value.position.inMilliseconds, 1800);
      await use(tester);
      expect(result, 2800 - 720000);
      expect(player.value.isPlaying, isFalse);
    });

    testWidgets('맞춘 채로 열면 이 영상의 줄부터 보이고, 위로 밀면 앞줄이 나온다', (tester) async {
      await open(tester, toClipMs: 3000 - 720000);
      expect(find.widgetWithText(ListTile, 'Line 24.'), findsOneWidget);
      expect(find.widgetWithText(ListTile, 'Line 23.'), findsNothing);
      await tester.drag(find.byType(CustomScrollView), const Offset(0, 100));
      await tester.pumpAndSettle();
      expect(find.widgetWithText(ListTile, 'Line 23.'), findsOneWidget);
    });

    testWidgets('어디서 잘랐는지 알면 시각으로 찾는다', (tester) async {
      await open(tester);
      await tester.enterText(find.byType(TextField), '12:3');
      await tester.pumpAndSettle();
      expect(find.byType(ListTile), findsOneWidget);
      expect(find.text('Line 25.'), findsOneWidget);
    });

    testWidgets('영상에 드는 줄이 없으면 쓸 수 없다', (tester) async {
      await open(tester, toClipMs: -5000 - 3600000);
      expect(find.text('이대로 쓰기 · 자막 0개'), findsOneWidget);
      await use(tester);
      expect(result, isNull);
      expect(find.text(subtitleSyncTitle), findsOneWidget);
    });

    // 세 줄짜리 자막에도 찾는 칸이 있었다. 몇 줄이면 한눈에 다 보인다
    // (에뮬레이터, 12-28).
    testWidgets('줄이 몇 없으면 찾는 칸을 두지 않는다', (tester) async {
      await open(tester, take: 3);
      expect(find.byType(TextField), findsNothing);
      expect(find.text('말이 시작될 때 멈추고 그 줄을 누르세요.'), findsOneWidget);
      expect(find.byKey(const ValueKey('subtitle-sync-use')), findsOneWidget);
    });

    testWidgets('줄이 많으면 찾는 칸이 있다', (tester) async {
      await open(tester);
      expect(find.byType(TextField), findsOneWidget);
    });

    testWidgets('찾는 말이 없으면 알리고, 지우면 다 나온다', (tester) async {
      await open(tester);
      await tester.enterText(find.byType(TextField), '없는 말');
      await tester.pumpAndSettle();
      expect(find.text('찾는 줄이 없어요.'), findsOneWidget);
      await tester.tap(find.byTooltip('지우기'));
      await tester.pumpAndSettle();
      expect(find.byType(ListTile), findsWidgets);
    });

    for (final (name, size, scale) in [
      ('작은 폰 큰 글씨', const Size(320, 568), 1.5),
      ('눕힌 폰', const Size(700, 340), 1.0),
      ('태블릿', const Size(800, 1280), 1.0),
    ]) {
      testWidgets('$name에서도 넘치지 않고 줄이 보인다', (tester) async {
        tester.view.physicalSize = size;
        tester.view.devicePixelRatio = 1;
        tester.platformDispatcher.textScaleFactorTestValue = scale;
        addTearDown(tester.view.reset);
        addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
        await open(tester);
        expect(tester.takeException(), isNull);
        expect(find.byType(ListTile).hitTestable(), findsWidgets);
        expect(find.byKey(const ValueKey('subtitle-sync-use')).hitTestable(),
            findsOneWidget);
      });
    }
  });
}
