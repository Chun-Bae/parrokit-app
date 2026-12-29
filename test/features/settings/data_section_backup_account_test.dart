// 더보기 '데이터' 칸의 백업이 **보는 계정**의 문장을 담는지(정리 잡 반복 413).
//
// 이 칸은 백업할 때 로그인했으면 그 계정, 아니면 손님(`guest`)을 넘긴다
// (`_runBackup`). 반복 408에서 그 손님 기본값을 `''`로 바꿔도 테스트가
// 통과했다. 계정을 잘못 넘기면 백업 파일에 **문장이 빠진다** - 백업은 다 된 것
// 처럼 끝난다. 알게 되는 것은 되돌릴 때다.
//
// 고르기 창 → 진행 창 → 진짜 `BackupService.createBackup`까지 돌린다. 파일은
// 가짜 폴더에 쓴다. FileSaver가 macOS에서만 다운로드 폴더에 쓴다.
//
// 실행: flutter test test/features/settings/data_section_backup_account_test.dart
import 'dart:convert';
import 'dart:io';

import 'package:archive/archive.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:parrokit/core/content/my_sentence_store.dart';
import 'package:parrokit/core/content/study_data_transfer.dart';
import 'package:parrokit/core/infrastructure/services/cache_service.dart';
import 'package:parrokit/core/shared/theme/app_theme.dart';
import 'package:parrokit/core/shared/utils/show_toast.dart';
import 'package:parrokit/core/state/provider/clip_provider.dart';
import 'package:parrokit/core/state/provider/user_provider.dart';
import 'package:parrokit/data/models/user.dart';
import 'package:parrokit/features/settings/more/presentation/sections/data_section.dart';
import 'package:path_provider_platform_interface/path_provider_platform_interface.dart';
import 'package:plugin_platform_interface/plugin_platform_interface.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _Paths extends PathProviderPlatform with MockPlatformInterfaceMixin {
  _Paths(this.root);
  final String root;
  @override
  Future<String?> getTemporaryPath() async => '$root/Caches';
  @override
  Future<String?> getApplicationDocumentsPath() async => '$root/docs';
  @override
  Future<String?> getDownloadsPath() async => '$root/downloads';
}

class _Clips extends ChangeNotifier implements ClipProvider {
  @override
  int cachedRemoteClipCount = 0;
  @override
  int cachedRemoteStorageUsedBytes = 0;
  @override
  bool get hasGoogleDriveLinked => false;
  @override
  Future<void> refreshStorageUsage() async {}

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _User extends ChangeNotifier implements UserProvider {
  @override
  AppUser? get currentUser => const AppUser(id: 'me');

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  late Directory root;

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    root = await Directory.systemTemp.createTemp('data_backup');
    for (final dir in ['Caches', 'docs', 'downloads']) {
      Directory('${root.path}/$dir').createSync();
    }
    PathProviderPlatform.instance = _Paths(root.path);
    CacheService.instance.sizeBytes.value = null;
  });

  tearDown(() async {
    CacheService.instance.sizeBytes.value = null;
    await root.delete(recursive: true);
  });

  Future<void> settle(WidgetTester tester, bool Function() done) async {
    for (var i = 0; i < 600 && !done(); i++) {
      await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 10)));
      await tester.pump();
    }
    expect(done(), isTrue, reason: '일이 끝나지 않았다');
  }

  /// 문장만 골라 백업하고, 만든 zip의 study 파일 글을 돌려준다.
  Future<String> backupSentences(WidgetTester tester,
      {required bool signedIn}) async {
    tester.view.physicalSize = const Size(800, 1600);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    Widget app = MaterialApp(
      theme: AppTheme.light,
      scaffoldMessengerKey: scaffoldMessengerKey,
      home: const Scaffold(body: SingleChildScrollView(child: DataSection())),
    );
    if (signedIn) {
      app = ChangeNotifierProvider<UserProvider>.value(
          value: _User(), child: app);
    }
    await tester.pumpWidget(ChangeNotifierProvider<ClipProvider>.value(
        value: _Clips(), child: app));
    // 전에는 이 칸이 뜨자마자 임시 파일을 쟀다. 그 숫자를 '저장 용량' 창으로
    // 옮겨서 여기서는 재지 않는다(군더더기 덜기, 12-28).
    await tester.pump();

    await tester.tap(find.text('백업'));
    await tester.pumpAndSettle();
    // 클립은 빼고 문장·단어만.
    await tester.tap(find.byKey(const ValueKey('backup-part-clips')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('backup-parts-confirm')));
    // 백업은 묻지 않고 바로 시작한다(12-28). 도는 표시가 있어 settle은 못 쓴다.
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.text('백업 시작'), findsNothing);
    await settle(tester, () => find.text('백업했어요.').evaluate().isNotEmpty);

    final zips = Directory('${root.path}/downloads')
        .listSync()
        .whereType<File>()
        .where((f) => f.path.endsWith('.zip'));
    final archive = ZipDecoder().decodeBytes(zips.single.readAsBytesSync());
    final study = archive.files.firstWhere((f) => f.name == studyDataFileName);
    return utf8.decode(study.content as List<int>);
  }

  final macOnly = Platform.isMacOS ? null : 'FileSaver가 macOS에서만 다운로드 폴더에 쓴다';

  testWidgets('로그인 안 했으면 손님 문장을 담는다', (tester) async {
    await tester.runAsync(() => MySentenceStore.add('guest',
        language: '영어', text: 'Guest backup line'));

    final study = await backupSentences(tester, signedIn: false);

    expect(study, contains('Guest backup line'));
  }, skip: macOnly != null);

  testWidgets('로그인했으면 그 계정 문장을 담고 손님 몫은 안 담는다', (tester) async {
    await tester.runAsync(() async {
      await MySentenceStore.add('me', language: '영어', text: 'My backup line');
      await MySentenceStore.add('guest', language: '영어', text: 'Guest only');
    });

    final study = await backupSentences(tester, signedIn: true);

    expect(study, contains('My backup line'));
    expect(study, isNot(contains('Guest only')));
  }, skip: macOnly != null);
}
