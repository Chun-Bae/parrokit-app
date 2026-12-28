// 더보기 '불러오기': 백업 파일을 먼저 고르고, 그 안에 든 것만 고르게 한다(12-29).
//
// 전에는 무엇을 불러올지 먼저 고르고, 네 문단짜리 창에서 '불러오기 시작'을 또
// 눌러야 파일을 골랐다. 그 창에서 취소해도 '새로 들어온 문장과 단어는 없어요.'가
// 떴다.
//
// 파일 고르기와 앱 다시 켜기만 가짜다. 백업 파일은 앱의 압축 함수로 만든다.
//
// 실행: flutter test test/features/settings/data_section_restore_test.dart
import 'dart:io';

import 'package:archive/archive.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:parrokit/core/content/my_sentence_store.dart';
import 'package:parrokit/core/content/study_data_transfer.dart';
import 'package:parrokit/core/infrastructure/services/backup_service.dart';
import 'package:parrokit/core/shared/theme/app_theme.dart';
import 'package:parrokit/core/shared/utils/show_toast.dart';
import 'package:parrokit/core/state/provider/clip_provider.dart';
import 'package:parrokit/features/settings/more/presentation/sections/data_section.dart';
import 'package:parrokit/features/settings/more/presentation/widgets/backup_parts_sheet.dart';
import 'package:parrokit/features/settings/more/presentation/widgets/backup_progress_dialog.dart';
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
}

