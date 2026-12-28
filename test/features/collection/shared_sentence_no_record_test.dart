// 저장하지 않은 남의 문장은 들어도 내 기록이 쌓이지 않는다(5차 410, 사용자 신고).
//
// 둘러보기·홈에서 남의 문장 소리를 듣기만 해도 그 문장의 '듣기 N회'가
// 쌓여 친밀도(숙련도)가 올라갔다. 따라 말하기와 기록 칸은 이미 내 문장일
// 때만 보이는데 듣기만 새어 나갔다.
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

String _sheetBody() {
  final source = File('lib/features/collection/shell/presentation/widgets/'
          'sentence_collection_preview.dart')
      .readAsStringSync();
  const start = 'class _SentenceDetailSheetState';
  final from = source.indexOf(start);
  expect(from, greaterThan(0));
  final to = source.indexOf('\nclass ', from + start.length);
  return source.substring(from, to == -1 ? source.length : to);
}

void main() {
  test('듣기 수는 내 문장일 때만 센다', () {
    final body = _sheetBody();
    final at = body.indexOf('void countListen()');
    expect(at, greaterThan(0));
    final head = body.substring(at, at + 200);
    expect(head, contains('if (!widget.saved) return;'),
        reason: '저장하지 않은 문장은 듣기 수를 세지 않는다');
  });

  // 따라 말하기 자리는 내 문장일 때만 보이지만 세는 쪽에서도 한 번 더 막는다
  // (5차 410). 듣기 쪽만 지켜져 있었다(정리 잡 반복 779).
  test('따라 말하기 수도 내 문장일 때만 센다', () {
    final body = _sheetBody();
    final at = body.indexOf('Future<void> completePractice(');
    expect(at, greaterThan(0));
    final head = body.substring(at, at + 300);
    expect(head, contains('if (!widget.saved) return;'));
  });

  test('친밀도 표시도 내 문장일 때만 그린다', () {
    final body = _sheetBody();
    final at = body.indexOf('_MasteryBadge(');
    expect(at, greaterThan(0));
    final before = body.substring(at < 220 ? 0 : at - 220, at);
    expect(before, contains('if (widget.saved)'));
  });
}
