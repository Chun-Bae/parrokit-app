// 클립 만들기 화면: 제목, 저장이 막힌 까닭, 나가기(정리 잡 반복 398).
//
// 화면 테스트가 없었다(`captioning_screen` 104줄 안 돎). 틀리면 조용하다:
// - 적어 둔 것이 있는데 묻지 않고 나간다(적은 것이 사라진다)
// - 아무것도 안 했는데 '그만둘까요?'를 묻는다
// - 저장 단추가 왜 꺼졌는지 모른다
//
// 진짜 `CaptioningProvider`(진짜 ClipProvider·메모리 DB)로 띄운다.
//
// 실행: flutter test test/features/content_studio/captioning_screen_test.dart
import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:parrokit/core/shared/theme/app_theme.dart';
import 'package:parrokit/core/state/provider/clip_provider.dart';
import 'package:parrokit/core/state/provider/user_provider.dart';
import 'package:parrokit/data/models/user.dart';
import 'package:parrokit/data/local/app_database.dart';
import 'package:parrokit/features/content-studio/captioning/domain/validators/clip_validator.dart';
import 'package:parrokit/features/content-studio/captioning/presentation/screens/captioning_screen.dart';
import 'package:parrokit/features/content-studio/hub/presentation/studio_hub_provider.dart';

class _Wallet extends ChangeNotifier implements UserProvider {
  @override
  AppUser? get currentUser => null;

  @override
  int coins = 12;

  @override
  dynamic noSuchMethod(Invocation i) =>
      throw UnsupportedError('${i.memberName}');
}

