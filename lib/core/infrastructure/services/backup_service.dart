import 'package:parrokit/core/shared/utils/write_whole_file.dart';
import 'package:parrokit/core/shared/utils/user_error_message.dart';
import 'package:parrokit/core/infrastructure/services/backup_file_name.dart';
import 'package:parrokit/data/models/user.dart' show guestAccountId;
// ============================================================================
// lib/core/services/backup_service.dart
// ============================================================================
//
// [역할]
// 앱 데이터(DB, 미디어 파일)의 백업 및 복원을 담당하는 서비스.
//
// [레이어]
// Core Layer > Services
// ============================================================================

import 'dart:async';
import 'dart:convert';
import 'dart:isolate';
import 'dart:typed_data' show Uint8List;
import 'dart:io' show File, Directory, Platform;

import 'package:flutter/foundation.dart' show visibleForTesting;
import 'package:archive/archive_io.dart';
import 'package:archive/archive.dart' as a;
import 'package:crypto/crypto.dart';
import 'package:file_picker/file_picker.dart';
import 'package:file_saver/file_saver.dart';
import 'package:flutter_file_dialog/flutter_file_dialog.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:restart_app/restart_app.dart';

import 'package:parrokit/core/content/progress_transfer.dart';
import 'package:parrokit/core/content/study_data_transfer.dart';
import 'package:parrokit/core/shared/utils/app_logger.dart';
import 'package:parrokit/core/infrastructure/services/backup_cancelled.dart';
import 'package:parrokit/features/settings/more/presentation/widgets/backup_progress_dialog.dart'
    show BackupProgress, BackupProgressState;

/// 압축 안의 이름을 풀어 둘 자리로 바꾼다. [root] 밖으로 나가면 null.
///
/// 백업 zip은 사용자가 고른 파일이라 내용이 어떻든 올 수 있다. 전에는 이름을
/// 그대로 이어 붙여서, 이름이 '../'로 시작하면 앱 폴더 밖에 파일을 쓸 수
/// 있었다(5차).
String? safeExtractPath(String root, String entryName) {
  final normalizedName = entryName.replaceAll('\\', '/').trim();
  if (normalizedName.isEmpty) return null;
  // 절대 경로(/etc/… 또는 C:\…)는 받지 않는다.
  if (p.isAbsolute(normalizedName) || normalizedName.startsWith('/')) {
    return null;
  }
  final rootPath = p.normalize(p.absolute(root));
  final candidate = p.normalize(p.join(rootPath, normalizedName));
  if (candidate == rootPath) return null;
  if (!p.isWithin(rootPath, candidate)) return null;
  return candidate;
}

// ─────────────────────────────────────────────────────────────────────────────
// Isolate 압축용 파라미터
// ─────────────────────────────────────────────────────────────────────────────

/// Isolate에 전달할 압축 작업 파라미터.
///
/// 테스트에서 [BackupService.compressBackup]을 직접 부르려고 공개했다.
class BackupCompressParams {
  final String zipPath;
  final String? dbPath;
  final String dbRelativePath;
  final String mediaPath;
  final List<String> filePaths;
  final String mediaRelativeDir;
  final String timestamp;

  /// 문장·단어를 담은 글(없으면 담지 않는다, 5차 345).
  final String? studyJson;

  /// 친밀도·XP·복습 진도를 담은 글(없으면 담지 않는다, 5차 566).
  final String? progressJson;

  /// 이 백업에 담은 것('clips', 'sentences', 'words').
  final List<String> parts;

  const BackupCompressParams({
    required this.zipPath,
    required this.dbPath,
    required this.dbRelativePath,
    required this.mediaPath,
    required this.filePaths,
    required this.mediaRelativeDir,
    required this.timestamp,
    this.studyJson,
    this.progressJson,
    this.parts = const ['clips'],
  });
}

/// 고른 백업 파일과 그 안에 든 것.
typedef PickedBackup = ({String path, BackupParts parts});

// ─────────────────────────────────────────────────────────────────────────────
// BackupService
// ─────────────────────────────────────────────────────────────────────────────

/// 백업 및 복원 서비스 (싱글톤).
class BackupService {
  BackupService._internal();

  static final BackupService instance = BackupService._internal();

  /// 테스트가 휴대폰 길(시스템 저장 창)을 돌리게 한다. null이면 실제 플랫폼
  /// (안드로이드 점검 76번). 저장 창은 [debugSaveDialog]로 바꿔 끼운다.
  @visibleForTesting
  static bool? debugMobile;

  /// 휴대폰 저장 창 대신 부를 것. 저장한 곳을 돌려주고, 그냥 닫으면 null.
  @visibleForTesting
  static Future<String?> Function(SaveFileDialogParams params)? debugSaveDialog;

  // ───────────────────────────────────────────────────────────────────────────
  // Constants
  // ───────────────────────────────────────────────────────────────────────────

