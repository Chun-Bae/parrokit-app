// 패롯 기록(손님 눈 목록 37 '메2', 12-26).
//
// 서버는 패롯이 오갈 때마다 장부를 남기는데 앱에서 볼 곳이 없었다.
//
// 실행: flutter test test/features/settings/parrot_history_test.dart
import 'dart:async';
import 'dart:io';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:parrokit/core/shared/theme/app_theme.dart';
import 'package:parrokit/features/settings/more/data/parrot_history.dart';
import 'package:parrokit/features/settings/more/presentation/parrot_history_screen.dart';

void main() {
  group('장부 읽기', () {
    late FakeFirebaseFirestore firestore;
    setUp(() => firestore = FakeFirebaseFirestore());

    Future<void> add(String id, Map<String, dynamic> data, DateTime at) =>
        firestore
            .collection('users/u1/wallet_ledger')
            .doc(id)
            .set({...data, 'at': Timestamp.fromDate(at)});

    test('패롯이 오간 것만 새것부터, 구독 패롯까지 합쳐서', () async {
      await add('a', {'reason': 'ad_reward', 'parrots': 3, 'subParrots': 0},
          DateTime(2026, 12, 1));
      await add('b', {'reason': 'tts', 'parrots': -1, 'subParrots': -4},
          DateTime(2026, 12, 3));
      await add('c', {'reason': 'practice_reward', 'parrots': 0, 'crackers': 9},
          DateTime(2026, 12, 4));
      await add('d', {'reason': 'question', 'parrots': 0, 'crackers': -50},
          DateTime(2026, 12, 5));
      await add(
          'e',
          {
            'reason': 'assist_credits',
            'parrots': -3,
            'meta': {'credits': 5}
          },
          DateTime(2026, 12, 2));

      final got = await loadParrotHistory('u1', firestore: firestore);

      expect([
        for (final e in got) (e.label, e.amount)
      ], [
        ('음성 만들기', -5),
        ('뜻·발음·원문 생성 +5번', -3),
        ('광고 보상', 3),
      ]);
    });

    test('남의 것은 섞이지 않는다', () async {
      await add('a', {'reason': 'ad_reward', 'parrots': 3}, DateTime(2026));
      expect(await loadParrotHistory('u2', firestore: firestore), isEmpty);
    });
  });

  test('환전은 패롯이 늘었는지 줄었는지로 방향을 말한다', () {
    expect(parrotHistoryLabel('exchange', amount: 1), '크래커를 패롯으로 환전');
    expect(parrotHistoryLabel('exchange', amount: -1), '패롯을 크래커로 환전');
  });

  // 서버가 까닭을 하나 늘리고 여기 이름을 안 붙이면 '그 밖'으로 보인다.
  test('패롯을 바꾸는 서버의 까닭마다 이름이 있다', () {
    const crackersOnly = {
      'practice_reward',
      'level_reward',
      'question',
      'accept_answer',
      'question_expired',
    };
    final reasons = <String>{};
    for (final file in Directory('functions/src')
        .listSync()
        .whereType<File>()
        .where((f) => f.path.endsWith('.ts'))) {
      final source = file.readAsStringSync();
      if (!source.contains('from "./wallet"') &&
          !file.path.endsWith('wallet.ts')) {
        continue;
      }
      reasons.addAll(RegExp(r'^\s+reason: "([a-z_]+)",?', multiLine: true)
          .allMatches(source)
          .map((m) => m[1]!));
    }
    reasons.removeAll({...crackersOnly, 'ok'});
    expect(reasons.length, greaterThan(12), reason: '$reasons');
    for (final reason in reasons) {
      expect(parrotHistoryLabel(reason, amount: 1), isNot('그 밖'),
          reason: reason);
    }
  });

  test('날짜 이름: 오늘·어제·올해·지난해', () {
    final now = DateTime(2026, 1, 1, 9);
    expect(parrotHistoryDay(DateTime(2026, 1, 1, 1), now), '오늘');
    expect(parrotHistoryDay(DateTime(2025, 12, 31, 23), now), '어제');
    expect(parrotHistoryDay(DateTime(2025, 12, 30), now), '2025년 12월 30일');
    expect(parrotHistoryDay(DateTime(2026, 1, 3), DateTime(2026, 5)), '1월 3일');
  });

  group('화면', () {
    Future<void> pump(WidgetTester tester,
        Future<List<ParrotHistoryEntry>> Function(String) load) async {
      await tester.pumpWidget(MaterialApp(
        theme: AppTheme.light,
        home: ParrotHistoryScreen(uid: 'u1', load: load),
      ));
    }

    testWidgets('쓴 것과 돌려받은 것이 줄마다 보이고 날짜는 한 번만', (tester) async {
      final now = DateTime.now();
      await pump(
          tester,
          (_) async => [
                ParrotHistoryEntry(
                    label: '음성 만들기 실패, 돌려받음', amount: 1200, at: now),
                ParrotHistoryEntry(label: '음성 만들기', amount: -1200, at: now),
              ]);
      await tester.pump();

      expect(find.text('+1,200'), findsOneWidget);
      expect(find.text('-1,200'), findsOneWidget);
      expect(find.text('오늘'), findsOneWidget);
      expect(find.bySemanticsLabel(RegExp('패롯 1,200개 빠짐')), findsOneWidget);
    });

    testWidgets('시각은 이름과 같은 줄에 있다', (tester) async {
      await pump(
          tester,
          (_) async => [
                ParrotHistoryEntry(
                    label: '뜻·발음·원문 생성 +5번',
                    amount: -3,
                    at: DateTime(2026, 11, 25, 2, 42)),
              ]);
      await tester.pump();
      final label = tester.getRect(find.text('뜻·발음·원문 생성 +5번'));
      final time = tester.getRect(find.text('02:42'));
      expect(time.left, greaterThan(label.right));
      expect(time.center.dy, closeTo(label.center.dy, 2));
    });

    testWidgets('없으면 없다고 하고, 못 불러오면 다시 부를 수 있다', (tester) async {
      await pump(tester, (_) async => const []);
      await tester.pump();
      expect(find.text('아직 기록이 없어요'), findsOneWidget);

      await tester.pumpWidget(const SizedBox());
      var calls = 0;
      await pump(tester, (_) async {
        if (calls++ == 0) throw StateError('막힘');
        return [
          ParrotHistoryEntry(label: '광고 보상', amount: 3, at: DateTime(2026))
        ];
      });
      await tester.pump();
      expect(find.text('아직 기록이 없어요'), findsNothing);
      await tester.tap(find.text('다시 불러오기'));
      await tester.pump();
      await tester.pump();
      expect(find.text('+3'), findsOneWidget);
    });

    testWidgets('불러오는 중에 나가도 안 깨진다', (tester) async {
      final wait = Completer<List<ParrotHistoryEntry>>();
      await pump(tester, (_) => wait.future);
      await tester.pumpWidget(const SizedBox());
      wait.complete(const []);
      await tester.pump();
      expect(tester.takeException(), isNull);
    });

    testWidgets('좁은 폰과 큰 글자에서도 넘치지 않는다', (tester) async {
      tester.view.physicalSize = const Size(320, 560);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      tester.platformDispatcher.textScaleFactorTestValue = 2;
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      await pump(
          tester,
          (_) async => [
                ParrotHistoryEntry(
                    label: '자동 자막 실패, 돌려받음',
                    amount: 12345,
                    at: DateTime(2025, 3, 4)),
              ]);
      await tester.pump();
      expect(tester.takeException(), isNull);
    });
  });
}
