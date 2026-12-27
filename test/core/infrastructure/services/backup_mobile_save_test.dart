// 휴대폰에서 백업을 저장하는 길(안드로이드 점검 76번, 12-21).
//
// 휴대폰(안드로이드·아이폰)은 만든 zip을 시스템 저장 창으로 내보낸다. 창을
// 그냥 닫으면 실패가 아니라 그만둔 것이다(5차 362). 저장했든 그만뒀든 앱 폴더에
// 만든 zip은 지운다. 데스크톱 길은 `backup_create_test.dart`가 본다.
//
// 실행: flutter test test/core/infrastructure/services/backup_mobile_save_test.dart
import 'dart:io';

import 'package:flutter_file_dialog/flutter_file_dialog.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:parrokit/core/infrastructure/services/backup_cancelled.dart';
import 'package:parrokit/core/infrastructure/services/backup_service.dart';
import 'package:parrokit/core/shared/utils/user_error_message.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider_platform_interface/path_provider_platform_interface.dart';
import 'package:plugin_platform_interface/plugin_platform_interface.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _Paths extends PathProviderPlatform with MockPlatformInterfaceMixin {
  _Paths(this.docs);
  final String docs;
  @override
  Future<String?> getApplicationDocumentsPath() async => docs;
  @override
  Future<String?> getTemporaryPath() async => docs;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late Directory docs;
  final service = BackupService.instance;

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    docs = Directory.systemTemp.createTempSync('backup_mobile');
    PathProviderPlatform.instance = _Paths(docs.path);
    File(p.join(docs.path, 'app.db')).writeAsStringSync('DB');
    BackupService.debugMobile = true;
  });

  tearDown(() {
    BackupService.debugMobile = null;
    BackupService.debugSaveDialog = null;
    docs.deleteSync(recursive: true);
  });

  List<String> zipsLeft() => [
        for (final f in docs.listSync(recursive: true).whereType<File>())
          if (f.path.endsWith('.zip')) f.path
      ];

  test('만든 zip을 백업 이름으로 저장 창에 넘기고, 저장하면 앱 폴더 zip은 지운다', () async {
    SaveFileDialogParams? asked;
    var existedWhenAsked = false;
    BackupService.debugSaveDialog = (params) async {
      asked = params;
      existedWhenAsked = File(params.sourceFilePath!).existsSync();
      return '/storage/Download/${params.fileName}';
    };

    await service.createBackup();

    expect(asked, isNotNull);
    expect(asked!.fileName, startsWith('Parrokit_백업_'));
    expect(asked!.fileName, endsWith('.zip'));
    expect(existedWhenAsked, isTrue, reason: '저장 창에 넘길 때 zip이 있어야 한다');
    expect(zipsLeft(), isEmpty);
  });

  test('저장 창을 그냥 닫으면 그만둔 것이고, 앱 폴더 zip은 지운다', () async {
    BackupService.debugSaveDialog = (_) async => null;

    await expectLater(service.createBackup(), throwsA(isA<BackupCancelled>()));
    expect(zipsLeft(), isEmpty);
  });

  test('저장하다 폰이 꽉 차면 그렇게 말하고, 앱 폴더 zip은 지운다', () async {
    BackupService.debugSaveDialog = (_) async => throw PlatformException(
        code: 'save_file_failed',
        message: 'write failed: ENOSPC (No space left on device)');

    await expectLater(service.createBackup(),
        throwsA(predicate((e) => '$e'.contains(diskFullMessage))));
    expect(zipsLeft(), isEmpty);
  });

  // 전에는 반쯤 만든 zip이 다음 백업까지 남아 꽉 찬 폰을 더 채웠다('마3', 12-26).
  test('압축하다 실패하면 만들던 zip을 지운다', () async {
    BackupService.debugSaveDialog = (_) async => 'x';
    // DB 자리에 읽을 수 없는 파일을 둔다.
    final db = File(p.join(docs.path, 'app.db'));
    Process.runSync('chmod', ['000', db.path]);
    addTearDown(() => Process.runSync('chmod', ['644', db.path]));

    await expectLater(service.createBackup(), throwsA(anything));
    expect(zipsLeft(), isEmpty);
  });
}