  /// 실제 Drift 데이터베이스 파일 이름(app_database.dart가 여는 그 파일).
  ///
  /// 'paro.db'로 적혀 있었다(5차 566). 그 이름의 파일은 없으므로 백업은
  /// DB 갈래를 한 번도 타지 않았고, manifest에는 담지도 않은 'paro.db'가
  /// 적혔다. 클립이 살아남은 것은 미디어 훑기가 Documents 전체를 쓸어
  /// 담으면서 app.db까지 따라 들어갔기 때문이다.
  ///
  /// 더 나쁜 것은 **되돌리기 안전망이 꺼져 있던 것**이다. 복원 전에
  /// 지금 DB를 복사해 두는 코드가 'paro.db'를 찾다 없어서 그냥 넘어갔고,
  /// 복원이 중간에 엎어지면 반쯤 섞인 자료로 돌아올 길이 없었다(5차 387에서
  /// 넣은 보호가 이름이 바뀌며 조용히 죽어 있었다).
  final String dbRelativePath = 'app.db';

  /// 예전 백업이 쓰던 이름. 그 파일로 담긴 zip도 되돌릴 수 있어야 한다.
  static const String legacyDbRelativePath = 'paro.db';
  final String mediaRelativeDir = '';

  // ───────────────────────────────────────────────────────────────────────────
  // Private Helpers
  // ───────────────────────────────────────────────────────────────────────────

  Future<Directory> _appDocDir() async =>
      await getApplicationDocumentsDirectory();

  /// DB 파일 경로 반환 (없으면 생성).
  Future<File> _dbFile() async {
    final dir = await _appDocDir();
    final f = File(p.join(dir.path, dbRelativePath));
    await f.parent.create(recursive: true);
    return f;
  }

  /// Media 디렉터리 경로 반환 (없으면 생성).
  Future<Directory> _mediaDir() async {
    final dir = await _appDocDir();
    final d = Directory(p.join(dir.path, mediaRelativeDir));
    await d.create(recursive: true);
    return d;
  }

  /// 마지막 복원에서 들어온 문장·단어 수(화면에서 알려 줄 때 쓴다, 5차 345).
  StudyRestoreCount lastStudyRestore = (sentences: 0, words: 0);

  /// 마지막 복원이 다른 계정의 백업이라 레벨을 두고 왔는지.
  bool lastRestoreLeftLevel = false;

  /// 파일의 SHA256 해시 계산 (무결성 검증용).
  Future<String> _sha256OfFile(File f) async {
    if (!await f.exists()) return '';
    final digest = await sha256.bind(f.openRead()).first;
    return digest.toString();
  }

  // ───────────────────────────────────────────────────────────────────────────
  // Public API: Backup
  // ───────────────────────────────────────────────────────────────────────────

