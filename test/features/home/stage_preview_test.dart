import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:parrokit/core/content/my_sentence_store.dart';
import 'package:parrokit/core/shared/widgets/speak_controls.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:parrokit/core/content/practice_log.dart';
import 'package:parrokit/core/content/sentence_activity_store.dart';
import 'package:parrokit/core/speech/phrase_recognizer.dart';
import 'package:parrokit/core/speech/presentation/speech_practice_view.dart';
import 'package:parrokit/features/home/dashboard/presentation/stage_preview_screen.dart';
import 'package:parrokit/core/shared/widgets/learning_language_picker.dart';
import 'package:parrokit/features/home/dashboard/presentation/widgets/phrase_settings_dialog.dart';

class FakeRecognizer implements PhraseRecognizer {
  bool available = true;
  bool listening = false;

  /// 몇 번 듣기 시작했는지. 자동으로 다시 듣는지 보는 데 쓴다.
  int starts = 0;
  String? localeId;
  void Function(String)? onResult;
  void Function(String?)? onDone;
  void Function(double)? onLevel;

  @override
  Future<bool> start({
    required String localeId,
    required void Function(String text) onResult,
    required void Function(String? error) onDone,
    void Function(double level)? onLevel,
  }) async {
    this.localeId = localeId;
    this.onResult = onResult;
    this.onDone = onDone;
    this.onLevel = onLevel;
    if (available) starts++;
    return listening = available;
  }

  @override
  Future<void> stop() async => listening = false;
}

Future<void> openPreview(
  WidgetTester tester, {
  Future<void> Function()? onPracticeCompleted,
  PhraseRecognizer? recognizer,
}) async {
  await tester.pumpWidget(MaterialApp(
      home: MediaQuery(
    data: const MediaQueryData(disableAnimations: true),
    child: Scaffold(
        body: SingleChildScrollView(
            child: StagePreviewScreen(
                embedded: true,
                recognizer: recognizer ?? FakeRecognizer(),
                onPracticeCompleted: onPracticeCompleted))),
  )));
  // 기본 문장을 없앤 뒤로는 무대가 내 문장을 읽어 와야 글이 나온다(5차).
  await tester.pump();
  await tester.pump();
}

