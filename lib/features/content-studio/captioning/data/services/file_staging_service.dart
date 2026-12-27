// ============================================================================
// lib/features/_content/editor/data/services/file_staging_service.dart
// ============================================================================
//
// [역할]
// 비디오 파일 스테이징 서비스.
// 임시 저장, 최종 저장, 오래된 파일 정리 기능.
//
// [레이어]
// Data Layer > Services
// ============================================================================

import 'dart:io';

import 'package:flutter/foundation.dart';

import 'package:parrokit/core/infrastructure/services/work_files.dart';
import 'package:path_provider/path_provider.dart';
import 'package:uuid/uuid.dart';

class FileStagingService {
  final String _stagingDirName;
  final _uuid = const Uuid();

  FileStagingService({String stagingDirName = 'video_staging'})
      : _stagingDirName = stagingDirName;

  /// 업로드 시 임시 동영상 저장 경로
  Future<Directory> _ensureStagingDir() async {
    final base = await workDirectory();
    final dir = Directory('${base.path}/$_stagingDirName');
    if (!await dir.exists()) {
      await dir.create(recursive: true);
    }
    return dir;
  }

  /// 최종 저장 경로
  Future<Directory> _ensureFinalDir() async {
    final base = await getApplicationDocumentsDirectory();
    final dir = Directory('${base.path}/videos');
    if (!await dir.exists()) {
      await dir.create(recursive: true);
    }
    return dir;
  }

  /// 확장자 반환 (".mp4")
  String _extensionOf(String path) {
    if (path.contains('.')) {
      // '.'의 인덱스 위치로 부분 문자열을 가져옴.
      return path.substring(path.lastIndexOf('.'));
    } else {
      return '.mp4';
    }
  }

  /// 확장자를 반환하는데 추천 값(suggested)을 먼저한 후 반환
  String _guessExt(String path, String? suggested) {
    String pick(String s) {
      if (s.contains('.')) {
        return s.substring(s.lastIndexOf('.'));
      } else {
        return '';
      }
    }

    final fromSug = suggested != null ? pick(suggested) : '';
    final fromPath = pick(path);
    return (fromSug.isNotEmpty
        ? fromSug
        : fromPath.isNotEmpty
            ? fromPath
            : '.mp4');
  }

  /// 파일을 바이트 단위로 쓰기
  ///
  /// 테스트가 잘린 복사를 만들 수 있게 열어 두었다(정리 잡 반복 806). 전에는
  /// `finalize`의 길이 검사를 `exists() || 길이 같음`으로 바꿔도 아무 테스트도
  /// 안 걸렸다 - 그러면 잘린 영상을 받아들이고 임시 원본을 지운다.
  @visibleForTesting
  Future<void> copyByStream(Stream<List<int>> input, File dest) async {
    final sink = dest.openWrite();
    try {
      await input.pipe(sink);
    } finally {
      await sink.close();
    }
  }

  /// 목적지 경로에 파일 저장
  Future<String> stageFromPath(String srcPath, {String? suggestedName}) async {
    final dir = await _ensureStagingDir();
    final ext = _guessExt(srcPath, suggestedName);
    final name = '${DateTime.now().millisecondsSinceEpoch}_${_uuid.v4()}$ext';
    final dest = File('${dir.path}/$name');
    try {
      await copyByStream(File(srcPath).openRead(), dest);
    } catch (_) {
      // 쓰다 만 사본을 남기지 않는다. 저장 공간이 모자라 멈춘 것이면 이
      // 사본이 남은 공간을 마저 먹는다(손님 눈 목록 4 '어').
      await _deleteQuietly(dest);
      rethrow;
    }
    return dest.path;
  }

  /// 고르기 플러그인이 만든 사본을 베끼지 않고 그대로 옮겨 온다. 긴 영상은 몇
  /// GB도 되어, 한 벌 더 베끼면 오래 걸리고 자리도 두 배로 먹는다.
  Future<String> adoptPickerCopy(String pickedPath,
      {String? suggestedName}) async {
    final temp = (await getTemporaryDirectory()).path;
    if (pickedPath.startsWith('$temp/') && !isInStaging(pickedPath)) {
      final dir = await _ensureStagingDir();
      final name = '${DateTime.now().millisecondsSinceEpoch}_${_uuid.v4()}'
          '${_guessExt(pickedPath, suggestedName)}';
      try {
        return (await File(pickedPath).rename('${dir.path}/$name')).path;
      } on FileSystemException {/* 옮길 수 없는 자리면 베낀다 */}
    }
    final staged =
        await stageFromPath(pickedPath, suggestedName: suggestedName);
    await discardPickerCopy(pickedPath);
    return staged;
  }

