// 화면을 끄거나 앱을 내려도 앵무새가 이어 말한다(12-27, 손님 눈 목록 47 '푸3').
//
// 앵무새는 화면이 돌아야 말해서, 폰을 주머니에 넣으면 멈췄다. 이제 문장을 음성
// 파일로 만들어 클립 소리와 같은 길로 튼다.
//
// 실행: flutter test test/features/home/parrot_away_test.dart
import 'dart:async';
import 'dart:io';

import 'package:audio_service/audio_service.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:just_audio/just_audio.dart';
import 'package:parrokit/core/content/my_sentence_store.dart';
import 'package:parrokit/core/content/sentence_activity_store.dart';
import 'package:parrokit/core/shared/utils/app_audio_session.dart';
import 'package:parrokit/core/shared/utils/audio_bg.dart';
import 'package:parrokit/core/shared/utils/earphone_buttons.dart';
import 'package:parrokit/core/shared/utils/show_toast.dart';
import 'package:parrokit/core/shared/widgets/speak_controls.dart';
import 'package:parrokit/features/home/dashboard/presentation/parrot_away.dart';
import 'package:parrokit/features/home/dashboard/presentation/stage_preview_screen.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// 묶음을 받아 적기만 하는 핸들러.
class _Handler extends BaseAudioHandler implements PiecesAudioHandler {
  PieceFeeder? feeder;
  final opened = <String>[];
  final said = <(String, List<AudioSource>)>[];
  int stops = 0;

  void tell(bool playing) => playbackState.add(playbackState.value
      .copyWith(playing: playing, processingState: AudioProcessingState.ready));

  @override
  void openPieces(PieceFeeder feeder,
      {required bool canSkip, required String title, String? subtitle}) {
    this.feeder = feeder;
    opened.add('$title / $subtitle / $canSkip');
    tell(true);
  }

  @override
  Future<void> playPieces(List<AudioSource> pieces,
          {required String title, String? subtitle}) async =>
      said.add((title, pieces));

  @override
  Future<void> stop() async {
    stops++;
    tell(false);
    final had = feeder;
    feeder = null;
    had?.onPiecesClosed();
  }
}

class _Away extends ParrotAway {
  final plans = <AwayPlan>[];
  bool on = false;
  bool rested = false;
  @override
  bool get active => on;
  @override
  Future<void> start(AwayPlan plan) async {
    plans.add(plan);
    on = true;
  }

  @override
  bool comeBack() {
    on = false;
    return rested;
  }
}

Finder key(String value) => find.byKey(ValueKey(value));

