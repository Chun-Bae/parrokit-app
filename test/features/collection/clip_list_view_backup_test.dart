// 보관함 클립 줄의 '백업'(정리 잡 반복 490).
//
// 줄을 밀어 '백업'을 누르면 구독자면 서버로 옮기고 목록을 다시 읽고 알린다.
// 이미 서버에 있으면 알려만 주고, 구독 중이 아니면 지킬 길 두 가지를 보여 준다.
// 백업 규칙(`clip_backup_action_test`)은 묶여 있지만 이 줄에서 그것을 잇는
// `_backUpClip`은 한 줄도 안 돌았다.
//
// 실행: flutter test test/features/collection/clip_list_view_backup_test.dart
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:parrokit/features/settings/more/presentation/widgets/backup_progress_dialog.dart';
import 'package:parrokit/core/domain/collection_clip/data/constants/clip_storage_constants.dart';
import 'package:parrokit/core/shared/theme/app_theme.dart';
import 'package:parrokit/core/shared/utils/show_toast.dart';
import 'package:parrokit/core/state/provider/clip_provider.dart';
import 'package:parrokit/data/local/app_database.dart';
import 'package:parrokit/data/models/clip_item.dart';
import 'package:parrokit/features/collection/library/presentation/providers/tag_filter_provider.dart';
import 'package:parrokit/features/collection/library/presentation/widgets/clip_backup_action.dart';
import 'package:parrokit/features/collection/library/presentation/widgets/clip_list_view.dart';
import 'package:parrokit/features/collection/library/presentation/widgets/swipe_action_tile.dart';
import 'package:parrokit/features/settings/subscription/domain/subscription_tier.dart';
import 'package:parrokit/features/settings/subscription/presentation/paywall_presenter.dart';
import 'package:parrokit/features/settings/subscription/presentation/providers/subscription_provider.dart';
import 'package:provider/provider.dart';

ClipItem _item(int id, String title, String mode, {bool onDevice = true}) =>
    ClipItem(
      onDevice: onDevice,
      clip: Clip(
        id: id,
        title: title,
        filePath: 'clips/$id.mp4',
        ownerScope: 'device',
        storageMode: mode,
        storageBytes: 0,
        durationMs: 6000,
      ),
      tags: const [],
      segments: const [],
    );

class _Clips extends ChangeNotifier implements ClipProvider {
  final calls = <String>[];
  bool moveSucceeds = true;

  @override
  int? selectedCollectionId = 4;

  @override
  Future<bool> moveClipToServer(int clipId) async {
    calls.add('move $clipId');
    return moveSucceeds;
  }

  @override
  Future<void> keepOnDevice(Iterable<int> clipIds) async =>
      calls.add('keep ${clipIds.join(',')}');