  Future<void> discard(String stagedPath) async {
    await _deleteQuietly(File(stagedPath));
  }

  /// 고르기 플러그인이 임시 폴더에 만들어 둔 사본을 지운다. 스테이징으로
  /// 옮긴 뒤엔 쓸 데가 없다.
  ///
  /// 안드로이드 file_picker는 고른 파일을 `cache/file_picker/` 아래에 한 벌
  /// 복사해 준다. 우리가 그걸 또 스테이징으로 복사해서, 영상을 고를 때마다
  /// 그 크기의 두 배가 임시 파일로 쌓였다(5분 80MB 영상 두 번에 324MB —
  /// 안드로이드 점검 100번, 12-21). 임시 폴더 밖(사용자 원본)과 스테이징
  /// 안은 건드리지 않는다.
  Future<void> discardPickerCopy(String pickedPath) async {
    if (isInStaging(pickedPath)) return;
    final temp = (await getTemporaryDirectory()).path;
    if (!pickedPath.startsWith('$temp/')) return;
    await _deleteQuietly(File(pickedPath));
  }

  /// 최종 저장
  ///
  /// 복사가 중간에 끊기면 반쯤 쓰인 파일을 지우고 던진다. 전에는 그냥 던져서
  /// 깨진 영상이 videos/ 아래에 남았고, sweepOld는 임시 폴더만 쓸기 때문에
  /// 아무도 치우지 않았다. 저장 용량에는 계속 잡힌다.
  ///
  /// 다 쓴 뒤 길이도 원본과 맞는지 본다. 전에는 `length > 0`만 봐서 잘린
  /// 파일도 통과했고, 그대로 임시 원본을 지워서 되돌릴 수가 없었다.
  ///
  /// [keepStaged]를 켜면 임시 파일을 남긴다. 같은 영상으로 클립을 하나 더 만들 때.
  Future<String> finalize(String stagedPath, {bool keepStaged = false}) async {
    final finalDir = await _ensureFinalDir();
    final ext = _extensionOf(stagedPath);
    final name = '${DateTime.now().millisecondsSinceEpoch}_${_uuid.v4()}$ext';
    final dest = File('${finalDir.path}/$name');

    final sourceLength = await File(stagedPath).length();

    try {
      await copyByStream(File(stagedPath).openRead(), dest);
    } catch (_) {
      await _deleteQuietly(dest);
      rethrow;
    }

    if (await dest.exists() && await dest.length() == sourceLength) {
      if (!keepStaged) await _deleteQuietly(File(stagedPath));
      return 'videos/$name'; // 상대 경로
    }

    await _deleteQuietly(dest);
    throw Exception('Final copy failed');
  }

  Future<void> _deleteQuietly(File file) async {
    try {
      if (await file.exists()) await file.delete();
    } catch (_) {}
  }

  /// 임시 저장 파일이 있는가?
  bool isInStaging(String path) {
    return path.contains('/$_stagingDirName/');
  }

  /// 오래된 임시 저장한 파일 지우기
  /// - 48시간 이상 지난 파일은 정리한다.
  ///
  /// 치우는 일이라 실패해도 던지지 않는다. 편집기를 열 때 기다리지 않고
  /// 부르므로(102번) 던지면 잡을 곳이 없다.
  Future<void> sweepOld({Duration ttl = const Duration(hours: 48)}) async {
    try {
      final dir = await _ensureStagingDir();
      if (!await dir.exists()) return;
      final now = DateTime.now();

      await for (final e in dir.list()) {
        if (e is File) {
          final stat = await e.stat();
          if (now.difference(stat.modified) > ttl) {
            try {
              await e.delete();
            } catch (_) {}
          }
        }
      }
    } catch (_) {/* 다음에 열 때 다시 치운다 */}
  }
}
