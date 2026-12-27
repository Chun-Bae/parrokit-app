// 모은 단어를 뜻과 함께 이어 듣는 창(12-27, 손님 눈 목록 49 '으3').
//
// 실행: flutter test test/features/collection/word_listen_sheet_test.dart
import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:parrokit/core/app/config/app_config.dart';
import 'package:parrokit/core/content/my_word_store.dart';
import 'package:parrokit/core/shared/theme/app_theme.dart';
import 'package:parrokit/core/shared/utils/audio_focus.dart';
import 'package:parrokit/core/shared/utils/call_state.dart';
import 'package:parrokit/core/shared/utils/earphone_buttons.dart';
import 'package:parrokit/core/shared/widgets/speak_controls.dart';
import 'package:parrokit/features/collection/shell/presentation/widgets/word_collection_preview.dart';
import 'package:parrokit/features/collection/shell/presentation/widgets/word_listen_sheet.dart';
import 'package:parrokit/features/home/dashboard/presentation/parrot_away.dart';
import 'package:shared_preferences/shared_preferences.dart';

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

void main() {
  const channel = MethodChannel('flutter_tts');
  const calls = MethodChannel('parrokit/call_state');
  final messenger =
      TestWidgetsFlutterBinding.ensureInitialized().defaultBinaryMessenger;

  Future<void> event(String name) => messenger.handlePlatformMessage(
        'flutter_tts',
        const StandardMethodCodec().encodeMethodCall(MethodCall(name)),
        (_) {},
      );

  /// 읽은 글과 그때의 언어·빠르기.
  late List<(String, String, double)> said;
  late Set<String> broken;
  late Set<String> missingVoices;
  late Set<String> notDownloaded;
  late _Away away;

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    AppConfig.homeLanguage = '영어';
    CallState.reset();
    EarphoneButtons.reset();
    AudioFocus.instance.prepareSession = () async {};
    said = [];
    broken = {};
    missingVoices = {};
    notDownloaded = {};
    away = _Away();
    messenger.setMockMethodCallHandler(calls, (_) async => 0);
    var language = '';
    var rate = 0.0;
    messenger.setMockMethodCallHandler(channel, (call) async {
      switch (call.method) {
        case 'isLanguageAvailable':
          return !missingVoices.contains(call.arguments);
        case 'isLanguageInstalled':
          return !notDownloaded.contains(call.arguments);
        case 'setLanguage':
          language = call.arguments as String;
        case 'setSpeechRate':
          rate = call.arguments as double;
        case 'speak':
          final args = call.arguments;
          final text = args is Map ? args['text'] as String : args as String;
          said.add((text, language, rate));
          await event('speak.onStart');
          if (broken.contains(text)) await event('speak.onError');
      }
      return 1;
    });
  });
  tearDown(() {
    messenger.setMockMethodCallHandler(channel, null);
    messenger.setMockMethodCallHandler(calls, null);
  });

  List<String> texts() => [for (final (text, _, _) in said) text];
  final words = [
    MyWord(id: 'a', language: '영어', word: 'leave', meaning: '떠나다 / 남기다'),
    MyWord(id: 'b', language: '영어', word: 'night'),
    MyWord(id: 'c', language: '영어', word: 'tunnel', meaning: '터널'),
  ];

  Future<void> open(WidgetTester tester,
      {List<MyWord>? list, bool remember = false, Random? random}) async {
    await tester.pumpWidget(MaterialApp(
      theme: AppTheme.light,
      home: Scaffold(
        body: SingleChildScrollView(
          child: WordListenSheet(
            accountId: 'guest',
            language: '영어',
            words: list ?? words,
            rememberPlace: remember,
            away: away,
            random: random,
          ),
        ),
      ),
    ));
    await tester.pump();
    await tester.pump();
  }

  /// 지금 읽는 글을 다 읽었다.
  Future<void> finish(WidgetTester tester) async {
    await event('speak.onComplete');
    await tester.pump();
  }

  Future<void> rest(WidgetTester tester, Duration time) async {
    await tester.pump(time);
    await tester.pump();
  }

  String shown(WidgetTester tester) =>
      tester.widget<Text>(find.byKey(const ValueKey('word-listen-word'))).data!;
  Finder key(String name) => find.byKey(ValueKey('word-listen-$name'));
  Future<void> close(WidgetTester tester) =>
      tester.pumpWidget(const SizedBox());

  test('뜻의 빗금과 물결은 소리로 읽을 말로 바꾼다', () {
    expect(spokenMeaning('가다, 떠나다 / (시간이) 지나다'), '가다, 떠나다, (시간이) 지나다');
    expect(spokenMeaning('~을 돌보다; 살피다'), '을 돌보다, 살피다');
    expect(spokenMeaning('~'), '');
  });

  testWidgets('단어, 뜻을 읽고 다음 단어로 넘어가고, 끝나면 처음부터 잇는다', (tester) async {
    await open(tester);
    expect(said.single, ('leave', 'en-US', normalSpeechRate));
    expect(find.text('1 / 3'), findsOneWidget);

    await finish(tester);
    expect(said, hasLength(1), reason: '뜻 앞에 잠깐 쉰다');
    await rest(tester, ParrotAway.meaningPause);
    expect(said.last, ('떠나다, 남기다', 'ko-KR', normalSpeechRate));

    await finish(tester);
    await rest(tester, wordListenGap);
    expect(texts().last, 'night');
    expect(shown(tester), 'night');

    // 뜻이 없으면 바로 다음 단어다.
    await finish(tester);
    await rest(tester, wordListenGap);
    expect(texts().last, 'tunnel');
    await finish(tester);
    await rest(tester, ParrotAway.meaningPause);
    await finish(tester);
    await rest(tester, wordListenGap);
    expect(texts().last, 'leave');
    await close(tester);
  });

  testWidgets('멈추면 조용하고, 다시 누르면 그 단어부터 읽는다', (tester) async {
    await open(tester);
    await tester.tap(key('play'));
    await tester.pump();
    await rest(tester, const Duration(seconds: 10));
    expect(texts(), ['leave']);

    // 멈춘 채 넘기면 자리만 옮긴다.
    await tester.tap(key('next'));
    await rest(tester, const Duration(seconds: 1));
    expect(shown(tester), 'night');
    expect(texts(), ['leave']);

    await tester.tap(key('play'));
    await rest(tester, Duration.zero);
    expect(texts().last, 'night');

    await tester.tap(key('prev'));
    await rest(tester, Duration.zero);
    await tester.tap(key('prev'));
    await rest(tester, Duration.zero);
    expect(texts().last, 'tunnel', reason: '첫 단어의 앞은 마지막 단어다');
    await close(tester);
  });

  testWidgets('천천히는 단어만 늦추고, 섞어도 듣던 단어는 그대로다', (tester) async {
    await open(tester, random: Random(3));
    await tester.tap(key('slow'));
    await rest(tester, Duration.zero);
    expect(said.last, ('leave', 'en-US', slowSpeechRate));
    await finish(tester);
    await rest(tester, ParrotAway.meaningPause);
    expect(said.last.$3, normalSpeechRate);

    await tester.tap(key('next'));
    await rest(tester, Duration.zero);
    expect(shown(tester), 'night');
    await tester.tap(key('shuffle'));
    await tester.pump();
    expect(shown(tester), 'night');
    expect(find.text('1 / 3'), findsOneWidget);
    await tester.tap(key('shuffle'));
    await tester.pump();
    expect(find.text('2 / 3'), findsOneWidget);
    await close(tester);
  });

  testWidgets('전체를 듣다 닫으면 다음에 듣던 단어부터 연다', (tester) async {
    await open(tester, remember: true);
    await tester.tap(key('next'));
    await rest(tester, Duration.zero);
    await close(tester);
    await tester.pump();
    await open(tester, remember: true);
    await tester.pump();
    expect(shown(tester), 'night');
    await close(tester);

    // 거른 목록은 늘 처음부터다.
    await open(tester);
    expect(shown(tester), 'leave');
    await close(tester);
  });

  testWidgets('음성이 없거나 못 받았으면 멈추고 까닭을 적는다', (tester) async {
    missingVoices = {'en-US'};
    await open(tester);
    await rest(tester, const Duration(seconds: 3));
    await rest(tester, const Duration(seconds: 3));
    expect(find.text(ttsNoVoiceHint), findsOneWidget);
    expect(find.byTooltip('이어 듣기'), findsOneWidget);
    await close(tester);

    // 음성은 있다고 하는데 아직 못 받았고 인터넷도 없다.
    missingVoices = {};
    broken = {'leave'};
    notDownloaded = {'en-US'};
    await open(tester);
    await tester.pump();
    expect(find.text(ttsVoiceNotDownloadedHint), findsOneWidget);
    expect(said, hasLength(1));
    await close(tester);
  });

  testWidgets('한 단어를 못 읽으면 넘기고, 셋을 잇달아 못 읽으면 멈춘다', (tester) async {
    broken = {'leave'};
    await open(tester);
    await rest(tester, wordListenGap);
    expect(texts().last, 'night');
    broken = {'leave', 'night', 'tunnel'};
    await finish(tester);
    for (var i = 0; i < 4; i++) {
      await rest(tester, wordListenGap);
    }
    expect(find.text(ttsFailedHint), findsOneWidget);
    final count = said.length;
    await rest(tester, const Duration(seconds: 10));
    expect(said, hasLength(count));
    await close(tester);
  });

  testWidgets('다른 소리가 나거나 이어폰이 빠지면 멈추고, 통화가 끝나면 잇는다', (tester) async {
    await open(tester);
    await AudioFocus.instance.claim();
    await tester.pump();
    expect(find.byTooltip('이어 듣기'), findsOneWidget);

    await tester.tap(key('play'));
    await rest(tester, Duration.zero);
    EarphoneButtons.unplug();
    await tester.pump();
    expect(find.byTooltip('이어 듣기'), findsOneWidget);

    await tester.tap(key('play'));
    await rest(tester, Duration.zero);
    final before = said.length;
    CallState.busy.value = true;
    await rest(tester, const Duration(seconds: 10));
    expect(said, hasLength(before));
    CallState.busy.value = false;
    await rest(tester, Duration.zero);
    expect(said, hasLength(before + 1));
    await close(tester);
  });

  testWidgets('화면을 끄면 듣던 단어부터 이어 가고, 돌아오면 거기서 잇는다', (tester) async {
    await open(tester);
    await tester.tap(key('next'));
    await rest(tester, Duration.zero);
    void life(List<AppLifecycleState> states) =>
        states.forEach(tester.binding.handleAppLifecycleStateChanged);
    const leave = [
      AppLifecycleState.inactive,
      AppLifecycleState.hidden,
      AppLifecycleState.paused,
    ];
    const back = [
      AppLifecycleState.hidden,
      AppLifecycleState.inactive,
      AppLifecycleState.resumed,
    ];
    life(leave);
    await rest(tester, const Duration(seconds: 5));
    final plan = away.plans.single;
    expect(plan.index, 1);
    expect(plan.readMeaning, isTrue);
    expect(plan.lines.first.meaning, '떠나다, 남기다');
    expect(plan.next(2), 0);
    final count = said.length;
    plan.onLine(2);

    life(back);
    await rest(tester, Duration.zero);
    expect(shown(tester), 'tunnel');
    expect(said, hasLength(count + 1));
    expect(texts().last, 'tunnel');

    // 재생 카드에서 멈췄으면 돌아와도 멈춘 채다.
    life(leave);
    await tester.pump();
    away.rested = true;
    life(back);
    await rest(tester, const Duration(seconds: 3));
    expect(find.byTooltip('이어 듣기'), findsOneWidget);
    expect(said, hasLength(count + 1));

    // 멈춘 채 내리면 소리를 내지 않는다.
    life(leave);
    await tester.pump();
    expect(away.plans, hasLength(2));
    life(back);
    await tester.pump();
    await close(tester);
  }, variant: TargetPlatformVariant.only(TargetPlatform.android));

  testWidgets('단어가 하나면 넘기는 단추와 막대가 없다', (tester) async {
    await open(tester, list: [words.last]);
    expect(key('next'), findsNothing);
    expect(key('slider'), findsNothing);
    expect(key('shuffle'), findsNothing);
    await close(tester);
  });

  for (final (size, scale) in [
    (const Size(320, 640), 2.0),
    (const Size(640, 360), 1.3),
  ]) {
    testWidgets('$size 글씨 $scale배에서도 넘치지 않는다', (tester) async {
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1;
      tester.platformDispatcher.textScaleFactorTestValue = scale;
      addTearDown(tester.view.reset);
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      await open(tester, list: [
        MyWord(
            id: 'l',
            language: '영어',
            word: 'internationalization' * 2,
            pronunciation: '인터내셔널라이제이션',
            meaning: '아주 긴 뜻 ' * 12),
        ...words,
      ]);
      expect(tester.takeException(), isNull);
      await close(tester);
    });
  }

  testWidgets('단어 탭의 단추는 보고 있는 목록을 최근 것부터 들려준다', (tester) async {
    tester.view.physicalSize = const Size(360, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await MyWordStore.add('guest', language: '영어', word: 'line', meaning: '줄');
    await MyWordStore.add('guest',
        language: '영어', word: 'crew', meaning: '승무원');
    await MyWordStore.add('guest', language: '일본어', word: '猫', meaning: '고양이');
    await tester.pumpWidget(MaterialApp(
      theme: AppTheme.light,
      home: const Scaffold(body: WordCollectionPreview()),
    ));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip(wordListenTitle));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    await tester.pump();
    expect(find.text('1 / 2'), findsOneWidget);
    expect(texts(), ['crew']);
    expect(tester.takeException(), isNull);
    await close(tester);
  });
}
