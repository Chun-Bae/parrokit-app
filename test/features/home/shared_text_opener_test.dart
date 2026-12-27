// 공유로 받은 글로 문장 추가 창 열기(사용자 요청 2026-12-25).
//
// 실행: flutter test test/features/home/shared_text_opener_test.dart
import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:parrokit/core/app/config/app_config.dart';
import 'package:parrokit/core/content/my_sentence_store.dart';
import 'package:parrokit/core/content/cloud_sentence_assist.dart';
import 'package:parrokit/core/shared/utils/shared_text.dart';
import 'package:parrokit/core/shared/utils/show_toast.dart';
import 'package:parrokit/features/home/dashboard/presentation/add_sentence_screen.dart';
import 'package:parrokit/features/home/dashboard/presentation/widgets/shared_text_opener.dart';
import 'package:parrokit/features/settings/subscription/presentation/providers/subscription_provider.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _NoAssist extends ChangeNotifier implements CloudSentenceAssist {
  @override
  int? get dailyLimit => null;
  @override
  int? get remainingToday => null;
  @override
  int? get assistCredits => null;

  @override
  Future<void> refreshUsage() async {}

  @override
  dynamic noSuchMethod(Invocation invocation) => null;
}

void main() {
  /// 안드로이드 쪽이 들고 있는 글.
  String? waiting;
  final messenger =
      TestWidgetsFlutterBinding.ensureInitialized().defaultBinaryMessenger;

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    MySentenceStore.cloud = null;
    AppConfig.homeLanguage = '영어';
    waiting = null;
    messenger.setMockMethodCallHandler(sharedTextChannel, (call) async {
      if (call.method != 'take') return null;
      final text = waiting;
      waiting = null;
      return text;
    });
  });

  Future<void> pump(WidgetTester tester) async {
    await tester.pumpWidget(MultiProvider(
      providers: [
        ChangeNotifierProvider<SubscriptionProvider>.value(
            value: SubscriptionProvider(firestore: FakeFirebaseFirestore())),
        ChangeNotifierProvider<CloudSentenceAssist?>.value(value: _NoAssist()),
      ],
      child: MaterialApp(
        scaffoldMessengerKey: scaffoldMessengerKey,
        home: Scaffold(
          body: SharedTextOpener(
              inbox: SharedTextInbox(), child: const Text('앱 화면')),
        ),
      ),
    ));
    // 첫 프레임 뒤에 채널로 물어보므로, 답이 온 다음 한 번 더 그린다.
    await tester.pumpAndSettle();
    await tester.pump(const Duration(milliseconds: 10));
    await tester.pumpAndSettle();
  }

  /// 앱이 떠 있을 때 공유가 온 것.
  Future<void> share(WidgetTester tester, String text) async {
    waiting = text;
    await messenger.handlePlatformMessage(
        sharedTextChannel.name,
        sharedTextChannel.codec.encodeMethodCall(const MethodCall('arrived')),
        (_) {});
    await tester.pumpAndSettle();
  }

  String field(WidgetTester tester, String key) =>
      tester.widget<TextField>(find.byKey(ValueKey(key))).controller!.text;

  testWidgets('켜기 전에 와 있던 글로 창이 열리고, 추가하면 내 문장이 된다', (tester) async {
    waiting = '"See you tomorrow."\n https://example.com';
    await pump(tester);
    expect(field(tester, 'sentence-text'), 'See you tomorrow.');

    await tester.enterText(
        find.byKey(const ValueKey('sentence-translation')), '내일 봐요.');
    await tester.pump();
    await tester.tap(find.byKey(const ValueKey('save-sentence')));
    await tester.pumpAndSettle();
    final mine = await MySentenceStore.load('guest');
    expect(mine.single.text, 'See you tomorrow.');
    expect(mine.single.language, '영어');
  });

  testWidgets('떠 있는 동안 와도 열리고, 글자에 맞는 언어로 연다', (tester) async {
    await pump(tester);
    expect(find.byKey(const ValueKey('sentence-text')), findsNothing);
    await share(tester, 'また明日ね。');
    expect(field(tester, 'sentence-text'), 'また明日ね。');
    expect(find.text('일본어'), findsOneWidget);
  });

  testWidgets('창이 떠 있는 동안만 뒤의 클립에 멈추라고 알린다', (tester) async {
    await pump(tester);
    expect(sharedTextWindowOpen.value, isFalse);
    await share(tester, 'See you tomorrow.');
    expect(sharedTextWindowOpen.value, isTrue);

    Navigator.of(tester.element(find.byKey(const ValueKey('sentence-text'))))
        .pop();
    await tester.pumpAndSettle();
    expect(sharedTextWindowOpen.value, isFalse);
  });

  testWidgets('한국어는 뜻 칸에 넣는다', (tester) async {
    await pump(tester);
    await share(tester, '내일 봐요.');
    expect(field(tester, 'sentence-text'), isEmpty);
    expect(field(tester, 'sentence-translation'), '내일 봐요.');
  });

  // 전에는 200자에서 말없이 잘려, 뒷문장을 담으려던 사람은 왜 안 보이는지
  // 몰랐다(손님 눈 목록 21 '다2', 12-25).
  testWidgets('긴 글이면 앞부분만 가져왔다고 말하고, 고치면 그 말이 사라진다', (tester) async {
    await pump(tester);
    await share(tester, 'We walked to the station. ' * 12);
    expect(field(tester, 'sentence-text').length, lessThanOrEqualTo(200));
    expect(find.text(sharedTextCutMessage), findsOneWidget);

    await tester.enterText(
        find.byKey(const ValueKey('sentence-text')), 'We walked.');
    await tester.pump();
    expect(find.text(sharedTextCutMessage), findsNothing);
  });

  testWidgets('긴 한국어 글은 뜻 칸 아래에서 말한다', (tester) async {
    await pump(tester);
    await share(tester, '우리는 역까지 걸어갔어요. ' * 20);
    expect(field(tester, 'sentence-text'), isEmpty);
    expect(find.text(sharedTextCutMessage), findsOneWidget);
  });

  testWidgets('짧은 글에는 그 말이 없다', (tester) async {
    await pump(tester);
    await share(tester, 'See you tomorrow.');
    expect(find.text(sharedTextCutMessage), findsNothing);
  });

  testWidgets('주소만 오면 창을 열지 않고 말한다', (tester) async {
    await pump(tester);
    await share(tester, 'https://example.com/a');
    expect(find.byKey(const ValueKey('sentence-text')), findsNothing);
    expect(find.text(sharedTextEmptyMessage), findsOneWidget);
  });

  testWidgets('문장 추가에서 쓰다 만 글은 공유로 연 창을 닫아도 남아 있다', (tester) async {
    const kept = '{"accountId":"","draft":{"language":"영어","text":"half",'
        '"translation":"","pronunciation":""}}';
    SharedPreferences.setMockInitialValues({'write_draft.sentence': kept});
    await pump(tester);
    await share(tester, 'Hello there.');
    expect(field(tester, 'sentence-text'), 'Hello there.');
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    await tester.tap(find.text('버리기'));
    await tester.pumpAndSettle();
    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getString('write_draft.sentence'), kept);
  });

  testWidgets('받는 쪽이 없는 기기에서도 앱 화면은 그대로다', (tester) async {
    messenger.setMockMethodCallHandler(sharedTextChannel, null);
    await pump(tester);
    expect(find.text('앱 화면'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
