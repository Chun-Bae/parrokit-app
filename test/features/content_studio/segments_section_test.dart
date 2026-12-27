// 자막 구간 고르기·더하기·지우기와 A·B 단추(정리 잡 반복 379).
//
// 클립을 만들거나 고칠 때 자막을 구간마다 적는 자리다
// (`segments_section` 311줄·`segment_card` 271줄, 화면 테스트 없음 —
// 있던 것은 소스 글자만 본다). 틀리면 적어 둔 자막이 조용히 사라진다:
// - 보고 있는 구간이 아니라 옆 구간이 지워진다
// - 구간 #3을 눌렀는데 #2의 칸에 적힌다
// - A·B가 다른 구간의 시각을 바꾼다
//
// 구간 로직은 진짜(`EditSegmentMixin`)를 쓰고, 나머지 Provider는 비워 둔다.
//
// 실행: flutter test test/features/content_studio/segments_section_test.dart
import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:video_player/video_player.dart';

import 'package:parrokit/core/shared/theme/app_theme.dart';
import 'package:parrokit/core/shared/utils/show_toast.dart';
import 'package:parrokit/features/content-studio/captioning/domain/utils/timecode_service.dart';
import 'package:parrokit/features/content-studio/captioning/presentation/providers/captioning_provider.dart';
import 'package:parrokit/features/content-studio/captioning/presentation/providers/mixins/edit_segment_mixin.dart';
import 'package:parrokit/features/content-studio/captioning/presentation/screens/subtitle_sync_screen.dart';
import 'package:parrokit/features/content-studio/captioning/presentation/sections/segments_section.dart';
import 'package:parrokit/features/content-studio/captioning/presentation/widgets/segment_card.dart';
import 'package:parrokit/features/content-studio/captioning/presentation/widgets/labeled_text_field.dart';
import 'package:parrokit/features/content-studio/captioning/presentation/widgets/time_triplet_field.dart';

class _Vm extends ChangeNotifier
    with EditSegmentMixin
    implements CaptioningProvider {
  @override
  final durationCtl = TextEditingController();

  bool stt = false;

  @override
  bool get isSttProcessing => stt;

  /// 검사를 부른 구간 번호.
  final validated = <int>[];

  @override
  bool validateSegmentAt(int index) {
    validated.add(index);
    return super.validateSegmentAt(index);
  }

  void setStt(bool value) {
    stt = value;
    notifyListeners();
  }

  @override
  dynamic noSuchMethod(Invocation i) =>
      throw UnsupportedError('${i.memberName}');
}

class _Picker extends FilePicker {
  String? path;

  @override
  Future<FilePickerResult?> pickFiles({
    String? dialogTitle,
    String? initialDirectory,
    FileType type = FileType.any,
    List<String>? allowedExtensions,
    Function(FilePickerStatus)? onFileLoading,
    bool allowCompression = false,
    int compressionQuality = 0,
    bool allowMultiple = false,
    bool withData = false,
    bool withReadStream = false,
    bool lockParentWindow = false,
    bool readSequential = false,
  }) async {
    final path = this.path;
    if (path == null) return null;
    return FilePickerResult([PlatformFile(name: 'a.srt', size: 1, path: path)]);
  }
}

/// 지금 보고 있는 자리만 알려 주는 플레이어.
class _Player implements VideoPlayerController {
  _Player(int positionMs, {bool ready = true})
      : value = VideoPlayerValue(
          duration: const Duration(minutes: 5),
          position: Duration(milliseconds: positionMs),
          isInitialized: ready,
        );

  @override
  VideoPlayerValue value;

  final seeks = <Duration>[];
  @override
  Future<void> seekTo(Duration position) async => seeks.add(position);
  @override
  Future<void> play() async {}
  @override
  Future<void> pause() async {}
  @override
  void addListener(VoidCallback listener) {}
  @override
  void removeListener(VoidCallback listener) {}

  @override
  dynamic noSuchMethod(Invocation i) =>
      throw UnsupportedError('${i.memberName}');
}

