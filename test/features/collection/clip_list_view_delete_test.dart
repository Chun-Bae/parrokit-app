// 보관함 클립 줄의 '지우기'(정리 잡 반복 423).
//
// 클립 파일과 기록이 사라지는 자리인데 테스트로 돈 적이 없었다(확인 창부터
// 결과 안내까지 0줄). 깨지면 조용하다: 묻지 않고 지우거나, 취소했는데 지우거나,
// 못 지웠는데 '지웠어요'라고 한다.
//
// 실행: flutter test test/features/collection/clip_list_view_delete_test.dart
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:parrokit/core/shared/theme/app_theme.dart';
import 'package:parrokit/core/shared/utils/show_toast.dart';
import 'package:parrokit/core/state/provider/clip_provider.dart';
import 'package:parrokit/data/local/app_database.dart';
import 'package:parrokit/data/models/clip_item.dart';
import 'package:parrokit/features/collection/library/presentation/providers/tag_filter_provider.dart';
import 'package:parrokit/features/collection/library/presentation/widgets/clip_list_view.dart';
import 'package:parrokit/features/collection/library/presentation/widgets/swipe_action_tile.dart';
import 'package:provider/provider.dart';

ClipItem _item(int id, String title, {String storageMode = 'local'}) =>
    ClipItem(
      clip: Clip(
        id: id,
        title: title,
        filePath: 'clips/$id.mp4',
        ownerScope: 'device',
        storageMode: storageMode,
        storageBytes: 0,
        durationMs: 6000,
      ),
      tags: const [],
      segments: const [],
    );

class _Clips extends ChangeNotifier implements ClipProvider {
  final deleted = <int>[];
  bool succeeds = true;

  @override
  Future<bool> deleteClipById(int clipId) async {
    deleted.add(clipId);
    return succeeds;
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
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

  setUp(() => clips = _Clips());

  Future<void> pump(
    WidgetTester tester,
    List<ClipItem> items, {
    String? Function(ClipItem item)? folderGoneWith,
  }) async {
    tester.view.physicalSize = const Size(440, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(MultiProvider(
      providers: [
        ChangeNotifierProvider<ClipProvider>.value(value: clips),
        ChangeNotifierProvider<TagFilterProvider>.value(value: _Tags()),
      ],
      child: MaterialApp(
        theme: AppTheme.light,
        scaffoldMessengerKey: scaffoldMessengerKey,
        home: Scaffold(body: ClipListView(
                items: items,
                onOpen: (_) {},
                folderGoneWith: folderGoneWith)),
      ),
    ));
    await tester.pumpAndSettle();
  }

  /// 그 줄을 밀어 '지우기'를 누른다.
  Future<void> swipeDelete(WidgetTester tester, String title) async {
    await tester.drag(
        find.descendant(
            of: find.byType(SwipeActionTile), matching: find.text(title)),
        const Offset(-300, 0));
    await tester.pumpAndSettle();
    final row = find.ancestor(
        of: find.text(title), matching: find.byType(SwipeActionTile));
    await tester.tap(find.descendant(of: row, matching: find.text('지우기')));
    await tester.pumpAndSettle();
  }

  testWidgets('지우기를 누르면 먼저 그 클립 이름으로 묻고, 취소하면 안 지운다', (tester) async {
    await pump(tester, [_item(1, '도쿄 타워'), _item(2, '교토 골목')]);
    await swipeDelete(tester, '교토 골목');

    expect(find.text('클립을 지울까요?'), findsOneWidget);
    expect(
        find.descendant(
            of: find.byType(AlertDialog), matching: find.text('교토 골목')),
        findsOneWidget);
    expect(clips.deleted, isEmpty, reason: '묻기 전에는 지우지 않는다');

    await tester.tap(find.widgetWithText(TextButton, '취소'));
    await tester.pumpAndSettle();
    expect(find.byType(AlertDialog), findsNothing);
    expect(clips.deleted, isEmpty);
  });

  testWidgets('영상까지 사라지고 되돌릴 수 없다고 말한다', (tester) async {
    await pump(tester, [_item(1, '도쿄 타워')]);
    await swipeDelete(tester, '도쿄 타워');
    expect(find.text('영상과 자막이 함께 사라져요.\n지우면 되돌릴 수 없어요.'), findsOneWidget);
  });

  testWidgets('서버에 백업한 클립은 서버 것도, 마지막 클립은 폴더도 사라진다고 말한다', (tester) async {
    await pump(tester, [_item(1, '도쿄 타워', storageMode: 'server')],
        folderGoneWith: (_) => '여행');
    await swipeDelete(tester, '도쿄 타워');
    expect(
        find.text("서버에 백업한 것까지 영상과 자막이 모두 사라져요.\n"
            "'여행' 폴더도 비어서 함께 사라져요.\n지우면 되돌릴 수 없어요."),
        findsOneWidget);
  });

  testWidgets('창 밖을 눌러 닫아도 안 지운다', (tester) async {
    await pump(tester, [_item(1, '도쿄 타워')]);
    await swipeDelete(tester, '도쿄 타워');
    expect(find.byType(AlertDialog), findsOneWidget);

    await tester.tapAt(const Offset(10, 10));
    await tester.pumpAndSettle();
    expect(find.byType(AlertDialog), findsNothing);
    expect(clips.deleted, isEmpty);
  });

  // 지웠다·못 지웠다는 덮개(StorageTransferOverlay)가 말한다. 전에는 덮개가
  // 사라지자마자 같은 말이 아래에 또 떴다(12-29).
  testWidgets('확인하면 그 클립만 지우고, 덮개가 한 말을 또 하지 않는다', (tester) async {
    await pump(tester, [_item(1, '도쿄 타워'), _item(2, '교토 골목')]);
    await swipeDelete(tester, '교토 골목');
    await tester.tap(find.widgetWithText(FilledButton, '지우기'));
    await tester.pumpAndSettle();

    expect(clips.deleted, [2]);
    expect(find.byType(SnackBar), findsNothing);
  });

  testWidgets('못 지웠을 때도 덮개가 한 말을 또 하지 않는다', (tester) async {
    clips.succeeds = false;
    await pump(tester, [_item(1, '도쿄 타워')]);
    await swipeDelete(tester, '도쿄 타워');
    await tester.tap(find.widgetWithText(FilledButton, '지우기'));
    await tester.pumpAndSettle();

    expect(clips.deleted, [1]);
    expect(find.byType(SnackBar), findsNothing);
  });

  testWidgets('클립이 없으면 만드는 길을 알려 준다', (tester) async {
    await pump(tester, const []);
    expect(find.text('아직 클립이 없어요'), findsOneWidget);
    expect(find.byType(SwipeActionTile), findsNothing);
  });
}
