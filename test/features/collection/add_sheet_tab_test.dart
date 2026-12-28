// 보관함 '무엇을 추가할까요?' 창에서 고른 뒤 어느 탭에 놓이는지.
//
// - 저장하면 담은 것이 보이는 탭으로 간다. 단어를 저장했는데 클립 화면이 보인 적이
//   있다(사용자 제보 2026-12-02).
// - 그냥 닫으면 보던 탭에 남는다. 전에는 고르자마자 옮겨서, 단어를 보다 '클립
//   추가'를 열고 나오면 클립 탭이었고 다음에 열어도 그 탭이었다(12-29).
//
// 실행: flutter test test/features/collection/add_sheet_tab_test.dart
import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:parrokit/core/app/config/app_config.dart';
import 'package:parrokit/core/app/router/app_routes.dart';
import 'package:parrokit/core/content/add_sentence_controller.dart';
import 'package:parrokit/core/content/my_word_store.dart';
import 'package:parrokit/core/infrastructure/services/cloud/google_drive_storage_service.dart';
import 'package:parrokit/core/shared/theme/app_theme.dart';
import 'package:parrokit/core/state/provider/clip_activity_provider.dart';
import 'package:parrokit/core/state/provider/clip_provider.dart';
import 'package:parrokit/core/state/provider/user_provider.dart';
import 'package:parrokit/data/local/app_database.dart';
import 'package:parrokit/data/models/user.dart';
import 'package:parrokit/features/collection/library/presentation/providers/tag_filter_provider.dart';
import 'package:parrokit/features/collection/shell/presentation/collection_shell_screen.dart';
import 'package:parrokit/features/collection/shell/presentation/widgets/word_collection_preview.dart';
import 'package:parrokit/features/home/dashboard/presentation/add_sentence_screen.dart';

class _Drive extends GoogleDriveStorageService {
  @override
  Future<String?> currentAccountKey() async => null;
}

class _Activity extends ChangeNotifier implements ClipActivityProvider {
  @override
  final recent6 = const [];

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _User extends ChangeNotifier implements UserProvider {
  @override
  AppUser? get currentUser => null;

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

/// 클립 만들기 화면 자리. 무엇을 돌려주고 닫을지만 정한다.
class _ClipMaker extends StatelessWidget {
  const _ClipMaker();

  @override
  Widget build(BuildContext context) => const Scaffold(body: Text('만드는 중'));
}

void main() {
  const sentence = CollectionShellScreen.sentenceTab;
  const word = CollectionShellScreen.wordTab;
  const clip = CollectionShellScreen.clipTab;

  late AppDatabase db;
  late ClipProvider clips;
  late TagFilterProvider tags;

  setUp(() {
    db = AppDatabase.withExecutor(NativeDatabase.memory());
    clips = ClipProvider(db,
        currentUid: () => null, googleDriveStorageService: _Drive());
    tags = TagFilterProvider(db);
  });

  tearDown(() async {
    AppConfig.libraryTab = 0;
    AppConfig.libraryTabChosen = false;
    CollectionShellScreen.forgetChips();
    await pumpEventQueue();
    tags.dispose();
    clips.dispose();
    await db.close();
  });

  Future<void> settle(WidgetTester tester) async {
    for (var i = 0; i < 8; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
  }

  Future<void> open(WidgetTester tester, int tab) async {
    SharedPreferences.setMockInitialValues({});
    await AppConfig.loadFromPrefs();
    AppConfig.libraryTab = tab;
    AppConfig.libraryTabChosen = true;
    tester.view
      ..physicalSize = const Size(440, 1400)
      ..devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final router = GoRouter(routes: [
      GoRoute(path: '/', builder: (_, __) => const CollectionShellScreen()),
      GoRoute(
        path: '${AppRoutes.clipsPath}/${AppRoutes.clipsCreatePath}',
        builder: (_, __) => const _ClipMaker(),
      ),
    ]);
    addTearDown(router.dispose);
    await tester.pumpWidget(MultiProvider(
      providers: [
        ChangeNotifierProvider<ClipProvider>.value(value: clips),
        ChangeNotifierProvider<TagFilterProvider>.value(value: tags),
        ChangeNotifierProvider<ClipActivityProvider>.value(value: _Activity()),
        ChangeNotifierProvider<UserProvider>.value(value: _User()),
      ],
      child: MaterialApp.router(theme: AppTheme.light, routerConfig: router),
    ));
    await settle(tester);
  }

  int shown(WidgetTester tester) =>
      tester.widget<TabBarView>(find.byType(TabBarView)).controller!.index;

  /// '+' 창에서 [title]을 고르고, 열린 [opened]를 [result]로 닫는다.
  Future<void> add(
    WidgetTester tester,
    String title,
    Type opened,
    Object? result,
  ) async {
    await tester.tap(find.byTooltip('새 항목 추가'));
    await settle(tester);
    await tester.tap(find.text(title).last);
    await settle(tester);
    Navigator.of(tester.element(find.byType(opened))).pop(result);
    await settle(tester);
  }

  for (final (title, opened, result, from, to) in [
    (
      '문장 추가',
      AddSentenceScreen,
      const AddedSentence(
          language: '영어', text: 'Take your time.', translation: '천천히 하세요.'),
      word,
      sentence,
    ),
    ('단어 추가', AddWordSheet, WordAddResult.added, sentence, word),
    ('클립 추가', _ClipMaker, true, word, clip),
  ]) {
    testWidgets('$title: 저장하면 그 탭으로 옮긴다', (tester) async {
      await open(tester, from);
      expect(shown(tester), from);
      await add(tester, title, opened, result);
      expect(shown(tester), to);
    });

    testWidgets('$title: 그냥 닫으면 보던 탭에 남고, 기억한 탭도 그대로다', (tester) async {
      await open(tester, from);
      await add(tester, title, opened, null);
      expect(shown(tester), from);
      expect(AppConfig.libraryTab, from);
    });
  }

  // 앱의 아이콘 색이 앞서서, 이 단추만 파란 바탕에 검은 더하기였다(12-29).
  testWidgets("파란 '+'의 더하기는 다른 파란 단추처럼 흰색이다", (tester) async {
    await open(tester, word);
    final plus = find.descendant(
        of: find.byTooltip('새 항목 추가'),
        matching: find.byIcon(Icons.add_rounded));
    expect(IconTheme.of(tester.element(plus)).color,
        AppTheme.light.colorScheme.onPrimary);
  });
}