  /// 백업 파일(.zip) 생성.
  ///
  /// 1. 데이터 확인: DB 및 미디어 파일 목록 수집, 용량 계산
  /// 2. 데이터 압축: Isolate에서 zip 파일 생성
  /// 3. 파일 저장: 사용자에게 저장 위치 선택
  Future<File> createBackup({
    Function(BackupProgress)? onProgress,
    BackupParts parts = const BackupParts.all(),
    String accountId = guestAccountId,
    BackupStop? stop,
  }) async {
    if (parts.isEmpty) throw Exception(backupNoPartsMessage);
    // 1단계: 데이터 확인
    onProgress?.call(BackupProgress(state: BackupProgressState.checking));

    final appDir = await _appDocDir();
    final db = await _dbFile();
    final media = await _mediaDir();
    final ts = DateTime.now();

    // 앱 폴더에 남은 예전 백업 찌꺼기 정리(예전 이름도 함께 본다)
    await for (final ent in appDir.list(recursive: false, followLinks: false)) {
      if (ent is File && isBackupFileName(p.basename(ent.path))) {
        try {
          await ent.delete();
        } catch (_) {}
      }
    }

    // 파일 목록 구성 및 용량 계산
    int totalBytes = 0;
    final List<String> filePaths = [];

    if (parts.clips && await db.exists()) {
      totalBytes += await db.length();
    }

    if (parts.clips && await media.exists()) {
      await for (final ent in media.list(recursive: true, followLinks: false)) {
        if (ent is! File) continue;
        // DB는 위에서 셌다. 두 번 세면 진행 막대가 끝까지 차지 않는다.
        if (ent.path == db.path) continue;
        final base = p.basename(ent.path);
        // 앱 폴더를 훑어 담는데, 되돌리기가 거기에 남겨 둔 제 파일까지
        // 같이 담겼다(5차). study.json·progress.json·manifest.json은
        // 아래에서 지금 값으로 새로 만들어 넣으므로, 훑다 만난 것은
        // 건너뛴다. 안 그러면 zip 안에 같은 이름이 둘 들어가고
        // manifest에도 서로 다른 sha256이 둘 적혀, 되돌릴 때
        // 'Hash mismatch for progress.json'으로 통째로 막혔다.
        if (isBackupFileName(base) ||
            base == 'manifest.json' ||
            base == studyDataFileName ||
            base == progressDataFileName) {
          continue;
        }
        filePaths.add(ent.path);
        totalBytes += await ent.length();
      }
    }

    // 용량 정보와 함께 상태 업데이트
    onProgress?.call(BackupProgress(
      state: BackupProgressState.checking,
      totalBytes: totalBytes,
    ));

    // 2단계: 데이터 압축 (별도 Isolate에서 실행)
    onProgress?.call(BackupProgress(
      state: BackupProgressState.compressing,
      totalBytes: totalBytes,
    ));

    final name = backupFileName(ts);
    final backupZipPath = p.join(appDir.path, name);

    // 문장·단어는 기기(또는 서버)에 따로 있어서 글로 만들어 함께 담는다(5차 345).
    final studyJson = parts.needsStudyFile
        ? await exportStudyData(accountId,
            sentences: parts.sentences, words: parts.words, ids: true)
        : null;

    // 진도는 문장을 담을 때 함께 담는다. 문장 없이 친밀도만 있어도
    // 쓸 데가 없다(5차 566).
    final progressJson = parts.needsStudyFile
        ? await exportProgress(
            sentences: parts.sentences,
            words: parts.words,
            accountId: accountId)
        : null;

    final backupZip = File(backupZipPath);

    await _runApart(
      compressBackup,
      BackupCompressParams(
        zipPath: backupZipPath,
        dbPath: parts.clips && await db.exists() ? db.path : null,
        studyJson: studyJson,
        progressJson: progressJson,
        parts: parts.names,
        dbRelativePath: dbRelativePath,
        mediaPath: media.path,
        filePaths: filePaths,
        mediaRelativeDir: mediaRelativeDir,
        timestamp: ts.toIso8601String(),
      ),
      onBytes: (bytes) => onProgress?.call(BackupProgress(
        state: BackupProgressState.compressing,
        totalBytes: totalBytes,
        processedBytes: bytes,
      )),
      stop: stop,
    ).catchError((Object error, StackTrace stack) async {
      // 반쯤 만든 zip을 두면 꽉 찬 폰을 더 채운 채 다음 백업까지 남는다
      // ('마3', 12-26).
      await deleteFileQuietly(backupZip);
      Error.throwWithStackTrace(error, stack);
    });

    // 3단계: 파일 저장
    onProgress?.call(BackupProgress(state: BackupProgressState.saving));
    final saved = await _save(backupZip, name);

    if (saved == BackupSaveResult.saved) {
      try {
        await backupZip.delete();
      } catch (_) {}
    } else {
      try {
        await backupZip.delete();
      } catch (_) {}
      // 스스로 닫은 것은 실패가 아니다(5차 362).
      if (saved == BackupSaveResult.cancelled) throw const BackupCancelled();
      throw Exception(saved == BackupSaveResult.diskFull
          ? diskFullMessage
          : '파일을 저장하지 못했어요.');
    }

    return backupZip;
  }

  // ─────────────────────────────────────────────────────────────────────────────
  // Isolate Helpers (static)
  // ─────────────────────────────────────────────────────────────────────────────

  /// [work]를 별도 Isolate에서 돌린다. 한 만큼을 [onBytes]로 알리고, 그만두라고
  /// 하면 하던 파일이 끝나기를 기다리지 않고 멈춘 뒤 [BackupCancelled]를 던진다.
  static Future<void> _runApart<P>(
    void Function(P params, void Function(int bytes) onBytes) work,
    P params, {
    void Function(int bytes)? onBytes,
    BackupStop? stop,
  }) async {
    stop?.check();
    final port = ReceivePort();
    final done = Completer<void>();
    port.listen((message) {
      switch (message) {
        case final int bytes:
          // 그만두기를 누른 뒤에 온 보고로 막대가 더 차지 않게 한다.
          if (!done.isCompleted) onBytes?.call(bytes);
        case (final Object error, final StackTrace stack):
          if (!done.isCompleted) done.completeError(error, stack);
        case [final String error, final String? stack]:
          if (!done.isCompleted) {
            done.completeError(
                RemoteError(error, stack ?? ''), StackTrace.current);
          }
        default: // 끝났다(onExit)
          if (!done.isCompleted) done.complete();
      }
    });
    try {
      final isolate = await Isolate.spawn(
        _apartMain<P>,
        (work, params, port.sendPort),
        onError: port.sendPort,
        onExit: port.sendPort,
      );
      unawaited(stop?.whenAsked
          .then((_) => isolate.kill(priority: Isolate.immediate)));
      await done.future;
      stop?.check();
    } finally {
      port.close();
    }
  }

  static void _apartMain<P>(
      (void Function(P, void Function(int)), P, SendPort) job) {
    final (work, params, port) = job;
    try {
      work(params, port.send);
    } catch (error, stack) {
      // 까닭(폰이 꽉 참 등)을 가리려면 예외가 그대로 와야 한다.
      port.send((error, stack));
    }
  }