void main() {
  const channel = MethodChannel('flutter_tts');
  final messenger =
      TestWidgetsFlutterBinding.ensureInitialized().defaultBinaryMessenger;

  Future<void> event(String name) => messenger.handlePlatformMessage(
        'flutter_tts',
        const StandardMethodCodec().encodeMethodCall(MethodCall(name)),
        (_) {},
      );

  tearDown(() => messenger.setMockMethodCallHandler(channel, null));

  group('소리', () {
    late Directory root;
    late _Handler handler;
    late ParrotAway away;

    /// 만든 글과 그때의 언어·빠르기.
    late List<(String, String, double)> made;
    late Set<String> broken;
    late List<int> lines;
    late List<String?> heard;
    late int rests;
    late List<int> history;

    /// 만들던 것이 다 끝나고 조용해질 때까지. 컴퓨터가 바쁘면 오래 걸린다.
    var making = 0;

    Future<void> settle() async {
      int seen() => made.length + handler.said.length + handler.stops;
      // 음성을 만든 뒤 파일을 닫는 일은 디스크가 바쁘면 한참 걸린다. 조용한
      // 시간만 재서 끝난 줄 알았다가 전체 테스트에서 두 번 걸렸다(12-29).
      for (var quiet = 0; quiet < 2;) {
        final before = seen();
        await away.idle;
        await Future<void>.delayed(const Duration(milliseconds: 30));
        quiet = making > 0 || seen() != before ? 0 : quiet + 1;
      }
    }

    setUp(() {
      root = Directory.systemTemp.createTempSync('parrot_away');
      handler = _Handler();
      made = [];
      broken = {};
      lines = [];
      heard = [];
      rests = 0;
      history = [];
      var language = '';
      var rate = 0.0;
      messenger.setMockMethodCallHandler(channel, (call) async {
        switch (call.method) {
          case 'setLanguage':
            language = call.arguments as String;
          case 'setSpeechRate':
            rate = call.arguments as double;
          case 'synthesizeToFile':
            final args = call.arguments as Map;
            final text = args['text'] as String;
            made.add((text, language, rate));
            making++;
            unawaited(Future(() async {
              await event('synth.onStart');
              if (broken.contains(text)) return event('synth.onError');
              File(args['fileName'] as String).writeAsBytesSync(Uint8List(100));
              await event('synth.onComplete');
            }).whenComplete(() => making--));
        }
        return 1;
      });
      away = ParrotAway(
          handler: () async => handler,
          folder: () async => Directory('${root.path}/away'));
    });
    tearDown(() async {
      away.dispose();
      await settle();
      try {
        await root.delete(recursive: true);
      } on FileSystemException {
        // 앱도 제 폴더를 지우는 중이라 도중에 없어질 수 있다.
      }
    });

    AwayPlan plan({
      bool readMeaning = true,
      int index = 0,
      int count = 3,
      int Function(int from, {bool skip})? next,
    }) =>
        AwayPlan(
          lines: [
            for (var i = 0; i < count; i++)
              (id: 's$i', text: 'line $i', meaning: i == 2 ? '' : '뜻 $i')
          ],
          index: index,
          history: history,
          next: next ?? (from, {skip = false}) => (from + 1) % count,
          locale: 'en-US',
          rate: slowSpeechRate,
          readMeaning: readMeaning,
          gap: const Duration(milliseconds: 1500),
          onLine: lines.add,
          onHeard: (line) => heard.add(line.id),
          onRest: () => rests++,
        );

    List<Object> shape(List<AudioSource> pieces) => [
          for (final p in pieces)
            p is SilenceAudioSource ? p.duration.inMilliseconds : 'sound'
        ];

    List<String> files() {
      try {
        return [
          for (final f in root.listSync(recursive: true))
            if (f is File) f.path
        ];
      } on PathNotFoundException {
        // 세는 사이에 폴더가 지워졌다. 다시 센다(전체 테스트에서 한 번, 12-28).
        return files();
      }
    }

    /// 폴더를 지우는 일은 기다려 주지 않는다. 컴퓨터가 바쁘면 도중에 센다.
    Future<void> cleared() async {
      for (var i = 0; i < 200 && files().isNotEmpty; i++) {
        await Future<void>.delayed(const Duration(milliseconds: 25));
      }
      expect(files(), isEmpty);
    }

    test('문장, 뜻, 쉬는 시간을 한 묶음으로 틀고 다음 문장을 미리 만든다', () async {
      await away.start(plan());
      await settle();
      expect(handler.opened, ['line 0 / 뜻 0 / true']);
      expect(handler.said.single.$1, 'line 0');
      expect(shape(handler.said.single.$2), ['sound', 600, 'sound', 1500]);
      expect(made, [
        ('line 0', 'en-US', slowSpeechRate),
        ('뜻 0', 'ko-KR', normalSpeechRate),
        ('line 1', 'en-US', slowSpeechRate),
        ('뜻 1', 'ko-KR', normalSpeechRate),
      ]);
      expect(lines, [0]);
    });

    test('뜻도 읽기를 껐거나 뜻이 없으면 문장만 말한다', () async {
      await away.start(plan(readMeaning: false));
      await settle();
      expect(shape(handler.said.single.$2), ['sound', 1500]);
      expect({for (final m in made) m.$2}, {'en-US'});
      away.comeBack();
      handler.said.clear();
      await away.start(plan(index: 2));
      expect(shape(handler.said.single.$2), ['sound', 1500]);
    });

    test('다 말하면 다음 문장으로 가고, 문장마다 한 번씩만 센다', () async {
      await away.start(plan());
      await settle();
      away.onPiece(0);
      expect(heard, isEmpty);
      away.onPiece(1);
      away.onPiece(2);
      expect(heard, ['s0']);
      away.onPiecesEnd();
      await settle();
      expect([for (final s in handler.said) s.$1], ['line 0', 'line 1']);
      expect(lines, [0, 1]);
      expect(history, [0]);
      expect(heard, ['s0']);
      away.onPiecesEnd();
      await settle();
      expect(heard, ['s0', 's1']);
      // 미리 만든 것을 다시 만들지 않는다.
      expect(made.length, made.toSet().length);
    });

    // 아이폰은 앞 문장이 끝났다는 신호가 한 번 더 늦게 온다. 새 문장이 나기도
    // 전에 들은 것으로 셌다(12-29 시뮬레이터).
    test('앞 문장의 늦은 신호로 다음 문장을 들은 것으로 치지 않는다', () async {
      await away.start(plan());
      await settle();
      away.onPiece(1);
      away.onPiecesEnd();
      away.onPiece(3);
      await settle();
      expect(lines, [0, 1]);
      expect(heard, ['s0']);
      away.onPiece(1);
      expect(heard, ['s0', 's1']);
    });

    test('이전은 지나온 문장으로, 하나 반복에서도 다음은 넘어간다', () async {
      await away.start(
          plan(next: (from, {skip = false}) => skip ? (from + 1) % 3 : from));
      await settle();
      away.onPiecesEnd();
      await settle();
      expect(lines, [0, 0]);
      away.onPieceSkip(1);
      await settle();
      expect(lines.last, 1);
      expect(heard, ['s0'], reason: '넘긴 문장은 안 센다');
      away.onPieceSkip(-1);
      await settle();
      expect(lines.last, 0);
      away.onPieceSkip(-1);
      away.onPieceSkip(-1);
      await settle();
      expect(lines.last, 2, reason: '지나온 것이 없으면 앞 번호로 간다');
      // 빨리 두 번 누르면 나중 것만 튼다.
      expect(handler.said.last.$1, 'line 2');
    });

    test('한 문장을 못 만들면 건너뛰고, 잇달아 못 만들면 조용히 접는다', () async {
      broken = {'line 0'};
      await away.start(plan());
      await settle();
      expect(handler.said.single.$1, 'line 1');
      expect(away.active, isTrue);
      away.comeBack();

      broken = {'line 0', 'line 1', 'line 2'};
      handler.said.clear();
      final stops = handler.stops;
      await away.start(plan());
      await settle();
      expect(handler.said, isEmpty);
      expect(away.active, isFalse);
      expect(handler.stops, stops + 1);
      expect(away.comeBack(), isFalse, reason: '사람이 멈춘 것이 아니다');
    });

    test('뜻만 못 만들면 문장은 말한다', () async {
      broken = {'뜻 0', '뜻 1'};
      await away.start(plan());
      await settle();
      expect(shape(handler.said.single.$2), ['sound', 1500]);
    });

    test('돌아오면 카드를 치우고 파일을 지운다', () async {
      await away.start(plan());
      await settle();
      expect(files(), hasLength(4));
      expect(away.comeBack(), isFalse);
      expect(away.active, isFalse);
      await settle();
      expect(handler.stops, 1);
      await cleared();
      expect(rests, 0);
      // 늦게 온 신호로 다시 말하지 않는다.
      away.onPiecesEnd();
      away.onPieceSkip(1);
      await settle();
      expect(handler.said, hasLength(1));
    });

    test('카드에서 멈췄거나 껐으면 돌아왔을 때 알 수 있다', () async {
      await away.start(plan());
      await settle();
      handler.tell(false);
      await settle();
      expect(rests, 1);
      expect(away.active, isTrue);
      handler.tell(true);
      await settle();
      expect(away.comeBack(), isFalse, reason: '다시 틀었다');

      await away.start(plan());
      await settle();
      handler.tell(false);
      await settle();
      expect(away.comeBack(), isTrue);

      await away.start(plan());
      await settle();
      await handler.stop();
      await settle();
      expect(away.active, isFalse);
      expect(away.comeBack(), isTrue);
      expect(away.comeBack(), isFalse, reason: '한 번만 알린다');
    });

    test('오래 들어도 파일이 쌓이지 않는다', () async {
      await away.start(plan(count: 30));
      for (var i = 0; i < 20; i++) {
        await Future<void>.delayed(const Duration(milliseconds: 15));
        away.onPiecesEnd();
      }
      await settle();
      expect(lines, hasLength(21));
      expect(files().length, lessThanOrEqualTo(8));
    });

    // 아이폰 플레이어는 SilenceAudioSource를 모른다. 그대로 주면 문장까지 통째로
    // 못 튼다(12-29 시뮬레이터).
    test('아이폰에서는 쉬는 시간도 소리 없는 파일로 튼다', () async {
      debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
      final (apply, activate) =
          (AppAudioSession.apply, AppAudioSession.activate);
      final session = <String>[];
      AppAudioSession.apply =
          (c) async => session.add(c == AppAudioSession.mixed ? '겹쳐' : '혼자');
      AppAudioSession.activate = () async {
        session.add('켬');
        return true;
      };
      addTearDown(() {
        debugDefaultTargetPlatformOverride = null;
        AppAudioSession.apply = apply;
        AppAudioSession.activate = activate;
      });
      await away.start(plan());
      await settle();
      final pieces = handler.said.single.$2;
      expect(shape(pieces), ['sound', 'sound', 'sound', 'sound']);
      final names = [
        for (final p in pieces) (p as UriAudioSource).uri.pathSegments.last
      ];
      expect(names, ['0.wav', 'quiet_600.wav', '1.wav', 'quiet_1500.wav']);
      expect(session, ['겹쳐', '혼자', '켬']);
      away.comeBack();
      await settle();
      await cleared();
    });

    test('소리 없는 파일의 길이가 맞다', () {
      final wav = quietWav(const Duration(milliseconds: 1500));
      expect(wav, hasLength(44 + 24000));
      final numbers = ByteData.sublistView(wav);
      expect(numbers.getUint32(4, Endian.little), wav.length - 8);
      // 1초에 쓰는 바이트로 나누면 1.5초다.
      expect(
          numbers.getUint32(40, Endian.little) /
              numbers.getUint32(28, Endian.little),
          1.5);
      expect(wav.skip(44).every((b) => b == 0), isTrue);
    });

    test('길이가 0으로 남은 음성 파일은 진짜 길이를 적고, 맞는 것은 그대로 둔다', () async {
      final right = quietWav(const Duration(milliseconds: 100));
      // 아이폰이 만든 것처럼 소리 앞에 빈 칸을 하나 끼우고 길이를 지운다.
      final open = Uint8List.fromList([
        ...right.take(36),
        ...'FLLR'.codeUnits, 3, 0, 0, 0, 0, 0, 0, 0, //
        ...right.skip(36),
      ]);
      final numbers = ByteData.sublistView(open);
      numbers.setUint32(4, 0, Endian.little);
      numbers.setUint32(52, 0, Endian.little);
      final file = File('${root.path}/open.wav')..writeAsBytesSync(open);
      await closeWav(file);
      final closed = ByteData.sublistView(file.readAsBytesSync());
      expect(closed.lengthInBytes, open.length);
      expect(closed.getUint32(4, Endian.little), open.length - 8);
      expect(closed.getUint32(52, Endian.little), 1600);

      final fine = File('${root.path}/fine.wav')..writeAsBytesSync(right);
      await closeWav(fine);
      expect(fine.readAsBytesSync(), right);
    });

    test('앱이 죽어 남은 파일은 다음에 시작할 때 비운다', () async {
      final old = File('${root.path}/away/1/0.wav')
        ..createSync(recursive: true);
      await away.start(plan());
      expect(old.existsSync(), isFalse);
    });
  });

  group('무대', () {
    late _Away away;
    late List<String> calls;

    setUp(() {
      StageMemory.forgetAll();
      MySentenceStore.cloud = null;
      debugDefaultTargetPlatformOverride = TargetPlatform.android;
      calls = [];
      messenger.setMockMethodCallHandler(channel, (call) async {
        calls.add(call.method);
        return call.method == 'isLanguageAvailable' ? true : 1;
      });
      away = _Away();
    });

    Future<void> open(WidgetTester tester, {bool? keepAway = true}) async {
      SharedPreferences.setMockInitialValues({
        'parrokit.speaking.auto_listen.v1.guest': false,
        if (keepAway != null) 'parrokit.speaking.keep_away.v1.guest': keepAway,
      });
      for (final (text, meaning) in [
        ('See you!', '또 봐요!'),
        ('Hello there!', '안녕하세요!'),
      ]) {
        await MySentenceStore.add('guest',
            language: '영어', text: text, translation: meaning);
      }
      await tester.pumpWidget(MaterialApp(
        scaffoldMessengerKey: scaffoldMessengerKey,
        home: MediaQuery(
          data: const MediaQueryData(disableAnimations: true),
          child: Scaffold(
            body: SingleChildScrollView(
                child: StagePreviewScreen(embedded: true, away: away)),
          ),
        ),
      ));
      await tester.pump();
      await tester.pump();
    }

    Future<void> close(WidgetTester tester) async {
      await tester.pumpWidget(const SizedBox.shrink());
      debugDefaultTargetPlatformOverride = null;
    }

    Future<void> tap(WidgetTester tester, String tooltip) async {
      await tester.ensureVisible(find.byTooltip(tooltip));
      await tester.tap(find.byTooltip(tooltip));
      await tester.pump();
      await tester.pump();
    }

    Future<void> leave(WidgetTester tester) async {
      for (final state in [
        AppLifecycleState.inactive,
        AppLifecycleState.hidden,
        AppLifecycleState.paused,
      ]) {
        tester.binding.handleAppLifecycleStateChanged(state);
      }
      await tester.pump();
    }

    Future<void> back(WidgetTester tester) async {
      for (final state in [
        AppLifecycleState.hidden,
        AppLifecycleState.inactive,
        AppLifecycleState.resumed,
      ]) {
        tester.binding.handleAppLifecycleStateChanged(state);
      }
      await tester.pump();
      await tester.pump();
    }

    testWidgets('듣다가 화면을 끄면 보던 문장부터 넘겨주고, 돌아오면 듣던 문장부터 잇는다', (tester) async {
      await open(tester);
      await tap(tester, '듣기 모드 켜기');
      await leave(tester);
      final plan = away.plans.single;
      expect(plan.lines, hasLength(2));
      expect(plan.locale, 'en-US');
      expect(plan.gap, const Duration(milliseconds: 1500));
      expect({for (final l in plan.lines) l.text: l.meaning},
          {'See you!': '또 봐요!', 'Hello there!': '안녕하세요!'});

      // 말하는 동안 음성 엔진을 끊지 않는다.
      calls.clear();
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
      await tester.pump();
      EarphoneButtons.unplug();
      await tester.pump();
      expect(calls, isEmpty);

      final other = 1 - plan.index;
      expect(plan.next(plan.index), other);
      plan.onLine(other);
      plan.onHeard(plan.lines[other]);
      await tester.pump();
      final loaded = await SentenceActivityStore.loadAll('guest');
      expect(loaded[plan.lines[other].id]?.listenCount, 1);

      await back(tester);
      expect(find.byTooltip('말하기 일시 정지'), findsOneWidget);
      expect(calls, contains('speak'));
      await leave(tester);
      expect(away.plans.last.index, other);
      await close(tester);
    });

    testWidgets('이어폰이나 카드로 멈췄으면 돌아와도 멈춰 있다', (tester) async {
      await open(tester);
      await tap(tester, '듣기 모드 켜기');
      await leave(tester);
      away.rested = true;
      calls.clear();
      await back(tester);
      expect(find.byTooltip('말하기 재개'), findsOneWidget);
      expect(calls, isNot(contains('speak')));
      await close(tester);
    });

    testWidgets('처음에는 꺼져 있고, 듣기·재생 중일 때만 이어진다', (tester) async {
      await open(tester, keepAway: null);
      await tap(tester, '듣기 모드 켜기');
      await leave(tester);
      expect(away.plans, isEmpty);
      await back(tester);

      await tap(tester, '말하기 설정');
      await tester.pump(const Duration(milliseconds: 400));
      await tester.tap(key('keep-away-switch'));
      await tester.pump();
      await tester.tap(find.text('닫기'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
      expect(
          (await SharedPreferences.getInstance())
              .getBool('parrokit.speaking.keep_away.v1.guest'),
          isTrue);

      await tap(tester, '말하기 일시 정지');
      await leave(tester);
      await back(tester);
      expect(away.plans, isEmpty, reason: '멈춰 뒀다');
      await tap(tester, '말하기 재개');
      await tap(tester, '듣기 모드 끄기');
      await leave(tester);
      await back(tester);
      expect(away.plans, isEmpty, reason: '듣기가 꺼져 있다');
      await tap(tester, '듣기 모드 켜기');
      await tap(tester, '따라 말하기 모드 켜기');
      await leave(tester);
      await back(tester);
      expect(away.plans, isEmpty, reason: '따라 말하기는 마이크가 필요하다');
      await tap(tester, '따라 말하기 모드 끄기');
      await leave(tester);
      expect(away.plans, hasLength(1));
      await close(tester);
    });

    testWidgets('아이폰도 같다', (tester) async {
      debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
      await open(tester);
      await tap(tester, '듣기 모드 켜기');
      await leave(tester);
      expect(away.plans, hasLength(1));
      await back(tester);
      await tap(tester, '말하기 설정');
      await tester.pump(const Duration(milliseconds: 400));
      expect(key('read-meaning-switch'), findsOneWidget);
      expect(key('keep-away-switch'), findsOneWidget);
      await close(tester);
    });
  });
}
