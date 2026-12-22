// 만든 음성을 기기에 내려받는 길(안드로이드 점검 51번·76번, 12-21).
//
// 휴대폰(안드로이드·아이폰)은 시스템 저장 창으로 내보낸다(백업과 같은 길).
// FileSaver는 안드로이드에선 앱 전용 폴더(Android/data/…)에, 아이폰에선 파일
// 앱에 안 보이는 Documents에 써서 사용자가 찾을 수 없었다. 데스크톱은 전처럼
// FileSaver가 다운로드 폴더에 쓴다.
//
// 화면에서 떼어 둔 것은 두 길을 테스트가 다 보게 하려고다.

import 'dart:io';
import 'dart:typed_data';

import 'package:file_saver/file_saver.dart';
import 'package:flutter_file_dialog/flutter_file_dialog.dart';
import 'package:parrokit/features/content-studio/tts/presentation/tts_file_name.dart';

/// 휴대폰 저장 창. 저장한 곳을 돌려주고, 그냥 닫으면 null.
typedef TtsSaveDialog = Future<String?> Function(SaveFileDialogParams params);

/// 데스크톱 저장. [name]은 확장자 없는 이름.
typedef TtsDesktopSave = Future<void> Function(String name, Uint8List bytes);

/// [path]의 음성을 내려받는다. 저장했으면 true, 저장 창을 그냥 닫으면 false.
/// 실패는 던진다(부르는 쪽이 알린다).
Future<bool> downloadTtsAudio(
  String path, {
  DateTime? now,
  bool? mobile,
  TtsSaveDialog? saveDialog,
  TtsDesktopSave? desktopSave,
}) async {
  final at = now ?? DateTime.now();
  final isMobile = mobile ?? (Platform.isAndroid || Platform.isIOS);
  if (isMobile) {
    final dialog = saveDialog ??
        (SaveFileDialogParams params) =>
            FlutterFileDialog.saveFile(params: params);
    final saved = await dialog(SaveFileDialogParams(
      sourceFilePath: path,
      fileName: ttsDownloadName(path, at),
    ));
    return saved != null;
  }
  final bytes = await File(path).readAsBytes();
  final save = desktopSave ??
      (String name, Uint8List data) => FileSaver.instance.saveFile(
            // 전에는 작은따옴표 안에서 \$를 써서 파일 이름이
            // 'Parrokit_TTS_${DateTime.now()...}' 그대로 저장됐다(5차 411).
            name: name,
            bytes: data,
            ext: 'mp3',
            mimeType: MimeType.mp3,
          );
  await save(ttsFileName(at), bytes);
  return true;
}
