// 클립만 있던 옛 앱(1.0.5)에서 업데이트한 사람의 보관함(손님 눈 목록 29 '누2',
// 12-26).
//
// 보관함은 처음에 문장 탭으로 열린다. 담아 둔 것이 클립뿐인 사람은 텅 빈 문장
// 탭을 보고 클립이 사라진 줄 알 수 있었다. 아직 탭을 고른 적이 없고 클립이 있으면
// 클립 탭으로 연다. 한 번이라도 고르면 그 뒤로는 고른 탭이다.
//
// 실행: flutter test test/features/collection/library_first_tab_test.dart
import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:parrokit/core/app/config/app_config.dart';
import 'package:parrokit/core/infrastructure/services/cloud/google_drive_storage_service.dart';
import 'package:parrokit/core/shared/theme/app_theme.dart';
import 'package:parrokit/core/state/provider/clip_activity_provider.dart';
import 'package:parrokit/core/state/provider/clip_provider.dart';
import 'package:parrokit/core/state/provider/user_provider.dart';
import 'package:parrokit/data/local/app_database.dart';
import 'package:parrokit/data/models/user.dart';
import 'package:parrokit/features/collection/library/presentation/providers/tag_filter_provider.dart';
import 'package:parrokit/features/collection/shell/presentation/collection_shell_screen.dart';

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

void main() {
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
    CollectionShellScreen.requestedTab.value = null;
    await pumpEventQueue();
    tags.dispose();
    clips.dispose();
    await db.close();
  });

  Future<void> keepClip() => db.into(db.clips).insert(ClipsCompanion.insert(
      title: '옛 클립', filePath: 'media/a.mp4', durationMs: 1000));

  /// 앱을 켜고 보관함을 연다. 고른 탭을 돌려준다.
  Future<int> open(WidgetTester tester, Map<String, Object> saved) async {
    SharedPreferences.setMockInitialValues(saved);
    await AppConfig.loadFromPrefs();
    tester.view
      ..physicalSize = const Size(440, 1000)
      ..devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(MultiProvider(
      providers: [
        ChangeNotifierProvider<ClipProvider>.value(value: clips),
        ChangeNotifierProvider<TagFilterProvider>.value(value: tags),
        ChangeNotifierProvider<ClipActivityProvider>.value(value: _Activity()),
        ChangeNotifierProvider<UserProvider>.value(value: _User()),
      ],
      child: MaterialApp(
          theme: AppTheme.light, home: const CollectionShellScreen()),
    ));
    for (var i = 0; i < 6; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
    return tester.widget<TabBarView>(find.byType(TabBarView)).controller!.index;
  }

  // 옛 앱(1.0.5)이 남겨 둔 설정. 보관함 탭 이름은 없다.
  const oldApp = <String, Object>{
    'hasSeenIntro': true,
    'autoNext': true,
    'repeatAll': false,
    'segmentLoop': false,
    'themeMode': 1,
  };

  testWidgets('옛 앱에서 클립을 담아 둔 사람은 클립 탭으로 열고, 그 뒤로 기억한다', (tester) async {
    await keepClip();
    expect(await open(tester, oldApp), CollectionShellScreen.clipTab);
    final saved = await SharedPreferences.getInstance();
    expect(saved.getInt('libraryTab'), CollectionShellScreen.clipTab);
  });

  testWidgets('클립이 없으면 문장 탭이다', (tester) async {
    expect(await open(tester, oldApp), CollectionShellScreen.sentenceTab);
  });

  testWidgets('탭을 고른 적이 있으면 클립이 있어도 고른 탭이다', (tester) async {
    await keepClip();
    expect(await open(tester, {...oldApp, 'libraryTab': 0}),
        CollectionShellScreen.sentenceTab);
  });
}
