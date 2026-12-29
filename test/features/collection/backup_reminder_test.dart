// 이 기기에만 있는 클립이 생긴 사람에게 백업하라고 한 번만 알린다(12-29).
//
// 전에는 클립이 하나도 없는 사람에게도 설치 뒤 처음에 '이용 안내' 창이 떠서 자동
// 자막 정확도와 백업을 길게 설명했다. 백업은 "보관함에서 클립을 왼쪽으로 밀어…"라고
// 글로 시켰는데, 이제 단추가 바로 그 창을 연다.
//
// 실행: flutter test test/features/collection/backup_reminder_test.dart
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:parrokit/core/state/provider/clip_provider.dart';
import 'package:parrokit/features/collection/library/presentation/widgets/clip_backup_action.dart';
import 'package:parrokit/features/settings/subscription/domain/subscription_tier.dart';
import 'package:parrokit/features/settings/subscription/presentation/providers/subscription_provider.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _Clips extends ChangeNotifier implements ClipProvider {
  bool local = true;
  @override
  Future<bool> hasLocalClip() async => local;
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _Sub extends ChangeNotifier implements SubscriptionProvider {
  @override
  SubscriptionTier tier = SubscriptionTier.free;
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  late _Clips clips;
  late _Sub sub;
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    clips = _Clips();
    sub = _Sub();
  });

  final reminder = find.byKey(const ValueKey('backup-reminder'));

  Future<void> come(WidgetTester tester) async {
    await tester.pumpWidget(MultiProvider(
      providers: [
        ChangeNotifierProvider<ClipProvider>.value(value: clips),
        ChangeNotifierProvider<SubscriptionProvider>.value(value: sub),
      ],
      child: MaterialApp(
        home: Scaffold(
          body: Builder(
            builder: (context) => TextButton(
              onPressed: () => remindBackupOnce(context),
              child: const Text('홈'),
            ),
          ),
        ),
      ),
    ));
    await tester.tap(find.text('홈'));
    await tester.pumpAndSettle();
  }

  testWidgets('클립이 없으면 안 뜨고, 생기면 그때 한 번만 뜬다', (tester) async {
    clips.local = false;
    await come(tester);
    expect(reminder, findsNothing);

    clips.local = true;
    await come(tester);
    expect(reminder, findsOneWidget);
    expect(find.text(deviceOnlyClipWarning), findsOneWidget);
    // 단추가 있는 자리를 글로 알려 주지 않는다.
    expect(find.textContaining('밀어'), findsNothing);
    await tester.tap(find.text('나중에'));
    await tester.pumpAndSettle();
    expect(reminder, findsNothing);

    await come(tester);
    expect(reminder, findsNothing, reason: '두 번째부터는 안 뜬다');
  });

  testWidgets("'백업하기'를 누르면 서버와 파일 중에 고르는 창이 바로 열린다", (tester) async {
    await come(tester);
    await tester.tap(find.text('백업하기'));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('clip-backup-server')), findsOneWidget);
    expect(find.byKey(const ValueKey('clip-backup-file')), findsOneWidget);
  });

  testWidgets('구독 중이면 저절로 백업되니 알리지 않는다', (tester) async {
    sub.tier = SubscriptionTier.plus;
    await come(tester);
    expect(reminder, findsNothing);
  });

  testWidgets("예전 '이용 안내'를 본 사람에게 또 띄우지 않는다", (tester) async {
    SharedPreferences.setMockInitialValues({'tip_dialog_auto_shown_v1': true});
    await come(tester);
    expect(reminder, findsNothing);
  });
}