void main() {
  late AppDatabase db;
  late ClipProvider clips;

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    db = AppDatabase.withExecutor(NativeDatabase.memory());
    clips = ClipProvider(db, currentUid: () => null);
  });

  /// 화면을 띄우고 닫을 때 돌려받은 것을 적는다.
  Future<List<Object?>> open(
    WidgetTester tester, {
    bool showAppBar = true,
    String? folder,
    StudioHubProvider? hub,
    bool withOnClose = true,
  }) async {
    tester.view.physicalSize = const Size(440, 2400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final closed = <Object?>[];
    await tester.pumpWidget(MultiProvider(
      providers: [
        Provider<AppDatabase>.value(value: db),
        ChangeNotifierProvider<ClipProvider>.value(value: clips),
        ChangeNotifierProvider<UserProvider>.value(value: _Wallet()),
        if (hub != null)
          ChangeNotifierProvider<StudioHubProvider>.value(value: hub),
      ],
      child: MaterialApp(
        theme: AppTheme.light,
        home: CaptioningScreen(
          showAppBar: showAppBar,
          initialCollectionName: folder,
          onClose: withOnClose ? (result) async => closed.add(result) : null,
        ),
      ),
    ));
    for (var i = 0; i < 4; i++) {
      await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 20)));
      await tester.pump(const Duration(milliseconds: 100));
    }
    addTearDown(() async {
      await tester.pumpWidget(const SizedBox());
      await tester.runAsync(() async {
        await pumpEventQueue();
        clips.dispose();
        await db.close();
      });
    });
    return closed;
  }

  ElevatedButton saveButton(WidgetTester tester) =>
      tester.widget<ElevatedButton>(find.ancestor(
          of: find.text('저장'), matching: find.byType(ElevatedButton)));

  String? blockedReason(WidgetTester tester) {
    final found = find.byKey(const ValueKey('save-blocked-reason'));
    return found.evaluate().isEmpty ? null : tester.widget<Text>(found).data;
  }

  Future<void> back(WidgetTester tester) async {
    await tester.tap(find.byTooltip('뒤로'));
    await tester.pumpAndSettle();
  }

  Future<void> typeTitle(WidgetTester tester, String title) async {
    final field = find.descendant(
        of: find
            .ancestor(of: find.text('클립 제목 *'), matching: find.byType(Row))
            .first,
        matching: find.byType(TextField));
    await tester.enterText(field, title);
    await tester.pump();
  }

  group('처음 열었을 때', () {
    testWidgets('새 클립 제목과 남은 패롯이 보인다', (tester) async {
      await open(tester);

      expect(find.text('새 클립'), findsOneWidget);
      expect(find.text('12'), findsOneWidget);
      expect(find.text('여기를 눌러 영상 고르기'), findsOneWidget);
    });

    testWidgets('영상이 없어 저장이 꺼져 있고, 단추 아래에 까닭을 적는다', (tester) async {
      await open(tester);

      expect(saveButton(tester).onPressed, isNull);
      expect(blockedReason(tester), ClipValidator.noFileMessage);
    });

    testWidgets('허브 안에서는 화면의 앱바를 그리지 않는다', (tester) async {
      await open(tester, showAppBar: false);

      expect(find.text('새 클립'), findsNothing);
      expect(find.byTooltip('뒤로'), findsNothing);
      expect(find.text('저장'), findsOneWidget);
    });
  });

  group('나가기', () {
    testWidgets('아무것도 안 했으면 묻지 않고 닫는다', (tester) async {
      final closed = await open(tester);
      await back(tester);

      expect(find.text('편집을 그만둘까요?'), findsNothing);
      expect(closed, [null]);
    });

    // 닫을 몫(onClose)이 없고 더 돌아갈 화면도 없으면(맨 아래 화면) 아무것도
    // 하지 않는다. `context.mounted && canPop()`을 `||`로 바꿔도 통과했다(정리
    // 잡 반복 676) - 그러면 맨 아래 화면을 꺼내 빈 화면이 된다.
    testWidgets('돌아갈 화면이 없으면 닫지 않는다', (tester) async {
      await open(tester, withOnClose: false);
      await back(tester);

      expect(find.text('새 클립'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('정해 두고 들어온 폴더는 건드린 것으로 치지 않는다', (tester) async {
      final closed = await open(tester, folder: '여행');
      await back(tester);

      expect(find.text('편집을 그만둘까요?'), findsNothing);
      expect(closed, [null]);
    });

    testWidgets('제목을 적었으면 묻고, 계속 편집을 고르면 머문다', (tester) async {
      final closed = await open(tester);
      await typeTitle(tester, '도쿄 여행');
      await back(tester);

      expect(find.text('편집을 그만둘까요?'), findsOneWidget);
      expect(find.text('지금 나가면 적은 내용이 모두 사라져요.'), findsOneWidget);
      await tester.tap(find.text('계속 편집'));
      await tester.pumpAndSettle();

      expect(closed, isEmpty);
      expect(find.text('도쿄 여행'), findsOneWidget);
    });

    testWidgets('물음에 나가기를 고르면 닫는다', (tester) async {
      final closed = await open(tester);
      await typeTitle(tester, '도쿄 여행');
      await back(tester);
      await tester.tap(find.text('나가기'));
      await tester.pumpAndSettle();

      expect(closed, [null]);
    });

    testWidgets('물음을 그냥 닫으면 머문다', (tester) async {
      final closed = await open(tester);
      await typeTitle(tester, '도쿄 여행');
      await back(tester);
      await tester.tapAt(const Offset(20, 20));
      await tester.pumpAndSettle();

      expect(closed, isEmpty);
    });

    testWidgets('시스템 뒤로가기도 같은 물음을 거친다', (tester) async {
      final closed = await open(tester);
      await typeTitle(tester, '도쿄 여행');
      final popped = await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();

      expect(popped, isTrue, reason: '화면이 뒤로가기를 받아 직접 처리한다');
      expect(find.text('편집을 그만둘까요?'), findsOneWidget);
      expect(closed, isEmpty);
    });
  });

  // 허브(스튜디오 탭) 안에서 열리면, 허브가 나갈 때 물을지 정하도록 '만든 것이
  // 있는지'를 알려 준다(정리 잡 반복 485). 깨지면 적어 둔 것이 있는데 허브를
  // 묻지 않고 나가거나, 아무것도 안 했는데 묻는다.
  group('허브에 알리기', () {
    testWidgets('아무것도 안 했으면 없다고, 제목을 적으면 있다고 알린다', (tester) async {
      final hub = StudioHubProvider();
      addTearDown(hub.dispose);
      await open(tester, showAppBar: false, hub: hub);
      expect(hub.hasUnsavedWork, isFalse);

      await typeTitle(tester, '첫 클립');
      expect(hub.hasUnsavedWork, isTrue);
    });
  });
}
