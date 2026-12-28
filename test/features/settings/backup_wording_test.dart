// 백업·불러오기 안내가 실제로 하는 일과 맞는지(5차 345에서 갱신).
//
// 이제 앞 시트에서 문장·단어·클립을 골라 담고 되돌린다. 클립과 자막은
// paro.db와 영상 파일이라 되돌리면 지금 것이 모두 바뀌고, 문장과 단어는
// 없는 것만 더한다. 안내가 그 차이를 말해야 한다.
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:parrokit/features/settings/more/presentation/widgets/backup_progress_dialog.dart';

Future<String> _descriptionOf(
    WidgetTester tester, BackupDialogType type) async {
  await tester.pumpWidget(MaterialApp(
    home: Scaffold(
      body: BackupProgressDialog(
        type: type,
        onStart: (_) async {},
      ),
    ),
  ));
  await tester.pump();
  final texts = tester
      .widgetList<Text>(find.byType(Text))
      .map((t) => t.data ?? '')
      .where((t) => t.contains('클립'));
  return texts.join('\n');
}

void main() {
  // 백업은 지워지는 것이 없어 묻지 않고 바로 시작한다(12-28). 전에는 '데이터
  // 백업' 창이 "앞에서 고른 것을 파일 하나로 묶어 둬요…"라고 풀이하며 '백업
  // 시작'을 한 번 더 누르게 했다. 클립이 크다는 말은 고르는 창의 줄에 있다.
  testWidgets('백업은 풀이 없이 바로 진행을 보인다', (tester) async {
    final text = await _descriptionOf(tester, BackupDialogType.backup);
    expect(text, isEmpty);
    expect(find.text('백업 시작'), findsNothing);
    expect(find.textContaining('고른 것'), findsNothing);
    await tester.pumpAndSettle();
  });

  testWidgets('클립을 불러오기 전에는 지금 것이 지워진다고 묻는다', (tester) async {
    final text = await _descriptionOf(tester, BackupDialogType.restore);
    expect(text, restoreClipsWarning);
    expect(text, contains('모두 지워지고'));
    expect(find.text('불러오기 시작'), findsOneWidget);
  });

  // 한 흐름을 두 이름으로 부르던 것(5차 487). 여는 단추와 진행 창은
  // '불러오기'인데 고르기 시트만 '되돌리기'였고, 끝난 뒤 안내는
  // '되돌렸어요'였다.
  test('되돌리는 쪽은 어디서나 불러오기라 부른다', () {
    const paths = [
      'lib/features/settings/more/presentation/widgets/backup_parts_sheet.dart',
      'lib/features/settings/more/presentation/widgets/backup_progress_dialog.dart',
      'lib/core/content/study_data_transfer.dart',
    ];
    for (final path in paths) {
      final code = File(path)
          .readAsLinesSync()
          .where((l) => !l.trimLeft().startsWith('//'))
          .join('\n');
      for (final word in ['되돌릴까요', '되돌리기', '되돌려요', '되돌렸어요', '되돌린 뒤']) {
        expect(code.contains(word), isFalse, reason: '$path: $word');
      }
    }
  });

  test('문장·단어와 진도는 각자 한 곳을 거쳐 담긴다', () {
    // 설정(SharedPreferences)을 통째로 담지 않는다. 담는 것은
    // study_data_transfer가 만든 글과 progress_transfer가 고른 진도뿐이고,
    // 예전 백업에는 두 파일이 없다.
    final code = File('lib/core/infrastructure/services/backup_service.dart')
        .readAsStringSync();
    expect(code.contains('SharedPreferences'), isFalse,
        reason: '설정까지 담게 되면 안내도 함께 고쳐야 한다');
    expect(code, contains('studyDataFileName'));
    expect(code, contains('progressDataFileName'));
    expect(code, contains('BackupParts.fromManifest'));
  });
}
