// 백업 만들기(createBackup): 무엇을 담고, 무엇을 빼고, 다 쓴 뒤 치우는지(정리 잡 반복 228).
//
// `backup_service.dart`에서 백업을 만드는 길(113줄)은 테스트에서 한 번도 안 돌았다. 되돌리기
// (`backup_restore_test.dart`)와 압축(`backup_compress_test.dart`)만 묶여 있었다. 백업에 빠진
// 파일은 사용자가 모른 채 잃는다.
//
// 저장 창은 데스크톱에서 `FileSaver`가 받아 '다운로드' 폴더에 쓴다. 그 폴더를 가짜 경로로
// 돌려 저장된 zip을 열어 본다. **macOS 호스트에서만 돈다**(FileSaver가 그때만 다운로드 폴더를 쓴다).
//
// 묶는 약속:
// - 하나도 안 고르면 아무것도 하지 않고 던진다
// - 클립을 담으면 DB(app.db)와 앱 폴더 파일을 담되, 예전 백업 zip·manifest·study·progress는 빼고
//   (study·progress는 지금 값으로 새로 만든다) 앱 폴더의 예전 백업 찌꺼기는 지운다
// - 문장·단어만 고르면 DB·미디어 없이 study.json·progress.json만(진도가 하나도 없으면 progress.json은 안 담는다)
// - 진행: 확인 → 확인(총 용량) → 압축(담은 만큼, 끝까지 찬다) → 저장
// - 그만두면 만들던 zip을 지우고 저장 창을 열지 않는다(12-29)
// - 저장했든 못 했든 앱 폴더에 만든 zip은 지운다, 못 했으면 던진다
//
// 실행: flutter test test/core/infrastructure/services/backup_create_test.dart
import 'dart:convert';
import 'dart:io';

import 'package:archive/archive.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:parrokit/core/content/my_sentence_store.dart';
import 'package:parrokit/core/content/progress_transfer.dart';
import 'package:parrokit/core/content/study_data_transfer.dart';
import 'package:parrokit/core/infrastructure/services/backup_cancelled.dart';
import 'package:parrokit/core/infrastructure/services/backup_service.dart';
import 'package:parrokit/features/settings/more/presentation/widgets/backup_progress_dialog.dart'
    show BackupProgress, BackupProgressState;