  /// 별도 Isolate에서 실행되는 압축 로직. 담은 만큼(바이트)을 [onBytes]로 알린다.
  ///
  /// 전에는 파일을 읽다 실패하면 빈 catch로 넘기고, manifest에는 그 파일이
  /// 들어간 것처럼 적었다. 그래서 이런 일이 생겼다.
  ///
  /// - DB를 못 읽으면 zip에 DB 없이 백업이 "완료"된다. 사용자는 성공했다고
  ///   믿고 원본을 지울 수도 있다.
  /// - manifest는 DB가 있다고 적혀 있으니, 나중에 복원할 때
  ///   `Missing file from archive`로 실패한다. **백업이 쓸모없다는 걸 복원하는
  ///   순간에야 알게 된다.** 보통 그때는 원본이 이미 없다.
  ///
  /// 그래서 DB를 못 읽으면 백업 자체를 실패시킨다. 미디어 파일 하나를 못
  /// 읽는 건 넘어가되, 실제로 담은 것만 manifest에 적는다.
  ///
  /// 파일 선택창 없이 압축만 부를 수 있게 공개했다. 전에는 private static이라
  /// 위 버그에 회귀 테스트를 붙일 수 없었다.
  @visibleForTesting
  static void compressBackup(BackupCompressParams params,
      [void Function(int bytes)? onBytes]) {
    final encoder = ZipFileEncoder();
    var done = 0;
    encoder.create(params.zipPath);

    final entries = <Map<String, dynamic>>[];

    // DB 추가
    if (params.dbPath != null) {
      final dbFile = File(params.dbPath!);
      final Uint8List bytes;
      try {
        bytes = dbFile.readAsBytesSync();
      } catch (e) {
        encoder.closeSync();
        throw StateError('백업할 데이터베이스를 읽지 못했습니다: $e');
      }
      encoder.addArchiveFile(
        a.ArchiveFile(params.dbRelativePath, bytes.length, bytes),
      );
      entries.add({
        'path': params.dbRelativePath,
        'sha256': sha256.convert(bytes).toString(),
        'bytes': bytes.length,
      });
      onBytes?.call(done += bytes.length);
    }

    // 압축하는 쪽이 스스로 적는 이름. 훑어 담는 파일이 같은 이름으로
    // 들어오면 건너뛴다. 되돌리기가 앱 폴더에 남긴 progress.json이 새로
    // 만든 것과 함께 담겨, manifest에 sha256이 서로 다른 줄이 둘 적혔다.
    // 그러면 방금 만든 백업도 'Hash mismatch for progress.json'으로
    // 되돌릴 수 없다(5차).
    final addedPaths = <String>{
      ...entries.map((e) => e['path'] as String),
      studyDataFileName,
      progressDataFileName,
      'manifest.json',
    };

    // Media 추가
    for (final filePath in params.filePaths) {
      if (filePath == params.dbPath) continue;
      final file = File(filePath);
      final rel =
          p.relative(filePath, from: params.mediaPath).replaceAll('\\', '/');
      final inZip = p.join(params.mediaRelativeDir, rel).replaceAll('\\', '/');

      // 같은 이름을 두 번 담지 않는다. manifest에 sha256이 둘 적히면
      // 되돌릴 때 하나는 반드시 어긋나 전체가 막힌다(5차).
      if (!addedPaths.add(inZip)) continue;

      final Uint8List bytes;
      try {
        if (!file.existsSync()) continue;
        // 대용량 파일일 수 있지만, 확실한 저장을 위해 바이트로 읽음
        bytes = file.readAsBytesSync();
      } catch (_) {
        // 미디어 파일 하나를 못 읽어도 나머지는 백업한다. manifest에 안 적으니
        // 복원할 때 없는 파일을 찾지 않는다.
        continue;
      }

      // 쓰다 실패한 것은 넘기지 않는다. 전에는 읽기와 함께 넘겨서, 폰이 꽉 차
      // 영상을 못 담았는데도 뒤의 작은 파일이 들어가면 백업이 '완료'될 수 있었다
      // ('마3', 12-26).
      encoder.addArchiveFile(a.ArchiveFile(inZip, bytes.length, bytes));

      // 실제로 담은 것만 적는다. 전에는 담기 실패한 파일도 manifest에
      // 들어가서 복원이 "Missing file from archive"로 넘어졌다.
      entries.add({
        'path': inZip,
        'sha256': sha256.convert(bytes).toString(),
        'bytes': bytes.length,
      });
      onBytes?.call(done += bytes.length);
    }

    // 문장·단어 파일. 무결성 검사는 다른 파일과 같게 entries에 적는다.
    final studyJson = params.studyJson;
    if (studyJson != null) {
      final bytes = utf8.encode(studyJson);
      encoder.addArchiveFile(
          a.ArchiveFile(studyDataFileName, bytes.length, bytes));
      entries.add({
        'path': studyDataFileName,
        'sha256': sha256.convert(bytes).toString(),
        'bytes': bytes.length,
      });
    }

    // 학습 진도. 문장·단어와 함께 담는다 - 문장만 돌아오고 익힌 기록이
    // 사라지면 되돌린 것이 아니다(5차 566).
    final progressJson = params.progressJson;
    if (progressJson != null) {
      final bytes = utf8.encode(progressJson);
      encoder.addArchiveFile(
          a.ArchiveFile(progressDataFileName, bytes.length, bytes));
      entries.add({
        'path': progressDataFileName,
        'sha256': sha256.convert(bytes).toString(),
        'bytes': bytes.length,
      });
    }

    final manifest = {
      'createdAt': params.timestamp,
      'db': params.dbRelativePath,
      'mediaDir': params.mediaRelativeDir,
      'entries': entries,
      // 무엇을 담았는지. 적혀 있지 않은 예전 백업은 클립만 담긴 것으로 읽는다.
      'parts': params.parts,
      'version': 1,
    };

    final manifestBytes =
        utf8.encode(const JsonEncoder.withIndent('  ').convert(manifest));

    encoder.addArchiveFile(
        a.ArchiveFile('manifest.json', manifestBytes.length, manifestBytes));

    encoder.closeSync();
  }

