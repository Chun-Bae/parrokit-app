// 백업 되돌리기를 실제로 돌린다(정리 잡 반복 202, `backup_service` 커버리지 77 / 269줄).
//
// 되돌리기는 **지금 데이터를 백업 것으로 바꾸는** 길이다. 앞쪽 문턱(이상한 경로, 없는
// 파일, 해시 불일치, 고른 것이 없음)에서 막히면 **지금 데이터는 하나도 안 바뀌고** 임시
// 폴더도 남지 않아야 한다. 통과하면 DB·미디어가 제자리에 놓이고, 떠 둔 DB 사본을 지우고,
// 그때만 앱을 다시 켠다. 백업 zip은 앱의 압축 함수(`compressBackup`)로 진짜로 만든다.
// 파일 고르기와 앱 다시 켜기는 가짜.
//
// 실행: flutter test test/core/infrastructure/services/backup_restore_test.dart
import 'dart:convert';
import 'dart:io';

import 'package:archive/archive.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:parrokit/core/content/study_data_transfer.dart';
import 'package:parrokit/core/infrastructure/services/backup_cancelled.dart';
import 'package:parrokit/core/infrastructure/services/backup_service.dart';
import 'package:parrokit/features/settings/more/presentation/widgets/backup_progress_dialog.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider_platform_interface/path_provider_platform_interface.dart';
import 'package:plugin_platform_interface/plugin_platform_interface.dart';

class _PathProvider extends PathProviderPlatform
    with MockPlatformInterfaceMixin {
  _PathProvider(this.docs);
  final String docs;
  @override
  Future<String?> getApplicationDocumentsPath() async => docs;
}

