// 더보기의 지갑 카드(정리 잡 반복 421).
//
// 패롯·크래커 잔액과 광고·충전·환전 단추를 한 카드에 둔다. 테스트로 띄운
// 적이 없었다(74줄 중 1줄). 돈을 보여 주는 자리라 깨지면 조용하다: 구독
// 패롯을 빼고 적으면 '쓸 수 있는 양'보다 적게 보이고, 환전 안내의 비율이
// 환전 화면과 다르면 안내만 틀린다.
//
// 실행: flutter test test/features/settings/wallet_section_test.dart
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/intl.dart';
import 'package:parrokit/core/shared/theme/app_theme.dart';
import 'package:parrokit/core/state/provider/user_provider.dart';
import 'package:parrokit/data/models/user.dart';
import 'package:parrokit/features/settings/more/presentation/exchange_screen.dart';
import 'package:parrokit/features/settings/more/presentation/sections/ad_reward_button.dart';
import 'package:parrokit/features/settings/more/presentation/sections/wallet_section.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _User extends ChangeNotifier implements UserProvider {
  _User(this.currentUser);

  @override
  final AppUser? currentUser;

  @override
  int get coins => currentUser?.spendableParrots ?? 0;

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  Future<void> pump(WidgetTester tester, AppUser? user) async {
    tester.view.physicalSize = const Size(440, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(ChangeNotifierProvider<UserProvider>.value(
      value: _User(user),
      child: MaterialApp(
        theme: AppTheme.light,
        home: const Scaffold(body: Center(child: WalletSection())),
      ),
    ));
    await tester.pump();
  }

  testWidgets('로그인했으면 패롯 기록으로 가는 줄이 있고, 아니면 없다', (tester) async {
    await pump(tester, const AppUser(id: 'u1', parrots: 9));
    expect(find.byKey(const ValueKey('parrot-history')), findsOneWidget);
    expect(find.bySemanticsLabel('패롯 기록'), findsOneWidget);
    await pump(tester, null);
    expect(find.byKey(const ValueKey('parrot-history')), findsNothing);
  });

  testWidgets('쓸 수 있는 패롯(구독 패롯 포함)과 크래커를 천 단위로 적는다', (tester) async {
    await pump(
        tester,
        const AppUser(
            id: 'u1', parrots: 1200, subParrots: 30, crackers: 44900));

    expect(find.text('1,230'), findsOneWidget);
    expect(find.text('44,900'), findsOneWidget);
    expect(find.text('구독 패롯 30개 포함'), findsOneWidget);
  });

  testWidgets('구독 패롯이 없으면 포함 안내는 없다', (tester) async {
    await pump(tester, const AppUser(id: 'u1', parrots: 7, crackers: 0));

    expect(find.text('7'), findsOneWidget);
    expect(find.byKey(const ValueKey('wallet-sub-parrots')), findsNothing);
  });

  testWidgets('로그인 전이면 둘 다 0이다', (tester) async {
    await pump(tester, null);
    expect(find.text('0'), findsNWidgets(2));
  });

  testWidgets('? 단추는 두 재화와 환전 비율을 알려 준다', (tester) async {
    await pump(tester, const AppUser(id: 'u1'));
    await tester.tap(find.byTooltip('패롯과 크래커'));
    await tester.pumpAndSettle();

    expect(find.text('패롯과 크래커'), findsWidgets);
    // 사기 전에 알아야 하는 것(손님 눈 목록 38 '케2', 12-26).
    expect(find.textContaining('구독하면 매달 받는 패롯은 구독이 끝나면 사라져요'), findsOneWidget);
    final rate = NumberFormat.decimalPattern('ko').format(exchangeRate);
    expect(find.textContaining('패롯 1개는 크래커 $rate개예요.'), findsOneWidget);
    // 환전 화면과 같은 비율이다(지금은 1,000).
    expect(find.textContaining('크래커 1,000개'), findsOneWidget);
    // 크래커는 거의 다 공부해서 받는데 커뮤니티 이야기만 있었다(12-26).
    expect(find.textContaining('크래커는 따라 말하거나 단어를 복습하면 받아요.'), findsOneWidget);
    // 영상 만들기는 앱에서 꺼져 있다. 패롯으로 영상을 만든다고 하지 않는다(12-23).
    expect(find.textContaining('자막·음성을 만들거나'), findsOneWidget);
    expect(find.textContaining('영상'), findsNothing);

    await tester.tap(find.text('확인'));
    await tester.pumpAndSettle();
    expect(find.byType(AlertDialog), findsNothing);
  });

  testWidgets('환전을 누르면 환전 화면을 연다', (tester) async {
    await pump(tester, const AppUser(id: 'u1', parrots: 4, crackers: 44900));
    await tester.tap(find.text('환전'));
    await tester.pumpAndSettle();
    expect(find.byType(ExchangeScreen), findsOneWidget);
  });
  // 360dp 폭(삼성 기본)·글꼴 1.3배에서 '광고 보고 패롯 +3'이 한 줄로 줄여져 4dp쯤까지
  // 작아졌다(안드로이드 점검 12-20). 지갑 칸에선 두 줄로 나누고 세 단추 높이를 맞춘다.
  testWidgets('좁은 화면·큰 글꼴에서 광고 단추 글은 두 줄이고 세 단추 높이가 같다', (tester) async {
    tester.view.physicalSize = const Size(360, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(ChangeNotifierProvider<UserProvider>.value(
      value: _User(const AppUser(id: 'u1')),
      child: MaterialApp(
        theme: AppTheme.light,
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context)
              .copyWith(textScaler: const TextScaler.linear(1.3)),
          child: child!,
        ),
        home: const Scaffold(body: Center(child: WalletSection())),
      ),
    ));
    await tester.pump();

    expect(tester.takeException(), isNull);
    final twoLine = find.descendant(
      of: find.byType(AdRewardButton),
      matching: find.byWidgetPredicate(
          (w) => w is Text && (w.data ?? '').contains('\n') && w.maxLines == 2),
    );
    expect(twoLine, findsOneWidget);

    final buttons = find.byWidgetPredicate((w) => w is FilledButton);
    expect(buttons, findsNWidgets(3));
    final heights = {
      for (final e in buttons.evaluate()) e.size!.height,
    };
    expect(heights, hasLength(1), reason: '세 단추 높이: $heights');
  });

  // 글꼴 1.3 + 디스플레이 크기 가장 크게(약 316dp)에서 '충/전', '환/전'으로 한
  // 글자씩 줄이 갈렸다(안드로이드 점검 69번). 한 줄로 두고 줄인다.
  testWidgets('아주 좁은 화면·큰 글꼴에서도 충전·환전은 한 줄이다', (tester) async {
    tester.view.physicalSize = const Size(316, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(ChangeNotifierProvider<UserProvider>.value(
      value: _User(const AppUser(id: 'u1')),
      child: MaterialApp(
        theme: AppTheme.light,
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context)
              .copyWith(textScaler: const TextScaler.linear(1.3)),
          child: child!,
        ),
        home: const Scaffold(body: Center(child: WalletSection())),
      ),
    ));
    await tester.pump();

    expect(tester.takeException(), isNull);
    for (final label in ['충전', '환전']) {
      final text = tester.widget<Text>(find.text(label));
      expect(text.maxLines, 1, reason: label);
      final box = tester.getSize(find.text(label));
      // 한 줄이면 높이가 글자 두 줄만큼 되지 않는다.
      expect(box.height, lessThan(box.width), reason: '$label: $box');
    }
  });
}