  /// 별도 Isolate에서 zip을 [params]의 root 아래에 푼다. 푼 만큼을 [onBytes]로
  /// 알린다. 전에는 화면과 같은 데서 풀어, 큰 영상 하나를 푸는 동안 화면이 멈췄다.
  static void _extractAll(({String zipPath, String root}) params,
      [void Function(int bytes)? onBytes]) {
    final input = InputFileStream(params.zipPath);
    var done = 0;
    try {
      for (final file in ZipDecoder().decodeStream(input)) {
        // 압축 안 이름이 묶음 밖을 가리키면(../) 풀지 않는다(5차).
        final outPath = safeExtractPath(params.root, file.name);
        if (outPath == null) {
          throw StateError('백업 파일 안에 이상한 경로가 있어요: ${file.name}');
        }
        if (!file.isFile) {
          Directory(outPath).createSync(recursive: true);
          continue;
        }
        File(outPath).parent.createSync(recursive: true);
        final out = OutputFileStream(outPath);
        file.writeContent(out);
        out.closeSync();
        onBytes?.call(done += file.size);
      }
    } finally {
      input.closeSync();
    }
  }

  // ─────────────────────────────────────────────────────────────────────────────
  // File Save Helpers
  // ─────────────────────────────────────────────────────────────────────────────

  /// 플랫폼별 파일 저장 다이얼로그 호출.
  Future<BackupSaveResult> _save(File backupZip, String suggestedName) async {
    try {
      if (debugMobile ?? (Platform.isAndroid || Platform.isIOS)) {
        final params = SaveFileDialogParams(
          sourceFilePath: backupZip.path,
          fileName: suggestedName,
        );
        final dialog = debugSaveDialog ??
            (SaveFileDialogParams params) =>
                FlutterFileDialog.saveFile(params: params);
        final savedPath = await dialog(params);
        // 저장 창을 그냥 닫으면 null이 온다. 실패와 가려 쓴다(5차 362).
        return savedPath == null
            ? BackupSaveResult.cancelled
            : BackupSaveResult.saved;
      } else {
        final bytes = await backupZip.readAsBytes();
        await FileSaver.instance.saveFile(
          name: suggestedName,
          bytes: bytes,
          mimeType: MimeType.zip,
        );
        return BackupSaveResult.saved;
      }
    } catch (e) {
      AppLogger.w('[Backup] 저장 창에서 실패: $e');
      return isDiskFullError(e)
          ? BackupSaveResult.diskFull
          : BackupSaveResult.failed;
    }
  }

  // ─────────────────────────────────────────────────────────────────────────────
  // Public API: Restore
  // ─────────────────────────────────────────────────────────────────────────────

  /// 백업 파일을 고르고, 안에 무엇이 들었는지 읽는다. 고르지 않고 닫으면 null.
  ///
  /// 전에는 무엇을 불러올지 먼저 고르고 파일을 골랐다. 파일에 무엇이 들었는지
  /// 모르는 채로 골라서 '파일에 없는 것은 건너뛰어요.'라고 적어 둬야 했고, 하나도
  /// 안 맞으면 끝에 가서야 알았다(군더더기 덜기, 12-29).
  Future<PickedBackup?> pickBackup() async {
    final path = await _pickZip();
    if (path == null) return null;
    final input = InputFileStream(path);
    try {
      final archive = ZipDecoder().decodeStream(input);
      final manifest = archive.files.firstWhere(
        (f) => f.isFile && f.name == 'manifest.json',
        orElse: () => archive.files.firstWhere((f) =>
            f.isFile &&
            p.basename(f.name).trim().toLowerCase() == 'manifest.json'),
      );
      final map = jsonDecode(utf8.decode(manifest.content)) as Map;
      // manifest.json은 다른 프로그램의 zip에도 흔한 이름이다. 우리 백업에는
      // 늘 담은 파일 목록이 있다.
      if (map['entries'] is! List) {
        throw const FormatException('not a parrokit backup');
      }
      return (path: path, parts: BackupParts.fromManifest(map['parts']));
    } catch (_) {
      await discardPickedCopy(path);
      rethrow;
    } finally {
      await input.close();
    }
  }

