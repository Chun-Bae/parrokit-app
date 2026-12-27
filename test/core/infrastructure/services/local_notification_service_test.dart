// 기기에서 예약하는 연습 알림: 깔기·지우기·권한·다시 깔기(정리 잡 반복 349).
//
// `local_notification_service.dart`는 알림을 눌렀을 때 가는 길만 묶여 있었고
// (`reminder_tap_test`), 예약하고 지우는 쪽은 '플러그인이 있어야 돈다'며
// 넘겨 왔다(124줄 중 64줄이 안 돌았다). 반복 348에서 찾은 길 - Android 구현을
// 등록하고 그 채널을 가로채기 - 로 무엇을 어떤 값으로 불렀는지 본다.
//
// 깨지면 조용하다 - 끈 알림이 남아 계속 울리거나, 알림을 눌렀는데 엉뚱한 문장이
// 열리거나, 예전에 깐 알림과 새로 깐 알림이 같이 울린다.
//
// 실행: flutter test test/core/infrastructure/services/local_notification_service_test.dart
import 'dart:io';
import 'package:flutter/services.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:parrokit/core/app/router/app_routes.dart';
import 'package:parrokit/core/content/my_sentence_store.dart';
import 'package:parrokit/core/content/my_word_store.dart';
import 'package:parrokit/core/content/practice_reminder.dart';
import 'package:parrokit/core/infrastructure/services/local_notification_service.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  const channel = MethodChannel('dexterous.com/flutter/local_notifications');

  /// 플러그인에 간 부름(차례대로)과 그 값.
  late List<MethodCall> calls;
  late Object? Function(MethodCall call) answer;

  setUpAll(AndroidFlutterLocalNotificationsPlugin.registerWith);

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    calls = [];
    answer = (call) => call.method == 'initialize' ? true : null;
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, (call) async {
      calls.add(call);
      return answer(call);
    });
  });

  tearDown(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, null);
  });

  Iterable<MethodCall> of(String method) =>
      calls.where((c) => c.method == method);
  List<int> cancelledIds() =>
      [for (final c in of('cancel')) (c.arguments as Map)['id'] as int];
  Map<Object?, Object?> args(MethodCall call) =>
      call.arguments as Map<Object?, Object?>;

  final soon = DateTime.now().add(const Duration(hours: 1));
  List<DateTime> times(int n) =>
      [for (var i = 0; i < n; i++) soon.add(Duration(days: i))];

  // 다른 알림(커뮤니티 등)을 지우면 안 된다. 연습 알림의 id 범위만 지운다.
  test('지우기: 연습 알림의 id 범위만, 하나도 빠짐없이 지운다', () async {
    await LocalNotificationService.cancelPracticeReminders();
    expect(cancelledIds(), [
      for (var i = 0; i < PracticeReminder.maxPending; i++)
        LocalNotificationService.practiceIdBase + i,
    ]);
    expect(of('cancelAll'), isEmpty);
  });

  group('깔기', () {
    test('먼저 깔린 것을 지우고, 시각마다 하나씩 차례대로 번호를 매겨 깐다', () async {
      await LocalNotificationService.schedulePracticeReminders(
          times: times(3), lines: const ['첫 문장', '둘째 문장', '셋째 문장']);

      final scheduled = of('zonedSchedule').toList();
      expect(scheduled.map((c) => args(c)['id']), [
        LocalNotificationService.practiceIdBase,
        LocalNotificationService.practiceIdBase + 1,
        LocalNotificationService.practiceIdBase + 2,
      ]);
      // 겹쳐 울리지 않게, 깔기 전에 다 지운다.
      final lastCancel = calls.lastIndexWhere((c) => c.method == 'cancel');
      final firstSchedule =
          calls.indexWhere((c) => c.method == 'zonedSchedule');
      expect(lastCancel, lessThan(firstSchedule));
      expect(cancelledIds(), hasLength(PracticeReminder.maxPending));
    });

    test('알림에는 그 자리의 문장을 싣고, 문장이 모자라면 기본 문구로 깐다', () async {
      await LocalNotificationService.schedulePracticeReminders(
          times: times(2), lines: const ['How are you?']);

      final scheduled = of('zonedSchedule').toList();
      final first = reminderContent('How are you?');
      final fallback = reminderContent(null);
      expect([args(scheduled[0])['title'], args(scheduled[0])['body']],
          [first.title, first.body]);
      expect([args(scheduled[1])['title'], args(scheduled[1])['body']],
          [fallback.title, fallback.body]);
    });

    // 누르면 그 문장의 시트까지 연다(5차 508). 자리가 밀리면 엉뚱한 문장이 열린다.
    test('눌렀을 때 열 문장 id를 같은 자리에 싣고, id가 모자라면 홈까지만 가는 표를 싣는다', () async {
      await LocalNotificationService.schedulePracticeReminders(
          times: times(3),
          lines: const ['a', 'b', 'c'],
          sentenceIds: const ['s1', 's2']);

      expect(of('zonedSchedule').map((c) => args(c)['payload']), [
        practiceReminderPayloadFor('s1'),
        practiceReminderPayloadFor('s2'),
        practiceReminderPayload,
      ]);
    });

    // 하나가 실패하면 그 뒤도 같은 까닭으로 실패한다(권한이 꺼졌다 등).
    test('하나를 못 깔면 거기서 멈춘다', () async {
      var scheduled = 0;
      answer = (call) {
        if (call.method == 'initialize') return true;
        if (call.method == 'zonedSchedule' && ++scheduled == 2) {
          throw PlatformException(code: 'exact_alarms_not_permitted');
        }
        return null;
      };
      await expectLater(
          LocalNotificationService.schedulePracticeReminders(
              times: times(4), lines: const []),
          completes);
      expect(of('zonedSchedule'), hasLength(2));
    });

    test('시각이 없으면 지우기만 한다', () async {
      await LocalNotificationService.schedulePracticeReminders(
          times: const [], lines: const []);
      expect(of('zonedSchedule'), isEmpty);
      expect(cancelledIds(), hasLength(PracticeReminder.maxPending));
    });
  });

  group('권한', () {
    test('휴대폰이 답한 대로 돌려준다', () async {
      answer = (call) => switch (call.method) {
            'initialize' => true,
            'requestNotificationsPermission' => true,
            _ => null,
          };
      expect(await LocalNotificationService.requestPermission(), isTrue);

      answer = (call) => switch (call.method) {
            'initialize' => true,
            'requestNotificationsPermission' => false,
            _ => null,
          };
      expect(await LocalNotificationService.requestPermission(), isFalse);
    });

    // 묻다가 넘어지면 허락받지 못한 것으로 본다(켜짐으로 적히면 안 된다).
    test('묻다가 실패하면 허락받지 못한 것으로 본다', () async {
      answer = (call) {
        if (call.method == 'initialize') return true;
        if (call.method == 'requestNotificationsPermission') {
          throw PlatformException(code: 'permission_error');
        }
        return null;
      };
      expect(await LocalNotificationService.requestPermission(), isFalse);
    });
  });

  group('설정대로 다시 깔기', () {
    const off = PracticeReminderSettings(
        enabled: false,
        hour: PracticeReminder.defaultHour,
        minute: PracticeReminder.defaultMinute);
    const on = PracticeReminderSettings(
        enabled: true,
        hour: PracticeReminder.defaultHour,
        minute: PracticeReminder.defaultMinute);
    const candidates = [
      ReminderCandidate(text: '첫 문장', id: 's1'),
      ReminderCandidate(text: '둘째 문장', id: 's2'),
    ];

    test('꺼져 있으면 모두 지우고, 적어 둔 문장도 비운다', () async {
      await PracticeReminder.saveLines(['묵은 문장']);
      await PracticeReminder.saveLineIds(['old']);

      await applyPracticeReminder(
          settings: off, candidates: candidates, accountId: 'guest');

      expect(of('zonedSchedule'), isEmpty);
      expect(cancelledIds(), hasLength(PracticeReminder.maxPending));
      expect(await PracticeReminder.loadLines(), isEmpty);
      expect(await PracticeReminder.loadLineIds(), isEmpty);
    });

    test('켜져 있으면 깔 시각만큼 깔고, 깐 문장과 id를 같은 차례로 적어 둔다', () async {
      await applyPracticeReminder(
          settings: on, candidates: candidates, accountId: 'guest');

      final scheduled = of('zonedSchedule').toList();
      expect(scheduled, isNotEmpty);
      final lines = await PracticeReminder.loadLines();
      final ids = await PracticeReminder.loadLineIds();
      expect(lines, hasLength(scheduled.length));
      expect(ids, hasLength(scheduled.length));
      // 적어 둔 것과 실제로 깐 것이 같은 자리에서 같아야 한다. 어긋나면
      // 다음에 문장을 못 읽었을 때 엉뚱한 문장으로 깔린다.
      for (var i = 0; i < scheduled.length; i++) {
        expect(args(scheduled[i])['body'], reminderContent(lines[i]).body,
            reason: '$i번째');
        expect(
            args(scheduled[i])['payload'], practiceReminderPayloadFor(ids[i]),
            reason: '$i번째');
      }
      expect(lines.toSet(), {'첫 문장', '둘째 문장'});
    });

    test('앱을 열 때: 꺼져 있으면 알림 쪽을 건드리지 않는다', () async {
      await refreshPracticeReminder('guest');
      expect(calls, isEmpty);
    });

    test('앱을 열 때: 켜져 있으면 다시 깐다(문장을 못 읽어도 적어 둔 문장으로)', () async {
      await PracticeReminder.save(on);
      await PracticeReminder.saveLines(['적어 둔 문장']);

      await refreshPracticeReminder('guest');

      final scheduled = of('zonedSchedule').toList();
      expect(scheduled, isNotEmpty);
      expect(args(scheduled.first)['body'], reminderContent('적어 둔 문장').body);
    });

    // 내 문장이 있으면 적어 둔 묵은 문장보다 지금 문장으로 깐다(정리 잡 반복 460).
    test('앱을 열 때: 내 문장이 있으면 적어 둔 문장 대신 그것으로, 그 id를 싣는다', () async {
      await PracticeReminder.save(on);
      await PracticeReminder.saveLines(['적어 둔 문장']);
      await PracticeReminder.saveLineIds(['old']);
      await MySentenceStore.add('guest', language: '영어', text: 'See you soon.');
      final id = (await MySentenceStore.load('guest')).single.id;

      await refreshPracticeReminder('guest');

      final scheduled = of('zonedSchedule').toList();
      expect(scheduled, isNotEmpty);
      expect(
          args(scheduled.first)['body'], reminderContent('See you soon.').body);
      expect(args(scheduled.first)['payload'], practiceReminderPayloadFor(id));
      expect(await PracticeReminder.loadLines(), everyElement('See you soon.'));
    });

    // 문장 없이 단어만 모으는 사람에게 '따라 말하면 크래커를 받아요'라고 부르고,
    // 누르면 따라 말할 것이 없는 홈이 열렸다(손님 눈 목록 30 '투2').
    test('문장이 없고 단어만 있으면 단어 복습을 부르고, 보관함으로 가는 표를 싣는다', () async {
      await PracticeReminder.save(on);
      await MyWordStore.add('guest',
          language: '영어', word: 'apple', meaning: '사과');

      await refreshPracticeReminder('guest');

      final scheduled = of('zonedSchedule').toList();
      expect(scheduled, isNotEmpty);
      for (final call in scheduled) {
        expect(args(call)['title'], '오늘 단어 복습');
        expect(args(call)['body'], isNot(contains('따라 말하')));
        expect(args(call)['payload'], wordReminderPayload);
      }
      expect(await PracticeReminder.loadWords(), isTrue);

      // 문장을 담으면 다음에 다시 깔 때 그 문장으로 돌아온다.
      calls.clear();
      await MySentenceStore.add('guest', language: '영어', text: 'See you soon.');
      await refreshPracticeReminder('guest');
      expect(args(of('zonedSchedule').first)['body'],
          reminderContent('See you soon.').body);
      expect(await PracticeReminder.loadWords(), isFalse);
    });

    test('문장도 단어도 없으면 전처럼 부른다', () async {
      await PracticeReminder.save(on);
      await refreshPracticeReminder('guest');
      final first = of('zonedSchedule').first;
      expect(args(first)['body'], reminderContent(null).body);
      expect(args(first)['payload'], practiceReminderPayload);
      expect(await PracticeReminder.loadWords(), isFalse);
    });

    // 문장을 못 읽은 것과 가리지 않아, 지운 문장이 알림에 계속 떴다.
    test('문장을 다 지운 사람에게 지운 문장을 띄우지 않는다', () async {
      await PracticeReminder.save(on);
      await PracticeReminder.saveLines(['지운 문장']);
      await PracticeReminder.saveLineIds(['gone']);

      await refreshPracticeReminder('u1');

      for (final call in of('zonedSchedule')) {
        expect(args(call)['body'], reminderContent(null).body);
      }
      expect(await PracticeReminder.loadLines(), isEmpty);
    });

    // 로그아웃한 뒤에도 떠난 계정의 문장이 알림에 떴다(안드로이드 점검 200번).
    test('계정이 바뀌면 떠난 계정의 문장으로 깔지 않는다', () async {
      await PracticeReminder.save(on);
      await PracticeReminder.saveLines(['떠난 계정의 문장']);
      await PracticeReminder.saveLineIds(['old']);

      await refreshPracticeReminder('guest', accountChanged: true);

      final scheduled = of('zonedSchedule').toList();
      expect(scheduled, isNotEmpty);
      for (final call in scheduled) {
        expect(args(call)['body'], reminderContent(null).body);
      }
      expect(await PracticeReminder.loadLines(), isEmpty);
    });

    // 떠 있는 알림에는 앞 계정의 문장과 댓글이 적혀 있다(손님 눈 목록 29 '두2').
    test('계정이 바뀌면 떠 있는 알림을 먼저 치우고 다시 깐다', () async {
      await LocalNotificationService.clearAll();
      expect(of('cancelAll'), hasLength(1));

      final app = File('lib/core/app/app.dart').readAsStringSync();
      final clear = app.indexOf('LocalNotificationService.clearAll()');
      expect(clear, greaterThan(-1));
      expect(app.indexOf('accountChanged: true'), greaterThan(clear));
    });

    // 앱을 새로 켤 때만 다시 채워서, 끄지 않고 쓰면 며칠 뒤 알림이 그쳤다.
    test('앱은 다음 날 돌아왔을 때와 계정이 바뀔 때 다시 채운다', () {
      final app = File('lib/core/app/app.dart').readAsStringSync();
      expect(app, contains('with NewDayOnResume'));
      expect(app, contains('refreshPracticeReminder(account)'));
      expect(app,
          contains('refreshPracticeReminder(account, accountChanged: true)'));
      expect(app, contains('_syncAccount(uid ?? guestAccountId)'));
    });
  });

  // 오늘 크래커를 다 받으면 오늘 남은 알림을 지우고 내일부터 다시 깐다
  // (5차 505). 테스트가 없었다(정리 잡 반복 460).
  group('오늘 알림 건너뛰기', () {
    // 하루 내내 한 시간마다. 오늘 창은 23:59에 끝나니 건너뛰면 내일 0시부터다.
    const allDay = PracticeReminderSettings(
        enabled: true,
        hour: 0,
        minute: 0,
        intervalMinutes: 60,
        endHour: 23,
        endMinute: 59);

    DateTime when(MethodCall call) {
      final a = args(call);
      final iso = (a['scheduledDateTimeISO8601'] ??
          (a['scheduledDate'] as Map?)?['scheduledDateTimeISO8601']) as String;
      return DateTime.parse(iso);
    }

    test('켜져 있으면 지우고 다시 까는데, 모두 내일 0시부터다', () async {
      await PracticeReminder.save(allDay);
      await PracticeReminder.saveLines(['적어 둔 문장']);
      final now = DateTime.now();
      final tomorrow = DateTime(now.year, now.month, now.day + 1);

      await skipTodayPracticeReminders('guest');

      expect(cancelledIds(), hasLength(PracticeReminder.maxPending));
      final scheduled = of('zonedSchedule').toList();
      expect(scheduled, isNotEmpty);
      for (final call in scheduled) {
        expect(when(call).isBefore(tomorrow), isFalse,
            reason: '오늘 것은 빠져야 한다: ${when(call).toLocal()}');
      }
      // 내일을 통째로 건너뛰지도 않는다.
      final first = scheduled.map(when).reduce((a, b) => a.isBefore(b) ? a : b);
      expect(first.isBefore(tomorrow.add(const Duration(days: 1))), isTrue,
          reason: '첫 알림은 내일이다: ${first.toLocal()}');
    });

    test('꺼져 있으면 알림 쪽을 건드리지 않는다', () async {
      await skipTodayPracticeReminders('guest');
      expect(calls, isEmpty);
    });
  });

  group('알림을 눌러 앱이 켜졌을 때', () {
    late List<String> went;
    late void Function(String) realGo;
    setUp(() {
      went = [];
      realGo = LocalNotificationService.go;
      LocalNotificationService.go = went.add;
    });
    tearDown(() => LocalNotificationService.go = realGo);

    Map<String, Object?> launch({required bool byNotification}) => {
          'notificationLaunchedApp': byNotification,
          'notificationResponse': {
            'notificationId': LocalNotificationService.practiceIdBase,
            'actionId': null,
            'input': null,
            'notificationResponseType': 0,
            'payload': practiceReminderPayload,
          },
        };

    test('연습 알림으로 켜졌으면 홈으로 간다', () async {
      answer = (call) => switch (call.method) {
            'initialize' => true,
            'getNotificationAppLaunchDetails' => launch(byNotification: true),
            _ => null,
          };
      await LocalNotificationService.handleLaunchByNotification();
      expect(went, [AppRoutes.dashboardPath]);
    });

    test('그냥 켠 것이면 화면을 옮기지 않는다', () async {
      answer = (call) => switch (call.method) {
            'initialize' => true,
            'getNotificationAppLaunchDetails' => launch(byNotification: false),
            _ => null,
          };
      await LocalNotificationService.handleLaunchByNotification();
      expect(went, isEmpty);
    });

    test('알아보다 실패해도 넘어지지 않는다', () async {
      answer = (call) {
        if (call.method == 'initialize') return true;
        throw PlatformException(code: 'boom');
      };
      await expectLater(
          LocalNotificationService.handleLaunchByNotification(), completes);
      expect(went, isEmpty);
    });
  });
}