/// 말풍선 시간(3초)과 문장 사이 기본 간격(1.5초)이 지나 다음 문장으로 넘어가기까지 시간을 흘린다.
Future<void> finishPhrase(WidgetTester tester) async {
  await tester.pump();
  for (var i = 0; i < 49; i++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
  await tester.pump(const Duration(milliseconds: 400));
}

Future<void> tapTooltip(WidgetTester tester, String label) async {
  await tester.ensureVisible(find.byTooltip(label));
  await tester.tap(find.byTooltip(label));
  await tester.pump();
}

Finder currentPhrase(String phrase) => find.byWidgetPredicate((widget) =>
    widget is Semantics && widget.properties.label == '앵무새가 이야기해요. $phrase');
const complete = ValueKey('complete-repeat');
const microphone = ValueKey('preview-microphone');
const restart = ValueKey('restart-practice');

/// 기본으로 주던 예시 문장을 없앴으므로(5차), 무대 테스트는 내 문장을
/// 몇 개 넣어 두고 시작한다. 순서는 저장한 차례 그대로다.
const _testSentences = [
  ('Hello there!', '안녕하세요!'),
  ('How was your day?', '오늘 하루 어땠어요?'),
  ('Can I get a coffee?', '커피 한 잔 주시겠어요?'),
];

String sentenceId(String text) => MySentenceStore.idFor('영어', text);

/// 저장소를 다시 비운 테스트는 내 문장도 다시 넣는다. 문장이 없으면 무대가
/// 안내 글만 띄우고 연습 칸을 열지 않는다(안드로이드 점검 162).
Future<void> addTestSentences() async {
  for (final (text, translation) in _testSentences) {
    await MySentenceStore.add('guest',
        language: '영어', text: text, translation: translation);
  }
}

void main() {
  setUp(() async {
    StageMemory.forgetAll();
    // 마이크 자동으로 켜기는 아래 '마이크 자동으로 켜기' 묶음에서 따로 본다. 나머지 테스트는
    // 마이크를 눌러서 하는 흐름이라 꺼 둔다(5차).
    SharedPreferences.setMockInitialValues(
        {'parrokit.speaking.auto_listen.v1.guest': false});
    MySentenceStore.cloud = null;
    await addTestSentences();
  });
  // '소리' 단추는 아래 '듣기'와 둘 다 켜져야 소리가 났고 혼자서는 하는 일이
  // 없었다. 소리를 켜고 끄는 단추는 '듣기' 하나다(군더더기 덜기, 12-27).
  testWidgets('소리를 켜고 끄는 단추는 듣기 하나다', (tester) async {
    await openPreview(tester);
    expect(find.byTooltip('소리 끄기'), findsNothing);
    expect(find.byTooltip('소리 켜기'), findsNothing);
    expect(find.byTooltip('듣기 모드 켜기'), findsOneWidget);

    await tapTooltip(tester, '듣기 모드 켜기');
    expect(find.byTooltip('듣기 모드 끄기'), findsOneWidget);
    await tapTooltip(tester, '듣기 모드 끄기');
    expect(find.byTooltip('듣기 모드 켜기'), findsOneWidget);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  // 고친 문장은 id가 그대로라 '바뀐 것이 없다'로 보고 옛 글을 계속 말했다(손님 눈
  // 목록 39 '바3', 12-26). 다른 기기에서 고친 것도 이 길로 온다.
  testWidgets('문장을 고치면 앵무새도 고친 글을 말한다', (tester) async {
    await openPreview(tester);
    expect(currentPhrase('Hello there!'), findsOneWidget);
    await MySentenceStore.update('guest', sentenceId('Hello there!'),
        text: 'Hello again!', language: '영어', translation: '또 만났네요!');
    await tester.pump();
    await tester.pump();
    expect(currentPhrase('Hello again!'), findsOneWidget);
    expect(currentPhrase('Hello there!'), findsNothing);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  // 아래 탭을 옮기면 홈이 새로 만들어진다. 전에는 그때마다 첫 문장으로 돌아가고
  // 멈춰 둔 앵무새가 다시 말했다(손님 눈 목록 40 '사3', 12-26).
  group('홈을 떠났다 돌아오면', () {
    Future<void> leave(WidgetTester tester) async {
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump();
    }

    testWidgets('보던 문장과 멈춤이 그대로다', (tester) async {
      await openPreview(tester);
      await tapTooltip(tester, '다음 문장');
      await tapTooltip(tester, '말하기 일시 정지');
      await leave(tester);

      await openPreview(tester);
      expect(currentPhrase('How was your day?'), findsOneWidget);
      expect(find.byTooltip('말하기 재개'), findsOneWidget);
      await leave(tester);
    });

    testWidgets('저절로 넘어간 문장에서도 잇고, 듣기 모드는 남기지 않는다', (tester) async {
      await openPreview(tester);
      await tapTooltip(tester, '듣기 모드 켜기');
      await finishPhrase(tester);
      expect(currentPhrase('How was your day?'), findsOneWidget);
      await leave(tester);

      await openPreview(tester);
      expect(currentPhrase('How was your day?'), findsOneWidget);
      expect(find.byTooltip('듣기 모드 켜기'), findsOneWidget);
      await leave(tester);
    });

    testWidgets('앱을 껐다 켜면 문장만 잇고 앵무새는 말한다', (tester) async {
      await openPreview(tester);
      await tapTooltip(tester, '다음 문장');
      await tapTooltip(tester, '말하기 일시 정지');
      await leave(tester);
      StageMemory.forgetAll();

      await openPreview(tester);
      await tester.pump();
      expect(currentPhrase('How was your day?'), findsOneWidget);
      expect(find.byTooltip('말하기 일시 정지'), findsOneWidget);
      await leave(tester);
    });

    testWidgets('그사이 앞 문장을 지워도 보던 문장이고, 보던 문장을 지웠으면 있는 문장이다', (tester) async {
      await openPreview(tester);
      await tapTooltip(tester, '다음 문장');
      await tapTooltip(tester, '말하기 일시 정지');
      // 홈이 떠 있는 채로 앞 문장이 없어졌다.
      await MySentenceStore.remove('guest', sentenceId('Hello there!'));
      await tester.pump();
      await tester.pump();
      expect(currentPhrase('How was your day?'), findsOneWidget);

      await leave(tester);
      await MySentenceStore.remove('guest', sentenceId('How was your day?'));
      await openPreview(tester);
      expect(currentPhrase('Can I get a coffee?'), findsOneWidget);
      await leave(tester);
    });

    testWidgets('언어마다 보던 문장을 따로 기억한다', (tester) async {
      for (final text in ['おはよう', 'こんばんは']) {
        await MySentenceStore.add('guest',
            language: '일본어', text: text, translation: '인사');
      }
      Future<void> show(String language) async {
        await tester.pumpWidget(MaterialApp(
            home: MediaQuery(
          data: const MediaQueryData(disableAnimations: true),
          child: Scaffold(
              body: SingleChildScrollView(
                  child: StagePreviewScreen(
                      embedded: true,
                      language: language,
                      recognizer: FakeRecognizer()))),
        )));
        for (var i = 0; i < 4; i++) {
          await tester.pump();
        }
      }

      await show('영어');
      await tapTooltip(tester, '다음 문장');
      await show('일본어');
      expect(currentPhrase('おはよう'), findsOneWidget);
      await tapTooltip(tester, '다음 문장');
      await show('영어');
      expect(currentPhrase('How was your day?'), findsOneWidget);
      await show('일본어');
      expect(currentPhrase('こんばんは'), findsOneWidget);
      await leave(tester);
    });
  });

  testWidgets('왼쪽 버튼에도 이름이 보인다', (tester) async {
    // 아래 조작 줄은 글자가 있는데 왼쪽 버튼만 아이콘뿐이라, 눌러 보기 전에는
    // 무엇인지 알 수 없었다(5차).
    await openPreview(tester);
    for (final name in ['문장 추가', '말하기 설정']) {
      expect(find.text(name), findsWidgets, reason: name);
    }
  });

  testWidgets('왼쪽 버튼 이름은 한 줄로 칸에 맞게 줄인다', (tester) async {
    // 큰 글자(안드로이드 1.3배)에서 두 줄로 넘어가며 '말하기 설 / 정'처럼 낱말
    // 가운데가 끊겼다(안드로이드 점검 12-20). 아래 조작 줄처럼 한 줄로 줄인다.
    await openPreview(tester);
    for (final name in ['문장 추가', '말하기 설정']) {
      final oneLine = find.byWidgetPredicate(
          (w) => w is Text && w.data == name && w.maxLines == 1);
      expect(
        find.ancestor(of: oneLine, matching: find.byType(FittedBox)),
        findsWidgets,
        reason: name,
      );
    }
  });

  testWidgets('자동 반복은 XP를 주거나 응답 UI를 띄우지 않는다', (tester) async {
    await openPreview(tester);
    expect(currentPhrase('Hello there!'), findsOneWidget);
    await finishPhrase(tester);
    expect(currentPhrase('How was your day?'), findsOneWidget);
    expect(find.byKey(complete), findsNothing);
    // 숫자는 막대를 누르면 뜨는 말풍선 글이다(2026-12-02).
    expect(find.byTooltip('0 / 15 XP'), findsOneWidget);
    expect(
        (await SharedPreferences.getInstance())
            .getInt('parrokit.speaking.xp.v1.guest'),
        isNull);
    await tester.pumpWidget(const SizedBox.shrink());
  });
  testWidgets('따라 말하기는 문장과 음파만 표시하고 체크로 다음 문장으로 넘어간다', (tester) async {
    await openPreview(tester);
    await tapTooltip(tester, '따라 말하기 모드 켜기');
    await finishPhrase(tester);
    expect(find.byType(BottomSheet), findsNothing);
    expect(find.byKey(microphone), findsOneWidget);
    expect(find.text('같은 문장 다시 보기'), findsNothing);
    expect(find.text('자동 모드로 돌아가기'), findsNothing);
    expect(find.text('따라 말해보세요'), findsNothing);
    await tester.pump(const Duration(seconds: 6));
    expect(currentPhrase('Hello there!'), findsOneWidget);
    await tester.ensureVisible(find.byKey(microphone));
    await tester.tap(find.byKey(microphone));
    await tester.pump();
    // 숫자는 막대를 누르면 뜨는 말풍선 글이다(2026-12-02).
    expect(find.byTooltip('0 / 15 XP'), findsOneWidget);
    await tester.ensureVisible(find.byKey(complete));
    await tester.tap(find.byKey(complete));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    expect(currentPhrase('How was your day?'), findsOneWidget);
    await tapTooltip(tester, '따라 말하기 모드 끄기');
    await finishPhrase(tester);
    expect(find.byKey(complete), findsNothing);
    await tester.pumpWidget(const SizedBox.shrink());
  });
  testWidgets('일시 정지 중에는 응답 UI를 쓸 수 없다', (tester) async {
    await openPreview(tester);
    await tapTooltip(tester, '따라 말하기 모드 켜기');
    await tester.pump(const Duration(seconds: 1));
    await tapTooltip(tester, '말하기 일시 정지');
    await tester.pump(const Duration(seconds: 5));
    expect(tester.widget<IconButton>(find.byKey(complete)).onPressed, isNull);
    await tapTooltip(tester, '말하기 재개');
    await finishPhrase(tester);
    expect(
        tester.widget<IconButton>(find.byKey(complete)).onPressed, isNotNull);
    await tester.pumpWidget(const SizedBox.shrink());
  });
  testWidgets('앵무새가 말하는 중에도 마이크를 누르면 멈추고 내 차례가 된다', (tester) async {
    final recognizer = FakeRecognizer();
    await openPreview(tester, recognizer: recognizer);
    await tapTooltip(tester, '따라 말하기 모드 켜기');
    await tester.pump(const Duration(milliseconds: 500));
    expect(find.byKey(microphone), findsOneWidget);
    await tester.ensureVisible(find.byKey(microphone));
    await tester.tap(find.byKey(microphone));
    await tester.pump();
    expect(recognizer.listening, isTrue);
    await tester.pump(const Duration(seconds: 5));
    expect(currentPhrase('Hello there!'), findsOneWidget);
    await tester.pumpWidget(const SizedBox.shrink());
  });
  // XP는 성취에만 붙는다(5차 566). 한 번 연습해서 바로 레벨이 오르던
  // 0.1 XP 적립은 없어졌다. 대신 하루 첫 연습(2)과 문장 단계 상승이
  // 준다. 옛 XP는 '보이던 레벨'을 지키며 새 자리로 옮겨 온다.
  testWidgets('마이크 시안은 XP 없음, 체크 중복 지급 방지와 레벨 복원', (tester) async {
    SharedPreferences.setMockInitialValues({
      // 옛 Lv.2의 턱밑. 옮기면 Lv.1 · 10/10이 아니라 Lv.1 그대로다.
      'parrokit.speaking.xp.v1.guest': 9.95,
      'parrokit.speaking.auto_listen.v1.guest': false,
    });
    await addTestSentences();
    await openPreview(tester);
    await tester.pump();
    await tester.pump();
    final prefs = await SharedPreferences.getInstance();
    final movedXp = prefs.getInt('parrokit.parrot.xp.v2.guest');
    expect(movedXp, 14, reason: '보이던 Lv.1 · 9.95/10을 그대로 옮긴다');

    await tapTooltip(tester, '따라 말하기 모드 켜기');
    await finishPhrase(tester);
    await tester.ensureVisible(find.byKey(microphone));
    await tester.tap(find.byKey(microphone));
    await tester.pump();
    expect(prefs.getInt('parrokit.parrot.xp.v2.guest'), movedXp,
        reason: '마이크를 누른 것만으로는 주지 않는다');

    final confirm = tester.widget<IconButton>(find.byKey(complete)).onPressed!;
    confirm();
    confirm();
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    // 하루 첫 연습 2 + 문장이 Lv.2가 되며 2. 두 번 눌러도 한 번만 센다.
    final after = (await SharedPreferences.getInstance())
        .getInt('parrokit.parrot.xp.v2.guest')!;
    expect(after, greaterThan(movedXp!));
    expect(find.text('Lv.2'), findsOneWidget);
    await tester.pumpWidget(const SizedBox.shrink());
    await openPreview(tester);
    await tester.pump();
    await tester.pump();
    expect(find.text('Lv.2'), findsOneWidget);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('따라 말하기 완료는 일일 기록 콜백을 한 번만 호출한다', (tester) async {
    var completionCount = 0;
    await openPreview(
      tester,
      onPracticeCompleted: () async => completionCount++,
    );
    await tapTooltip(tester, '따라 말하기 모드 켜기');
    await finishPhrase(tester);

    final confirm = tester.widget<IconButton>(find.byKey(complete)).onPressed!;
    confirm();
    confirm();
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));

    expect(completionCount, 1);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  // 앵무새가 말한 횟수(parrotSpeakCount)는 읽는 곳이 없어 적기를
  // 멈췄다(5차 566). 사용자가 연습한 횟수만 센다.
  testWidgets('내 문장의 앵무새 말하기와 사용자 연습 횟수를 기록한다', (tester) async {
    await openPreview(tester);
    await tapTooltip(tester, '따라 말하기 모드 켜기');
    await finishPhrase(tester);

    var activity =
        await SentenceActivityStore.load('guest', sentenceId('Hello there!'));
    expect(activity.parrotSpeakCount, 0);
    expect(activity.practiceCount, 0);

    await tester.tap(find.byKey(complete));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    activity =
        await SentenceActivityStore.load('guest', sentenceId('Hello there!'));
    expect(activity.practiceCount, 1);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  // 창 아래의 '문장 추가'는 이 창을 여는 단추 바로 위에 같은 단추가 있어 뺐다.
  // 언어 고르개는 홈의 언어 줄과 겹쳤다. 앵무새는 홈에서 배우는 언어의 문장만
  // 말한다(군더더기 덜기, 12-27).
  testWidgets('문장 목록 창에는 문장 추가 단추와 언어 고르개가 없다', (tester) async {
    await openPreview(tester);
    await tapTooltip(tester, '문장 목록');
    await tester.pump(const Duration(milliseconds: 400));
    final dialog = find.byType(PhraseSettingsDialog);
    expect(dialog, findsOneWidget);
    expect(find.byKey(const ValueKey('phrase-settings-add')), findsNothing);
    expect(find.descendant(of: dialog, matching: find.text('문장 추가')),
        findsNothing);
    expect(
        find.descendant(
            of: dialog, matching: find.byType(LearningLanguagePicker)),
        findsNothing);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('문장 목록 창의 체크는 적용 없이 바로 저장되고 무대에 반영된다', (tester) async {
    final targetId = sentenceId('How was your day?');
    await openPreview(tester);
    expect(currentPhrase('Hello there!'), findsOneWidget);
    await tapTooltip(tester, '문장 목록');
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.text('적용'), findsNothing);
    final tile = find.widgetWithText(CheckboxListTile, 'How was your day?');
    await tester.ensureVisible(tile);
    await tester.tap(tile);
    await tester.pump();
    // 창을 닫기 전에 이미 저장돼 있다(문장 탭 '앵무새 끄기'와 같은 값).
    expect((await SentenceActivityStore.load('guest', targetId)).routineEnabled,
        isFalse);
    await tapTooltip(tester, '닫기');
    await tester.pump(const Duration(milliseconds: 400));
    // 꺼진 문장은 건너뛰고 다음 문장으로 간다.
    await finishPhrase(tester);
    expect(currentPhrase('How was your day?'), findsNothing);
    expect(currentPhrase('Can I get a coffee?'), findsOneWidget);
  });

  testWidgets('문장 추가 화면에서 원문, 뜻, 발음을 저장해 바로 보여준다', (tester) async {
    await openPreview(tester);
    await tester.tap(find.byKey(const ValueKey('add-phrase')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    // 왼쪽 버튼에도 '문장 추가' 글자가 생겨(5차) 화면에 둘이 보인다.
    // 창이 열렸는지는 아래 칸들로 확인한다.
    expect(find.text('문장 추가'), findsWidgets);
    expect(find.byKey(const ValueKey('sentence-language')), findsOneWidget);
    // 안 써도 되는 칸에는 꼬리말을 안 붙인다. 별표가 없으면 비워도 된다는
    // 뜻이다(5차 565, 사용자 요청).
    expect(
        find.byKey(const ValueKey('sentence-pronunciation')), findsOneWidget);
    expect(find.text('원문 *'), findsOneWidget);
    // 뜻이 없으면 저장할 수 없다.
    await tester.enterText(
        find.byKey(const ValueKey('sentence-text')), 'Nice to meet you!');
    await tester.pump();
    expect(
        tester
            .widget<FilledButton>(find.byKey(const ValueKey('save-sentence')))
            .onPressed,
        isNull);
    await tester.enterText(
        find.byKey(const ValueKey('sentence-translation')), '만나서 반가워요!');
    await tester.pump();
    await tester.tap(find.byKey(const ValueKey('save-sentence')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));

    expect(tester.takeException(), isNull);
    expect(currentPhrase('Nice to meet you!'), findsOneWidget);
    final saved = (await MySentenceStore.loadFor('guest', '영어'))
        .firstWhere((s) => s.text == 'Nice to meet you!');
    expect(saved.translation, '만나서 반가워요!');
    expect(saved.pronunciation, isEmpty);
    await tester.pumpWidget(const SizedBox.shrink());
  });
  testWidgets('인식된 말이 문장과 충분히 비슷하면 자동으로 완료한다', (tester) async {
    final recognizer = FakeRecognizer();
    await openPreview(tester, recognizer: recognizer);
    await tapTooltip(tester, '따라 말하기 모드 켜기');
    await finishPhrase(tester);
    await tester.ensureVisible(find.byKey(microphone));
    await tester.tap(find.byKey(microphone));
    await tester.pump();
    expect(recognizer.listening, isTrue);
    expect(recognizer.localeId, 'en_US');
    recognizer.onResult!('hello');
    await tester.pump();
    expect(currentPhrase('Hello there!'), findsOneWidget);
    recognizer.onResult!('hello there');
    await tester.pump();
    expect(find.text('100점'), findsOneWidget);
    expect(recognizer.listening, isFalse);
    // 통과해도 자동으로 넘어가지 않고 체크를 눌러야 넘어간다.
    await tester.pump(const Duration(seconds: 3));
    expect(currentPhrase('Hello there!'), findsOneWidget);
    await tester.tap(find.byKey(complete));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    expect(currentPhrase('How was your day?'), findsOneWidget);
    // 하루 첫 연습 2 + 100점이라 문장이 Lv.2가 되며 2.
    expect(
        (await SharedPreferences.getInstance())
            .getInt('parrokit.parrot.xp.v2.guest'),
        4);
    await tester.pumpWidget(const SizedBox.shrink());
  });
  testWidgets('인식이 끝났는데 비슷하지 않으면 다시 말하도록 안내한다', (tester) async {
    final recognizer = FakeRecognizer();
    await openPreview(tester, recognizer: recognizer);
    await tapTooltip(tester, '따라 말하기 모드 켜기');
    await finishPhrase(tester);
    await tester.ensureVisible(find.byKey(microphone));
    await tester.tap(find.byKey(microphone));
    await tester.pump();
    recognizer.onResult!('good morning');
    recognizer.onDone!(null);
    await tester.pump();
    expect(find.text('다시 한번 말해볼까요?'), findsOneWidget);
    expect(currentPhrase('Hello there!'), findsOneWidget);
    // 어디가 틀렸는지 보이게 내가 말한 것을 그대로 적는다(5차).
    expect(find.text('내가 말한 것'), findsOneWidget);
    expect(find.byKey(const ValueKey('speech-heard')), findsOneWidget);
    expect(find.text('good morning'), findsOneWidget);
    await tester.pumpWidget(const SizedBox.shrink());
  });
  testWidgets('음성 인식을 쓸 수 없으면 안내하고 체크로 넘어갈 수 있다', (tester) async {
    final recognizer = FakeRecognizer()..available = false;
    await openPreview(tester, recognizer: recognizer);
    await tapTooltip(tester, '따라 말하기 모드 켜기');
    await finishPhrase(tester);
    await tester.ensureVisible(find.byKey(microphone));
    await tester.tap(find.byKey(microphone));
    await tester.pump();
    expect(find.textContaining('음성 인식을 쓸 수 없어요'), findsOneWidget);
    expect(find.byKey(complete), findsOneWidget);
    await tester.pumpWidget(const SizedBox.shrink());
  });
  testWidgets('듣는 동안 목소리 크기에 맞춰 음파 막대 높이가 달라진다', (tester) async {
    final recognizer = FakeRecognizer();
    await openPreview(tester, recognizer: recognizer);
    await tapTooltip(tester, '따라 말하기 모드 켜기');
    await finishPhrase(tester);
    await tester.ensureVisible(find.byKey(microphone));
    await tester.tap(find.byKey(microphone));
    await tester.pump();
    double barHeight() =>
        tester.getSize(find.byKey(const ValueKey('wave-bar-0'))).height;
    recognizer.onLevel!(0.1);
    await tester.pump();
    final quiet = barHeight();
    expect(quiet, lessThan(10));
    for (var i = 0; i < 6; i++) {
      recognizer.onLevel!(1);
      await tester.pump();
    }
    expect(barHeight(), greaterThan(quiet));
    await tester.pumpWidget(const SizedBox.shrink());
  });
  testWidgets('설정의 쉬는 시간 슬라이더 값이 저장된다', (tester) async {
    await openPreview(tester);
    await tester.pump();
    await tapTooltip(tester, '말하기 설정');
    await tester.pump();
    expect(find.text('1.5초'), findsWidgets);
    final slider =
        tester.widget<Slider>(find.byKey(const ValueKey('gap-slider')));
    slider.onChanged!(7.5);
    await tester.pump();
    await tester.tap(find.text('닫기'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    expect(
        (await SharedPreferences.getInstance())
            .getDouble('parrokit.speaking.gap_seconds.v1.guest'),
        7.5);
    await tester.pumpWidget(const SizedBox.shrink());
  });
  testWidgets('인식 성공과 실패, 직접 완료가 모두 시도 기록으로 남는다', (tester) async {
    final recognizer = FakeRecognizer();
    await openPreview(tester, recognizer: recognizer);
    await tapTooltip(tester, '따라 말하기 모드 켜기');
    await finishPhrase(tester);

    // 1) 실패: 엉뚱한 말을 하고 인식이 끝난다.
    await tester.ensureVisible(find.byKey(microphone));
    await tester.tap(find.byKey(microphone));
    await tester.pump();
    recognizer.onResult!('good morning');
    await tester.pump(const Duration(milliseconds: 500));
    recognizer.onDone!(null);
    await tester.pump();

    // 2) 성공: 다시 눌러 제대로 말한다.
    await tester.tap(find.byKey(microphone));
    await tester.pump();
    recognizer.onResult!('hello there');
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));

    final log = await PracticeLogStore.load('guest');
    expect(log, hasLength(2));
    expect(log[0].success, isFalse);
    expect(log[0].heard, 'good morning');
    expect(log[0].durationMs, greaterThanOrEqualTo(0));
    expect(log[1].success, isTrue);
    expect(log[1].score, 1);
    expect(log[1].sentenceId, sentenceId('Hello there!'));
    await tester.pumpWidget(const SizedBox.shrink());
  });
  testWidgets('체크 버튼으로 직접 완료하면 직접 완료로 기록한다', (tester) async {
    await openPreview(tester);
    await tapTooltip(tester, '따라 말하기 모드 켜기');
    await finishPhrase(tester);
    await tester.ensureVisible(find.byKey(complete));
    await tester.tap(find.byKey(complete));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    final log = await PracticeLogStore.load('guest');
    expect(log, hasLength(1));
    expect(log.single.manual, isTrue);
    expect(log.single.success, isTrue);
    expect(log.single.score, isNull);
    await tester.pumpWidget(const SizedBox.shrink());
  });
  // 'Lv.3'이 무엇인지 궁금해 숫자를 눌러도 아무 일이 없었다(12-26). 그 뒤로는
  // 옆의 ? 단추와 배지가 같은 창을 열었고, 창은 단추마다 한 줄씩 풀이하는
  // '도움말'이었다. 이제 배지 하나가 레벨 창을 연다(군더더기 덜기, 12-27).
  testWidgets('레벨 배지를 누르면 레벨 창이 뜬다', (tester) async {
    final handle = tester.ensureSemantics();
    await openPreview(tester);
    await tester.pump();
    expect(find.byTooltip('도움말'), findsNothing);
    expect(tester.getSemantics(find.byKey(const ValueKey('home-level-badge'))),
        containsSemantics(isButton: true, hasTapAction: true));

    await tester.tap(find.byKey(const ValueKey('home-level-badge')));
    await tester.pump();
    expect(
        find.descendant(
            of: find.byType(AlertDialog), matching: find.text('레벨')),
        findsOneWidget);
    // 레벨 표(2026-12-02): 구간과 최고 레벨이 함께 뜬다.
    expect(find.byKey(const ValueKey('level-tier-table')), findsOneWidget);
    expect(find.textContaining('최고 레벨은 Lv.50'), findsOneWidget);
    // 크래커는 레벨 표 아래에 있다.
    expect(
        tester.getTopLeft(find.text('크래커')).dy,
        greaterThan(tester
            .getBottomLeft(find.byKey(const ValueKey('level-tier-table')))
            .dy));
    handle.dispose();
    await tester.pumpWidget(const SizedBox.shrink());
  });
  testWidgets('레벨 창은 지금 경험치를 적고, 단추 풀이는 하지 않는다', (tester) async {
    await openPreview(tester);
    await tester.pump();
    await tester.tap(find.byKey(const ValueKey('home-level-badge')));
    await tester.pump();
    // 전에는 '홈 맨 위 막대를 누르면 지금 얼마인지 보여요'라고 글로만 알렸다.
    expect(
        tester.widget<Text>(find.byKey(const ValueKey('level-guide-xp'))).data,
        anyOf(contains(' XP'), contains('불러오는 중')));
    expect(find.textContaining('맨 위 막대를 누르면'), findsNothing);
    for (final gone in ['왼쪽 버튼', '아래 줄', '재생 순서', '멈춤 · 재생']) {
      expect(find.text(gone), findsNothing, reason: gone);
    }
    await tester.pumpWidget(const SizedBox.shrink());
  });
  testWidgets('말하기 설정에서 듣기 횟수 기록을 끄면 저장된다', (tester) async {
    await openPreview(tester);
    await tester.pump();
    await tapTooltip(tester, '말하기 설정');
    await tester.pump();
    // 창 제목이 버튼 이름과 같다(예전 '설정').
    expect(
        find.descendant(
            of: find.byType(AlertDialog), matching: find.text('말하기 설정')),
        findsOneWidget);
    final toggle = find.byKey(const ValueKey('count-listen-switch'));
    expect(tester.widget<SwitchListTile>(toggle).value, isTrue);
    await tester.ensureVisible(toggle); // 맨 아래 칸이라 창을 내려야 보인다.
    await tester.pump();
    await tester.tap(toggle);
    await tester.pump();
    await tester.tap(find.text('닫기'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    expect(
        (await SharedPreferences.getInstance())
            .getBool('parrokit.speaking.count_listen.v1.guest'),
        isFalse);
    await tester.pumpWidget(const SizedBox.shrink());
  });
  // 앵무새 말이 빨라 못 알아듣는 사람(손님 눈 목록 46 '두3', 12-27).
  testWidgets('천천히 말하기를 켜면 저장되고 그 빠르기로 읽는다', (tester) async {
    final spoken = <double>[];
    var rate = 0.0;
    const channel = MethodChannel('flutter_tts');
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(channel, (call) async {
      if (call.method == 'isLanguageAvailable') return true;
      if (call.method == 'setSpeechRate') rate = call.arguments as double;
      if (call.method == 'speak') spoken.add(rate);
      return 1;
    });
    addTearDown(() => messenger.setMockMethodCallHandler(channel, null));
    await openPreview(tester);
    await tester.pump();
    // 상세 창에서 천천히 듣고 와 엔진에 다른 빠르기가 남아 있어도 보통으로 읽는다.
    rate = slowSpeechRate;
    await tapTooltip(tester, '듣기 모드 켜기');
    await tester.pump();
    expect(spoken.last, normalSpeechRate);

    await tapTooltip(tester, '말하기 설정');
    await tester.pump(const Duration(milliseconds: 400));
    final toggle = find.byKey(const ValueKey('slow-speech-switch'));
    expect(tester.widget<SwitchListTile>(toggle).value, isFalse);
    await tester.tap(toggle);
    await tester.pump();
    await tester.tap(find.text('닫기'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    expect(
        (await SharedPreferences.getInstance())
            .getBool('parrokit.speaking.slow.v1.guest'),
        isTrue);
    await tapTooltip(tester, '다음 문장');
    await tester.pump();
    await tester.pump();
    expect(spoken.last, slowSpeechRate);
    await tester.pumpWidget(const SizedBox.shrink());
  });
  // '저장'을 눌러야 했고, 창 밖을 눌러 닫으면 바꾼 것이 말없이 버려졌다
  // (군더더기 덜기, 12-27).
  testWidgets('말하기 설정은 바꾸는 즉시 적히고, 창 밖을 눌러 닫아도 남는다', (tester) async {
    await openPreview(tester);
    await tester.pump();
    await tapTooltip(tester, '말하기 설정');
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.text('저장'), findsNothing);
    expect(find.text('취소'), findsNothing);

    await tester.tap(find.byKey(const ValueKey('slow-speech-switch')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
    expect(
        (await SharedPreferences.getInstance())
            .getBool('parrokit.speaking.slow.v1.guest'),
        isTrue,
        reason: '닫기 전에 이미 적혀 있다');

    await tester.tapAt(const Offset(5, 5)); // 창 밖
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.byType(AlertDialog), findsNothing);

    await tapTooltip(tester, '말하기 설정');
    await tester.pump(const Duration(milliseconds: 400));
    expect(
        tester
            .widget<SwitchListTile>(
                find.byKey(const ValueKey('slow-speech-switch')))
            .value,
        isTrue);
    await tester.tap(find.text('닫기'));
    await tester.pump();
    await tester.pumpWidget(const SizedBox.shrink());
  });
  // 스위치마다 '어느 모드에서만 돼요'라고 적혀 처음 여는 사람이 읽을 것이
  // 많았다(손님 눈 목록 48 '느3', 12-27).
  testWidgets('말하기 설정은 모드별로 묶고, 어느 모드인지 되풀이해 적지 않는다', (tester) async {
    await openPreview(tester);
    await tester.pump();
    await tapTooltip(tester, '말하기 설정');
    await tester.pump(const Duration(milliseconds: 400));
    final dialog = find.byType(AlertDialog);
    double y(Finder f) =>
        tester.getTopLeft(find.descendant(of: dialog, matching: f)).dy;
    Finder row(String key) => find.byKey(ValueKey(key));

    final order = [
      y(row('slow-speech-switch')),
      y(find.text('듣기')),
      y(row('gap-slider')),
      y(row('read-meaning-switch')),
      y(find.text('따라 말하기')),
      y(row('auto-listen-switch')),
      y(row('count-listen-switch')),
    ];
    expect(order, [...order]..sort());
    expect(find.descendant(of: dialog, matching: find.textContaining('모드')),
        findsNothing);
    await tester.tap(find.text('닫기'));
    await tester.pump();
    await tester.pumpWidget(const SizedBox.shrink());
  });
  // 이 스위치는 홈 무대 자동 재생에만 걸린다. 문장 창에서 직접 들은 것은
  // 설정과 상관없이 센다. 그 범위를 설명이 말해야 한다(5차 567).
  testWidgets('듣기 횟수 기록 설명이 어디까지 걸리는지 말한다', (tester) async {
    await openPreview(tester);
    await tester.pump();
    await tapTooltip(tester, '말하기 설정');
    await tester.pump();

    expect(find.text(countListenHint), findsOneWidget);
    expect(countListenHint, contains('친밀도'));
    expect(countListenHint, contains('문장 창에서 직접'));

    await tester.tap(find.text('닫기'));
    await tester.pump();
    await tester.pumpWidget(const SizedBox.shrink());
  });
  testWidgets('재생 순서 버튼은 누를 때마다 순서대로, 하나 반복, 랜덤으로 바뀐다', (tester) async {
    await openPreview(tester);
    expect(find.byTooltip('재생 순서: 순서대로'), findsOneWidget);
    await tapTooltip(tester, '재생 순서: 순서대로');
    expect(find.byTooltip('재생 순서: 하나 반복'), findsOneWidget);
    await tapTooltip(tester, '재생 순서: 하나 반복');
    expect(find.byTooltip('재생 순서: 랜덤'), findsOneWidget);
    await tapTooltip(tester, '재생 순서: 랜덤');
    expect(find.byTooltip('재생 순서: 순서대로'), findsOneWidget);
    await tester.pumpWidget(const SizedBox.shrink());
  });
  // 랜덤으로 듣는 사람은 앱을 켤 때마다 다시 눌러야 했다(손님 눈 목록 8 '루',
  // 12-24 에뮬레이터).
  testWidgets('고른 재생 순서는 화면을 다시 열어도 남는다', (tester) async {
    await openPreview(tester);
    await tapTooltip(tester, '재생 순서: 순서대로');
    await tapTooltip(tester, '재생 순서: 하나 반복');
    expect(find.byTooltip('재생 순서: 랜덤'), findsOneWidget);
    await tester
        .runAsync(() => Future<void>.delayed(const Duration(milliseconds: 20)));
    await tester.pumpWidget(const SizedBox.shrink());

    await openPreview(tester);
    await tester
        .runAsync(() => Future<void>.delayed(const Duration(milliseconds: 20)));
    await tester.pump();
    expect(find.byTooltip('재생 순서: 랜덤'), findsOneWidget);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('하나 반복은 같은 문장을 계속 보여준다', (tester) async {
    await openPreview(tester);
    await tapTooltip(tester, '재생 순서: 순서대로');
    await finishPhrase(tester);
    await finishPhrase(tester);
    expect(currentPhrase('Hello there!'), findsOneWidget);
    await tester.pumpWidget(const SizedBox.shrink());
  });
  testWidgets('랜덤은 방금 본 문장을 바로 다시 고르지 않는다', (tester) async {
    await openPreview(tester);
    await tapTooltip(tester, '재생 순서: 순서대로');
    await tapTooltip(tester, '재생 순서: 하나 반복');
    await finishPhrase(tester);
    expect(currentPhrase('Hello there!'), findsNothing);
    await tester.pumpWidget(const SizedBox.shrink());
  });
  testWidgets('다음 문장과 이전 문장 버튼으로 바로 넘어간다', (tester) async {
    await openPreview(tester);
    await tester.pump();
    expect(currentPhrase('Hello there!'), findsOneWidget);
    await tapTooltip(tester, '다음 문장');
    await tester.pump();
    expect(currentPhrase('How was your day?'), findsOneWidget);
    await tapTooltip(tester, '이전 문장');
    await tester.pump();
    expect(currentPhrase('Hello there!'), findsOneWidget);
    await tester.pumpWidget(const SizedBox.shrink());
  });
  testWidgets('하나 반복 중에도 다음 문장 버튼은 다음 문장으로 간다', (tester) async {
    await openPreview(tester);
    await tapTooltip(tester, '재생 순서: 순서대로');
    await tapTooltip(tester, '다음 문장');
    await tester.pump();
    expect(currentPhrase('Hello there!'), findsNothing);
    await tester.pumpWidget(const SizedBox.shrink());
  });
  testWidgets('따라 말하기 중에는 그 문장의 친밀도 게이지가 보이고 완료하면 올라간다', (tester) async {
    await openPreview(tester);
    expect(find.byKey(const ValueKey('repeat-affinity')), findsNothing);
    await tapTooltip(tester, '따라 말하기 모드 켜기');
    await tester.pump();
    expect(find.byKey(const ValueKey('repeat-affinity')), findsOneWidget);
    expect(find.text('Lv.1 낯선'), findsOneWidget);
    expect(find.text('다음 단계까지 3점'), findsOneWidget);
    await tester.ensureVisible(find.byKey(complete));
    await tester.tap(find.byKey(complete));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    await tester.tap(find.byTooltip('이전 문장'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    // 점수 없이 체크로 넘기면 1점만 오른다(5차: 점수에 비례해 오른다).
    expect(find.text('다음 단계까지 2점'), findsOneWidget);
    await tester.pumpWidget(const SizedBox.shrink());
  });
  // 오늘 몫(6점)을 다 쓰면 아무리 말해도 점수가 안 오른다. 전에는 '다음 단계까지
  // N점'이 그대로라 고장 난 것처럼 보였다(손님 눈 목록 32 '스2', 12-26).
  testWidgets('한 문장만 되풀이해 오늘 몫을 다 쓰면 내일 다시 쌓인다고 한다', (tester) async {
    await openPreview(tester);
    await tapTooltip(tester, '재생 순서: 순서대로');
    while (find.byTooltip('재생 순서: 하나 반복').evaluate().isEmpty) {
      await tapTooltip(
          tester,
          tester
              .widgetList<Tooltip>(find.byType(Tooltip))
              .map((t) => t.message ?? '')
              .firstWhere((m) => m.startsWith('재생 순서')));
    }
    await tapTooltip(tester, '따라 말하기 모드 켜기');
    await tester.pump();
    for (var i = 0; i < sentenceDailyPointCap; i++) {
      expect(find.text(sentenceTomorrowHint), findsNothing);
      await tester.ensureVisible(find.byKey(complete));
      await tester.tap(find.byKey(complete));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
      expect(currentPhrase('Hello there!'), findsOneWidget);
    }
    expect(find.text(sentenceTomorrowHint), findsOneWidget);
    expect(find.textContaining('다음 단계까지'), findsNothing);
    await tester.pumpWidget(const SizedBox.shrink());
  });
  testWidgets('말풍선을 누르면 문장 정보 시트가 열린다', (tester) async {
    await openPreview(tester);
    await tester.pump();
    final box = find.byKey(const ValueKey('phrase-bubble'));
    final top = tester.getTopLeft(box);
    final size = tester.getSize(box);
    await tester.tapAt(Offset(top.dx + size.width / 2, top.dy + 30));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('sentence-affinity')), findsOneWidget);
    await tester.pumpWidget(const SizedBox.shrink());
  });
  // 화면 읽기는 말풍선이 아니라 무대 한가운데를 눌러 아무 일도 없었다(고3, 12-27).
  testWidgets('화면 읽기로 무대를 눌러도 문장 정보 시트가 열린다', (tester) async {
    final handle = tester.ensureSemantics();
    await openPreview(tester);
    await tester.pump();
    // 이름 없이 눌리는 칸이 무대에 겹쳐 있으면 안 된다.
    expect(
        find.semantics
            .byAction(SemanticsAction.tap)
            .evaluate()
            .where((n) => n.label.isEmpty && n.tooltip.isEmpty),
        isEmpty);
    tester.semantics.tap(find.semantics.byLabel(RegExp('^앵무새가 이야기해요')));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('sentence-affinity')), findsOneWidget);
    await tester.pumpWidget(const SizedBox.shrink());
    handle.dispose();
  });
  // 전에는 창이 둘이었다. 왼쪽 '문장 설정'은 켜고 끄기, 아래 '목록'은 건너뛰기
  // (군더더기 덜기, 12-28). 이제 '목록' 하나가 같은 창을 연다.
  testWidgets('문장 목록에서 ▶를 누른 문장으로 바로 이동한다', (tester) async {
    await openPreview(tester);
    await tester.pump();
    expect(find.byTooltip('문장 설정'), findsNothing);
    await tapTooltip(tester, '문장 목록');
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.byType(PhraseSettingsDialog), findsOneWidget);
    // 지금 말하는 문장에는 ▶ 대신 소리 그림이 있다.
    final now = find.byKey(const ValueKey('routine-current'));
    expect(now, findsOneWidget);
    expect(
        (tester.getCenter(now).dy -
                tester
                    .getCenter(
                        find.widgetWithText(CheckboxListTile, 'Hello there!'))
                    .dy)
            .abs(),
        lessThan(4),
        reason: '지금 말하는 문장의 줄에 붙는다');

    final go =
        find.byKey(ValueKey('routine-go-${sentenceId('How was your day?')}'));
    await tester.ensureVisible(go);
    await tester.tap(go);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    await tester.runAsync(() => Future<void>.delayed(Duration.zero));
    await tester.pump();
    expect(find.byType(PhraseSettingsDialog), findsNothing);
    expect(currentPhrase('How was your day?'), findsOneWidget);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('무대는 글자 달린 조작 줄을 쓰고 준비 중 버튼은 없다', (tester) async {
    await openPreview(tester);
    await tester.pump();
    // 아이콘 아래 글자가 보인다.
    for (final label in ['따라 말하기', '듣기', '이전', '멈춤', '다음', '목록']) {
      expect(find.text(label), findsOneWidget, reason: label);
    }
    // 눌러도 아무 일 없던 준비 중 버튼은 없다.
    for (final label in ['캐릭터 정보', '꾸미기', '도전 과제', '쇼츠 학습', '공유 영상', '학습 기록']) {
      expect(find.byTooltip(label), findsNothing, reason: label);
    }
    // 멈춤을 누르면 재생으로 바뀐다.
    await tester.tap(find.text('멈춤'));
    await tester.pump();
    expect(find.text('재생'), findsOneWidget);
    // 말하기 설정은 왼쪽 줄로 옮겼다.
    expect(find.byTooltip('말하기 설정'), findsOneWidget);
  });

  testWidgets('문장이 하나도 없으면 안내를 보여 주고 눌러서 고를 수 있다', (tester) async {
    // 기본으로 주던 예시 문장을 없앴으므로(5차) 처음 켠 사람이 보는 화면이다.
    SharedPreferences.setMockInitialValues({});
    for (final sentence in await MySentenceStore.load('guest')) {
      await MySentenceStore.remove('guest', sentence.id);
    }
    await openPreview(tester);
    expect(currentPhrase('여기를 눌러 따라 말할 문장을 골라 보세요.'), findsOneWidget);

    final bubble = tester.getRect(find.byKey(const ValueKey('phrase-bubble')));
    await tester.tapAt(Offset(bubble.center.dx, bubble.top + 40));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    // 전에는 빈 적기 화면이 열려, 이제 배우기 시작한 말을 스스로 써야 했다.
    expect(find.byKey(const ValueKey('sentence-language')), findsNothing);
    expect(find.byKey(const ValueKey('starter-title')), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('starter-save')));
    await finishPhrase(tester);
    expect(find.byKey(const ValueKey('starter-title')), findsNothing);
    expect((await MySentenceStore.load('guest')).length, 3);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  // 처음 온 사람에게 단추 일곱 개가 다 켜져 보였는데 '이전'·'다음'·'순서대로'는
  // 눌러도 아무 일이 없었다(12-29). 하나뿐이어도 앞뒤와 순서는 없다.
  testWidgets('문장이 없으면 조작 줄이 없고, 하나면 앞뒤와 순서가 없다', (tester) async {
    final row = find.byKey(const ValueKey('phrase-list-button'));
    final step = find.byKey(const ValueKey('next-phrase'));
    final back = find.byKey(const ValueKey('previous-phrase'));
    final order = find.byKey(const ValueKey('play-order'));
    Future<void> reopen() async {
      await tester.pumpWidget(const SizedBox.shrink());
      await openPreview(tester);
    }

    SharedPreferences.setMockInitialValues({});
    await openPreview(tester);
    expect(row, findsNothing);
    expect(find.byTooltip('따라 말하기 모드 켜기'), findsNothing);
    expect(find.byTooltip('말하기 일시 정지'), findsNothing);
    // 왼쪽의 두 단추는 그대로다.
    expect(find.byKey(const ValueKey('add-phrase')), findsOneWidget);

    await MySentenceStore.add('guest',
        language: '영어', text: 'Hi.', translation: '안녕.');
    await reopen();
    expect(row, findsOneWidget);
    expect(find.byTooltip('말하기 일시 정지'), findsOneWidget);
    for (final gone in [step, back, order]) {
      expect(gone, findsNothing);
    }

    await MySentenceStore.add('guest',
        language: '영어', text: 'Bye.', translation: '잘 가.');
    await reopen();
    for (final shown in [row, step, back, order]) {
      expect(shown, findsOneWidget);
    }
    await tester.pumpWidget(const SizedBox.shrink());
  });

  // 화면 읽기(손님 눈 목록 3 '머', 12-24). 아래 재생 단추들은 '단추'라고만
  // 읽히고 누르기가 없었고(안드로이드), 이름이 두 번씩 읽혔다(아이폰 '이전 문장
  // 이전 문장'). 왼쪽 단추 아래의 작은 글은 화면 맨 위 마디에 섞여 읽혔다.
  testWidgets('재생 단추는 이름이 한 번만 읽히고 화면 읽기로 눌린다', (tester) async {
    await openPreview(tester);

    final pause = find.semantics.byLabel('말하기 일시 정지');
    expect(pause.evaluate().single.getSemanticsData().tooltip, isEmpty,
        reason: '같은 말을 풍선 도움말로 또 읽히지 않는다');
    tester.semantics.tap(pause);
    await tester.pump();
    expect(find.semantics.byLabel('말하기 재개'), findsOne);

    // 왼쪽 단추의 이름은 단추에만 있다.
    expect(find.semantics.byLabel(RegExp('문장 추가')), findsOne);
    expect(find.semantics.byLabel(RegExp('말하기 설정')), findsOne);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  // 내 문장을 읽어 오기 전에는 '추가해 보세요'라고 하지 않는다. 문장이 300개인
  // 사람도 앱을 켤 때마다 1초쯤 그 말풍선을 봤다(손님 눈 목록 3 '더', 12-24).
  testWidgets('문장을 읽어 오기 전에는 추가하라고 하지 않는다', (tester) async {
    SharedPreferences.setMockInitialValues({});
    const hint = '여기를 눌러 따라 말할 문장을 골라 보세요.';
    await tester.pumpWidget(MaterialApp(
        home: MediaQuery(
      data: const MediaQueryData(disableAnimations: true),
      child: Scaffold(
          body: SingleChildScrollView(
              child: StagePreviewScreen(
                  embedded: true, recognizer: FakeRecognizer()))),
    )));
    expect(currentPhrase(hint), findsNothing);

    await tester.pump();
    await tester.pump();
    expect(currentPhrase(hint), findsOneWidget);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  // 안드로이드 점검 155: 문장은 있는데 '홈 말하기 루틴'을 다 꺼 두면 전에는
  // '추가해 보세요'라서, 누르면 있는 문장을 또 넣게 됐다. 켜라고 하고 문장
  // 설정을 연다.
  testWidgets('문장을 다 꺼 두면 켜라고 안내하고 눌러서 문장 설정을 연다', (tester) async {
    for (final sentence in await MySentenceStore.load('guest')) {
      await SentenceActivityStore.setRoutineEnabled(
          'guest', sentence.id, false);
    }
    await openPreview(tester);
    await tester.pump();
    expect(currentPhrase('여기를 눌러 앵무새가 말할 문장을 켜 보세요.'), findsOneWidget);
    expect(currentPhrase('여기를 눌러 따라 말할 문장을 골라 보세요.'), findsNothing);

    final bubble = tester.getRect(find.byKey(const ValueKey('phrase-bubble')));
    await tester.tapAt(Offset(bubble.center.dx, bubble.top + 40));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    // 문장 추가 화면이 아니라 문장 설정이 열린다.
    expect(find.byKey(const ValueKey('sentence-language')), findsNothing);
    expect(find.textContaining('앵무새가 말할 문장 0 / '), findsOneWidget);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  // 안드로이드 점검 162: 말할 문장이 없으면 말풍선이 안내 글인데, 따라 말하기
  // 모드에서 그 글에 연습 칸이 떠 '완료'하면 오늘 첫 연습 경험치와 오늘 목표가
  // 올랐다. 안내 글에는 연습 칸을 띄우지 않는다.
  testWidgets('말할 문장이 없으면 따라 말하기 모드에서도 안내 글로 연습하지 않는다', (tester) async {
    for (final sentence in await MySentenceStore.load('guest')) {
      await SentenceActivityStore.setRoutineEnabled(
          'guest', sentence.id, false);
    }
    var completed = 0;
    await openPreview(tester, onPracticeCompleted: () async => completed++);
    await tester.pump();
    expect(currentPhrase('여기를 눌러 앵무새가 말할 문장을 켜 보세요.'), findsOneWidget);

    // 켜는 창이 열린다. 하나도 안 켜고 닫으면 그대로다('츠3').
    await tapTooltip(tester, '따라 말하기 모드 켜기');
    await tester.pumpAndSettle();
    expect(find.textContaining('앵무새가 말할 문장 0 / '), findsOneWidget);
    await tester.binding.handlePopRoute();
    await finishPhrase(tester);
    expect(find.byType(SpeechPracticeView), findsNothing);
    expect(find.byKey(complete), findsNothing);
    expect(completed, 0);
    await tester.pumpWidget(const SizedBox.shrink());
  });
  group('마이크 자동으로 켜기', () {
    setUp(() async {
      // 기본값(켬)으로 돌려놓는다.
      SharedPreferences.setMockInitialValues({});
      await addTestSentences();
    });

    Future<FakeRecognizer> openWaiting(WidgetTester tester) async {
      final recognizer = FakeRecognizer();
      await openPreview(tester, recognizer: recognizer);
      await tapTooltip(tester, '따라 말하기 모드 켜기');
      await finishPhrase(tester);
      // 내 차례가 된 뒤 스스로 켜지기까지 기다린다.
      await tester.pump(const Duration(milliseconds: 600));
      return recognizer;
    }

    testWidgets('내 차례가 되면 마이크를 누르지 않아도 듣는다', (tester) async {
      final recognizer = await openWaiting(tester);

      expect(recognizer.listening, isTrue);
      await tester.pumpWidget(const SizedBox.shrink());
    });

    testWidgets('잘 따라 하면 누르지 않아도 다음 문장으로 넘어간다', (tester) async {
      var completed = 0;
      final recognizer = FakeRecognizer();
      await openPreview(tester,
          recognizer: recognizer, onPracticeCompleted: () async => completed++);
      await tapTooltip(tester, '따라 말하기 모드 켜기');
      await finishPhrase(tester);
      await tester.pump(const Duration(milliseconds: 600));
      expect(recognizer.starts, 1);

      // 지금 따라 말할 문장을 그대로 말했다고 친다.
      final view =
          tester.widget<SpeechPracticeView>(find.byType(SpeechPracticeView));
      recognizer.onResult!(view.phrase);
      await tester.pump();
      // 다 맞췄으므로 바로 끝내고, 잠깐 보여 준 뒤에 넘어간다.
      expect(find.text('잘했어요! 다음 문장으로 넘어가요.'), findsOneWidget);
      expect(completed, 0);

      for (var i = 0; i < 20; i++) {
        await tester.pump(const Duration(milliseconds: 100));
      }
      expect(completed, 1, reason: '체크를 누르지 않아도 넘어간다');
      await tester.pumpWidget(const SizedBox.shrink());
    });

    testWidgets('못 맞춘 채 끝나면 혼자 다시 듣는다', (tester) async {
      final recognizer = await openWaiting(tester);

      expect(recognizer.starts, 1);
      recognizer.onResult!('good morning');
      recognizer.onDone!(null);
      await tester.pump();
      expect(find.text('다시 한번 말해볼까요?'), findsOneWidget);

      await tester.pump(const Duration(milliseconds: 1000));
      expect(recognizer.starts, 2, reason: '혼자 다시 들어야 한다');
      await tester.pumpWidget(const SizedBox.shrink());
    });

    testWidgets('정해진 횟수를 넘기면 그만 듣고 기다린다', (tester) async {
      final recognizer = await openWaiting(tester);

      for (var i = 0; i < 4; i++) {
        recognizer.onDone!(null);
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 1000));
      }

      expect(recognizer.starts, 3, reason: '처음 한 번과 다시 듣기 두 번까지만');
      expect(find.text('다시 하기를 누르면 또 들을게요. 체크를 누르면 다음 문장으로 넘어가요.'),
          findsOneWidget);
      await tester.pumpWidget(const SizedBox.shrink());
    });

    testWidgets('자동일 때는 마이크 버튼 대신 다시 하기 버튼이 있다', (tester) async {
      await openWaiting(tester);

      expect(find.byKey(microphone), findsNothing);
      expect(find.byKey(restart), findsOneWidget);
      await tester.pumpWidget(const SizedBox.shrink());
    });

    testWidgets('다시 하기를 누르면 들은 것을 버리고 처음부터 다시 듣는다', (tester) async {
      final recognizer = await openWaiting(tester);
      recognizer.onResult!('good');
      await tester.pump();
      expect(find.byKey(const ValueKey('speech-heard')), findsOneWidget);

      await tester.ensureVisible(find.byKey(restart));
      await tester.tap(find.byKey(restart));
      await tester.pump();
      await tester.pump();

      expect(find.byKey(const ValueKey('speech-heard')), findsNothing);
      expect(find.byKey(const ValueKey('speech-score')), findsNothing);
      expect(recognizer.starts, 2);
      await tester.pumpWidget(const SizedBox.shrink());
    });

    testWidgets('그만 듣고 기다리는 중에도 다시 하기로 또 들을 수 있다', (tester) async {
      final recognizer = await openWaiting(tester);
      for (var i = 0; i < 4; i++) {
        recognizer.onDone!(null);
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 1000));
      }
      expect(recognizer.starts, 3);

      await tester.ensureVisible(find.byKey(restart));
      await tester.tap(find.byKey(restart));
      await tester.pump();
      await tester.pump();
      expect(recognizer.starts, 4, reason: '기다리는 중에도 다시 들을 수 있다');
      await tester.pumpWidget(const SizedBox.shrink());
    });

    testWidgets('말하기 설정에서 끄면 저장되고 스스로 듣지 않는다', (tester) async {
      final recognizer = FakeRecognizer();
      await openPreview(tester, recognizer: recognizer);
      await tapTooltip(tester, '말하기 설정');
      await tester.pump(const Duration(milliseconds: 400));

      await tester.tap(find.byKey(const ValueKey('auto-listen-switch')));
      await tester.pump();
      await tester.tap(find.text('닫기'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));

      expect(
          (await SharedPreferences.getInstance())
              .getBool('parrokit.speaking.auto_listen.v1.guest'),
          isFalse);

      await tapTooltip(tester, '따라 말하기 모드 켜기');
      await finishPhrase(tester);
      await tester.pump(const Duration(milliseconds: 600));
      expect(recognizer.listening, isFalse);
      expect(find.byKey(microphone), findsOneWidget, reason: '끄면 마이크로 돌아간다');
      await tester.pumpWidget(const SizedBox.shrink());
    });
  });

  test('문장 설정 창은 무엇의 수인지 적는다', () {
    // 숫자만 '50 / 50'이라 무엇을 세는지 알 수 없었다(5차 UX 점검).
    expect(routineCountLabel(on: 3, total: 5), '앵무새가 말할 문장 3 / 5');
    expect(routineCountLabel(on: 5, total: 5), '앵무새가 말할 문장 5개');
    expect(routineCountLabel(on: 0, total: 0), '앵무새가 말할 문장 0개');
  });
}
