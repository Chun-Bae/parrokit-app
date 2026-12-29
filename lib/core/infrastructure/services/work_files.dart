import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

/// 테스트에서 안드로이드인 척할 때 정한다. 비우면 진짜 기기를 본다.
@visibleForTesting
bool? debugWorkFilesOnAndroid;

bool _swept = false;

/// 쓰는 중이거나 다시 만들기 아까운 파일을 두는 곳: 클립으로 만들려고 고른 영상,
/// 자막 넣은 영상, 패롯을 내고 만든 음성.
///
/// 안드로이드는 저장 공간이 거의 차면 앱을 쓰는 중에도 1분마다 임시 폴더(`cache`)를
/// 비운다. 자막 넣은 영상을 만들고 1분 뒤 '기기에 저장'을 누르면 파일이 이미 없어
/// 저장하지 못했다(손님 눈 목록 36 '히2', 12-26 에뮬레이터). 그래서 안드로이드에서는
/// 시스템이 비우지 않는 `no_backup`에 둔다. 이름대로 자동 백업에도 안 올라간다
/// (`files`에 두면 큰 영상이 백업 한도를 넘긴다).
///
/// `no_backup`에는 다른 라이브러리 파일도 있어서 우리 폴더를 따로 둔다. 아이폰은 앱이
/// 떠 있는 동안 비우지 않으므로 그대로 임시 폴더다.
Future<Directory> workDirectory() async {
  if (!(debugWorkFilesOnAndroid ?? Platform.isAndroid)) {
    return getTemporaryDirectory();
  }
  final files = await getApplicationSupportDirectory();
  final dir = Directory('${files.parent.path}/no_backup/parrokit_work');
  if (!await dir.exists()) await dir.create(recursive: true);
  if (!_swept) {
    _swept = true;
    unawaited(sweepWorkFiles(dir));
  }
  return dir;
}

/// 시스템이 대신 비워 주지 않으니 오래된 파일은 여기서 치운다. 안의 폴더(고른 영상,
/// 자막 넣은 영상)는 쓰는 곳이 스스로 치운다.
@visibleForTesting
Future<void> sweepWorkFiles(
  Directory dir, {
  Duration ttl = const Duration(days: 30),
  DateTime? now,
}) async {
  final before = (now ?? DateTime.now()).subtract(ttl);
  try {
    await for (final entity in dir.list(followLinks: false)) {
      if (entity is! File) continue;
      if ((await entity.stat()).modified.isBefore(before)) {
        await entity.delete();
      }
    }
  } catch (_) {/* 다음에 켤 때 다시 치운다 */}
}

/// 테스트에서 아이폰의 `tmp`인 척할 폴더.
@visibleForTesting
Directory? debugPickerDirectory;

/// 아이폰의 고르기 플러그인이 고른 사진·영상의 사본을 두는 곳.
///
/// 아이폰의 [getTemporaryDirectory]는 `tmp`가 아니라 `Library/Caches`다. 거기만 보고
/// 치워서, 클립으로 만들려고 고른 영상이 고를 때마다 한 벌씩 폰에 남았다(12-29
/// 시뮬레이터에서 11월에 고른 영상까지 그대로 있었다). 안드로이드는 둘이 같다.
Directory? get _pickerDirectory =>
    debugPickerDirectory ?? (Platform.isIOS ? Directory.systemTemp : null);

/// [path]가 임시 폴더에 든 사본인지. 아니면 사용자의 원본이라 지우거나 옮기면 안 된다.
Future<bool> isTemporaryCopy(String path) async {
  try {
    final real = await File(path).resolveSymbolicLinks();
    for (final dir in [await getTemporaryDirectory(), _pickerDirectory]) {
      if (dir == null || !await dir.exists()) continue;
      if (p.isWithin(await dir.resolveSymbolicLinks(), real)) return true;
    }
  } catch (_) {/* 없는 파일은 옮기거나 지울 것도 없다 */}
  return false;
}

/// 고른 뒤 아무도 가져가지 않은 사본(글에 올린 사진, 고르고 닫은 파일)을 앱을 켤 때
/// 치운다. 쓰다 만 글은 사진을 여기서 다시 읽으므로(`WriteDraftKeeper`) 한 달은 둔다.
/// 고친 때가 아니라 놓인 때를 본다 - 사본은 원본의 고친 때를 그대로 갖는다.
Future<void> sweepPickerCopies({
  Duration ttl = const Duration(days: 30),
  DateTime? now,
}) async {
  final before = (now ?? DateTime.now()).subtract(ttl);
  try {
    final dir = _pickerDirectory;
    if (dir == null) return;
    await for (final entity in dir.list(followLinks: false)) {
      if (entity is! File || p.basename(entity.path).startsWith('.')) continue;
      if ((await entity.stat()).changed.isBefore(before)) await entity.delete();
    }
  } catch (_) {/* 다음에 켤 때 다시 치운다 */}
}

/// 공유 창에 넘길 파일의 자리. 지난번에 넘긴 것은 지워서 하나만 남는다. 넘기자마자
/// 지우지 않는 것은, 받는 앱이 나중에 읽기도 해서다.
Future<File> shareFile(String name) async {
  final dir =
      Directory('${(await getTemporaryDirectory()).path}/parrokit_share');
  try {
    if (await dir.exists()) await dir.delete(recursive: true);
  } catch (_) {/* 못 지워도 새 파일은 쓴다 */}
  await dir.create(recursive: true);
  return File('${dir.path}/$name');
}