  Future<String?> _pickZip() async {
    final res = await FilePicker.platform.pickFiles(
      type: FileType.custom,
      allowedExtensions: ['zip'],
    );
    if (res == null || res.files.isEmpty) return null;
    return res.files.single.path;
  }

  /// 고르면서 앱의 임시 폴더에 생긴 사본을 지운다. 영상까지 담긴 백업은 몇
  /// GB라 고르기만 하고 닫아도 그만큼 찼다. 임시 폴더 밖의 파일(사용자의
  /// 원본)은 건드리지 않는다.
  Future<void> discardPickedCopy(String path) async {
    try {
      final real = await File(path).resolveSymbolicLinks();
      // 아이폰의 getTemporaryDirectory는 Caches라 고른 파일이 놓이는 tmp가
      // 아니다. 둘 다 본다.
      for (final dir in [Directory.systemTemp, await getTemporaryDirectory()]) {
        if (!await dir.exists()) continue;
        if (p.isWithin(await dir.resolveSymbolicLinks(), real)) {
          await File(real).delete();
          return;
        }
      }
    } catch (_) {/* 못 지우면 '임시 파일 정리'가 치운다 */}
  }

  /// 백업 파일(.zip)에서 데이터 복원.
  ///
  /// [zipPath]는 [pickBackup]으로 고른 파일. 없으면 여기서 고르게 한다.
  ///
  /// 1. 파일 분석: zip 파일 선택 및 manifest 확인
  /// 2. 압축 해제: 임시 디렉터리에 파일 추출
  /// 3. 데이터 복원: 파일 무결성 검증 후 이동, 앱 재시작
  Future<void> restoreBackup({
    Function(BackupProgress)? onProgress,
    BackupParts only = const BackupParts.all(),
    String accountId = guestAccountId,
    String? zipPath,
    BackupStop? stop,
  }) async {
    // 지난 되돌리기의 숫자를 지운다. 이 값을 안 비우면, 글을 못 읽고 넘어간
    // 되돌리기 뒤에 화면이 '문장 3개를 불러왔어요' 같은 지난번 숫자를 그대로
    // 보여 준다(5차).
    lastStudyRestore = (sentences: 0, words: 0);
    lastRestoreLeftLevel = false;

    // 1단계: 파일 분석
    onProgress?.call(BackupProgress(state: BackupProgressState.analyzing));

    zipPath ??= await _pickZip();
    // 고르기 창을 그냥 닫은 것은 실패가 아니다(5차 362).
    if (zipPath == null) throw const BackupCancelled();

    final appDir = await _appDocDir();
    final ts = DateTime.now().millisecondsSinceEpoch;

    // 이전 임시 폴더와 예전에 떠 둔 DB 사본 정리(5차 388).
    //
    // 사본(paro.db.bak_*)은 387 전까지 지워지지 않아 되돌릴 때마다 쌓였다.
    // DB 하나가 수십 MB라 그대로 두면 기기 용량을 갉아먹는다.
    await cleanRestoreLeftovers(appDir);

    final tmpDir = Directory(p.join(appDir.path, '.restore_tmp_$ts'));
    await tmpDir.create(recursive: true);

    Archive archive;
    try {
      final inputStream = InputFileStream(zipPath);
      archive = ZipDecoder().decodeStream(inputStream);
      await inputStream.close();
    } catch (e) {
      try {
        await _deleteDir(tmpDir);
      } catch (_) {}
      rethrow;
    }

    // 푼 것을 하나씩 다시 읽어 맞는지 보므로, 목록(manifest)만 빼고 두 번 센다.
    var unpacked = 0;
    var toCheck = 0;
    for (final file in archive.files) {
      unpacked += file.size;
      if (p.basename(file.name) != 'manifest.json') toCheck += file.size;
    }
    void extracted(int bytes) => onProgress?.call(BackupProgress(
          state: BackupProgressState.extracting,
          totalBytes: unpacked + toCheck,
          processedBytes: bytes,
        ));

    /// 여기까지는 임시 폴더만 썼다. 그만두라고 했으면 그것만 지우고 멈춘다.
    Future<void> stopIfAsked() async {
      try {
        stop?.check();
      } on BackupCancelled {
        try {
          await _deleteDir(tmpDir);
        } catch (_) {}
        rethrow;
      }
    }

    // 2단계: 압축 해제
    extracted(0);

    try {
      await _runApart(_extractAll, (zipPath: zipPath, root: tmpDir.path),
          onBytes: extracted, stop: stop);
    } catch (e) {
      try {
        await _deleteDir(tmpDir);
      } catch (_) {}
      rethrow;
    }

    // manifest.json 로드
    Future<File?> findManifestIn(Directory root) async {
      final exact = File(p.join(root.path, 'manifest.json'));
      if (await exact.exists()) return exact;
      await for (final ent in root.list(recursive: true, followLinks: false)) {
        if (ent is File &&
            p.basename(ent.path).trim().toLowerCase() == 'manifest.json') {
          return ent;
        }
      }
      return null;
    }

    final tmpManifest = await findManifestIn(tmpDir);
    if (tmpManifest == null) {
      try {
        await _deleteDir(tmpDir);
      } catch (_) {}
      throw StateError('Backup manifest.json not found in archive.');
    }

    Map<String, dynamic> manifestMap;
    try {
      manifestMap =
          jsonDecode(await tmpManifest.readAsString()) as Map<String, dynamic>;
    } catch (e) {
      try {
        await _deleteDir(tmpDir);
      } catch (_) {}
      throw StateError('Invalid manifest.json.');
    }

    // manifest가 위치한 디렉토리를 기준으로 파일 찾기
    final manifestDir = tmpManifest.parent;

    // 엔트리 검증
    final List entries = manifestMap['entries'] ?? [];
    var checked = 0;
    for (final e in entries) {
      await stopIfAsked();
      final rel = (e['path'] as String?) ?? '';
      if (rel.isEmpty || p.isAbsolute(rel) || rel.contains('..')) {
        try {
          await _deleteDir(tmpDir);
        } catch (_) {}
        throw StateError('Unsafe path in manifest: $rel');
      }
      // manifest 디렉토리 기준으로 파일 찾기
      final tmpFile = File(p.join(manifestDir.path, rel));
      if (!await tmpFile.exists()) {
        try {
          await _deleteDir(tmpDir);
        } catch (_) {}
        throw StateError('Missing file from archive: $rel');
      }
      final expectedSha = (e['sha256'] as String?) ?? '';
      if (expectedSha.isNotEmpty) {
        final sha = await _sha256OfFile(tmpFile);
        if (sha != expectedSha) {
          try {
            await _deleteDir(tmpDir);
          } catch (_) {}
          throw StateError('Hash mismatch for $rel');
        }
      }
      extracted(unpacked + (checked += await tmpFile.length()));
    }

    // 백업에 무엇이 담겼는지. 예전 백업에는 이 칸이 없어 클립만 담긴 것으로 읽는다.
    final inFile = BackupParts.fromManifest(manifestMap['parts']);
    final restoring = only.intersect(inFile);

    // 고른 것이 이 파일에 하나도 없으면 여기서 멈춘다(5차).
    //
    // 전에는 그대로 끝까지 가서 '다 됐어요 / 다 불러왔어요.'를 띄웠다.
    // 클립만 고르고 문장·단어만 담긴 파일을 고르면 아무것도 안 들어오는데
    // 다 들어온 것처럼 말했다. 되찾는 자리라 더 나쁘다 - 다 돌아온 줄 알고
    // 진짜 백업 파일을 지운다.
    if (restoring.isEmpty) {
      try {
        await _deleteDir(tmpDir);
      } catch (_) {}
      throw Exception(backupNothingRestoredMessage);
    }

    // 3단계: 데이터 복원. 여기부터는 지금 자료가 바뀌므로 그만두지 못한다.
    await stopIfAsked();
    onProgress?.call(BackupProgress(state: BackupProgressState.restoring));

    // 문장·단어 되돌리기. 파일 옮기기 전에 해 둔다(앱이 다시 켜지기 때문).
    var idMap = const <String, String>{};
    if (restoring.needsStudyFile) {
      final studyFile = File(p.join(manifestDir.path, studyDataFileName));
      if (await studyFile.exists()) {
        try {
          final source = await studyFile.readAsString();
          lastStudyRestore = await importStudyData(
            accountId,
            source,
            sentences: restoring.sentences,
            words: restoring.words,
          );
          // 새로 들어온 문장·단어의 id에 아래 진도를 잇는다.
          idMap = await studyIdMap(
            accountId,
            source,
            sentences: restoring.sentences,
            words: restoring.words,
          );
        } catch (_) {
          // 문장·단어를 못 읽어도 클립 되돌리기는 이어 간다.
        }
      }
    }

    // 진도 되돌리기. 백업에 없는 칸은 건드리지 않는다(5차 566).
    if (restoring.needsStudyFile) {
      final progressFile = File(p.join(manifestDir.path, progressDataFileName));
      if (await progressFile.exists()) {
        try {
          final raw = await progressFile.readAsString();
          await importProgress(
            raw,
            sentences: restoring.sentences,
            words: restoring.words,
            accountId: accountId,
            idMap: idMap,
          );
          lastRestoreLeftLevel =
              restoring.sentences && progressLeavesLevel(raw, accountId);
        } catch (_) {
          // 진도를 못 읽어도 나머지 되돌리기는 이어 간다.
        }
      }
    }

    // 클립을 고르지 않았으면 파일은 건드리지 않는다(앱도 다시 켜지 않는다).
    if (!restoring.clips) {
      try {
        await _deleteDir(tmpDir);
      } catch (_) {}
      return;
    }

    // 현재 DB 백업. 되돌리다 멈추면 이 파일로 제자리에 돌려놓는다(5차 387).
    final dbFileNow = await _dbFile();
    String? dbBackupPath;
    try {
      if (await dbFileNow.exists()) {
        dbBackupPath = '${dbFileNow.path}.bak_$ts';
        await dbFileNow.copy(dbBackupPath);
      }
    } catch (_) {
      if (dbBackupPath != null) await deleteFileQuietly(File(dbBackupPath));
      try {
        await _deleteDir(tmpDir);
      } catch (_) {}
      rethrow;
    }

    var restored = false;
    try {
      for (final e in entries) {
        if (entries.indexOf(e) % 5 == 0) {
          await Future.delayed(const Duration(milliseconds: 1));
        }

        final rel = e['path'] as String;
        // 문장·단어 글과 진도는 위에서 이미 읽었다. 앱 폴더에 남기지
        // 않는다. 전에는 progress.json만 남겨서, 다음 백업이 앱 폴더를
        // 훑을 때 그 묵은 파일이 새로 만든 것과 함께 담겼다(5차).
        if (rel == studyDataFileName || rel == progressDataFileName) continue;
        // manifest 디렉토리 기준으로 소스 파일 찾기
        final src = File(p.join(manifestDir.path, rel));
        final dst = File(p.join(appDir.path, rel));

        if (!await src.exists()) continue;

        await dst.parent.create(recursive: true);
        try {
          await src.rename(dst.path);
        } catch (_) {
          await src.copy(dst.path);
          try {
            await src.delete();
          } catch (_) {}
        }
      }

      // manifest.json 이동
      final dstManifest = File(p.join(appDir.path, 'manifest.json'));
      await dstManifest.parent.create(recursive: true);
      try {
        await tmpManifest.rename(dstManifest.path);
      } catch (_) {
        await tmpManifest.copy(dstManifest.path);
        try {
          await tmpManifest.delete();
        } catch (_) {}
      }

      // DB가 제자리에 놓였는지 본다. 예전 백업은 'paro.db'로 담겨 있어
      // 그 이름도 함께 찾는다(5차 566).
      final dbRel = dbRelativePath;
      final dbSrc = File(p.join(tmpDir.path, dbRel));
      final dbDst = File(p.join(appDir.path, dbRel));
      if (!await dbSrc.exists() && !await dbDst.exists()) {
        ArchiveFile? dbEntry;
        for (final name in [dbRel, legacyDbRelativePath]) {
          for (final f in archive.files) {
            if (f.isFile && f.name.replaceAll('\\', '/') == name) {
              dbEntry = f;
              break;
            }
          }
          if (dbEntry != null) break;
        }
        if (dbEntry != null) {
          await dbDst.parent.create(recursive: true);
          final out = OutputFileStream(dbDst.path);
          dbEntry.writeContent(out);
          await out.close();
        }
      }
      restored = true;
    } catch (e) {
      // 되돌리다 멈췄다. 백업해 둔 paro.db를 제자리로 돌려놓는다(5차 387).
      // 전에는 여기서도 앱을 다시 켜서, 반쯤 섞인 자료로 돌아왔다.
      if (dbBackupPath != null) {
        try {
          final bak = File(dbBackupPath);
          // 옮긴다. 베끼면 폰이 꽉 찼을 때 제자리 DB를 비운 채 멈춘다.
          if (await bak.exists()) await bak.rename(dbFileNow.path);
        } catch (error) {
          AppLogger.e('[Backup] 되돌리기 실패 뒤 DB 복구도 실패', error: error);
        }
      }
      rethrow;
    } finally {
      try {
        await _deleteDir(tmpDir);
      } catch (_) {}
      // 다 끝났을 때만 앱을 다시 켠다. 실패하면 화면이 까닭을 보여 줘야 한다.
      if (restored) {
        if (dbBackupPath != null) {
          try {
            await File(dbBackupPath).delete();
          } catch (_) {}
        }
        Restart.restartApp();
      }
    }
  }

