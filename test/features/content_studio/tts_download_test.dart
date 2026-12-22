// 만든 음성 내려받기(안드로이드 점검 51번·76번, 12-21).
//
// 휴대폰은 시스템 저장 창으로 내보낸다. 전에는 FileSaver가 안드로이드에선 앱
// 전용 폴더, 아이폰에선 파일 앱에 안 보이는 곳에 써서 사용자가 찾을 수 없었다.
// 두 길(휴대폰·데스크톱)을 플랫폼을 바꿔 끼워 본다.
//
// 실행: flutter test test/features/content_studio/tts_download_test.dart
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_file_dialog/flutter_file_dialog.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:parrokit/features/content-studio/tts/presentation/tts_download.dart';

void main() {
  late Directory tmp;
  setUp(() => tmp = Directory.systemTemp.createTempSync('tts'));
  tearDown(() => tmp.deleteSync(recursive: true));

  final at = DateTime(2026, 1, 5, 3, 7, 9);

  test('휴대폰은 저장 창에 만든 파일과 확장자 붙은 이름을 넘긴다', () async {
    final wav = File('${tmp.path}/voice.wav')..writeAsBytesSync([1, 2]);
    SaveFileDialogParams? asked;
    var desktop = 0;
    final saved = await downloadTtsAudio(
      wav.path,
      now: at,
      mobile: true,
      saveDialog: (params) async {
        asked = params;
        return '/storage/Download/x.wav';
      },
      desktopSave: (_, __) async => desktop++,
    );
    expect(saved, isTrue);
    expect(asked!.sourceFilePath, wav.path);
    expect(asked!.fileName, 'Parrokit_음성_20260105_030709.wav');
    expect(desktop, 0, reason: '휴대폰에서 FileSaver를 쓰면 찾을 수 없는 곳에 쓴다');
  });

  test('휴대폰에서 저장 창을 그냥 닫으면 저장하지 않은 것이다', () async {
    final mp3 = File('${tmp.path}/voice.mp3')..writeAsBytesSync([1]);
    final saved = await downloadTtsAudio(
      mp3.path,
      now: at,
      mobile: true,
      saveDialog: (_) async => null,
    );
    expect(saved, isFalse);
  });

  test('데스크톱은 전처럼 이름과 내용을 넘겨 저장한다', () async {
    final mp3 = File('${tmp.path}/voice.mp3')..writeAsBytesSync([7, 8, 9]);
    String? name;
    Uint8List? bytes;
    var dialogs = 0;
    final saved = await downloadTtsAudio(
      mp3.path,
      now: at,
      mobile: false,
      saveDialog: (_) async {
        dialogs++;
        return null;
      },
      desktopSave: (n, b) async {
        name = n;
        bytes = b;
      },
    );
    expect(saved, isTrue);
    expect(name, 'Parrokit_음성_20260105_030709');
    expect(bytes, [7, 8, 9]);
    expect(dialogs, 0);
  });
}