class _Picker extends FilePicker with MockPlatformInterfaceMixin {
  String? path;
  @override
  Future<FilePickerResult?> pickFiles({
    String? dialogTitle,
    String? initialDirectory,
    FileType type = FileType.any,
    List<String>? allowedExtensions,
    Function(FilePickerStatus)? onFileLoading,
    bool allowCompression = false,
    int compressionQuality = 0,
    bool allowMultiple = false,
    bool withData = false,
    bool withReadStream = false,
    bool lockParentWindow = false,
    bool readSequential = false,
  }) async {
    final picked = path;
    if (picked == null) return null;
    return FilePickerResult(
        [PlatformFile(name: 'backup.zip', size: 0, path: picked)]);
  }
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

void main() {
  late Directory root;
  late _Picker picker;

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    root = await Directory.systemTemp.createTemp('data_restore');
    for (final dir in ['Caches', 'docs', 'src']) {
      Directory('${root.path}/$dir').createSync();
    }
    File('${root.path}/docs/app.db').writeAsStringSync('now-db');
    PathProviderPlatform.instance = _Paths(root.path);
    FilePicker.platform = picker = _Picker();
  });

  tearDown(() => root.delete(recursive: true));

  Future<void> settle(WidgetTester tester, bool Function() done) async {
    for (var i = 0; i < 400 && !done(); i++) {
      await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 10)));
      // 되돌리기는 중간중간 1ms씩 쉰다. 시계도 같이 돌려야 이어진다.
      await tester.pump(const Duration(milliseconds: 5));
    }
    expect(done(), isTrue, reason: '일이 끝나지 않았다');
    // 창이 다 올라오거나 내려가게 한다.
    await tester.pump(const Duration(milliseconds: 400));
    await tester.pump(const Duration(milliseconds: 400));
  }

  /// 다른 기기에서 만든 백업. [parts]만 담는다.
  Future<String> backup(BackupParts parts) async {
    if (parts.sentences) {
      await MySentenceStore.add('elsewhere',
          language: '영어', text: 'From backup');
    }
    final db = File('${root.path}/src/app.db')..writeAsStringSync('old-db');
    final path = '${root.path}/Caches/backup.zip';
    BackupService.compressBackup(BackupCompressParams(
      zipPath: path,
      dbPath: parts.clips ? db.path : null,
      dbRelativePath: 'app.db',
      mediaPath: '${root.path}/src',
      filePaths: const [],
      mediaRelativeDir: '',
      timestamp: '2026-12-29T00:00:00.000',
      studyJson: parts.needsStudyFile
          ? await exportStudyData('elsewhere',
              sentences: parts.sentences, words: parts.words, ids: true)
          : null,
      parts: parts.names,
    ));
    return path;
  }

  Future<void> tapRestore(WidgetTester tester, Type opens) async {
    tester.view.physicalSize = const Size(800, 1600);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(ChangeNotifierProvider<ClipProvider>.value(
      value: _Clips(),
      child: MaterialApp(
        theme: AppTheme.light,
        scaffoldMessengerKey: scaffoldMessengerKey,
        home: const Scaffold(body: SingleChildScrollView(child: DataSection())),
      ),
    ));
    await tester.pump();
    await tester.tap(find.text('불러오기'));
    await settle(
        tester,
        () =>
            find.byType(opens).evaluate().isNotEmpty &&
            find.byKey(const ValueKey('data-file-busy')).evaluate().isEmpty);
  }

  Finder part(String name) => find.byKey(ValueKey('backup-part-$name'));

  testWidgets('파일에 든 것만 고르게 하고, 문장·단어는 묻지 않고 시작한다', (tester) async {
    picker.path =
        await tester.runAsync(() => backup(const BackupParts(clips: false)));
    await tapRestore(tester, BackupPartsSheet);

    expect(part('sentences'), findsOneWidget);
    expect(part('words'), findsOneWidget);
    expect(part('clips'), findsNothing);
    expect(find.textContaining('건너뛰어요'), findsNothing);

    await tester.tap(find.byKey(const ValueKey('backup-parts-confirm')));
    await settle(tester, () => find.text('확인').evaluate().isNotEmpty);
    // 몇 개 들어왔는지는 그 창에서 한 번만 말한다.
    expect(find.text('문장 1개를 불러왔어요.'), findsOneWidget);
    expect(find.text('다 불러왔어요.'), findsNothing);
    final mine = await tester.runAsync(() => MySentenceStore.load('guest'));
    expect(mine!.map((s) => s.text), ['From backup']);

    await tester.tap(find.text('확인'));
    await settle(
        tester, () => find.byType(BackupProgressDialog).evaluate().isEmpty);
    expect(find.textContaining('불러왔어요'), findsNothing);
    // 고르며 생긴 사본은 남기지 않는다.
    await settle(tester, () => !File(picker.path!).existsSync());
  });

  testWidgets('이미 다 있는 문장이면 새로 들어온 것이 없다고 말한다', (tester) async {
    picker.path = await tester.runAsync(() async {
      await MySentenceStore.add('guest', language: '영어', text: 'From backup');
      return backup(const BackupParts(clips: false, words: false));
    });
    // 하나만 든 파일은 고를 것이 없다. 바로 불러온다.
    await tapRestore(tester, BackupProgressDialog);
    expect(find.byType(BackupPartsSheet), findsNothing);
    await settle(tester, () => find.text('확인').evaluate().isNotEmpty);
    expect(find.text('새로 들어온 문장과 단어는 없어요.'), findsOneWidget);
  });

  testWidgets('클립이 있으면 지워진다고 묻고, 취소하면 아무 일도 없다', (tester) async {
    picker.path = await tester.runAsync(() => backup(const BackupParts.all()));
    await tapRestore(tester, BackupPartsSheet);
    expect(part('clips'), findsOneWidget);
    expect(find.text('지금 기기의 것은 지워지고 바뀌어요'), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('backup-parts-confirm')));
    await tester.pumpAndSettle();
    expect(find.text(restoreClipsWarning), findsOneWidget);

    await tester.tap(find.text('취소'));
    await tester.pumpAndSettle();
    expect(find.byType(BackupProgressDialog), findsNothing);
    // 전에는 취소해도 이 말이 떴다.
    expect(find.text('새로 들어온 문장과 단어는 없어요.'), findsNothing);
    expect(File('${root.path}/docs/app.db').readAsStringSync(), 'now-db');
    final mine = await tester.runAsync(() => MySentenceStore.load('guest'));
    expect(mine, isEmpty);
  });

  testWidgets('클립을 끄면 묻지 않고 문장·단어만 불러온다', (tester) async {
    picker.path = await tester.runAsync(() => backup(const BackupParts.all()));
    await tapRestore(tester, BackupPartsSheet);
    await tester.tap(part('clips'));
    await tester.pump();
    await tester.tap(find.byKey(const ValueKey('backup-parts-confirm')));
    await settle(tester, () => find.text('확인').evaluate().isNotEmpty);
    expect(find.text('문장 1개를 불러왔어요.'), findsOneWidget);
    expect(File('${root.path}/docs/app.db').readAsStringSync(), 'now-db');
  });

  testWidgets('파일을 고르지 않고 닫으면 아무것도 안 뜬다', (tester) async {
    await tapRestore(tester, DataSection);
    await tester.pumpAndSettle();
    expect(find.byType(BackupPartsSheet), findsNothing);
    expect(find.byType(BackupProgressDialog), findsNothing);
    expect(find.text(backupFileUnreadableMessage), findsNothing);
  });

  for (final (name, files) in [
    ('zip이 아닌 파일', null),
    ('백업이 아닌 zip', {'photo.txt': 'hello'}),
    // 다른 프로그램도 manifest.json을 쓴다.
    ('남의 manifest가 든 zip', {'manifest.json': '{"name":"other"}'}),
  ]) {
    testWidgets('$name이면 고르자마자 알린다', (tester) async {
      final file = File('${root.path}/Caches/other.zip');
      if (files == null) {
        file.writeAsStringSync('not a zip at all');
      } else {
        final archive = Archive();
        files.forEach((k, v) => archive.addFile(ArchiveFile.string(k, v)));
        file.writeAsBytesSync(ZipEncoder().encode(archive));
      }
      picker.path = file.path;
      await tapRestore(tester, DataSection);
      await settle(tester,
          () => find.text(backupFileUnreadableMessage).evaluate().isNotEmpty);
      expect(find.byType(BackupPartsSheet), findsNothing);
      expect(find.byType(BackupProgressDialog), findsNothing);
    });
  }

  test('임시 폴더 밖의 원본은 지우지 않는다', () async {
    final outside = Directory.current.createTempSync('.restore_outside_');
    addTearDown(() => outside.deleteSync(recursive: true));
    final original = File('${outside.path}/backup.zip')..writeAsStringSync('x');
    final copy = File('${root.path}/Caches/backup.zip')..writeAsStringSync('x');
    await BackupService.instance.discardPickedCopy(original.path);
    await BackupService.instance.discardPickedCopy(copy.path);
    expect(original.existsSync(), isTrue);
    expect(copy.existsSync(), isFalse);
  });
}