import 'package:path/path.dart' as p;
import 'package:path_provider_platform_interface/path_provider_platform_interface.dart';
import 'package:plugin_platform_interface/plugin_platform_interface.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _Paths extends PathProviderPlatform with MockPlatformInterfaceMixin {
  _Paths(this.docs, this.downloads);
  final String docs;
  final String? downloads;
  @override
  Future<String?> getApplicationDocumentsPath() async => docs;
  @override
  Future<String?> getDownloadsPath() async => downloads;
  @override
  Future<String?> getTemporaryPath() async => docs;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late Directory root;
  late Directory docs;
  late Directory downloads;
  final service = BackupService.instance;

  setUp(() {
    // 진도가 있어야 progress.json이 담긴다(없으면 안 담는다 - 아래 테스트).
    SharedPreferences.setMockInitialValues({'parrokit.parrot.xp.v2.guest': 7});
    root = Directory.systemTemp.createTempSync('backup_create');
    docs = Directory(p.join(root.path, 'docs'))..createSync();
    downloads = Directory(p.join(root.path, 'downloads'))..createSync();
    PathProviderPlatform.instance = _Paths(docs.path, downloads.path);
  });

  tearDown(() => root.deleteSync(recursive: true));

  void write(String rel, String text) =>
      File(p.join(docs.path, rel))
        ..createSync(recursive: true)
        ..writeAsStringSync(text);

  /// 다운로드 폴더에 저장된 zip 하나를 열어 이름 → 글.
  Map<String, String> savedZip() {
    final zips =
        downloads.listSync().whereType<File>().where((f) => f.path.endsWith('.zip'));
    final archive = ZipDecoder().decodeBytes(zips.single.readAsBytesSync());
    return {
      for (final f in archive.files.where((f) => f.isFile))
        f.name: utf8.decode(f.content as List<int>, allowMalformed: true),
    };
  }

  List<String> docsFiles() => [
        for (final e in docs.listSync(recursive: true).whereType<File>())
          p.relative(e.path, from: docs.path)
      ]..sort();

  final macOnly = Platform.isMacOS ? null : 'FileSaver가 macOS에서만 다운로드 폴더에 쓴다';

  test('하나도 안 고르면 아무것도 하지 않고 던진다', () async {
    write('Parrokit_백업_20260101_000000.zip', 'old');
    await expectLater(
        service.createBackup(
            parts: const BackupParts(clips: false, sentences: false, words: false)),
        throwsA(predicate((e) => '$e'.contains(backupNoPartsMessage))));
    expect(docsFiles(), ['Parrokit_백업_20260101_000000.zip'],
        reason: '찌꺼기 정리도 시작하지 않는다');
  });

  test('담는 중에 그만두면 만들던 zip을 지우고 저장하지 않는다', () async {
    write('app.db', 'DB');
    // 담는 데 몇 초는 걸리게 한다. 다 담기를 기다렸다 멈추면 안 된다.
    final big = File(p.join(docs.path, 'clips', 'big.mp4'))
      ..createSync(recursive: true);
    big.writeAsBytesSync(List.filled(64 * 1024 * 1024, 7));

    final stop = BackupStop();
    final states = <BackupProgressState>[];
    await expectLater(
        service.createBackup(
          stop: stop,
          onProgress: (e) {
            states.add(e.state);
            if (e.processedBytes == 2) stop.ask();
          },
        ),
        throwsA(isA<BackupCancelled>()));

    expect(states, isNot(contains(BackupProgressState.saving)));
    expect(docsFiles(), ['app.db', 'clips/big.mp4']);
    expect(downloads.listSync(), isEmpty);
  });

  test('클립을 담으면 DB와 앱 폴더 파일을 담고, 예전 백업·되돌리기 찌꺼기는 빼고 지운다', () async {
    write('app.db', 'DB');
    write('clips/a.mp4', 'VIDEO');
    write('media/thumbnails/clip_1.jpg', 'JPG');
    write('Parrokit_백업_20250101_000000.zip', 'old-new-name');
    write('backup_20240101_000000.zip', 'old-old-name');
    write('nested/manifest.json', '{}');
    write('nested/$studyDataFileName', 'stale');
    write('nested/$progressDataFileName', 'stale');

    final progress = <BackupProgress>[];
    await service.createBackup(onProgress: progress.add);

    final zip = savedZip();
    expect(zip['app.db'], 'DB');
    expect(zip['clips/a.mp4'], 'VIDEO');
    expect(zip['media/thumbnails/clip_1.jpg'], 'JPG');
    expect(zip.keys.where((k) => k.contains('백업') || k.startsWith('backup_')),
        isEmpty);
    expect(zip.keys.where((k) => k.startsWith('nested/')), isEmpty);
    expect(zip.keys, containsAll(['manifest.json', studyDataFileName, progressDataFileName]));
    expect(zip.keys.where((k) => k == 'manifest.json'), hasLength(1));

    final manifest = jsonDecode(zip['manifest.json']!) as Map<String, dynamic>;
    expect(manifest['parts'], ['clips', 'sentences', 'words']);

    expect(docsFiles().where((f) => f.endsWith('.zip')), isEmpty,
        reason: '예전 찌꺼기와 이번에 만든 zip 모두 앱 폴더에 안 남는다');

    expect([for (final e in progress) e.state], [
      BackupProgressState.checking,
      BackupProgressState.checking,
      BackupProgressState.compressing,
      // 담은 파일마다 한 번씩(DB·영상·썸네일)
      BackupProgressState.compressing,
      BackupProgressState.compressing,
      BackupProgressState.compressing,
      BackupProgressState.saving,
    ]);
    // 전에는 앱 폴더를 훑다 만난 DB를 한 번 더 세어, 막대가 끝까지 안 찼다.
    expect(progress[1].totalBytes, 2 + 5 + 3);
    expect(progress[3].fraction, 0.2, reason: 'DB부터 담는다');
    expect(progress[5].fraction, 1);
    final entries = (manifest['entries'] as List).cast<Map<String, dynamic>>();
    expect(entries.where((e) => e['path'] == 'app.db'), hasLength(1));
  }, skip: macOnly);

  test('문장·단어만 고르면 DB·미디어 없이 study·progress만', () async {
    write('app.db', 'DB');
    write('clips/a.mp4', 'VIDEO');
    final progress = <BackupProgress>[];
    await service.createBackup(
        parts: const BackupParts(clips: false), onProgress: progress.add);
    final zip = savedZip();
    expect(zip.keys.toSet(),
        {'manifest.json', studyDataFileName, progressDataFileName});
    // 담지 않는 DB·미디어는 진행 창의 총 용량에도 안 센다. DB 크기 더하기의
    // `parts.clips &&`를 `||`로 바꿔도 통과했다(정리 잡 반복 634).
    expect(progress[1].totalBytes, 0);
    final manifest = jsonDecode(zip['manifest.json']!) as Map<String, dynamic>;
    expect(manifest['parts'], ['sentences', 'words']);
    expect(zip[progressDataFileName], contains('parrokit.parrot.xp.v2.guest'));
  }, skip: macOnly);

  // 계정을 안 넘기면 손님(`guest`) 몫을 담는다. 더보기의 데이터 칸은 로그인
  // 안 했을 때 그 값을 넘긴다(반복 409).
  test('계정을 안 넘기면 손님 문장을 담는다', () async {
    await MySentenceStore.add('guest', language: '영어', text: 'Guest line');
    await service.createBackup(parts: const BackupParts(clips: false));
    expect(savedZip()[studyDataFileName], contains('Guest line'));
  }, skip: macOnly);

  test('진도가 하나도 없으면 progress.json은 안 담는다', () async {
    SharedPreferences.setMockInitialValues({});
    await service.createBackup(parts: const BackupParts(clips: false));
    expect(savedZip().keys.toSet(), {'manifest.json', studyDataFileName});
  }, skip: macOnly);

  test('클립만 고르면 study·progress를 안 담는다', () async {
    write('app.db', 'DB');
    await service.createBackup(
        parts: const BackupParts(sentences: false, words: false));
    final zip = savedZip();
    expect(zip.keys, isNot(contains(studyDataFileName)));
    expect(zip.keys, isNot(contains(progressDataFileName)));
    expect(zip['app.db'], 'DB');
  }, skip: macOnly);

  test('저장하지 못하면 던지고, 앱 폴더에 만든 zip은 지운다', () async {
    PathProviderPlatform.instance = _Paths(docs.path, null);
    write('app.db', 'DB');
    await expectLater(service.createBackup(),
        throwsA(predicate((e) => '$e'.contains('파일을 저장하지 못했어요.'))));
    expect(docsFiles().where((f) => f.endsWith('.zip')), isEmpty);
  }, skip: macOnly);
}
