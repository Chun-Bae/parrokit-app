// 문장·단어 파일을 기기에 저장(안드로이드 점검 111번, 12-21).
//
// 안드로이드 공유 창엔 기기에 파일로 남기는 칸이 없어 더보기 '문장·단어
// 주고받기'에 '기기에 저장'을 두었다. 저장 창(SAF)에 넘기는 이름·내용과,
// 닫았을 때·저장했을 때를 본다. 임시 파일은 남기지 않는다.
//
// 실행: flutter test test/features/settings/study_file_save_test.dart
import 'dart:io';

import 'package:flutter_file_dialog/flutter_file_dialog.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:parrokit/core/content/study_file_name.dart';
import 'package:parrokit/features/settings/more/presentation/sections/study_file_save.dart';

void main() {
  late Directory temp;
  setUp(() => temp = Directory.systemTemp.createTempSync('study_save'));
  tearDown(() => temp.deleteSync(recursive: true));

  final now = DateTime(2026, 12, 21, 20, 39, 19);

  test('저장 창에 내보내기와 같은 이름·내용을 넘기고, 저장하면 true', () async {
    SaveFileDialogParams? got;
    String? content;
    final saved = await saveStudyFileToDevice('{"sentences":[]}',
        now: now, tempDir: temp, saveDialog: (params) async {
      got = params;
      content = await File(params.sourceFilePath!).readAsString();
      return '/storage/emulated/0/Download/x.json';
    });
    expect(saved, isTrue);
    expect(got!.fileName, studyFileName(now));
    expect(content, '{"sentences":[]}');
    expect(temp.listSync(), isEmpty); // 임시 파일은 지운다
  });

  test('저장 창을 닫으면 false, 임시 파일도 남지 않는다', () async {
    final saved = await saveStudyFileToDevice('{}',
        now: now, tempDir: temp, saveDialog: (_) async => null);
    expect(saved, isFalse);
    expect(temp.listSync(), isEmpty);
  });
}
