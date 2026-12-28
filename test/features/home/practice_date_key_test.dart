// 대시보드가 연습 달력과 같은 날짜 열쇠로 기록을 찾는다(정리 잡 반복 324).
//
// 연습 달력(`PracticeCalendar.dateKey`)이 'yyyy-MM-dd'로 기록을 적는데,
// 학습 정원이 같은 글을 제 손으로 다시 지어 찾았다.
// 한쪽만 바뀌면(예: 앞 0을 빼면) 기록은 있는데 정원이 조용히 빈다.
//
// 실행: flutter test test/features/home/practice_date_key_test.dart
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:parrokit/core/content/practice_calendar.dart';

void main() {
  test('달력 열쇠는 앞 0을 채운 yyyy-MM-dd다', () {
    expect(PracticeCalendar.dateKey(DateTime(2026, 1, 5)), '2026-01-05');
    expect(PracticeCalendar.dateKey(DateTime(2026, 12, 31, 23, 59)),
        '2026-12-31');
  });

  test('날짜 열쇠를 손으로 짓는 곳은 달력과 사용자 파일뿐이다', () {
    final owners = <String>[];
    for (final file in Directory('lib')
        .listSync(recursive: true)
        .whereType<File>()
        .where((f) => f.path.endsWith('.dart'))) {
      if (file.readAsStringSync().contains(".year.toString().padLeft(4, '0')}-'")) {
        owners.add(file.path);
      }
    }
    expect(owners..sort(), [
      'lib/core/content/practice_calendar.dart',
      // 사용자의 커밋 안 된 작업이 있는 파일이라 이 루프가 건드리지 않는다.
      'lib/features/home/dashboard/presentation/character_dashboard_screen.dart',
    ]);
    expect(
        File('lib/features/home/dashboard/presentation/widgets/study_garden_preview.dart')
            .readAsStringSync(),
        contains('String dateKey(DateTime date) => PracticeCalendar.dateKey(date);'));
  });
}
