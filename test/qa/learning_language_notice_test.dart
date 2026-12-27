// 언어 고르개에 없는 기능을 말하지 않는다(5차 481, 2026-12-23).
//
// 문장 설정에는 고르개 바로 아래에 자물쇠와 '그 외 언어는 준비 중'이
// 붙어 있었다. 고르개는 영어·일본어·중국어를 다 내주는데 그 밑에서
// 잠겼다고 하니 어긋나 보였다.
//
// 고르개 맨 아래에는 '+' 그림과 '새 언어는 이 목록에 계속 추가할 수
// 있어요.'가 있었다. 만드는 쪽 메모인데 쓰는 사람에게는 언어를 더하는
// 단추로 보였고, 눌러도 아무 일이 없었다. 그래서 뺐다.

import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

Iterable<File> _dartFiles() => Directory('lib')
    .listSync(recursive: true)
    .whereType<File>()
    .where((f) => f.path.endsWith('.dart'));

String _code(File file) => file
    .readAsLinesSync()
    .where((line) => !line.trimLeft().startsWith('//'))
    .join('\n');

void main() {
  test('언어가 잠겨 있다고 말하는 화면이 없다', () {
    final offenders = <String>[];
    for (final file in _dartFiles()) {
      if (_code(file).contains('그 외 언어는 준비 중')) offenders.add(file.path);
    }
    expect(offenders, isEmpty, reason: '고르개가 내주는 언어를 두고 잠겼다고 적지 않는다');
  });

  test('쓰는 사람이 언어를 더할 수 있다고 말하는 화면이 없다', () {
    final offenders = <String>[];
    for (final file in _dartFiles()) {
      if (_code(file).contains('새 언어는 이 목록에')) offenders.add(file.path);
    }
    expect(offenders, isEmpty, reason: '언어를 더하는 기능은 없다');
  });
}