  @override
  Future<void> selectCollection(int? collectionId) async =>
      calls.add('select $collectionId');

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _Sub extends ChangeNotifier implements SubscriptionProvider {
  _Sub(this.tier);
  @override
  SubscriptionTier tier;

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _Paywall implements PaywallPresenter {
  int shown = 0;
  @override
  Future<void> show(BuildContext context) async => shown++;
}

class _Tags extends ChangeNotifier implements TagFilterProvider {
  @override
  int get resultsVersion => 0;
  @override
  bool get isLoading => false;

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  late _Clips clips;
  late int opened;

  setUp(() {
    clips = _Clips();
    opened = 0;
  });

  Future<void> pump(WidgetTester tester, ClipItem item,
      {SubscriptionTier tier = SubscriptionTier.plus}) async {
    tester.view.physicalSize = const Size(440, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(MultiProvider(
      providers: [
        ChangeNotifierProvider<ClipProvider>.value(value: clips),
        ChangeNotifierProvider<TagFilterProvider>.value(value: _Tags()),
        ChangeNotifierProvider<SubscriptionProvider>.value(value: _Sub(tier)),
      ],
      child: MaterialApp(
        theme: AppTheme.light,
        scaffoldMessengerKey: scaffoldMessengerKey,
        home: Scaffold(
            body: ClipListView(items: [item], onOpen: (_) => opened++)),
      ),
    ));
    await tester.pumpAndSettle();
  }

  Future<void> swipeBackup(WidgetTester tester, String title) async {
    await tester.drag(
        find.descendant(
            of: find.byType(SwipeActionTile), matching: find.text(title)),
        const Offset(-300, 0));
    await tester.pumpAndSettle();
    await tester.tap(find.text('백업'));
    await tester.pumpAndSettle();
  }

  testWidgets('구독 중이면 서버로 옮기고, 보던 폴더를 다시 읽고, 백업했다고 알린다', (tester) async {
    await pump(
        tester, _item(7, '도쿄 타워', ClipStorageConstants.storageModeLocal));
    await swipeBackup(tester, '도쿄 타워');
    expect(clips.calls, ['move 7', 'select 4']);
    expect(find.text(backupDoneMessage(1)), findsOneWidget);
  });

  // 백업과 지우기는 줄을 밀어야만 나왔다(손님 눈 목록 32 '으2').
  testWidgets('밀지 않고 메뉴 단추를 눌러도 백업한다', (tester) async {
    await pump(
        tester, _item(7, '도쿄 타워', ClipStorageConstants.storageModeLocal));
    final row =
        tester.state<SwipeActionTileState>(find.byType(SwipeActionTile));
    await tester.tap(find.byTooltip('클립 메뉴'));
    await tester.pumpAndSettle();
    expect(row.isOpen, isTrue);
    await tester.tap(find.text('백업'));
    await tester.pumpAndSettle();
    expect(clips.calls, ['move 7', 'select 4']);
  });

  testWidgets('메뉴 단추를 한 번 더 누르거나 줄을 누르면 닫히기만 한다', (tester) async {
    await pump(
        tester, _item(7, '도쿄 타워', ClipStorageConstants.storageModeLocal));
    final row =
        tester.state<SwipeActionTileState>(find.byType(SwipeActionTile));
    for (final close in [
      () => tester.tap(find.byTooltip('클립 메뉴')),
      () => tester.tapAt(
          tester.getCenter(find.byTooltip('클립 메뉴')) - const Offset(60, 0)),
    ]) {
      await tester.tap(find.byTooltip('클립 메뉴'));
      await tester.pumpAndSettle();
      expect(row.isOpen, isTrue);
      await close();
      await tester.pumpAndSettle();
      expect(row.isOpen, isFalse);
    }
    expect(opened, 0);
  });

  testWidgets('서버에만 있는 클립은 백업 대신 받기가 나온다', (tester) async {
    await pump(
        tester,
        _item(7, '도쿄 타워', ClipStorageConstants.storageModeServer,
            onDevice: false));
    expect(find.text('서버에만'), findsOneWidget);
    expect(find.text('백업'), findsNothing);
    await tester.tap(find.byTooltip('클립 메뉴'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('받기'));
    await tester.pumpAndSettle();
    expect(clips.calls, ['keep 7']);
    final row =
        tester.state<SwipeActionTileState>(find.byType(SwipeActionTile));
    expect(row.isOpen, isFalse);
  });

  testWidgets('이미 서버에 있으면 옮기지 않고 알려만 준다', (tester) async {
    await pump(
        tester, _item(7, '도쿄 타워', ClipStorageConstants.storageModeServer));
    await swipeBackup(tester, '도쿄 타워');
    expect(clips.calls, isEmpty);
    expect(find.text(backupAlreadyDoneMessage), findsOneWidget);
  });

  // 전에는 구독하라는 띠만 떠서, 파일로 백업하는 길을 알 수 없었다
  // (손님 눈 목록 36 '네2', 12-26).
  testWidgets('구독 중이 아니면 옮기지 않고 지킬 길 두 가지를 보여 준다', (tester) async {
    await pump(tester, _item(7, '도쿄 타워', ClipStorageConstants.storageModeLocal),
        tier: SubscriptionTier.free);
    await swipeBackup(tester, '도쿄 타워');
    expect(clips.calls, isEmpty);
    expect(find.text(deviceOnlyClipTitle), findsOneWidget);
    expect(find.text(deviceOnlyClipWarning), findsOneWidget);
    expect(find.byKey(const ValueKey('clip-backup-server')), findsOneWidget);
    expect(find.byKey(const ValueKey('clip-backup-file')), findsOneWidget);
  });

  testWidgets('파일로 백업은 클립만 고른 채 백업 창을 연다', (tester) async {
    await pump(tester, _item(7, '도쿄 타워', ClipStorageConstants.storageModeLocal),
        tier: SubscriptionTier.free);
    await swipeBackup(tester, '도쿄 타워');
    await tester.tap(find.byKey(const ValueKey('clip-backup-file')));
    await tester.pumpAndSettle();

    expect(find.text(deviceOnlyClipTitle), findsNothing);
    bool on(String part) => tester
        .widget<CheckboxListTile>(find.byKey(ValueKey('backup-part-$part')))
        .value!;
    expect([on('sentences'), on('words'), on('clips')], [false, false, true]);
    await tester.tap(find.byKey(const ValueKey('backup-parts-confirm')));
    // 백업은 묻지 않고 바로 시작한다(12-28). 도는 표시가 있어 settle은 못 쓴다.
    for (var i = 0; i < 5; i++) {
      await tester.pump(const Duration(milliseconds: 200));
    }
    expect(find.byType(BackupProgressDialog), findsOneWidget);
    expect(find.text('백업 시작'), findsNothing);
  });

  testWidgets('서버에 백업은 구독 화면을 연다', (tester) async {
    final paywall = _Paywall();
    await tester.pumpWidget(ChangeNotifierProvider<SubscriptionProvider>.value(
      value: _Sub(SubscriptionTier.free),
      child: MaterialApp(
        theme: AppTheme.light,
        home: Scaffold(
          body: Builder(
            builder: (context) => TextButton(
              onPressed: () => ensureBackupAllowed(context, presenter: paywall),
              child: const Text('백업'),
            ),
          ),
        ),
      ),
    ));
    await tester.tap(find.text('백업'));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('clip-backup-server')));
    await tester.pumpAndSettle();
    expect(paywall.shown, 1);
    expect(find.text(deviceOnlyClipTitle), findsNothing);
  });

  testWidgets('옮기지 못하면 목록을 다시 읽지도, 백업했다고 하지도 않는다', (tester) async {
    clips.moveSucceeds = false;
    await pump(
        tester, _item(7, '도쿄 타워', ClipStorageConstants.storageModeLocal));
    await swipeBackup(tester, '도쿄 타워');
    expect(clips.calls, ['move 7']);
    expect(find.text(backupDoneMessage(1)), findsNothing);
  });
}
