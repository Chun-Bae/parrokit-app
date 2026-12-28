// 연습 알림 설정 시트: 간격·차례를 바꾸면 적고 다시 깐다(정리 잡 반복 350).
//
// 반복 348에서 더보기 줄의 켜고 끄기를 묶었고, 같은 파일의 설정 시트
// (`PracticeReminderSheet`)가 남아 있었다. 시트에서 값을 바꾸면 기기에 적고
// 알림을 **다시 깐다.** 깨지면 조용하다 - 화면에는 바뀐 값이 보이는데 알림은
// 옛 설정대로 울리거나, 꺼 둔 채로 바꿨는데 알림이 깔린다.
//
// 알림 플러그인은 반복 348과 같은 꼴로 채널을 가로챈다.
//
// 실행: flutter test test/features/settings/practice_reminder_sheet_test.dart
import 'package:flutter/cupertino.dart' show CupertinoPicker;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:parrokit/core/content/my_sentence_store.dart';
import 'package:parrokit/core/content/my_word_store.dart';
import 'package:parrokit/core/content/practice_reminder.dart';
import 'package:parrokit/core/shared/theme/app_theme.dart';
import 'package:parrokit/core/shared/utils/show_toast.dart';
import 'package:parrokit/core/state/provider/user_provider.dart';
import 'package:parrokit/data/models/user.dart';
import 'package:parrokit/features/settings/more/presentation/widgets/practice_reminder_tile.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _User extends ChangeNotifier implements UserProvider {
  _User([this.currentUser = const AppUser(id: 'me')]);

  @override
  final AppUser? currentUser;

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  const channel = MethodChannel('dexterous.com/flutter/local_notifications');
  late List<String> plugin;

  /// 예약한 알림의 인자를 글로 바꾼 것.
  late List<String> scheduled;

  setUpAll(AndroidFlutterLocalNotificationsPlugin.registerWith);

  setUp(() {
    plugin = [];
    scheduled = [];
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, (call) async {
      plugin.add(call.method);
      if (call.method == 'zonedSchedule') scheduled.add('${call.arguments}');
      return switch (call.method) {
        'initialize' => true,
        'requestNotificationsPermission' => true,
        _ => null,
      };
    });
  });

  tearDown(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, null);
  });

  Future<void> open(WidgetTester tester,
      {bool enabled = true,
      AppUser? user = const AppUser(id: 'me'),
      Future<void> Function()? saved}) async {
    SharedPreferences.setMockInitialValues({
      if (enabled) PracticeReminder.enabledKey: true,
    });
    await saved?.call();
    tester.view.physicalSize = const Size(800, 1600);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(ChangeNotifierProvider<UserProvider>.value(
      value: _User(user),
      child: MaterialApp(
        theme: AppTheme.light,
        scaffoldMessengerKey: scaffoldMessengerKey,
        home: Scaffold(
          body: Builder(
            builder: (context) => TextButton(
              onPressed: () => showModalBottomSheet<void>(
                context: context,
                isScrollControlled: true,
                builder: (_) => const PracticeReminderSheet(),
              ),
              child: const Text('알림 설정 열기'),
            ),
          ),
        ),
      ),
    ));
    await tester.tap(find.text('알림 설정 열기'));
    await tester.pumpAndSettle();
    plugin.clear();
  }

  /// 고르는 칸([key])을 열어 [label]을 고른다.
  Future<void> choose(WidgetTester tester, String key, String label) async {
    await tester.tap(find.byKey(ValueKey(key)));
    await tester.pumpAndSettle();
    await tester.tap(find.text(label).last);
    await tester.pumpAndSettle();
  }

  int count(String method) => plugin.where((m) => m == method).length;
  Future<PracticeReminderSettings> saved() => PracticeReminder.load();
  bool sheetOpen() => find
      .byKey(const ValueKey('practice-reminder-done'))
      .evaluate()
      .isNotEmpty;

  // 전에는 스위치 아래에 '매일 오후 8:00에 저장한 차례대로 …'라고 아래 칸을
  // 그대로 옮긴 줄이 있었다(12-29).
  testWidgets('켜져 있으면 지금 설정을 칸에만 보여 준다', (tester) async {
    await open(tester);
    final settings = await saved();
    expect(find.textContaining(settings.whenLabel), findsNothing);
    expect(find.text(settings.label), findsOneWidget);
    expect(find.text('받는 시각'), findsOneWidget);
    expect(find.text('하루 한 번'), findsOneWidget);
    expect(find.text('내 문장 전부'), findsOneWidget);
    expect(find.text(ReminderPick.inOrder.label), findsOneWidget);
    expect(plugin, isEmpty, reason: '보기만 해서는 알림 쪽을 건드리지 않는다');
  });

  // 문장 없이 단어만 모으는 사람(손님 눈 목록 30 '투2', 12-26). 알림은 단어
  // 복습을 부르는데, 창은 '저장한 차례대로'라며 없는 문장을 고르라고 했다.
  testWidgets('단어만 모은 사람에게는 단어 복습이라 적고, 문장 고르는 줄을 두지 않는다', (tester) async {
    await open(tester,
        saved: () => MyWordStore.add('me',
            language: '영어', word: 'apple', meaning: '사과'));
    await choose(
        tester, 'practice-reminder-interval', reminderIntervalLabel(60));

    expect(scheduled, isNotEmpty);
    expect(scheduled, everyElement(contains('오늘 단어 복습')));
    expect(find.text(reminderWordsHint), findsOneWidget);
    expect(find.text('어떤 문장'), findsNothing);
    expect(find.text('어떤 차례로'), findsNothing);
    expect(find.text('얼마나 자주'), findsOneWidget);
  });

  // 폰을 24시간제로 쓰면 받는 시각도 그렇게 적는다(손님 눈 목록 10 '느', 12-24).
  testWidgets('24시간제 폰에서는 시각을 오전·오후 없이 적는다', (tester) async {
    tester.platformDispatcher.alwaysUse24HourFormatTestValue = true;
    addTearDown(tester.platformDispatcher.clearAlwaysUse24HourTestValue);
    await open(tester);
    final settings = await saved();
    expect(find.textContaining('오후'), findsNothing);
    expect(find.textContaining('오전'), findsNothing);
    expect(
        tester
            .widget<Text>(find.descendant(
                of: find.byKey(const ValueKey('practice-reminder-time')),
                matching: find.byType(Text)))
            .data,
        settings.labelFor(use24: true));
  });

  group('어떤 차례로', () {
    testWidgets('바꾸면 기기에 적고, 알림을 지우고 다시 깔고, 칸의 값을 고친다', (tester) async {
      await open(tester);
      await choose(tester, 'practice-reminder-pick', ReminderPick.random.label);

      expect((await saved()).pick, ReminderPick.random);
      expect(count('zonedSchedule'), greaterThan(0));
      expect(
          plugin.indexOf('cancel'), lessThan(plugin.indexOf('zonedSchedule')));
      expect(find.text(ReminderPick.random.label), findsOneWidget);
      expect(find.text(ReminderPick.inOrder.label), findsNothing);
    });

    testWidgets('지금 값을 다시 고르면 아무 일도 없다', (tester) async {
      await open(tester);
      await choose(
          tester, 'practice-reminder-pick', ReminderPick.inOrder.label);
      expect(plugin, isEmpty);
    });
  });

  // 로그인 안 했으면 다시 깔 때도 손님(`guest`) 문장을 싣는다(반복 411).
  testWidgets('로그인 안 했으면 차례를 바꿔 다시 깔 때 손님 문장을 싣는다', (tester) async {
    await open(tester, user: null);
    await tester.runAsync(() =>
        MySentenceStore.add('guest', language: '영어', text: 'Guest sheet line'));
    await choose(tester, 'practice-reminder-pick', ReminderPick.random.label);

    expect(scheduled, isNotEmpty);
    expect(scheduled.any((s) => s.contains('Guest sheet line')), isTrue);
  });

  group('얼마나 자주', () {
    testWidgets('간격을 고르면 적고 다시 깔고, 받는 때(시작~끝)를 보여 준다', (tester) async {
      await open(tester);
      await choose(
          tester, 'practice-reminder-interval', reminderIntervalLabel(60));

      final settings = await saved();
      expect(settings.intervalMinutes, 60);
      expect(count('zonedSchedule'), greaterThan(0));
      // 간격으로 받으면 그만 받을 시각도 고를 수 있어야 한다.
      expect(find.text('받는 때'), findsOneWidget);
      expect(find.text('받는 시각'), findsNothing);
      expect(
          find.byKey(const ValueKey('practice-reminder-end')), findsOneWidget);
      expect(find.text(settings.label), findsOneWidget);
      expect(find.text(settings.endLabel), findsOneWidget);
    });

    testWidgets('지금 값을 다시 고르면 아무 일도 없다', (tester) async {
      await open(tester);
      await choose(
          tester, 'practice-reminder-interval', reminderIntervalLabel(0));
      expect(plugin, isEmpty);
    });

    // 간격이 짧으면 하루에 여러 번 깔린다. 기기가 들 수 있는 수를 넘지 않는다.
    testWidgets('짧은 간격을 골라도 기기가 들 수 있는 수를 넘겨 깔지 않는다', (tester) async {
      await open(tester);
      await choose(
          tester, 'practice-reminder-interval', reminderIntervalLabel(1));
      expect(count('zonedSchedule'),
          lessThanOrEqualTo(PracticeReminder.maxPending));
      expect(count('zonedSchedule'), greaterThan(0));
    });
  });

  // 시각 고르기(정리 잡 반복 476). 시각 창의 시 칸을 한 칸 올려(+1시간)
  // 고른 시각이 기기에 적히고 다시 깔리는지 본다.
  group('시각 고르기', () {
    Future<void> openTime(WidgetTester tester, String key) async {
      await tester.tap(find.byKey(ValueKey(key)));
      await tester.pumpAndSettle();
    }

    Future<void> nextHour(WidgetTester tester) async {
      await tester.drag(
          find.byType(CupertinoPicker).first, const Offset(0, -32));
      await tester.pumpAndSettle();
    }

    Future<void> previousHour(WidgetTester tester) async {
      await tester.drag(
          find.byType(CupertinoPicker).first, const Offset(0, 32));
      await tester.pumpAndSettle();
    }

    testWidgets('하루 한 번이면 \'알림 받을 시각\'을 묻고, 고른 시각을 적고 다시 깐다', (tester) async {
      await open(tester);
      final before = await saved();
      await openTime(tester, 'practice-reminder-time');
      expect(find.text('알림 받을 시각'), findsOneWidget);
      await nextHour(tester);
      await tester.tap(find.byKey(const ValueKey('time-sheet-done')));
      await tester.pumpAndSettle();

      final after = await saved();
      expect(after.hour, (before.hour + 1) % 24);
      expect(after.minute, before.minute);
      expect(count('zonedSchedule'), greaterThan(0));
      expect(find.text(after.label), findsOneWidget);
    });

    testWidgets('취소하면 아무것도 바꾸지 않는다', (tester) async {
      await open(tester);
      final before = await saved();
      await openTime(tester, 'practice-reminder-time');
      await nextHour(tester);
      await tester.tap(find.byKey(const ValueKey('time-sheet-cancel')));
      await tester.pumpAndSettle();
      expect((await saved()).hour, before.hour);
      expect(plugin, isEmpty);
    });

    testWidgets('간격으로 받으면 시작 시각은 \'받기 시작할\', 끝은 \'그만 받을\' 시각을 묻는다',
        (tester) async {
      await open(tester);
      await choose(
          tester, 'practice-reminder-interval', reminderIntervalLabel(60));
      await openTime(tester, 'practice-reminder-time');
      expect(find.text('알림을 받기 시작할 시각'), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('time-sheet-cancel')));
      await tester.pumpAndSettle();

      final before = await saved();
      plugin.clear();
      await openTime(tester, 'practice-reminder-end');
      expect(find.text('알림을 그만 받을 시각'), findsOneWidget);
      await nextHour(tester);
      await tester.tap(find.byKey(const ValueKey('time-sheet-done')));
      await tester.pumpAndSettle();

      final after = await saved();
      expect(after.endHour, (before.endHour + 1) % 24);
      expect(after.hour, before.hour, reason: '시작 시각은 그대로');
      expect(count('zonedSchedule'), greaterThan(0));
    });

    // 끝이 시작보다 앞서면 하루 한 번만 온다. 그대로 받아 주면 화면에 적힌
    // 간격과 달라진다(손님 눈 목록 3 '너', 12-24).
    testWidgets('시작보다 이른 끝 시각은 받지 않고 창 안에서 알린다', (tester) async {
      await open(tester);
      await choose(
          tester, 'practice-reminder-interval', reminderIntervalLabel(60));
      final before = await saved();
      expect(before.label, '오후 8:00');
      plugin.clear();

      await openTime(tester, 'practice-reminder-end');
      // 오후 10시에서 세 칸 앞(오후 7시)으로 돌린다.
      for (var i = 0; i < 3; i++) {
        await previousHour(tester);
      }
      await tester.tap(find.byKey(const ValueKey('time-sheet-done')));
      await tester.pumpAndSettle();

      expect((await saved()).endHour, before.endHour);
      expect(plugin, isEmpty);
      expect(find.text('오후 8:00보다 늦은 시각을 골라 주세요.'), findsOneWidget);
    });

    testWidgets('끝 시각보다 늦게 시작하게 바꾸면 끝을 그날 끝까지로 늘린다', (tester) async {
      await open(tester);
      await choose(
          tester, 'practice-reminder-interval', reminderIntervalLabel(60));
      await openTime(tester, 'practice-reminder-time');
      for (var i = 0; i < 3; i++) {
        await nextHour(tester);
      }
      await tester.tap(find.byKey(const ValueKey('time-sheet-done')));
      await tester.pumpAndSettle();

      expect((await saved()).whenLabel, '오후 11:00~오후 11:59, 1시간마다');
    });
  });

  // 알림에 쓸 문장 고르기(정리 잡 반복 477). 고른 문장만 알림에 실려야 한다.
  group('어떤 문장', () {
    // 문장 읽기·적기는 진짜 비동기라 시간이 아니라 끝났는지를 보고 기다린다
    // (정해진 20ms는 전체를 돌릴 때 모자랄 수 있다, 반복 483).
    Future<void> waitFor(WidgetTester tester, bool Function() done) async {
      for (var i = 0; i < 200 && !done(); i++) {
        await tester.runAsync(
            () => Future<void>.delayed(const Duration(milliseconds: 10)));
        await tester.pump();
      }
      await tester.pumpAndSettle();
      expect(done(), isTrue, reason: '기다린 일이 끝나지 않았다');
    }

    bool pickerOpen() => find.text('알림에 쓸 문장').evaluate().isNotEmpty;
    testWidgets('고르면 기기에 적고, 고른 문장으로만 다시 깔고, 고른 수를 보여 준다', (tester) async {
      await open(tester);
      await tester.runAsync(() async {
        await MySentenceStore.add('me', language: '영어', text: 'Pick me');
        await MySentenceStore.add('me', language: '영어', text: 'Skip me');
      });
      final picked = (await tester.runAsync(() => MySentenceStore.load('me')))!
          .firstWhere((s) => s.text == 'Pick me');

      await tester
          .tap(find.byKey(const ValueKey('practice-reminder-sentences')));
      await waitFor(tester, pickerOpen);
      expect(find.text('알림에 쓸 문장'), findsOneWidget);
      await tester.tap(find.text('Pick me'));
      await tester.pump();
      await tester.tap(find.byKey(const ValueKey('reminder-pick-done')));
      await waitFor(tester, () => scheduled.isNotEmpty);

      expect(await PracticeReminder.loadChosen(), {picked.id});
      expect(find.text('고른 1개'), findsOneWidget);
      expect(scheduled, isNotEmpty);
      expect(scheduled.every((s) => s.contains('Pick me')), isTrue);
      expect(scheduled.any((s) => s.contains('Skip me')), isFalse);
    });

    testWidgets('고르기 창을 그냥 닫으면 아무것도 안 바꾼다', (tester) async {
      await open(tester);
      await tester.runAsync(
          () => MySentenceStore.add('me', language: '영어', text: 'Pick me'));
      await tester
          .tap(find.byKey(const ValueKey('practice-reminder-sentences')));
      await waitFor(tester, pickerOpen);
      await tester.tapAt(const Offset(10, 10)); // 창 밖
      await tester.pumpAndSettle();

      expect(await PracticeReminder.loadChosen(), isEmpty);
      expect(find.text('내 문장 전부'), findsOneWidget);
      expect(plugin, isEmpty);
    });
  });

  group('꺼져 있을 때', () {
    // 전에는 스위치 아래에 '켜면 정한 때에 따라 말할 문장을 알려 줘요'라고
    // 적었다. 이름과 아래 네 칸이 하는 말이라 뺐다(군더더기 덜기, 12-28).
    testWidgets('풀이 글은 없고, 아래 칸들은 눌리지 않는다', (tester) async {
      await open(tester, enabled: false);
      expect(find.textContaining('켜면 정한 때에'), findsNothing);

      await tester.tap(find.byKey(const ValueKey('practice-reminder-pick')),
          warnIfMissed: false);
      await tester.pumpAndSettle();
      expect(find.text(ReminderPick.random.label), findsNothing,
          reason: '고르는 칸이 열리지 않는다');
      expect(plugin, isEmpty);
    });

    testWidgets('시트의 스위치로 켜면 켜짐으로 적고 알림을 깐다', (tester) async {
      await open(tester, enabled: false);
      await tester
          .tap(find.byKey(const ValueKey('practice-reminder-sheet-switch')));
      await tester.pumpAndSettle();

      expect((await saved()).enabled, isTrue);
      expect(count('requestNotificationsPermission'), 1);
      expect(count('zonedSchedule'), greaterThan(0));
    });
  });

  testWidgets('시트의 스위치로 끄면 꺼짐으로 적고 알림을 지운다', (tester) async {
    await open(tester);
    await tester
        .tap(find.byKey(const ValueKey('practice-reminder-sheet-switch')));
    await tester.pumpAndSettle();

    expect((await saved()).enabled, isFalse);
    expect(count('cancel'), greaterThan(0));
    expect(count('zonedSchedule'), 0);
  });

  testWidgets('닫기를 누르면 시트가 닫힌다', (tester) async {
    await open(tester);
    await tester.tap(find.byKey(const ValueKey('practice-reminder-done')));
    await tester.pumpAndSettle();
    expect(sheetOpen(), isFalse);
  });

  // 고른 것은 폰에 적어 둔다. 한 폰에서 계정을 바꾸면 앞 계정의 문장까지 '고른
  // 3개'로 셌다. 알림에는 안 나오는 문장이다(손님 눈 목록 29 '두2', 12-26).
  testWidgets('이 계정에 없는 문장은 고른 수에 안 넣는다', (tester) async {
    await open(tester, saved: () async {
      await MySentenceStore.add('me', language: '영어', text: 'Good morning.');
      final id = (await MySentenceStore.load('me')).single.id;
      await PracticeReminder.saveChosen({id, '앞 계정 1', '앞 계정 2'});
    });
    expect(find.text('고른 1개'), findsOneWidget);
  });

  testWidgets('고른 것이 모두 앞 계정의 문장이면 내 문장 전부다', (tester) async {
    await open(tester, saved: () async {
      await PracticeReminder.saveChosen({'앞 계정 1', '앞 계정 2'});
    });
    expect(find.text('내 문장 전부'), findsOneWidget);
  });
}
