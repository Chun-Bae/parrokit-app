// 구독 줄과 미리보기 화면. 스토어 상품이 없어도 화면이 열리고, 심사가
// 요구하는 안내가 빠지지 않아야 한다.

import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:parrokit/core/shared/theme/components/typography/app_texts_theme.dart';
import 'package:parrokit/features/settings/subscription/domain/subscription_quota.dart';
import 'package:parrokit/features/settings/subscription/domain/subscription_state.dart';
import 'package:parrokit/features/settings/subscription/domain/subscription_tier.dart';
import 'package:parrokit/features/settings/subscription/presentation/paywall_presenter.dart';
import 'package:parrokit/features/settings/subscription/presentation/subscription_preview_sheet.dart';
import 'package:parrokit/features/settings/subscription/presentation/subscription_texts.dart';

Widget _wrap(Widget child) {
  final cs = ColorScheme.fromSeed(seedColor: Colors.blue);
  return MaterialApp(
    theme: ThemeData(
      colorScheme: cs,
      textTheme: appTextTheme(cs, isDark: false),
    ),
    home: Scaffold(body: child),
  );
}

void main() {
  group('단계 이름', () {
    test('이름과 부제가 단계에 맞는다', () {
      expect(subscriptionTierName(SubscriptionTier.free), '무료');
      expect(subscriptionTierName(SubscriptionTier.light), '라이트');
      expect(subscriptionTierName(SubscriptionTier.pro), '프로');
      expect(subscriptionRowSubtitle(SubscriptionState.free),
          '광고 없이, 매달 패롯과 자동 채우기를 더 받아요.');
      expect(
          subscriptionRowSubtitle(const SubscriptionState(
              tier: SubscriptionTier.pro, status: SubscriptionStatus.active)),
          contains('구독 중'));
    });

    // 광고가 다시 나오고 패롯이 줄었는데 까닭을 아는 자리가 없었다(쿠2, 12-26).
    test('끝난 구독은 한 달 동안 언제 끝났는지 적는다', () {
      final end = DateTime(2026, 12, 15, 9);
      final ended = SubscriptionState(periodEnd: end);
      String at(DateTime now) => subscriptionRowSubtitle(ended, now: now);
      expect(at(DateTime(2026, 12, 16)), '12월 15일에 구독이 끝났어요.');
      expect(at(DateTime(2027, 1, 3)), '2026년 12월 15일에 구독이 끝났어요.');
      expect(at(DateTime(2027, 3, 1)), '광고 없이, 매달 패롯과 자동 채우기를 더 받아요.');
      // 환불처럼 기간이 남은 채 끝나면 앞날을 '끝났어요'라고 하지 않는다.
      expect(at(DateTime(2026, 12, 1)), isNot(contains('12월 15일')));
    });

    test('밀린 결제와 해지 예약은 눌러 보지 않아도 보인다', () {
      String row(SubscriptionStatus status) => subscriptionRowSubtitle(
          SubscriptionState(
              tier: SubscriptionTier.light,
              status: status,
              periodEnd: DateTime(2026, 12, 15)),
          now: DateTime(2026, 12, 1));
      expect(row(SubscriptionStatus.grace), contains('결제가 밀렸어요'));
      expect(row(SubscriptionStatus.canceled), startsWith('12월 15일에 끝나요'));
    });

    test('광고는 무료이면서 1회 구매도 없을 때만 보여 준다', () {
      expect(showsAds(tier: SubscriptionTier.free, adsRemoved: false), isTrue);
      expect(showsAds(tier: SubscriptionTier.free, adsRemoved: true), isFalse);
      expect(showsAds(tier: SubscriptionTier.light, adsRemoved: false), isFalse);
    });
  });

  group('Paywall 고르기', () {
    // 2026-12-09부터 개발 빌드(테스트도 개발 모드다)도 진짜 Paywall을 띄운다.
    test('늘 진짜 Paywall', () {
      expect(resolvePaywallPresenter(), isA<RevenueCatPaywallPresenter>());
    });
  });

  group('미리보기 화면', () {
    testWidgets('네 단계와 혜택, 값을 보여 준다', (tester) async {
      await tester.pumpWidget(_wrap(const SubscriptionPreviewSheet()));

      expect(find.text('라이트'), findsOneWidget);
      expect(find.text('플러스'), findsOneWidget);
      expect(find.text('프로'), findsOneWidget);
      expect(find.text('맥스'), findsOneWidget);
      expect(find.text('월 ₩4,000'), findsOneWidget);
      expect(find.text('월 ₩20,000'), findsOneWidget);
      expect(find.text('매달 패롯 100개'), findsOneWidget);
      expect(find.text('서버 백업 30GB'), findsOneWidget);
      expect(find.text('예문 생성 하루 500번'), findsOneWidget);
      expect(find.text('라이트 시작하기'), findsOneWidget);
    });

    testWidgets('심사가 요구하는 안내가 빠지지 않는다', (tester) async {
      await tester.pumpWidget(_wrap(const SubscriptionPreviewSheet()));

      expect(find.text(subscriptionRenewalNotice), findsOneWidget);
      expect(find.text(subscriptionParrotNotice), findsOneWidget);
      expect(find.text(subscriptionRestoreLabel), findsOneWidget);
    });

    testWidgets('미리보기라는 것을 숨기지 않는다', (tester) async {
      await tester.pumpWidget(_wrap(const SubscriptionPreviewSheet()));
      expect(find.byKey(const ValueKey('subscription-preview-notice')),
          findsOneWidget);
    });

    testWidgets('살 수 없으니 눌리지도 않는다(5차 448)', (tester) async {
      // 370에서는 누른 뒤 까닭을 시트 안에 적었다. 그래도 파란 버튼이라
      // 살 수 있어 보였다. 이제 눌리지 않고, 까닭은 누르기 전에 보인다.
      await tester.pumpWidget(_wrap(const SubscriptionPreviewSheet()));

      for (final key in ['start-light', 'start-plus', 'start-pro', 'start-max']) {
        final button = tester.widget<FilledButton>(
            find.byKey(ValueKey(key), skipOffstage: false));
        expect(button.onPressed, isNull, reason: key);
      }
    });

    // 복원은 눌린다(5차).
    //
    // 448에서는 '시작하기'와 함께 꺼 뒀다. 그런데 위 안내는 살 상품이
    // 없다는 말이고 이 줄은 이미 산 사람에게 하는 말이다. 안내는 카드 넷
    // 위에 있어 여기까지 내려오면 화면 밖이라, 눌러도 아무 일이 없으면
    // 까닭을 알 수 없다. 복원은 상품 목록과 상관없이 부를 수 있고,
    // 찾은 것이 없으면 '복원할 구독을 찾지 못했어요'라고 말해 준다.
    testWidgets('구매 복원은 상품이 없어도 눌린다(5차)', (tester) async {
      await tester.pumpWidget(_wrap(const SubscriptionPreviewSheet()));

      final restore = tester.widget<TextButton>(
          find.byKey(const ValueKey('subscription-restore'),
              skipOffstage: false));
      expect(restore.onPressed, isNotNull);
    });

    // 토스트는 Scaffold 자리에 뜨는데 이 시트는 root navigator 위에 있다.
    // 열어 둔 채로 띄우면 결과가 시트 뒤에 가려, 눌러도 아무 일이 없는
    // 것처럼 보인다(시뮬레이터에서 로그만 남았다, 5차).
    test('복원은 시트를 닫고 부른다', () {
      final src = File(
        'lib/features/settings/subscription/presentation/'
        'subscription_preview_sheet.dart',
      ).readAsStringSync();
      final body = src.substring(src.indexOf('void _restore('));
      final pop = body.indexOf('Navigator.of(context).pop()');
      final call = body.indexOf('restorePurchases(');
      expect(pop, greaterThan(-1));
      expect(call, greaterThan(-1));
      expect(pop, lessThan(call), reason: '닫기가 먼저다');
    });

    testWidgets('준비 중이라는 안내가 단계 카드보다 위에 있다(5차 448)', (tester) async {
      await tester.pumpWidget(_wrap(const SubscriptionPreviewSheet()));

      final notice = tester.getTopLeft(
          find.byKey(const ValueKey('subscription-preview-notice')));
      final firstCard = tester.getTopLeft(
          find.byKey(const ValueKey('start-light'), skipOffstage: false));
      expect(notice.dy, lessThan(firstCard.dy));
    });

    testWidgets('눌리지 않아도 무엇이 생길지는 보인다', (tester) async {
      await tester.pumpWidget(_wrap(const SubscriptionPreviewSheet()));
      expect(find.text('라이트 시작하기'), findsOneWidget);
      expect(find.text('프로 시작하기'), findsOneWidget);
      expect(find.text(subscriptionRestoreLabel), findsOneWidget);
    });

    test('안내 글이 앱 말투다', () {
      for (final text in [
        subscriptionFreeBody,
        subscriptionRenewalNotice,
        subscriptionParrotNotice,
        subscriptionNotReadyToast,
        subscriptionPreviewNotice,
      ]) {
        expect(text, isNot(contains('습니다')), reason: text);
      }
    });
  });

  // 뜻·발음과 예문은 서로 다른 축인데, 전에는 예문만 숫자를 적고 뜻·발음은
  // '하루 한도가 늘어요'로 뭉뚱그렸다. 두 가지가 있다는 것도, 얼마나 되는지도
  // 알 수 없었다(5차 531).
  group('혜택 줄', () {
    test('두 한도를 숫자로 나눠 적는다', () {
      final light = subscriptionTiers
          .firstWhere((c) => c.tier == SubscriptionTier.light)
          .benefits;
      expect(light, contains('뜻·발음·원문 생성 하루 15번'));
      expect(light, contains('예문 생성 하루 30번'));
      expect(light, contains('한 낱말에 예문 5개까지'));
      // 숫자 없이 뭉뚱그리던 줄은 사라졌다.
      expect(light.any((l) => l.contains('한도가 늘어요')), isFalse);
    });

    test('단계마다 수가 다르다', () {
      for (final copy in subscriptionTiers) {
        expect(
          copy.benefits,
          contains('뜻·발음·원문 생성 하루 ${dailyAssistFor(copy.tier)}번'),
        );
        expect(
          copy.benefits,
          contains('예문 생성 하루 ${dailyExamplesFor(copy.tier)}번'),
        );
      }
      // 맥스가 가장 많다.
      expect(dailyAssistFor(SubscriptionTier.max), 120);
    });
  });
}
