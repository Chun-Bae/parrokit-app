import 'dart:async';

// 더보기의 '연습 알림' 줄: 켜고 끄기(정리 잡 반복 348).
//
// `practice_reminder_tile.dart`는 241줄 중 2줄만 돌았다. 켜면 휴대폰 알림
// 권한을 묻고, 설정을 기기에 적고, 알림을 예약한다. 깨지면 조용하다 - 권한을
// 거절했는데 '켜짐'으로 적혀 알림이 영영 안 오거나, 껐는데 예약이 남아 계속
// 울린다.
//
// 알림 플러그인은 테스트에 없다. Android 구현을 등록하고 그 채널을 가로채
// 무엇을 불렀는지만 적는다.
//
// 실행: flutter test test/features/settings/practice_reminder_toggle_test.dart
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:parrokit/core/content/my_sentence_store.dart';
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

  /// 알림 플러그인에 간 부름(차례대로).
  late List<String> plugin;

  /// 예약한 알림의 글(`zonedSchedule`의 인자를 글로 바꾼 것).
  late List<String> scheduled;
  late bool permissionGranted;

  /// 휴대폰에서 이 앱 알림이 켜져 있는지(모르면 null).
  bool? phoneEnabled;

  /// 채워 두면 권한 묻기가 이것이 끝날 때까지 기다린다.
  Completer<bool>? permissionGate;

  setUpAll(AndroidFlutterLocalNotificationsPlugin.registerWith);

  setUp(() {
    plugin = [];
    scheduled = [];
    permissionGranted = true;
    phoneEnabled = null;
    permissionGate = null;
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, (call) async {
      plugin.add(call.method);
      if (call.method == 'zonedSchedule') scheduled.add('${call.arguments}');
      return switch (call.method) {
        'initialize' => true,
        'areNotificationsEnabled' => phoneEnabled,
        'requestNotificationsPermission' =>
          await (permissionGate?.future ?? Future.value(permissionGranted)),
        _ => null,
      };
    });
  });

  tearDown(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, null);
  });

  Future<void> open(WidgetTester tester,
      {bool enabled = false, AppUser? user = const AppUser(id: 'me')}) async {
    SharedPreferences.setMockInitialValues({
      if (enabled) PracticeReminder.enabledKey: true,
    });
    await tester.pumpWidget(ChangeNotifierProvider<UserProvider>.value(
      value: _User(user),
      child: MaterialApp(
        theme: AppTheme.light,
        scaffoldMessengerKey: scaffoldMessengerKey,
        home: const Scaffold(body: PracticeReminderTile()),
      ),
    ));
    await tester.pumpAndSettle();
  }

  Future<void> flip(WidgetTester tester) async {
    await tester.tap(find.byKey(const ValueKey('practice-reminder-switch')));
    await tester.pumpAndSettle();
  }

  bool switchOn(WidgetTester tester) => tester
      .widget<Switch>(find.byKey(const ValueKey('practice-reminder-switch')))
      .value;

  Future<bool?> savedEnabled() async => (await SharedPreferences.getInstance())
      .getBool(PracticeReminder.enabledKey);

  int count(String method) => plugin.where((m) => m == method).length;

  // 전에는 이름 아래에 '정한 시각에 따라 말할 문장을 알려 줘요'라고 적었다.
  // 이름만으로 읽혀서 뺐다(군더더기 덜기, 12-28).
  testWidgets('꺼져 있으면 이름만 적고 스위치가 꺼져 있다', (tester) async {
    await open(tester);
    expect(find.text('연습 알림'), findsOneWidget);
    expect(
        find.descendant(
            of: find.byKey(const ValueKey('practice-reminder-tile')),
            matching: find.byType(Text)),
        findsOneWidget);
    expect(switchOn(tester), isFalse);
    expect(plugin, isEmpty, reason: '보기만 해서는 알림 쪽을 건드리지 않는다');
  });

  group('켜기', () {
    testWidgets('권한을 받으면 켜짐으로 적고, 알림을 예약하고, 언제 울리는지 적는다', (tester) async {
      await open(tester);
      await flip(tester);

      expect(count('requestNotificationsPermission'), 1);
      expect(await savedEnabled(), isTrue);
      expect(count('zonedSchedule'), greaterThan(0));
      // 먼저 깔려 있던 것을 지우고 새로 깐다(겹쳐 울리지 않게).
      expect(
          plugin.indexOf('cancel'), lessThan(plugin.indexOf('zonedSchedule')));
      expect(switchOn(tester), isTrue);

      final settings = await PracticeReminder.load();
      expect(find.text('${settings.whenLabel} ${settings.pick.hint}'),
          findsOneWidget);
    });

    // 로그인 안 했으면 손님(`guest`) 문장을 알림에 싣는다. 계정을 잘못 고르면
    // 기본 문구만 울린다 - 깨져도 조용하다(반복 411).
    testWidgets('로그인 안 했으면 손님 문장을 알림에 싣는다', (tester) async {
      await open(tester, user: null);
      await tester.runAsync(() => MySentenceStore.add('guest',
          language: '영어', text: 'Guest reminder line'));
      await flip(tester);

      expect(scheduled, isNotEmpty);
      expect(scheduled.any((s) => s.contains('Guest reminder line')), isTrue);
    });

    testWidgets('로그인했으면 그 계정 문장을 싣고 손님 몫은 안 싣는다', (tester) async {
      await open(tester);
      await tester.runAsync(() async {
        await MySentenceStore.add('me', language: '영어', text: 'My line');
        await MySentenceStore.add('guest', language: '영어', text: 'Guest only');
      });
      await flip(tester);

      expect(scheduled.any((s) => s.contains('My line')), isTrue);
      expect(scheduled.any((s) => s.contains('Guest only')), isFalse);
    });

    // 거절했는데 켜짐으로 적으면 알림이 안 오는 까닭을 알 수 없다.
    testWidgets('권한을 거절하면 켜지 않고, 어디서 켜는지 알린다', (tester) async {
      permissionGranted = false;
      await open(tester);
      await flip(tester);

      expect(count('requestNotificationsPermission'), 1);
      expect(await savedEnabled(), isNot(true));
      expect(count('zonedSchedule'), 0);
      expect(switchOn(tester), isFalse);
      expect(find.text('$reminderRefusedHint.'), findsOneWidget);
      expect(find.widgetWithText(SnackBarAction, reminderPhoneOnLabel),
          findsOneWidget);
    });

    // 거절한 사람이 나중에 다시 켜는 길(손님 눈 목록 34 '미2', 12-26).
    testWidgets('막힌 뒤 단추를 눌러 허락하면 연습 알림도 켜진다', (tester) async {
      permissionGranted = false;
      await open(tester);
      await flip(tester);
      permissionGranted = true;
      await tester
          .tap(find.widgetWithText(SnackBarAction, reminderPhoneOnLabel));
      await tester.pumpAndSettle();
      expect(await savedEnabled(), isTrue);
      expect(switchOn(tester), isTrue);
      expect(count('zonedSchedule'), greaterThan(0));
    });

    group('휴대폰 설정에 다녀오면', () {
      const settings = MethodChannel('parrokit/system_settings');
      setUp(() {
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
            .setMockMethodCallHandler(settings, (call) async {
          plugin.add(call.method);
          return true;
        });
      });
      tearDown(() {
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
            .setMockMethodCallHandler(settings, null);
      });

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

      Future<void> comeBack(WidgetTester tester) async {
        for (final state in [
          AppLifecycleState.hidden,
          AppLifecycleState.inactive,
          AppLifecycleState.resumed,
        ]) {
          tester.binding.handleAppLifecycleStateChanged(state);
        }
        await tester.pumpAndSettle();
      }

      testWidgets('설정 창 안에서 막혔다고 알리고, 켜고 오면 저절로 켜진다', (tester) async {
        permissionGranted = false;
        phoneEnabled = false;
        await open(tester);
        await tester.tap(find.byKey(const ValueKey('practice-reminder-tile')));
        await tester.pumpAndSettle();
        await tester
            .tap(find.byKey(const ValueKey('practice-reminder-sheet-switch')));
        await tester.pumpAndSettle();
        // 알림 막대는 창 뒤에 가린다. 창 안에 적는다.
        expect(find.byType(SnackBar), findsNothing);
        expect(find.text(reminderRefusedHint), findsOneWidget);

        await tester
            .tap(find.byKey(const ValueKey('practice-reminder-phone-on')));
        await tester.pumpAndSettle();
        expect(count('openNotificationSettings'), 1);

        // 허락을 묻는 창이 닫힐 때 오는 '돌아옴'은 다녀온 것이 아니다.
        tester.binding
            .handleAppLifecycleStateChanged(AppLifecycleState.inactive);
        tester.binding
            .handleAppLifecycleStateChanged(AppLifecycleState.resumed);
        await tester.pumpAndSettle();

        await leave(tester);
        phoneEnabled = permissionGranted = true;
        await comeBack(tester);
        expect(await savedEnabled(), isTrue);
        expect(count('zonedSchedule'), greaterThan(0));
        expect(find.text(reminderRefusedHint), findsNothing);
      });

      testWidgets('켜지 않고 오면 꺼진 채 두고, 단추는 남는다', (tester) async {
        permissionGranted = phoneEnabled = false;
        await open(tester);
        await tester.tap(find.byKey(const ValueKey('practice-reminder-tile')));
        await tester.pumpAndSettle();
        await tester
            .tap(find.byKey(const ValueKey('practice-reminder-sheet-switch')));
        await tester.pumpAndSettle();
        await tester
            .tap(find.byKey(const ValueKey('practice-reminder-phone-on')));
        await tester.pumpAndSettle();
        await leave(tester);
        await comeBack(tester);
        expect(await savedEnabled(), isNot(true));
        expect(find.byKey(const ValueKey('practice-reminder-phone-on')),
            findsOneWidget);

        // 한참 뒤 다른 까닭으로 휴대폰 알림을 켜도 연습 알림이 저 혼자 켜지지 않는다.
        await leave(tester);
        phoneEnabled = permissionGranted = true;
        await comeBack(tester);
        expect(await savedEnabled(), isNot(true));
      });
    });
  });

  group('끄기', () {
    testWidgets('꺼짐으로 적고, 깔려 있던 알림을 지우고, 새로 깔지 않는다', (tester) async {
      await open(tester, enabled: true);
      await PracticeReminder.saveLines(['적어 둔 문장']);
      expect(switchOn(tester), isTrue);

      await flip(tester);

      expect(await savedEnabled(), isFalse);
      expect(count('cancel'), greaterThan(0));
      expect(count('zonedSchedule'), 0);
      expect(switchOn(tester), isFalse);
      // 끌 때는 권한을 묻지 않는다.
      expect(count('requestNotificationsPermission'), 0);
      // 다음에 켤 때 묵은 문장으로 깔지 않게 적어 둔 문장도 비운다.
      expect(await PracticeReminder.loadLines(), isEmpty);
    });
  });

  // 앱에서는 켜 뒀는데 휴대폰에서 알림이 꺼져 있으면(설정에서 끔, 백업으로 새
  // 폰에 옮겨 옴) 알림이 영영 안 온다. 전에는 '오전 8:00에 … 알려 줘요'라고만
  // 했다(안드로이드 점검 192번).
  group('켜 뒀는데 휴대폰 알림이 꺼져 있으면', () {
    testWidgets('줄에 오지 않는다고 적고, 켜고 돌아오면 다시 언제 오는지 적는다', (tester) async {
      phoneEnabled = false;
      await open(tester, enabled: true);
      final settings = await PracticeReminder.load();
      final when = find.text('${settings.whenLabel} ${settings.pick.hint}');
      expect(find.text(reminderBlockedHint), findsOneWidget);
      expect(when, findsNothing);
      expect(switchOn(tester), isTrue, reason: '적어 둔 설정은 그대로다');

      phoneEnabled = true;
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await tester.pumpAndSettle();
      expect(find.text(reminderBlockedHint), findsNothing);
      expect(when, findsOneWidget);
    });

    testWidgets('꺼 둔 연습 알림에는 아무 말도 안 한다', (tester) async {
      phoneEnabled = false;
      await open(tester);
      expect(find.text(reminderBlockedHint), findsNothing);
      expect(count('areNotificationsEnabled'), 0);
    });

    testWidgets("설정 창의 '알림 켜기'는 묻고, 허락하면 안내가 사라진다", (tester) async {
      phoneEnabled = false;
      await open(tester, enabled: true);
      await tester.tap(find.byKey(const ValueKey('practice-reminder-tile')));
      await tester.pumpAndSettle();
      final button = find.byKey(const ValueKey('practice-reminder-phone-on'));
      expect(button, findsOneWidget);

      phoneEnabled = true;
      await tester.tap(button);
      await tester.pumpAndSettle();
      expect(count('requestNotificationsPermission'), 1);
      expect(button, findsNothing);
    });

    testWidgets("이미 거절했으면 '알림 켜기'가 설정 화면을 열고, 못 열면 어디인지 알린다", (tester) async {
      phoneEnabled = false;
      permissionGranted = false;
      await open(tester, enabled: true);
      await tester.tap(find.byKey(const ValueKey('practice-reminder-tile')));
      await tester.pumpAndSettle();
      await tester
          .tap(find.byKey(const ValueKey('practice-reminder-phone-on')));
      // 테스트에는 설정을 열어 줄 플랫폼이 없다 - 못 여는 길이다. 플랫폼 부름은
      // 진짜 비동기로 끝난다.
      for (var i = 0; i < 10; i++) {
        await tester.runAsync(
            () => Future<void>.delayed(const Duration(milliseconds: 20)));
        await tester.pump();
        if (find.byType(SnackBar).evaluate().isNotEmpty) break;
      }
      await tester.pumpAndSettle();
      expect(find.text('휴대폰 설정 > 패로킷 > 알림에서 켜 주세요.'), findsOneWidget);
      expect(find.byKey(const ValueKey('practice-reminder-phone-on')),
          findsOneWidget);
    });
  });

  // 켜는 동안(권한 묻는 중) 줄과 스위치를 다시 못 누른다. `settings == null ||
  // _busy`의 `||`를 `&&`로 바꿔도 통과했다(정리 잡 반복 673) - 그러면 묻는 중에
  // 또 눌러 켜기가 두 번 겹친다(스위치 쪽 손잡이는 _busy를 다시 보지 않는다).
  testWidgets('켜는 동안은 줄과 스위치를 다시 못 누른다', (tester) async {
    await open(tester);
    permissionGate = Completer<bool>();
    await tester.tap(find.byKey(const ValueKey('practice-reminder-switch')));
    await tester.pump();

    expect(
        tester
            .widget<Switch>(
                find.byKey(const ValueKey('practice-reminder-switch')))
            .onChanged,
        isNull);
    expect(
        tester
            .widget<InkWell>(
                find.byKey(const ValueKey('practice-reminder-tile')))
            .onTap,
        isNull);

    permissionGate!.complete(true);
    await tester.pumpAndSettle();
    expect(switchOn(tester), isTrue);
    expect(
        tester
            .widget<Switch>(
                find.byKey(const ValueKey('practice-reminder-switch')))
            .onChanged,
        isNotNull);
  });
}
