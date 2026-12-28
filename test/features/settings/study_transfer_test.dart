// 문장·단어를 설정에서도 주고받을 수 있어야 한다(사용자 요청 2026-11-17).
//
// 전에는 보관함 문장 탭의 ⋮ 메뉴에만 있었고 단어는 아예 길이 없었다.
// 백업은 클립과 영상까지 담는 큰 일이라, 글만 주고받고 싶을 때 쓸 자리가
// 따로 필요하다.

import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:parrokit/core/content/study_file_name.dart';

String _code(String path) => File(path)
    .readAsLinesSync()
    .where((line) => !line.trimLeft().startsWith('//'))
    .join('\n');

void main() {
  test('파일 이름이 백업·음성과 같은 꼴이다', () {
    expect(studyFileName(DateTime(2026, 11, 17, 12, 44, 5)),
        'Parrokit_문장단어_20261117_124405.json');
  });

  test('더보기 데이터 칸에 주고받기 줄이 있다', () {
    final code = _code(
        'lib/features/settings/more/presentation/sections/data_section.dart');
    expect(code, contains("title: '문장·단어 주고받기'"));
    expect(code, contains('_openStudyTransferSheet'));
  });

  test('내보내기와 불러오기 둘 다 있다', () {
    final code = _code(
        'lib/features/settings/more/presentation/sections/data_section.dart');
    expect(code, contains("ValueKey('study-export')"));
    expect(code, contains("ValueKey('study-import')"));
    // 백업과 같은 글귀 모음을 쓴다(문장 N개 · 단어 N개).
    expect(code, contains('studyRestoreSummary(count)'));
    // 같은 문장·단어는 건너뛴다. 하지 않는 일을 적지 않는다(12-29).
    expect(code, contains("Text('없는 것만 더해요')"));
    expect(code, isNot(contains("Text('없는 것은 더하고, 고친 것은 바꿔요')")));
    expect(code, isNot(contains('이미 있는 문장·단어는 건너뛰어요\'')));
  });

  // 창 맨 위 글이 제목과 아래 줄을 한 번 더 말했다(군더더기 덜기, 12-28).
  test('창 머리 글은 백업과 다른 점만 말한다', () {
    final code = _code(
        'lib/features/settings/more/presentation/sections/data_section.dart');
    expect(code, contains("'클립과 연습 기록은 백업으로 담아요.'"));
    expect(code, isNot(contains('파일 하나로 내보내고')));
  });

  test('고르지 않고 닫으면 아무 일도 하지 않는다', () {
    final code = _code(
        'lib/features/settings/more/presentation/sections/data_section.dart');
    expect(code, contains('if (path == null) return;'));
    expect(code, contains('if (choice == null || !mounted) return;'));
  });
}