/// 파일 고르기 창. [path]가 null이면 그냥 닫은 것.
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
        [PlatformFile(name: p.basename(picked), size: 0, path: picked)]);
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late Directory root;
  late Directory app;
  late _Picker picker;
  late int restarts;
  final service = BackupService.instance;

  setUp(() async {
    root = await Directory.systemTemp.createTemp('restore_test');
    app = Directory(p.join(root.path, 'app'))..createSync();
    PathProviderPlatform.instance = _PathProvider(app.path);
    picker = _Picker();
    FilePicker.platform = picker;
    restarts = 0;
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(const MethodChannel('restart'), (_) async {
      restarts++;
      return 'ok'; // 플러그인은 글을 돌려받는다
    });
    // 지금 데이터.
    File(p.join(app.path, 'app.db')).writeAsStringSync('now-db');
    File(p.join(app.path, 'media', 'old.mp4'))
      ..createSync(recursive: true)
      ..writeAsStringSync('old');
  });

  tearDown(() async {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(const MethodChannel('restart'), null);
    await root.delete(recursive: true);
  });

  /// 앱의 압축 함수로 백업 zip을 만든다(클립 갈래: DB + 미디어 하나).
  String makeBackup({List<String> parts = const ['clips']}) {
    final src = Directory(p.join(root.path, 'src'))..createSync();
    final db = File(p.join(src.path, 'app.db'))..writeAsStringSync('backup-db');
    final clip = File(p.join(src.path, 'media', 'clip.mp4'))
      ..createSync(recursive: true)
      ..writeAsStringSync('clip');
    final zipPath = p.join(root.path, 'backup.zip');
    BackupService.compressBackup(BackupCompressParams(
      zipPath: zipPath,
      dbPath: db.path,
      dbRelativePath: 'app.db',
      mediaPath: src.path,
      filePaths: [clip.path],
      mediaRelativeDir: '',
      timestamp: '2026-12-02T00:00:00.000',
      parts: parts,
    ));
    return zipPath;
  }

  /// zip 안 manifest를 고쳐 다시 쓴다.
  void editManifest(String zipPath, void Function(Map<String, dynamic>) edit) {
    final archive = ZipDecoder().decodeBytes(File(zipPath).readAsBytesSync());
    final out = Archive();
    for (final f in archive.files) {
      if (f.name == 'manifest.json') {
        final m = jsonDecode(utf8.decode(f.content as List<int>))
            as Map<String, dynamic>;
        edit(m);
        final bytes = utf8.encode(jsonEncode(m));
        out.addFile(ArchiveFile('manifest.json', bytes.length, bytes));
      } else {
        out.addFile(f);
      }
    }
    File(zipPath).writeAsBytesSync(ZipEncoder().encode(out));
  }

  String read(String rel) => File(p.join(app.path, rel)).readAsStringSync();
  List<String> leftovers() => [
        for (final e in app.listSync())
          if (p.basename(e.path).startsWith('.restore_tmp_') ||
              p.basename(e.path).contains('.bak_'))
            p.basename(e.path)
      ];

  test('본길: DB·미디어를 제자리에, 사본·임시 폴더를 치우고, 그때 앱을 다시 켠다', () async {
    picker.path = makeBackup();
    await service.restoreBackup();
    expect(read('app.db'), 'backup-db');
    expect(read('media/clip.mp4'), 'clip');
    expect(read('media/old.mp4'), 'old', reason: '백업에 없는 파일은 지우지 않는다');
    expect(File(p.join(app.path, 'manifest.json')).existsSync(), isTrue);
    expect(leftovers(), isEmpty);
    expect(restarts, 1);
  });

  // 반복 747: 되돌리는 동안 진행 창에 단계를 알린다(분석 → 풀기 → 되돌리기).
  // 커버리지(반복 743)에서 이 세 알림이 안 돌았다 - 있던 테스트가 진행을 받지 않았다.
  test('되돌리는 동안 분석·풀기·되돌리기 단계를 차례로 알린다', () async {
    picker.path = makeBackup();
    final states = <BackupProgressState>[];
    await service.restoreBackup(onProgress: (p) => states.add(p.state));
    expect(
        states,
        containsAllInOrder([
          BackupProgressState.analyzing,
          BackupProgressState.extracting,
          BackupProgressState.restoring,
        ]));
  });

  test('푸는 만큼 차오르고, 다 풀면 끝까지 찬다', () async {
    picker.path = makeBackup();
    final fractions = <double>[];
    await service.restoreBackup(onProgress: (p) {
      if (p.fraction case final value?) fractions.add(value);
    });
    expect(fractions.first, 0);
    expect(fractions, orderedEquals([...fractions]..sort()));
    expect(fractions.last, 1);
    expect(fractions.where((f) => f > 0 && f < 1), isNotEmpty);
  });

  // 풀고 맞춰 보는 동안은 임시 폴더만 쓴다. 그때 그만두면 지금 자료가 그대로다.
  for (final (moment, over) in [('푸는 중에', 0.0), ('맞춰 보는 중에', 0.5)]) {
    test('$moment 그만두면 지금 자료는 그대로이고 임시 폴더도 안 남는다', () async {
      picker.path = makeBackup();
      final stop = BackupStop();
      await expectLater(
          service.restoreBackup(
            stop: stop,
            onProgress: (p) {
              if ((p.fraction ?? 0) > over) stop.ask();
            },
          ),
          throwsA(isA<BackupCancelled>()));
      expect(read('app.db'), 'now-db');
      expect(leftovers(), isEmpty);
      expect(restarts, 0);
    });
  }

  test('자료를 바꾸기 시작한 뒤에는 그만두라고 해도 끝까지 한다', () async {
    picker.path = makeBackup();
    final stop = BackupStop();
    await service.restoreBackup(
      stop: stop,
      onProgress: (p) {
        if (p.state == BackupProgressState.restoring) stop.ask();
      },
    );
    expect(read('app.db'), 'backup-db');
    expect(read('media/clip.mp4'), 'clip');
    expect(restarts, 1);
  });

  test('고르기 창을 그냥 닫으면 취소(실패 아님), 아무것도 안 바뀐다', () async {
    picker.path = null;
    await expectLater(service.restoreBackup(), throwsA(isA<BackupCancelled>()));
    expect(read('app.db'), 'now-db');
    expect(restarts, 0);
  });

  test('해시가 다르면 막고 지금 데이터는 그대로, 임시 폴더도 안 남는다', () async {
    final zip = makeBackup();
    editManifest(zip, (m) => (m['entries'] as List).first['sha256'] = 'bad');
    picker.path = zip;
    await expectLater(
        service.restoreBackup(),
        throwsA(isA<StateError>()
            .having((e) => e.message, 'message', startsWith('Hash mismatch'))));
    expect(read('app.db'), 'now-db');
    expect(leftovers(), isEmpty);
    expect(restarts, 0);
  });

  test('manifest가 묶음 밖 경로를 가리키면 막는다', () async {
    final zip = makeBackup();
    editManifest(zip, (m) => (m['entries'] as List).add({'path': '../evil'}));
    picker.path = zip;
    await expectLater(
        service.restoreBackup(),
        throwsA(isA<StateError>()
            .having((e) => e.message, 'message', startsWith('Unsafe path'))));
    expect(read('app.db'), 'now-db');
    expect(leftovers(), isEmpty);
  });

  // 위 테스트는 '..'만 본다. 절대 경로·빈 경로를 거르는 갈래는 아무도 안 봐서
  // `||`를 `&&`로 바꿔도 통과했다(정리 잡 반복 630). 절대 경로가 지나가면
  // 기기에 있는 아무 파일이나 백업 안 파일로 읽힌다.
  test('manifest가 절대 경로나 빈 경로를 적어도 막는다', () async {
    final outside = File(p.join(root.path, 'outside.txt'))
      ..writeAsStringSync('기기 안 다른 파일');
    for (final path in [outside.path, '']) {
      final zip = makeBackup();
      editManifest(zip, (m) => (m['entries'] as List).add({'path': path}));
      picker.path = zip;
      await expectLater(
          service.restoreBackup(),
          throwsA(isA<StateError>()
              .having((e) => e.message, 'message', startsWith('Unsafe path'))),
          reason: path);
      expect(read('app.db'), 'now-db');
      expect(leftovers(), isEmpty);
    }
  });

  // 칸이 빠진 목록 줄(정리 잡 반복 850). 위 테스트는 경로를 늘 적어 두어, 빈 칸의
  // `?? ''`을 `?? 'x'`로 바꿔도 통과했다 - 그러면 경로 없는 줄이 'x'라는 파일을
  // 찾으러 가고, 그 이름의 파일이 묶음에 있으면 검사 없이 지나간다.
  test('manifest 줄에 경로 칸이 없으면 빈 경로로 보고 막는다', () async {
    final zip = makeBackup();
    editManifest(zip, (m) => (m['entries'] as List).add(<String, Object>{}));
    picker.path = zip;
    await expectLater(
        service.restoreBackup(),
        throwsA(isA<StateError>()
            .having((e) => e.message, 'message', 'Unsafe path in manifest: ')));
    expect(read('app.db'), 'now-db');
    expect(leftovers(), isEmpty);
  });

  // 해시 칸이 없는 줄은 검사를 건너뛴다(정리 잡 반복 850). 빈 칸의 `?? ''`을
  // `?? 'x'`로 바꿔도 통과했다 - 그러면 해시를 적지 않은 옛 백업이 모두
  // 'Hash mismatch'로 막힌다.
  test('manifest 줄에 해시 칸이 없으면 그 파일은 해시를 보지 않고 되돌린다', () async {
    final zip = makeBackup();
    editManifest(zip, (m) {
      for (final e in m['entries'] as List) {
        (e as Map).remove('sha256');
      }
    });
    picker.path = zip;
    await service.restoreBackup();
    expect(read('app.db'), 'backup-db');
    expect(read('media/clip.mp4'), 'clip');
    expect(restarts, 1);
  });

  test('manifest에 적힌 파일이 zip에 없으면 막는다', () async {
    final zip = makeBackup();
    editManifest(
        zip, (m) => (m['entries'] as List).add({'path': 'media/ghost.mp4'}));
    picker.path = zip;
    await expectLater(
        service.restoreBackup(),
        throwsA(isA<StateError>()
            .having((e) => e.message, 'message', startsWith('Missing file'))));
    expect(read('app.db'), 'now-db');
    expect(restarts, 0);
  });

  test('고른 갈래가 이 백업에 없으면 다 불러온 척하지 않고 막는다', () async {
    picker.path = makeBackup();
    await expectLater(
        service.restoreBackup(
            only:
                const BackupParts(clips: false, sentences: true, words: false)),
        throwsA(isA<Exception>().having((e) => e.toString(), 'message',
            contains(backupNothingRestoredMessage))));
    expect(read('app.db'), 'now-db');
    expect(leftovers(), isEmpty);
    expect(restarts, 0);
  });

  test('지난 되돌리기의 숫자를 지운다', () async {
    service.lastStudyRestore = (sentences: 3, words: 2);
    picker.path = null;
    await expectLater(service.restoreBackup(), throwsA(isA<BackupCancelled>()));
    expect(service.lastStudyRestore, (sentences: 0, words: 0));
  });

  // 되돌리다 **중간에** 엎어지면 떠 둔 DB 사본으로 제자리에 돌려놓는다(5차 387).
  // 반복 203: 미디어를 놓을 자리에 비지 않은 폴더를 두어 옮기기·복사 둘 다 실패시킨다.
  // DB는 미디어보다 먼저 옮겨지므로, 돌려놓지 않으면 **반쯤 섞인 자료**가 남는다.
  test('중간에 엎어지면 DB를 지금 것으로 돌려놓고 앱을 다시 켜지 않는다', () async {
    picker.path = makeBackup();
    Directory(p.join(app.path, 'media', 'clip.mp4', 'blocker'))
        .createSync(recursive: true);

    await expectLater(service.restoreBackup(), throwsA(anything));

    expect(read('app.db'), 'now-db', reason: '백업 DB가 먼저 놓였다가 돌려놓아졌다');
    expect(restarts, 0);
    expect(
        app
            .listSync()
            .where((e) => p.basename(e.path).startsWith('.restore_tmp_')),
        isEmpty,
        reason: '임시 폴더는 치운다');
    // 사본을 제자리로 옮긴다('마3', 12-26). 전에는 베끼고 사본을 남겼는데, 폰이
    // 꽉 찼을 때 베끼면 DB를 비운 채 멈춘다.
    expect(
        app
            .listSync()
            .where((e) => p.basename(e.path).startsWith('app.db.bak_')),
        isEmpty);
  });

  test('다음 되돌리기를 시작하면 지난번 사본·임시 폴더를 치운다', () async {
    File(p.join(app.path, 'app.db.bak_1')).writeAsStringSync('old copy');
    File(p.join(app.path, 'paro.db.bak_1')).writeAsStringSync('older copy');
    Directory(p.join(app.path, '.restore_tmp_1')).createSync();
    picker.path = makeBackup();
    await service.restoreBackup();
    expect(leftovers(), isEmpty);
    expect(read('app.db'), 'backup-db');
  });

  // ── 반복 329: 문턱에서 한 번도 안 돌던 갈래 ──────────────────────────
  //
  // 고른 파일이 zip이 아니거나, 안에 묶음 밖 이름이 있거나, manifest가 없거나
  // 깨졌을 때다. 넷 다 '지금 데이터는 그대로, 임시 폴더는 안 남긴다'가 약속이다.
  // 임시 폴더는 앱 폴더 안에 생겨서, 안 치우면 다음 백업이 그것까지 쓸어 담는다.

  /// zip의 파일들을 [rename]이 준 이름으로 다시 담는다(null이면 뺀다).
  void repack(String zipPath, String? Function(String name) rename,
      {Map<String, String> extra = const {}}) {
    final archive = ZipDecoder().decodeBytes(File(zipPath).readAsBytesSync());
    final out = Archive();
    for (final f in archive.files) {
      final name = rename(f.name);
      if (name == null) continue;
      final bytes = f.content as List<int>;
      out.addFile(ArchiveFile(name, bytes.length, bytes));
    }
    extra.forEach((name, text) {
      final bytes = utf8.encode(text);
      out.addFile(ArchiveFile(name, bytes.length, bytes));
    });
    File(zipPath).writeAsBytesSync(ZipEncoder().encode(out));
  }

  void expectUntouched() {
    expect(read('app.db'), 'now-db');
    expect(read('media/old.mp4'), 'old');
    expect(File(p.join(app.path, 'media', 'clip.mp4')).existsSync(), isFalse);
    expect(leftovers(), isEmpty);
    expect(restarts, 0);
  }

  test('zip이 아닌 파일을 고르면 막고, 지금 데이터는 그대로다', () async {
    final zip = p.join(root.path, 'backup.zip');
    File(zip).writeAsStringSync('이것은 zip이 아니다');
    picker.path = zip;
    await expectLater(service.restoreBackup(), throwsA(anything));
    expectUntouched();
  });

  // 고른 뒤에 파일이 사라졌거나 아직 내려받지 않은 클라우드 파일일 때다.
  // 여는 데서 터지고, 그때도 만들어 둔 임시 폴더를 치운다.
  test('고른 파일을 열 수 없으면 막고, 지금 데이터는 그대로다', () async {
    picker.path = p.join(root.path, '사라진 백업.zip');
    await expectLater(
        service.restoreBackup(), throwsA(isA<FileSystemException>()));
    expectUntouched();
  });

  // 압축 안 이름이 묶음 밖(../)을 가리키면 풀지 않는다(5차). 풀면 앱 폴더의
  // 다른 파일을 덮어쓴다.
  test('zip 안에 묶음 밖을 가리키는 이름이 있으면 풀지 않고 막는다', () async {
    final zip = makeBackup();
    repack(zip, (name) => name, extra: {'../evil.txt': '덮어쓰기'});
    picker.path = zip;
    await expectLater(
        service.restoreBackup(),
        throwsA(isA<StateError>().having(
            (e) => e.message, 'message', startsWith('백업 파일 안에 이상한 경로가 있어요'))));
    expect(File(p.join(app.path, 'evil.txt')).existsSync(), isFalse);
    expectUntouched();
  });

  // 압축을 다시 풀고 묶으면서 한 폴더 안에 들어가고 이름이 대문자가 된
  // 백업(정리 잡 반복 585). 찾을 때 이름의 대소문자를 맞추는 줄을 빼도 다
  // 통과했다 - 빠지면 'manifest.json을 못 찾았다'로 막힌다. 맨 위 폴더는
  // 맥 파일 시스템이 대소문자를 안 가려서 하위 폴더에 둬야 이 줄이 일한다.
  test('한 폴더 안에 대문자 이름의 manifest로 묶여도 찾아 되돌린다', () async {
    final zip = makeBackup();
    repack(
        zip,
        (name) =>
            name == 'manifest.json' ? 'Backup/MANIFEST.JSON' : 'Backup/$name');
    picker.path = zip;
    await service.restoreBackup();
    expect(read('app.db'), 'backup-db');
    expect(read('media/clip.mp4'), 'clip');
    expect(leftovers(), isEmpty);
    expect(restarts, 1);
  });

  test('manifest가 없으면 막는다', () async {
    final zip = makeBackup();
    repack(zip, (name) => name == 'manifest.json' ? null : name);
    picker.path = zip;
    await expectLater(
        service.restoreBackup(),
        throwsA(isA<StateError>().having((e) => e.message, 'message',
            'Backup manifest.json not found in archive.')));
    expectUntouched();
  });

  for (final (label, text) in [
    ('글이 깨졌으면', '{"entries": ['),
    ('묶음(맵)이 아니면', '[]'),
  ]) {
    test('manifest $label 막는다', () async {
      final zip = makeBackup();
      repack(zip, (name) => name == 'manifest.json' ? null : name,
          extra: {'manifest.json': text});
      picker.path = zip;
      await expectLater(
          service.restoreBackup(),
          throwsA(isA<StateError>()
              .having((e) => e.message, 'message', 'Invalid manifest.json.')));
      expectUntouched();
    });
  }

  // 백업을 풀었다가 폴더째 다시 묶으면 모든 파일이 폴더 하나 안에 들어간다.
  // manifest를 안쪽에서 찾고, 파일도 그 폴더를 기준으로 찾는다.
  test('manifest가 폴더 안에 들어 있어도 찾아서 되돌린다', () async {
    final zip = makeBackup();
    repack(zip, (name) => 'Parrokit 백업/$name');
    picker.path = zip;
    await service.restoreBackup();
    expect(read('app.db'), 'backup-db');
    expect(read('media/clip.mp4'), 'clip');
    expect(File(p.join(app.path, 'manifest.json')).existsSync(), isTrue);
    expect(Directory(p.join(app.path, 'Parrokit 백업')).existsSync(), isFalse,
        reason: '감싼 폴더째 놓으면 앱이 못 찾는다');
    expect(leftovers(), isEmpty);
    expect(restarts, 1);
  });

  // DB가 목록(entries)에 없고 옛 이름으로만 담긴 zip(5차 566).
  group('DB가 옛 이름(paro.db)으로만 담긴 백업', () {
    String legacyBackup() {
      final zip = makeBackup();
      repack(zip, (name) => name == 'app.db' ? 'paro.db' : name);
      editManifest(
          zip,
          (m) =>
              (m['entries'] as List).removeWhere((e) => e['path'] == 'app.db'));
      return zip;
    }

    test('기기에 DB가 없으면 그 파일을 지금 이름(app.db)으로 놓는다', () async {
      File(p.join(app.path, 'app.db')).deleteSync();
      picker.path = legacyBackup();
      await service.restoreBackup();
      expect(read('app.db'), 'backup-db');
      expect(read('media/clip.mp4'), 'clip');
      expect(File(p.join(app.path, 'paro.db')).existsSync(), isFalse);
      expect(restarts, 1);
    });

    // 지금 동작: 기기에 DB가 이미 있으면 '놓였다'고 보고 옛 이름의 DB를 쓰지
    // 않는다. 미디어만 들어오고 DB는 지금 것 그대로인데 끝까지 간다.
    test('지금 동작: 기기에 DB가 있으면 지금 DB를 그대로 둔다', () async {
      picker.path = legacyBackup();
      await service.restoreBackup();
      expect(read('app.db'), 'now-db');
      expect(read('media/clip.mp4'), 'clip');
      expect(restarts, 1);
    });

    // 옛 이름 DB를 zip 맨 뒤에 둔다. 위 테스트는 DB가 맨 앞이라 이름 맞추기를
    // `||`로 바꿔도(처음 나온 아무 파일이나 DB로 씀) 통과했다(정리 잡 반복 631).
    test('옛 이름 DB가 zip 뒤쪽에 있어도 이름이 맞는 파일만 DB로 놓는다', () async {
      File(p.join(app.path, 'app.db')).deleteSync();
      final zip = makeBackup();
      repack(zip, (name) => name == 'app.db' ? null : name,
          extra: {'paro.db': 'backup-db'});
      editManifest(
          zip,
          (m) =>
              (m['entries'] as List).removeWhere((e) => e['path'] == 'app.db'));
      picker.path = zip;
      await service.restoreBackup();
      expect(read('app.db'), 'backup-db');
      expect(restarts, 1);
    });
  });
}
