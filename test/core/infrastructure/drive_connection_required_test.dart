// 드라이브에 쓰는 길은 **연결이 없으면 터진다**(정리 잡 반복 121).
//
// 전에는 그 네 줄이 다섯 길에 같게 있었다(올리기·내리기·JSON 올리기·지우기·
// 메타데이터 읽기). 터뜨리는 말이 사람에게 간다 — `userErrorMessage`는 한글이고
// 짧은 글을 '앱이 적어 둔 까닭'으로 보고 그대로 보여 준다. 다섯이 저마다
// 적으면 **한 곳만 다른 말로 알린다.**
//
// 목록을 읽는 길 넷은 **일부러 다르다**(빈 목록이나 null). 보여 줄 것이 없을
// 뿐이고 그 때문에 화면이 멈추면 안 된다.
//
// 실행: flutter test test/core/infrastructure/drive_connection_required_test.dart
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:google_sign_in/google_sign_in.dart';
import 'package:parrokit/core/infrastructure/services/cloud/google_drive_storage_service.dart';
import 'package:parrokit/core/shared/utils/user_error_message.dart';

/// 연결이 없는 드라이브. `connect()`만 가로챈다.
class _NotConnectedDrive extends GoogleDriveStorageService {
  int connectCalls = 0;

  @override
  Future<GoogleSignInAccount?> connect() async {
    connectCalls++;
    return null;
  }
}

void main() {
  test('쓰는 길 다섯은 연결이 없으면 터진다', () async {
    final drive = _NotConnectedDrive();
    final runs = <String, Future<void> Function()>{
      '올리기': () => drive.uploadClipFile(
            file: File('/tmp/parrokit-does-not-exist.mp4'),
            fileName: 'a.mp4',
            clipId: 'c1',
            storagePath: 'Parrokit/a.mp4',
            title: 'a',
            storageBytes: 1,
            durationMs: 1000,
            remoteDocId: 'doc-1',
            ownerScope: 'cloud_account',
          ),
      '내리기': () => drive.downloadClipFile(
            fileId: 'f1',
            destination: File('/tmp/parrokit-does-not-exist.mp4'),
          ),
      'JSON 올리기': () => drive.upsertJsonFile(
            storagePath: 'Parrokit/a.json',
            content: const {},
          ),
      '지우기': () => drive.deleteFile('f1'),
      '메타데이터 읽기': () => drive.fetchFileMetadata('f1'),
    };

    for (final entry in runs.entries) {
      await expectLater(entry.value(), throwsA(isA<StateError>()),
          reason: entry.key);
    }
    expect(drive.connectCalls, runs.length, reason: '길마다 한 번씩 물어본다');
  });

  // 터뜨리는 말이 사람에게 그대로 간다. 영어였다면 fallback이 덮는다.
  test('터뜨리는 말이 사람에게 그대로 간다', () async {
    final drive = _NotConnectedDrive();
    try {
      await drive.deleteFile('f1');
      fail('터지지 않았다');
    } catch (e) {
      expect(userErrorMessage(e, fallback: '대신 쓰는 말'),
          'Google Drive 연결이 필요합니다.');
    }
  });

  // 읽는 길은 터지지 않는다. 이쪽을 묶지 않은 까닭이다.
  test('목록을 읽는 길 넷과 폴더 기록 지우기는 터지지 않는다', () async {
    final drive = _NotConnectedDrive();

    expect(await drive.listClipFolders(), isEmpty);
    expect(await drive.listFilesInFolder('folder-1'), isEmpty);
    expect(await drive.listFilesInFolderPath(const ['Parrokit']), isEmpty);
    expect(await drive.downloadFileContent('f1'), isNull);
    await drive.deleteJsonFile('groups/g1.json');
  });

  group('손으로 적어 둔 곳이 없다', () {
    final source = File(
            'lib/core/infrastructure/services/cloud/google_drive_storage_service.dart')
        .readAsLinesSync()
        .where((line) => !line.trimLeft().startsWith('//'))
        .join('\n');

    test('터뜨리는 자리가 한 곳뿐이다', () {
      expect("throw StateError('Google Drive 연결이 필요합니다.')"
              .allMatches(source)
              .length,
          1);
    });

    test('쓰는 길 다섯이 공용 것을 부른다', () {
      expect('await _requireConnectedAccount();'.allMatches(source).length, 5);
      expect('Future<GoogleSignInAccount> _requireConnectedAccount('
              .allMatches(source)
              .length,
          1);
    });

    // 읽는 길은 그대로 connect()를 부른다. 공용 것으로 바꾸면 터지게 된다.
    test('읽는 길은 그대로 connect를 부른다', () {
      // connect()를 직접 부르는 자리: 읽는 길 넷 + 폴더 기록 지우기 + 공용 것 하나.
      expect('await connect();'.allMatches(source).length, 6);
    });
  });
}
