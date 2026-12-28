import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';

import 'package:parrokit/core/shared/theme/app_theme.dart';
import 'package:parrokit/core/state/provider/user_provider.dart';
import 'package:parrokit/data/models/user.dart';
import 'package:parrokit/features/settings/more/presentation/exchange_screen.dart';

class _FakeUserProvider extends ChangeNotifier implements UserProvider {
  _FakeUserProvider({this.subParrots = 0});

  final int subParrots;

  @override
  AppUser? get currentUser =>
      AppUser(id: 'u1', parrots: 4, crackers: 44900, subParrots: subParrots);

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

Future<void> _open(WidgetTester tester, {int subParrots = 0}) async {
  tester.view.physicalSize = const Size(440, 1100);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(ChangeNotifierProvider<UserProvider>.value(
    value: _FakeUserProvider(subParrots: subParrots),
    child: MaterialApp(theme: AppTheme.light, home: const ExchangeScreen()),
  ));
  await tester.pump();
}

void main() {
  testWidgets('화면 제목·버튼과 같은 말(환전)을 쓴다', (tester) async {
    await _open(tester);
    // 여기만 '교환할'이라 '환전소'·'환전하기'와 어긋났다(5차).
    expect(find.textContaining('교환할'), findsNothing);
    expect(find.text('환전할 패롯 수량'), findsOneWidget);
  });

  // 더보기의 '환전' 단추로 들어오는데 제목만 '환전소'였다(12-28).
  testWidgets('제목이 들어온 단추의 이름과 같다', (tester) async {
    await _open(tester);
    expect(find.descendant(of: find.byType(AppBar), matching: find.text('환전')),
        findsOneWidget);
    expect(find.text('환전소'), findsNothing);
    final wallet = File('lib/features/settings/more/presentation/sections/'
            'wallet_section.dart')
        .readAsStringSync();
    expect(wallet, contains("Text('환전', maxLines: 1)"));
  });

  // 전에는 '바꿀 수량을 적어 주세요.'라고 적었다. 바로 위의 '환전할 패롯 수량'
  // 칸과 같은 말이라 뺐다(군더더기 덜기, 12-28).
  testWidgets('수량을 넣기 전에는 칸 아래에 아무것도 적지 않는다', (tester) async {
    await _open(tester);
    expect(find.text('바꿀 수량을 적어 주세요.'), findsNothing);
    expect(find.byKey(const ValueKey('exchange-preview')), findsNothing);
    expect(
        tester
            .widget<ElevatedButton>(find.widgetWithText(ElevatedButton, '환전하기'))
            .onPressed,
        isNull);
  });

  // 가진 양 칸은 그림 옆에 이름이 글로 있다. 그림까지 읽으면 '패롯 패롯'이 된다.
  testWidgets('가진 양 칸의 이름을 화면 읽기가 한 번만 읽는다', (tester) async {
    final handle = tester.ensureSemantics();
    await _open(tester);
    expect(find.bySemanticsLabel('패롯'), findsNWidgets(2),
        reason: '가진 양 칸의 글 하나와 비율 줄의 그림 하나');
    expect(find.bySemanticsLabel('크래커'), findsNWidgets(2));
    handle.dispose();
  });

  testWidgets('수량을 넣으면 받을 양을 미리 보여준다', (tester) async {
    await _open(tester);
    await tester.enterText(find.byType(TextField), '2');
    await tester.pump();

    expect(find.text('받을 양: 2,000 크래커'), findsOneWidget);
  });

  testWidgets('가진 것보다 많으면 받을 양 대신 까닭을 보여준다', (tester) async {
    await _open(tester);
    await tester.enterText(find.byType(TextField), '10');
    await tester.pump();

    expect(find.text('가진 패롯보다 많아요 (보유 4)'), findsOneWidget);
  });

  testWidgets('구독 패롯이 있으면 환전할 수 없다는 것을 알린다', (tester) async {
    await _open(tester, subParrots: 100);

    expect(find.byKey(const ValueKey('exchange-sub-parrots-note')),
        findsOneWidget);
    expect(find.text('구독으로 받은 패롯 100개는 환전할 수 없어요.'), findsOneWidget);
    // 환전에 쓸 수 있는 값은 보통 패롯 그대로다.
    expect(find.text('4'), findsWidgets);
  });

  testWidgets('구독 패롯이 없으면 그 안내는 없다', (tester) async {
    await _open(tester);

    expect(
        find.byKey(const ValueKey('exchange-sub-parrots-note')), findsNothing);
  });

  // 칩은 값을 갈아 끼우지 않고 더한다(5차 566, 사용자 요청).
  testWidgets('칩을 두 번 누르면 쌓인다', (tester) async {
    await _open(tester);

    // 이 가짜 지갑은 패롯이 4개다. +5는 막혀 있으니 +1을 쌓아 본다.
    await tester.tap(find.text('+1'));
    await tester.pump();
    expect(
        tester.widget<TextField>(find.byType(TextField)).controller!.text, '1');

    await tester.tap(find.text('+1'));
    await tester.pump();

    final field = tester.widget<TextField>(find.byType(TextField));
    expect(field.controller!.text, '2');
  });

  testWidgets("'전부'는 더하지 않고 가진 것을 채운다", (tester) async {
    await _open(tester);

    await tester.tap(find.text('+1'));
    await tester.pump();
    await tester.tap(find.text('전부'));
    await tester.pump();

    // 가진 패롯 4개를 그대로 채운다. 1 + 4가 아니다.
    final field = tester.widget<TextField>(find.byType(TextField));
    expect(field.controller!.text, '4');
  });

  // 환전 비율은 한 곳(`exchangeRate`)이고 서버와 같다(정리 잡 반복 417).
  // 전에는 크래커 칩(1,000·5,000·10,000)·'전부'의 단위·지갑 안내가 1000을
  // 따로 적고 있었다.
  group('환전 비율', () {
    test('서버와 같다', () {
      final server = File('functions/src/wallet.ts').readAsStringSync();
      final match = RegExp(r'export const CRACKERS_PER_PARROT = (\d+);')
          .firstMatch(server);
      expect(match, isNotNull, reason: '서버 상수 이름이 바뀌었다');
      expect(exchangeRate, int.parse(match!.group(1)!));
    });

    testWidgets('크래커 칩은 비율의 1·5·10배이고, 전부는 비율 단위로 내린다', (tester) async {
      await _open(tester);
      await tester.tap(find.text('크래커 → 패롯'));
      await tester.pump();

      for (final n in [1, 5, 10]) {
        expect(
            find.text('+${n * exchangeRate}'.replaceAllMapped(
                RegExp(r'(\d)(?=(\d{3})+$)'), (m) => '${m[1]},')),
            findsOneWidget,
            reason: '$n배');
      }

      // 가짜 지갑은 크래커 44,900개다. 비율 단위로 내려 44,000을 채운다.
      await tester.tap(find.text('전부'));
      await tester.pump();
      expect(tester.widget<TextField>(find.byType(TextField)).controller!.text,
          '${(44900 ~/ exchangeRate) * exchangeRate}');
    });

    test('환전 화면은 비율 선언 말고 1000을 적지 않는다', () {
      // 값이 같아 화면으로는 안 보인다. 비율을 바꿀 때 한 곳만 바뀌는 것을 막는다.
      final code =
          File('lib/features/settings/more/presentation/exchange_screen.dart')
              .readAsLinesSync()
              .where((l) => !l.trimLeft().startsWith('//'))
              .where((l) => !l.startsWith('const exchangeRate ='))
              .join('\n');
      expect(RegExp(r'\b1000\b').hasMatch(code), isFalse);
    });

    test('지갑 안내도 같은 값을 쓴다', () {
      final wallet = File(
              'lib/features/settings/more/presentation/sections/wallet_section.dart')
          .readAsStringSync();
      expect(wallet, contains('_count.format(exchangeRate)'));
      expect(wallet, isNot(contains('1,000 크래커')));
    });
  });
}
