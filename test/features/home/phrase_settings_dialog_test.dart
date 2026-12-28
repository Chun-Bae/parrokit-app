// 홈 '문장 설정' 창에서 앵무새가 말할 문장 고르기(손님 눈 목록 42 '어3', 12-27).
//
// 전에는 체크뿐이라 358개 가운데 셋만 말하게 하려면 355번 눌러야 했고, 마지막
// 하나는 눌러도 아무 일이 없었다.
//
// 실행: flutter test test/features/home/phrase_settings_dialog_test.dart
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:parrokit/core/content/default_conversation_sentences.dart';
import 'package:parrokit/core/content/practice_log.dart';
import 'package:parrokit/core/content/sentence_activity_store.dart';
import 'package:parrokit/features/home/dashboard/presentation/widgets/phrase_settings_dialog.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  const only = ValueKey('routine-only-on');
  const allOn = ValueKey('routine-all-on');
  const allOff = ValueKey('routine-all-off');
  const undo = ValueKey('routine-undo');
  const search = ValueKey('routine-search');
  const justThese = ValueKey('routine-just-these');

  setUp(() => SharedPreferences.setMockInitialValues({}));

  Future<void> open(
    WidgetTester tester, {
    int count = 40,
    Map<String, bool> enabled = const {},
    Size size = const Size(360, 640),
    double keyboard = 0,
    double textScale = 1,
    String Function(int i)? topicOf,
    Set<String> liked = const {},
  }) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    tester.view.viewInsets = FakeViewPadding(bottom: keyboard);
    addTearDown(tester.view.reset);
    await tester.pumpWidget(MaterialApp(
      home: MediaQuery.withClampedTextScaling(
        minScaleFactor: textScale,
        maxScaleFactor: textScale,
        child: PhraseSettingsDialog(
          accountId: 'a',
          initialLanguage: '영어',
          mySentences: [
            for (var i = 1; i <= count; i++)
              DefaultConversationSentence(
                id: 's$i',
                text: i % 10 == 0 ? 'Coffee number $i' : 'Sentence number $i',
                translation: '뜻 $i',
                pronunciation: '',
                language: '영어',
                topic: topicOf?.call(i) ?? '일상',
              ),
          ],
          initialEnabled: enabled,
          liked: liked,
        ),
      ),
    ));
    await tester.pumpAndSettle();
  }

  Future<void> tap(WidgetTester tester, Key key) async {
    await tester.tap(find.byKey(key));
    await tester.pumpAndSettle();
  }

  String count(WidgetTester tester) =>
      tester.widget<Text>(find.byKey(const ValueKey('routine-count'))).data!;

  Future<Set<String>> savedOff() async => {
        for (final entry in (await SentenceActivityStore.loadAll('a')).entries)
          if (!entry.value.routineEnabled) entry.key,
      };

  bool canTap(WidgetTester tester, Key key) =>
      tester.widget<ButtonStyleButton>(find.byKey(key)).enabled;

  testWidgets('모두 끄고 몇 개만 켜면 그것만 남는다', (tester) async {
    await open(tester);
    expect(count(tester), '앵무새가 말할 문장 40개');
    // 지금 할 수 없는 것은 흐리게 두지 않고 안 보인다(12-29).
    expect(find.byKey(allOn), findsNothing);
    expect(find.byKey(only), findsNothing);

    var redraws = 0;
    void onRevision() => redraws++;
    SentenceActivityStore.revision.addListener(onRevision);
    addTearDown(
        () => SentenceActivityStore.revision.removeListener(onRevision));
    await tap(tester, allOff);
    expect(count(tester), '앵무새가 말할 문장 0 / 40');
    expect(await savedOff(), hasLength(40));
    expect(redraws, 1, reason: '무대는 한 번만 다시 읽는다');
    expect(find.byKey(allOff), findsNothing);
    expect(find.byKey(undo), findsNothing, reason: "'모두 켜기'가 곧 되돌리기다");

    await tester.tap(find.text('Sentence number 2'));
    await tester.pumpAndSettle();
    expect(count(tester), '앵무새가 말할 문장 1 / 40');
    expect((await savedOff()).contains('s2'), isFalse);
    // 마지막 하나도 끌 수 있다.
    await tester.tap(find.text('Sentence number 2'));
    await tester.pumpAndSettle();
    expect(count(tester), '앵무새가 말할 문장 0 / 40');
  });

  testWidgets('한꺼번에 끈 것은 되돌릴 수 있고, 하나를 바꾸면 되돌리기가 사라진다', (tester) async {
    await open(tester, enabled: {'s1': false, 's3': false});
    await tap(tester, allOff);
    await tap(tester, undo);
    expect(count(tester), '앵무새가 말할 문장 38 / 40', reason: '골라 둔 대로 돌아온다');
    expect(await savedOff(), isNot(contains('s2')));
    expect(find.byKey(undo), findsNothing);

    await tap(tester, allOn);
    expect(find.byKey(undo), findsOneWidget);
    await tester.tap(find.text('Sentence number 1'));
    await tester.pumpAndSettle();
    expect(find.byKey(undo), findsNothing);
  });

  testWidgets('찾은 것만 켜고 끈다', (tester) async {
    await open(tester);
    await tap(tester, allOff);
    await tester.enterText(find.byKey(search), 'coffee');
    await tester.pumpAndSettle();
    expect(find.text('4개 켜기'), findsOneWidget);
    expect(find.textContaining('Sentence'), findsNothing);
    await tap(tester, allOn);
    expect(count(tester), '앵무새가 말할 문장 4 / 40');

    // 뜻으로도 찾는다. 없으면 없다고 한다.
    await tester.enterText(find.byKey(search), '뜻 7');
    await tester.pumpAndSettle();
    expect(find.text('Sentence number 7'), findsOneWidget);
    await tester.enterText(find.byKey(search), 'zzz');
    await tester.pumpAndSettle();
    expect(find.text('검색 결과가 없어요.'), findsOneWidget);
    expect(find.byKey(allOff), findsNothing);
  });

  // 여행 전날 여행 문장만 연습하려는 사람(손님 눈 목록 44 '노3', 12-27). 전에는
  // 모두 끈 뒤 60개를 하나씩 켜야 했다.
  group('주제', () {
    // 1~5는 여행, 6~10은 회사, 나머지는 안 붙임.
    String topicOf(int i) => i <= 5
        ? '여행'
        : i <= 10
            ? '회사'
            : '내 문장';
    Key topic(String name) => ValueKey('routine-topic-$name');

    testWidgets('여행을 누르고 여행만 켜면 나머지는 꺼지고, 되돌리면 골라 둔 대로다', (tester) async {
      const picked = {'s2': false, 's20': false};
      await SentenceActivityStore.setRoutinesEnabled('a', picked);
      await open(tester,
          size: const Size(360, 900), enabled: picked, topicOf: topicOf);
      expect(find.byKey(topic('카페')), findsNothing, reason: '없는 주제는 안 보인다');
      expect(find.byKey(justThese), findsNothing);
      await tap(tester, topic('여행'));
      expect(find.byType(CheckboxListTile), findsNWidgets(5));
      expect(find.text('여행만 켜기'), findsOneWidget);
      expect(find.text('5개 끄기').hitTestable(), findsOneWidget,
          reason: '좁은 폰에서도 단추 셋이 한 줄에 다 보인다');

      var redraws = 0;
      void onRevision() => redraws++;
      SentenceActivityStore.revision.addListener(onRevision);
      addTearDown(
          () => SentenceActivityStore.revision.removeListener(onRevision));
      await tap(tester, justThese);
      expect(count(tester), '앵무새가 말할 문장 5 / 40');
      expect(await savedOff(), {for (var i = 6; i <= 40; i++) 's$i'});
      expect(redraws, 1, reason: '켜고 끄는 것을 한 번에 적는다');
      expect(canTap(tester, justThese), isFalse);

      await tap(tester, undo);
      expect(await savedOff(), {'s2', 's20'});
    });

    testWidgets('주제 안에서 찾고, 찾은 것만 켤 수 있다', (tester) async {
      await open(tester, topicOf: topicOf);
      await tap(tester, topic('회사'));
      await tester.enterText(find.byKey(search), 'number 1');
      await tester.pumpAndSettle();
      expect(find.text('Coffee number 10'), findsOneWidget);
      expect(find.text('Sentence number 11'), findsNothing);
      await tap(tester, justThese);
      expect(count(tester), '앵무새가 말할 문장 1 / 40');
    });

    // 전에는 '켠 문장만'과 주제를 겹쳐 고를 수 있어 빈 목록이 나왔다(12-29).
    testWidgets("'켠 문장'과 주제는 하나만 골라진다", (tester) async {
      await open(tester,
          enabled: {for (var i = 1; i <= 5; i++) 's$i': false},
          topicOf: topicOf);
      await tap(tester, only);
      expect(find.text('Sentence number 1'), findsNothing);
      await tap(tester, topic('여행'));
      expect(find.text('Sentence number 1'), findsOneWidget);
      expect(find.text('Sentence number 6'), findsNothing);
      expect(tester.widget<ChoiceChip>(find.byKey(only)).selected, isFalse);
      await tap(tester, topic('전체'));
      expect(find.text('Sentence number 1'), findsOneWidget);
    });

    testWidgets('주제가 다 같거나 문장이 적으면 주제 줄이 없다', (tester) async {
      await open(tester);
      expect(find.byKey(topic('전체')), findsNothing);
      await open(tester, count: 6, topicOf: topicOf);
      expect(find.byKey(topic('전체')), findsNothing);
    });

    for (final (name, size, scale) in [
      ('작은 폰·큰 글자', const Size(320, 568), 1.3),
      ('눕힌 폰', const Size(800, 360), 1.0),
    ]) {
      testWidgets('$name: 여행만 켤 수 있다', (tester) async {
        await open(tester, size: size, textScale: scale, topicOf: topicOf);
        await tester.tap(find.byKey(topic('여행')).hitTestable());
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(justThese).hitTestable());
        await tester.pumpAndSettle();
        expect(await savedOff(), hasLength(35));
      });
    }
  });

  testWidgets("'켠 문장'에서 끈 문장은 바로 되켤 수 있게 남는다", (tester) async {
    await open(tester, enabled: {
      for (var i = 1; i <= 40; i++) 's$i': i == 12 || i == 33,
    });
    await tap(tester, only);
    expect(find.byType(CheckboxListTile), findsNWidgets(2));
    await tester.tap(find.text('Sentence number 33'));
    await tester.pumpAndSettle();
    expect(find.text('Sentence number 33'), findsOneWidget);
    expect(count(tester), '앵무새가 말할 문장 1 / 40');
    // 칩을 다시 누르면 지금 켜진 것만 다시 거른다.
    await tap(tester, only);
    expect(find.byType(CheckboxListTile), findsOneWidget);
  });

  // 전에는 문장 위에 제목·검색·이름과 수·칩·단추 다섯 줄이 있었다(12-29).
  testWidgets('수와 모두 끄기가 한 줄에 있고, 고를 칩이 없으면 바로 아래가 문장이다', (tester) async {
    await open(tester, size: const Size(440, 956));
    final label = tester.getRect(find.byKey(const ValueKey('routine-count')));
    final button = tester.getRect(find.byKey(allOff));
    expect(button.left, greaterThan(label.right));
    expect(button.center.dy, closeTo(label.center.dy, 2));
    expect(tester.getRect(find.byType(CheckboxListTile).first).top,
        lessThan(button.bottom + 24));
  });

  testWidgets('칩을 눌러도 칩 줄이 제자리에 있다', (tester) async {
    await open(tester, size: const Size(440, 956), liked: {'s2'});
    final chip = find.byKey(const ValueKey('routine-topic-좋아요'));
    final before = tester.getRect(chip);
    await tester.tap(chip);
    await tester.pumpAndSettle();
    expect(find.text('좋아요만 켜기'), findsOneWidget);
    expect(tester.getRect(chip).top, before.top);
  });

  // 찾은 것을 켠 뒤 검색을 지우면 '되돌리기·모두 켜기·모두 끄기'가 다 나온다.
  testWidgets('작은 폰·큰 글자에서 단추 셋이 넘치지 않는다', (tester) async {
    await open(tester,
        size: const Size(320, 568),
        textScale: 1.5,
        enabled: {for (var i = 1; i <= 40; i++) 's$i': i < 5});
    await tester.enterText(find.byKey(search), 'coffee');
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(allOn).hitTestable());
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(search), '');
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    for (final key in [undo, allOn, allOff]) {
      expect(find.byKey(key).hitTestable(), findsOneWidget);
    }
  });

  // 켜고 끄는 '문장 설정'과 건너뛰는 '목록'이 한 창이 됐다(군더더기 덜기, 12-28).
  testWidgets('켠 문장에만 ▶가 있고, 끄면 사라진다', (tester) async {
    await open(tester, count: 4, enabled: const {'s2': false});
    expect(find.text('문장 목록'), findsOneWidget);
    expect(find.byKey(const ValueKey('routine-go-s1')), findsOneWidget);
    expect(find.byKey(const ValueKey('routine-go-s2')), findsNothing);
    expect(find.byTooltip('이 문장으로 가기'), findsNWidgets(3));
    // 화면 읽기에서 ▶는 체크 줄과 따로 눌린다. 줄 안에 넣었더니 체크와 한
    // 덩이로 읽혀 ▶를 누를 길이 없었다(에뮬레이터에서 봄).
    final handle = tester.ensureSemantics();
    final go = tester.getSemantics(find.byKey(const ValueKey('routine-go-s1')));
    expect(go, containsSemantics(isButton: true, hasTapAction: true));
    expect(go.label, isNot(contains('Sentence number 1')),
        reason: '체크 줄과 한 덩이가 아니다');
    handle.dispose();

    // 줄을 누르면 전처럼 켜고 끈다. 창은 닫히지 않는다.
    await tester.tap(find.text('Sentence number 1'));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('routine-go-s1')), findsNothing);
    expect(find.byType(PhraseSettingsDialog), findsOneWidget);
    expect(await savedOff(), contains('s1'));
  });

  testWidgets('문장이 적으면 찾기와 한꺼번에 단추를 안 보인다', (tester) async {
    await open(tester, count: 3);
    expect(find.byType(CheckboxListTile), findsNWidgets(3));
    for (final key in [only, allOn, allOff, search]) {
      expect(find.byKey(key), findsNothing);
    }
    await open(tester, count: 0);
    expect(find.text('아직 모은 문장이 없어요.'), findsOneWidget);
  });

  // 넘치면 테스트가 스스로 떨어진다.
  for (final (name, size, keyboard, scale) in [
    ('작은 폰·큰 글자', const Size(320, 568), 0.0, 1.3),
    ('작은 폰·자판', const Size(360, 640), 280.0, 1.0),
    ('작은 폰·자판·큰 글자', const Size(360, 640), 280.0, 1.3),
    ('눕힌 폰', const Size(800, 360), 0.0, 1.0),
    ('눕힌 폰·자판', const Size(800, 360), 180.0, 1.0),
  ]) {
    testWidgets('$name: 자리가 넘치지 않고 문장을 누를 수 있다', (tester) async {
      await open(tester, size: size, keyboard: keyboard, textScale: scale);
      await tester.enterText(find.byKey(search), 'number 20');
      await tester.pumpAndSettle();
      await tester.tap(find.text('Coffee number 20').hitTestable());
      await tester.pumpAndSettle();
      expect(await savedOff(), {'s20'});
    });
  }

  testWidgets('하트를 누른 문장만 켤 수 있다(소3, 12-27)', (tester) async {
    await open(tester, count: 12, liked: {'s2', 's7'});
    // 주제가 하나뿐이면 주제 칩은 없지만 좋아요는 고를 수 있다.
    expect(find.byKey(const ValueKey('routine-topic-일상')), findsNothing);
    await tap(tester, const ValueKey('routine-topic-좋아요'));
    expect(find.text('Sentence number 2'), findsOneWidget);
    expect(find.text('Sentence number 3'), findsNothing);
    expect(find.text('좋아요만 켜기'), findsOneWidget);
    await tap(tester, justThese);
    expect((await savedOff()).length, 10);
    expect((await savedOff()).intersection({'s2', 's7'}), isEmpty);
  });

  testWidgets('점수가 80점 아래인 문장만 켤 수 있다(추3, 12-27)', (tester) async {
    for (final (id, score) in [('s2', 0.5), ('s7', 0.95), ('s9', 0.79)]) {
      await PracticeLogStore.add(
          'a',
          PracticeAttempt(
            at: DateTime.now(),
            sentenceId: id,
            score: score,
            heard: 'x',
            success: score >= 0.8,
            durationMs: 1000,
          ));
    }
    await open(tester, count: 12);
    await tap(tester, const ValueKey('routine-topic-80점 아래'));
    expect(find.text('Sentence number 2'), findsOneWidget);
    expect(find.text('Sentence number 7'), findsNothing);
    expect(find.text('80점 아래만 켜기'), findsOneWidget);
    await tap(tester, justThese);
    expect((await savedOff()).length, 10);
    expect((await savedOff()).intersection({'s2', 's9'}), isEmpty);
  });

  testWidgets('하트를 누른 문장이 이 언어에 없으면 칩을 두지 않는다', (tester) async {
    await open(tester, count: 12, liked: {'other'});
    expect(find.byKey(const ValueKey('routine-topic-좋아요')), findsNothing);
  });
}
