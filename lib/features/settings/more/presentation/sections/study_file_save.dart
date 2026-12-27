import 'dart:io';

import 'package:flutter_file_dialog/flutter_file_dialog.dart';
import 'package:path_provider/path_provider.dart';
import 'package:parrokit/core/content/study_file_name.dart';

/// 문장·단어 파일을 기기에 저장했을 때 보일 말.
const studyFileSavedText = '문장·단어 파일을 저장했어요.';

/// 문장·단어 파일을 기기의 고른 곳에 저장한다. 저장했으면 true, 닫았으면 false.
///
/// 안드로이드 공유 창에는 기기에 파일로 남기는 칸이 없다(Quick Share·Drive·
/// Gmail뿐). 아이폰 공유 창엔 '파일에 저장'이 있어 내보내기만으로 됐지만,
/// 안드로이드에선 다른 기기로 옮기려면 Drive를 거쳐야 했다(안드로이드 점검
/// 111번, 12-21 — 자막 내보내기 46번·음성 저장 51번과 같은 까닭). 저장 창은
/// 백업과 같은 `FlutterFileDialog.saveFile`(SAF)이다.
Future<bool> saveStudyFileToDevice(
  String json, {
  DateTime? now,
  Directory? tempDir,
  Future<String?> Function(SaveFileDialogParams params)? saveDialog,
}) async {
  final dir = tempDir ?? await getTemporaryDirectory();
  final name = studyFileName(now ?? DateTime.now());
  final file = File('${dir.path}/$name');
  try {
    await file.writeAsString(json);
    // `FlutterFileDialog.saveFile`은 이름 붙은 인자(`params:`)를 받는다. `??`로
    // 바로 섞으면 타입이 풀려 위치 인자로 불리고, analyze는 못 잡은 채 실행 때
    // NoSuchMethodError가 났다(111번 첫 빌드). 음성·백업 저장과 같은 꼴로 감싼다.
    final dialog = saveDialog ??
        (SaveFileDialogParams params) =>
            FlutterFileDialog.saveFile(params: params);
    final saved = await dialog(
      SaveFileDialogParams(sourceFilePath: file.path, fileName: name),
    );
    return saved != null;
  } finally {
    // 저장 창이 복사해 갔다. 임시 파일은 남길 까닭이 없다.
    try {
      if (await file.exists()) await file.delete();
    } catch (_) {}
  }
}