  // ───────────────────────────────────────────────────────────────────────────
  // Utilities
  // ───────────────────────────────────────────────────────────────────────────

  /// 되돌리기가 남긴 임시 폴더와 예전 DB 사본을 치운다(5차 388).
  ///
  /// 되돌리기를 시작할 때 한 번 부른다. 지금 쓰는 paro.db는 건드리지 않는다.
  @visibleForTesting
  Future<void> cleanRestoreLeftovers(Directory appDir) async {
    try {
      await for (final ent
          in appDir.list(recursive: false, followLinks: false)) {
        final name = p.basename(ent.path);
        final isTempDir = ent is Directory && name.startsWith('.restore_tmp_');
        final isOldDbCopy = ent is File &&
            (name.startsWith('$dbRelativePath.bak_') ||
                name.startsWith('$legacyDbRelativePath.bak_'));
        if (!isTempDir && !isOldDbCopy) continue;
        try {
          if (ent is Directory) {
            await ent.delete(recursive: true);
          } else {
            await ent.delete();
          }
        } catch (_) {}
      }
    } catch (_) {}
  }

  /// 디렉터리 삭제 (존재 시).
  Future<void> _deleteDir(Directory dir) async {
    if (await dir.exists()) {
      await dir.delete(recursive: true);
    }
  }

  /// 숫자를 2자리 문자열로 패딩.
  String pad2(int n) => n.toString().padLeft(2, '0');
}