void main() {
  late _Vm vm;

  setUp(() {
    vm = _Vm();
    // 구간 셋. 사이에 틈이 있어 검사가 시각을 옮기지 않는다.
    const seed = [
      ('00:00.500', '00:01.900', 'one', '하나', '원'),
      ('00:02.000', '00:03.900', 'two', '둘', '투'),
      ('00:04.000', '00:06.500', 'three', '셋', '쓰리'),
    ];
    for (var i = 0; i < seed.length; i++) {
      vm.addSegment();
      final (start, end, original, ko, pron) = seed[i];
      vm.setSegmentAt(i,
          start: start, end: end, original: original, pron: pron, ko: ko);
    }
  });

  tearDown(() => vm.disposeSegmentForms());

  Future<void> open(WidgetTester tester, {VideoPlayerController? player}) =>
      tester.pumpWidget(MaterialApp(
        theme: AppTheme.light,
        scaffoldMessengerKey: scaffoldMessengerKey,
        home: Scaffold(
          body: SingleChildScrollView(
            child: ListenableBuilder(
              listenable: vm,
              builder: (context, _) =>
                  SegmentsSection(vm: vm, playerController: player),
            ),
          ),
        ),
      ));

  Finder originalField(int index) => find.byWidgetPredicate((w) =>
      w is TextField && w.controller == vm.segmentForms[index].originalCtl);

  /// 카드가 보여 주는 구간 번호(없으면 -1).
  int shown() {
    for (var i = 0; i < vm.segmentForms.length; i++) {
      if (originalField(i).evaluate().isNotEmpty) return i;
    }
    return -1;
  }

  List<String> originals() =>
      [for (final f in vm.segmentForms) f.originalCtl.text];

  Future<void> select(WidgetTester tester, int number) async {
    await tester.tap(find.text('구간 #$number'));
    await tester.pumpAndSettle();
  }

  Future<void> delete(WidgetTester tester) async {
    await tester.tap(find.byIcon(Icons.delete_outline_rounded));
    await tester.pumpAndSettle();
  }

  Future<void> tapLabel(WidgetTester tester, String label) async {
    await tester.tap(find.text(label));
    await tester.pumpAndSettle();
  }

  group('구간 고르기', () {
    testWidgets('구간마다 칩이 있고 처음에는 첫 구간의 카드가 보인다', (tester) async {
      await open(tester);

      for (final label in ['구간 #1', '구간 #2', '구간 #3', '+ 추가']) {
        expect(find.text(label), findsOneWidget);
      }
      expect(find.text('구간 #4'), findsNothing);
      expect(shown(), 0);
      expect(find.text('one'), findsOneWidget);
      expect(find.text('하나'), findsOneWidget);
    });

    testWidgets('칩을 누르면 그 구간의 카드가 뜨고, 적은 글은 그 구간에만 들어간다', (tester) async {
      await open(tester);
      await select(tester, 3);

      expect(shown(), 2);
      expect(find.text('three'), findsOneWidget);
      expect(find.text('one'), findsNothing);

      await tester.enterText(originalField(2), 'three!');
      expect(originals(), ['one', 'two', 'three!']);

      await select(tester, 2);
      expect(shown(), 1);
      expect(find.text('둘'), findsOneWidget);
    });

    testWidgets('원문·해석·발음 칸은 보고 있는 구간의 제 칸에 묶인다', (tester) async {
      await open(tester);
      await select(tester, 2);

      TextEditingController? under(String label) => tester
          .widget<TextField>(find.descendant(
              of: find.widgetWithText(LabeledTextField, label),
              matching: find.byType(TextField)))
          .controller;
      final form = vm.segmentForms[1];
      expect(under('원문 *'), same(form.originalCtl));
      expect(under('해석 *'), same(form.koCtl));
      expect(under('발음'), same(form.pronCtl));
      expect(find.text('투'), findsOneWidget);
    });
  });

  // 5분 영상이면 줄이 백 개쯤 된다. 고칠 줄을 찾아 구간 줄을 끝까지 밀어야
  // 했다(손님 눈 목록 29 '무2', 12-26).
  group('줄이 백 개일 때', () {
    setUp(() {
      vm.ensureSegmentFormsLength(100);
      for (var i = 0; i < 100; i++) {
        String at(int ms) =>
            '${'${ms ~/ 60000}'.padLeft(2, '0')}:${'${ms ~/ 1000 % 60}'.padLeft(2, '0')}.000';
        vm.setSegmentAt(i,
            start: at(i * 3000),
            end: at(i * 3000 + 2000),
            original: 'line ${i + 1}',
            pron: '',
            ko: '줄');
      }
    });

    /// 그 구간 칩이 화면 안에 있는지.
    bool chipOnScreen(WidgetTester tester, int number) {
      final x = tester.getCenter(find.text('구간 #$number')).dx;
      return x > 0 && x < tester.getSize(find.byType(SegmentsSection)).width;
    }

    testWidgets('듣던 구간부터 열리고, 영상도 그 줄의 처음으로 간다', (tester) async {
      vm.segmentToShow.value = 86;
      final player = _Player(0);
      await open(tester);
      await tester.pumpAndSettle();
      expect(shown(), 86);
      expect(chipOnScreen(tester, 87), isTrue);
      expect(vm.segmentToShow.value, isNull);

      // 영상이 늦게 준비돼도 한 번만 옮긴다.
      await open(tester, player: player);
      expect(player.seeks, [const Duration(seconds: 258)]);
      await open(tester, player: player);
      expect(player.seeks, hasLength(1));
    });

    testWidgets('보여 달라고 하면 그 구간으로 간다. 같은 것을 또 청해도 된다', (tester) async {
      final player = _Player(0);
      await open(tester, player: player);
      for (final _ in [1, 2]) {
        vm.segmentToShow.value = 41;
        await tester.pumpAndSettle();
        expect(shown(), 41);
        expect(chipOnScreen(tester, 42), isTrue);
        await select(tester, 41);
        expect(shown(), 40);
      }
      expect(player.seeks, hasLength(2), reason: '칩을 손으로 누를 때는 멈춘 자리를 잃지 않는다');
    });

    testWidgets('없는 구간을 청하면 보던 것을 그대로 둔다', (tester) async {
      vm.segmentToShow.value = 100;
      await open(tester);
      expect(shown(), 0);
      vm.segmentToShow.value = -1;
      await tester.pumpAndSettle();
      expect(shown(), 0);
    });
  });

  group('구간 더하기', () {
    testWidgets('맨 뒤에 하나 더하고 그 구간으로 간다. 시작은 앞 구간의 끝이다', (tester) async {
      await open(tester);
      await tapLabel(tester, '+ 추가');

      expect(vm.segmentForms, hasLength(4));
      expect(find.text('구간 #4'), findsOneWidget);
      expect(shown(), 3);
      expect(vm.segmentForms[3].startCtl.text, '00:06.500');
      expect(vm.segmentForms[3].originalCtl.text, isEmpty);
      // 있던 것은 그대로다.
      expect(originals().take(3), ['one', 'two', 'three']);
    });

    testWidgets('다른 구간을 보고 있어도 맨 뒤에 더한다', (tester) async {
      await open(tester);
      await select(tester, 1);
      await tapLabel(tester, '+ 추가');

      expect(originals(), ['one', 'two', 'three', '']);
      expect(shown(), 3);
    });
  });

  // 자막 파일이 있어도 넣을 길이 없어 줄마다 손으로 옮겨야 했다(손님 눈 목록 42
  // '버3', 12-27).
  group('자막 파일', () {
    late _Picker picker;
    late Directory dir;

    setUp(() {
      picker = _Picker();
      FilePicker.platform = picker;
      dir = Directory.systemTemp.createTempSync('subtitle');
      vm.durationCtl.text = '10000';
    });
    tearDown(() => dir.deleteSync(recursive: true));

    /// 알리거나 물을 때까지 기다린다.
    Future<void> answered(WidgetTester tester, {int tries = 100}) async {
      for (var i = 0; i < tries; i++) {
        await tester.runAsync(
            () => Future<void>.delayed(const Duration(milliseconds: 50)));
        await tester.pump();
        if (find.byType(SnackBar).evaluate().isNotEmpty ||
            find.byType(SubtitleSyncScreen).evaluate().isNotEmpty) {
          break;
        }
      }
      await tester.pumpAndSettle();
    }

    /// [text]가 든 파일을 고른다. 파일을 읽는 일은 진짜 시간이 든다.
    Future<void> import(WidgetTester tester, String? text) async {
      if (text != null) {
        picker.path = (File('${dir.path}/a.srt')..writeAsStringSync(text)).path;
      }
      await tester.runAsync(() => tester.tap(find.text('자막 파일')));
      // 컴퓨터가 바쁘면 파일 읽기가 0.2초를 넘기도 한다. 고르지 않았거나 막혔으면 아무 일도 없다.
      final quiet = picker.path == null || vm.stt;
      await answered(tester, tries: quiet ? 4 : 100);
    }

    List<String> kos() => [for (final f in vm.segmentForms) f.koCtl.text];

    const english = '1\n00:00:01,000 --> 00:00:02,000\nHello.\n\n'
        '2\n00:00:03,000 --> 00:00:04,000\nBye.\n\n'
        '3\n00:01:03,000 --> 00:01:04,000\nLater.\n';
    const korean = '1\n00:00:01,000 --> 00:00:02,000\n안녕.\n\n'
        '2\n00:00:03,000 --> 00:00:04,000\n잘 가.\n';

    testWidgets('영어 파일은 구간을 채우고, 한국어 파일은 그 옆 해석이 된다', (tester) async {
      await open(tester);
      await select(tester, 3);
      await import(tester, english);

      expect(originals(), ['Hello.', 'Bye.']);
      expect(vm.segmentForms[1].startCtl.text, '00:03.000');
      expect(shown(), 0);
      expect(find.text('자막 2개를 넣었어요. 영상보다 뒤에 있는 1개는 뺐어요.'), findsOneWidget);

      // 진짜 시간으로 도는 동안 앞 알림이 물러나면 테스트가 끝난 뒤에 터진다.
      scaffoldMessengerKey.currentState!.removeCurrentSnackBar();
      await tester.pumpAndSettle();
      await import(tester, korean);
      expect(originals(), ['Hello.', 'Bye.']);
      expect(kos(), ['안녕.', '잘 가.']);

      // 두 번 넣은 것을 차례로 되돌린다.
      await tapLabel(tester, '되돌리기');
      expect(kos(), ['', '']);
    });

    testWidgets('바뀐 구간은 되돌리기로 살린다', (tester) async {
      await open(tester);
      await import(tester, english);
      await tapLabel(tester, '되돌리기');
      expect(originals(), ['one', 'two', 'three']);
      expect(kos(), ['하나', '둘', '셋']);
    });

    testWidgets('닫거나 자막이 아닌 파일이면 적어 둔 것이 그대로다', (tester) async {
      await open(tester);
      await import(tester, null);
      expect(originals(), ['one', 'two', 'three']);

      await import(tester, '그냥 글');
      expect(originals(), ['one', 'two', 'three']);
      expect(find.text(subtitleUnreadableMessage), findsOneWidget);
    });

    testWidgets('시각이 이 영상과 안 맞으면 알리고 그대로 둔다', (tester) async {
      await open(tester);
      await import(tester, '1\n01:00:01,000 --> 01:00:02,000\nHello.\n');
      expect(originals(), ['one', 'two', 'three']);
      expect(find.text(subtitleOutOfRangeMessage), findsOneWidget);
    });

    group('다른 앱에서 잘라 온 영상', () {
      // 영화의 12분부터 10초를 잘라 왔다. 자막 파일은 영화 전체의 것이다.
      String movie(List<String> texts) => [
            for (final (i, text) in texts.indexed)
              '${i + 1}\n00:1$i:00,000 --> 00:1$i:02,000\n$text\n',
            '90\n00:12:04,000 --> 00:12:05,000\n${texts[2]} 2\n',
          ].join('\n');
      final english = movie(['Ten.', 'Eleven.', 'Twelve.', 'Thirteen.']);
      final korean = movie(['열.', '열하나.', '열둘.', '열셋.']);

      /// 파일을 고른 뒤의 일은 진짜 시간으로 돌고 있다.
      Future<void> use(WidgetTester tester) async {
        await tester.tap(find.byKey(const ValueKey('subtitle-sync-use')));
        await tester.pumpAndSettle();
        await answered(tester);
        scaffoldMessengerKey.currentState!.removeCurrentSnackBar();
        await tester.pumpAndSettle();
      }

      Future<void> match(WidgetTester tester, String line) async {
        await tester.tap(find.widgetWithText(ListTile, line));
        await tester.pumpAndSettle();
        await use(tester);
      }

      List<String> rows() => [
            for (final f in vm.segmentForms)
              '${f.startCtl.text} ${f.originalCtl.text}|${f.koCtl.text}',
          ];

      testWidgets('들리는 줄을 누르면 그 자리에 맞게 들어가고, 해석 파일은 맞춘 채로 열린다', (tester) async {
        final player = _Player(3000);
        await open(tester, player: player);
        await import(tester, english);
        expect(find.text(subtitleSyncTitle), findsOneWidget);
        await match(tester, 'Twelve.');
        expect(rows(), ['00:03.000 Twelve.|', '00:07.000 Twelve. 2|']);

        player.value = player.value.copyWith(position: Duration.zero);
        await import(tester, korean);
        expect(find.text('이대로 쓰기 · 자막 2개'), findsOneWidget);
        await use(tester);
        expect(rows(), ['00:03.000 Twelve.|열둘.', '00:07.000 Twelve. 2|열둘. 2']);
      });

      testWidgets('그냥 나오면 적어 둔 것이 그대로다', (tester) async {
        await open(tester, player: _Player(3000));
        await import(tester, english);
        await tester.pageBack();
        await tester.pumpAndSettle();
        expect(originals(), ['one', 'two', 'three']);
      });
    });

    testWidgets('적어 둔 구간을 통째로 밀고, 되돌린다', (tester) async {
      await open(tester, player: _Player(3000));
      await tapLabel(tester, subtitleSyncTitle);
      await tester.tap(find.byKey(const ValueKey('subtitle-sync-later')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('subtitle-sync-use')));
      await tester.pumpAndSettle();
      expect([for (final f in vm.segmentForms) f.startCtl.text],
          ['00:00.700', '00:02.200', '00:04.200']);
      expect(kos(), ['하나', '둘', '셋']);
      await tapLabel(tester, '되돌리기');
      expect(vm.segmentForms.first.startCtl.text, '00:00.500');
    });

    testWidgets('좁은 화면에 큰 글씨여도 넘치지 않고, 구간이 많아도 보인다', (tester) async {
      tester.view.physicalSize = const Size(320, 900);
      tester.view.devicePixelRatio = 1;
      tester.platformDispatcher.textScaleFactorTestValue = 1.3;
      addTearDown(tester.view.reset);
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      vm.ensureSegmentFormsLength(30);
      await open(tester);
      expect(tester.takeException(), isNull);
      expect(tester.getRect(find.text('자막 파일')).right, lessThan(320));
    });

    testWidgets('자동 자막이 도는 동안에는 막힌다', (tester) async {
      await open(tester);
      vm.setStt(true);
      await tester.pumpAndSettle();
      await import(tester, english);
      expect(originals(), ['one', 'two', 'three']);
    });
  });

  group('구간 지우기', () {
    testWidgets('보고 있는 구간만 지우고 바로 앞 구간으로 간다', (tester) async {
      await open(tester);
      await select(tester, 2);
      await delete(tester);

      expect(originals(), ['one', 'three']);
      expect(shown(), 0);
      expect(find.text('one'), findsOneWidget);
      expect(find.text('구간 #3'), findsNothing);
    });

    testWidgets('첫 구간을 지우면 새 첫 구간이 보인다', (tester) async {
      await open(tester);
      await delete(tester);

      expect(originals(), ['two', 'three']);
      expect(shown(), 0);
      expect(find.text('two'), findsOneWidget);
    });

    testWidgets('마지막 구간을 지우면 그 앞 구간이 보인다', (tester) async {
      await open(tester);
      await select(tester, 3);
      await delete(tester);

      expect(originals(), ['one', 'two']);
      expect(shown(), 1);
      expect(find.text('two'), findsOneWidget);
    });

    testWidgets('하나 남은 구간은 지우지 않고 알린다', (tester) async {
      await open(tester);
      await delete(tester);
      await delete(tester);
      expect(originals(), ['three']);

      await delete(tester);

      expect(originals(), ['three']);
      expect(shown(), 0);
      expect(find.text(lastSegmentDeleteBlockedMessage), findsOneWidget);
      // Provider에도 같은 막음이 있고, 이제 같은 말을 쓴다(2026-12-03).
      // 화면이 먼저 막으므로 알림은 한 번만 뜬다.
    });
  });

  group('자동 자막을 만드는 동안', () {
    testWidgets('더하기·지우기·입력이 막히고, 끝나면 풀린다', (tester) async {
      await open(tester);
      vm.setStt(true);
      await tester.pumpAndSettle();

      await tapLabel(tester, '+ 추가');
      expect(vm.segmentForms, hasLength(3));
      expect(find.byIcon(Icons.delete_outline_rounded), findsNothing);
      expect(find.text('지우기'), findsNothing);
      // 카드 맨 바깥의 막음.
      IgnorePointer cardGate() => tester.widget<IgnorePointer>(find
          .descendant(
              of: find.byType(SegmentCard),
              matching: find.byType(IgnorePointer))
          .first);
      expect(cardGate().ignoring, isTrue);

      vm.setStt(false);
      await tester.pumpAndSettle();
      expect(cardGate().ignoring, isFalse);
      expect(find.text('지우기'), findsOneWidget);
      await tapLabel(tester, '+ 추가');
      expect(vm.segmentForms, hasLength(4));
    });

    testWidgets('구간 칩은 눌러서 볼 수 있다', (tester) async {
      await open(tester);
      vm.setStt(true);
      await tester.pumpAndSettle();
      await select(tester, 2);

      expect(shown(), 1);
    });
  });

  group('A·B 단추', () {
    String start(int i) => vm.segmentForms[i].startCtl.text;
    String end(int i) => vm.segmentForms[i].endCtl.text;

    testWidgets('A는 지금 보고 있는 자리를 보고 있는 구간의 시작에 넣고 그 구간을 검사한다', (tester) async {
      await open(tester, player: _Player(3200));
      await select(tester, 2);
      await tapLabel(tester, 'A');

      expect(start(1), '00:03.200');
      expect(end(1), '00:03.900');
      expect(vm.validated, [1]);
      // 옆 구간은 그대로다.
      expect([start(0), end(0), start(2), end(2)],
          ['00:00.500', '00:01.900', '00:04.000', '00:06.500']);
    });

    testWidgets('B는 지금 보고 있는 자리를 끝에 넣는다', (tester) async {
      await open(tester, player: _Player(3500));
      await select(tester, 2);
      await tapLabel(tester, 'B');

      expect(start(1), '00:02.000');
      expect(end(1), '00:03.500');
      expect(vm.validated, [1]);
    });

    testWidgets('A가 B보다 뒤면 B도 따라 옮기고 까닭을 알린다', (tester) async {
      await open(tester, player: _Player(7000));
      await select(tester, 3);
      await tapLabel(tester, 'A');

      expect(start(2), '00:07.000');
      expect(end(2), '00:07.050');
      expect(find.text('B는 A보다 뒤여야 해서 B를 A 바로 뒤로 옮겼어요.'), findsOneWidget);
    });

    testWidgets('B가 A보다 앞이면 A도 따라 옮긴다', (tester) async {
      await open(tester, player: _Player(200));
      await tapLabel(tester, 'B');

      expect(start(0), '00:00.200');
      expect(end(0), '00:00.250');
    });

    testWidgets('시각 칸을 고치고 나가면 보고 있는 구간에 넣고 그 구간을 검사한다', (tester) async {
      await open(tester);
      await select(tester, 2);

      /// 시작(0)·끝(1) 칸의 '초' 자리.
      Finder seconds(int which) => find
          .descendant(
              of: find.byType(TimeTripletField).at(which),
              matching: find.byType(TextField))
          .at(1);

      // 끝 03.900 → 02.900
      await tester.tap(seconds(1));
      await tester.pump();
      await tester.enterText(seconds(1), '2');
      await tester.tap(originalField(1));
      await tester.pumpAndSettle();
      expect(end(1), '00:02.900');
      expect(vm.validated, isNotEmpty);
      expect(vm.validated.toSet(), {1});

      // 시작 02.000 → 02.500이 아니라 '초'만: 02 → 01은 앞 구간과 겹쳐 되밀린다.
      vm.validated.clear();
      await tester.tap(seconds(0));
      await tester.pump();
      await tester.enterText(seconds(0), '1');
      await tester.tap(originalField(1));
      await tester.pumpAndSettle();
      expect(vm.validated.toSet(), {1});
      // 앞 구간의 끝(01.900)에서 0.05초 뒤로 옮긴다.
      expect(start(1), '00:01.950');
      expect(find.text('앞뒤 구간과 겹치지 않게 시각을 옮겼어요.'), findsOneWidget);
    });

    testWidgets('영상이 준비되지 않았으면 바꾸지 않고 알린다', (tester) async {
      await open(tester, player: _Player(3200, ready: false));
      await tapLabel(tester, 'A');
      await tapLabel(tester, 'B');

      expect([start(0), end(0)], ['00:00.500', '00:01.900']);
      expect(vm.validated, isEmpty);
      expect(find.text('재생 위치를 확인하지 못했어요.'), findsOneWidget);
    });

    testWidgets('영상이 없어도 바꾸지 않고 알린다', (tester) async {
      await open(tester);
      await tapLabel(tester, 'A');

      expect(start(0), '00:00.500');
      expect(find.text('재생 위치를 확인하지 못했어요.'), findsOneWidget);
    });
  });

  // 자동 자막이 구간 수를 줄여 보던 구간이 사라지면 남은 마지막 구간을
  // 보여 준다. 전에는 카드가 안 떠서 칩을 눌러야 돌아왔다(반복 379에서 찾음).
  testWidgets('보던 구간이 밖에서 사라지면 남은 마지막 구간의 카드가 보인다', (tester) async {
    await open(tester);
    await select(tester, 3);

    vm.ensureSegmentFormsLength(2);
    await tester.pumpAndSettle();
    expect(find.text('구간 #3'), findsNothing);
    expect(shown(), 1);

    vm.ensureSegmentFormsLength(1);
    await tester.pumpAndSettle();
    expect(shown(), 0);
    expect(find.text('one'), findsOneWidget);

    // 다시 늘어나도 보던 자리(첫 구간)에 머문다.
    vm.ensureSegmentFormsLength(3);
    await tester.pumpAndSettle();
    expect(shown(), 0);
  });

  // 자동 자막이 틀려서 손으로 고치는 사람(손님 눈 목록 32 '츠2', 12-26).
  group('나누기·합치기·되돌리기', () {
    testWidgets('보고 있는 자리에서 나누고, 되돌리면 그대로다', (tester) async {
      vm.segmentForms[1].originalCtl.text = 'two. again';
      await open(tester, player: _Player(3000));
      await select(tester, 2);
      expect(find.text('되돌리기'), findsNothing);

      await tapLabel(tester, '나누기');
      expect(originals(), ['one', 'two.', 'again', 'three']);
      expect(shown(), 1);

      await tapLabel(tester, '되돌리기');
      expect(originals(), ['one', 'two. again', 'three']);
      expect(find.text('되돌리기'), findsNothing);
      expect(tester.takeException(), isNull);
    });

    testWidgets('다른 자리에 멈춰 있으면 나누지 않고 알린다', (tester) async {
      await open(tester, player: _Player(3000));
      await tapLabel(tester, '나누기');
      expect(originals(), hasLength(3));
      expect(find.text('구간 안에서 나눌 자리에 멈추고 눌러 주세요.'), findsOneWidget);
    });

    testWidgets('다음과 합치고, 마지막 구간에는 그 단추가 없다', (tester) async {
      await open(tester);
      await tapLabel(tester, '다음과 합치기');
      expect(originals(), ['one two', 'three']);
      await select(tester, 2);
      expect(find.text('다음과 합치기'), findsNothing);
      expect(find.text('되돌리기'), findsOneWidget);
    });

    testWidgets('지운 구간을 되돌리면 그 구간이 보인다', (tester) async {
      await open(tester);
      await select(tester, 2);
      await delete(tester);
      expect(shown(), 0);
      await tapLabel(tester, '되돌리기');
      expect(originals(), ['one', 'two', 'three']);
      expect(shown(), 1);
    });

    testWidgets('나눈 줄을 고치면 되돌리기가 사라진다', (tester) async {
      await open(tester, player: _Player(1200));
      await tapLabel(tester, '나누기');
      expect(find.text('되돌리기'), findsOneWidget);
      await tester.enterText(originalField(0), 'won');
      await tester.pump();
      expect(find.text('되돌리기'), findsNothing);
    });

    testWidgets('빠진 줄을 더해 A를 누르면 제 차례로 가고, 보던 구간을 따라간다', (tester) async {
      vm.segmentForms[1].startCtl.text = '00:03.000';
      await open(tester, player: _Player(2200));
      await tapLabel(tester, '+ 추가');
      await tapLabel(tester, 'A');
      expect(originals(), ['one', '', 'two', 'three']);
      expect(shown(), 1);
      expect(find.text('시각 차례에 맞춰 구간 #2 자리로 옮겼어요.'), findsOneWidget);
      expect(vm.segmentForms[1].startCtl.text, '00:02.200');
    });

    // 손으로 적는 사람(손님 눈 목록 34 '디2', 12-26).
    testWidgets('새 줄에 A만 누르면 끝은 비워 두고, B를 누르면 다 찬다', (tester) async {
      final player = _Player(8000);
      await open(tester, player: player);
      await tapLabel(tester, '+ 추가');
      await tapLabel(tester, 'A');
      final form = vm.segmentForms[3];
      expect(form.startCtl.text, '00:08.000');
      expect(TimecodeService.tryParseToMs(form.endCtl.text) ?? 0, 0);
      expect(find.byType(SnackBar), findsNothing);
      expect(find.text('나누기'), findsNothing);

      player.value =
          player.value.copyWith(position: const Duration(seconds: 9));
      await tapLabel(tester, 'B');
      expect(form.endCtl.text, '00:09.000');
      expect(find.byType(SnackBar), findsNothing);
      expect(find.text('나누기'), findsOneWidget);
    });

    testWidgets('영상 끝까지를 누르면 끝이 영상 길이가 되고 단추가 사라진다', (tester) async {
      await open(tester, player: _Player(0));
      expect(find.text('영상 끝까지'), findsNothing);
      await tapLabel(tester, '+ 추가');
      await tapLabel(tester, '영상 끝까지');
      final form = vm.segmentForms[3];
      expect(
          (form.startCtl.text, form.endCtl.text), ('00:06.550', '05:00.000'));
      expect(find.text('영상 끝까지'), findsNothing);
      // 영상 끝에서 더한 줄은 더 갈 데가 없다.
      await tapLabel(tester, '+ 추가');
      expect(find.text('영상 끝까지'), findsNothing);
    });

    testWidgets('새 줄이 다른 구간 위면 옮기지 않고 알린다', (tester) async {
      await open(tester, player: _Player(3000));
      await tapLabel(tester, '+ 추가');
      await tapLabel(tester, 'A');
      expect(originals(), ['one', 'two', 'three', '']);
      expect(find.text('구간 #2 시각과 겹쳐요. 그 구간을 나누거나 줄여 주세요.'), findsOneWidget);
      expect(vm.segmentForms[3].startCtl.text, '00:03.000');
    });
  });
}
