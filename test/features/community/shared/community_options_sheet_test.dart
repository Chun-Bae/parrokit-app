// 커뮤니티의 '옵션' 시트(글·댓글·문장의 ⋮).

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:parrokit/features/community/shared/presentation/widgets/community_options_sheet.dart';

void main() {
  Future<void> openSheet(
    WidgetTester tester,
    List<CommunityOptionAction> actions,
  ) async {
    await tester.pumpWidget(MaterialApp(
      home: Builder(
        builder: (context) => Scaffold(
          body: Center(
            child: TextButton(
              onPressed: () =>
                  showCommunityOptionsSheet(context: context, actions: actions),
              child: const Text('열기'),
            ),
          ),
        ),
      ),
    ));
    await tester.tap(find.text('열기'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
  }

  testWidgets('줄을 누르면 그 일을 하고 시트가 닫힌다', (tester) async {
    var ran = 0;
    await openSheet(tester, [
      CommunityOptionAction(label: '고치기', onTap: () async => ran++),
    ]);

    await tester.tap(find.text('고치기'));
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    await tester.pump(const Duration(seconds: 1));

    expect(ran, 1);
    expect(find.text('고치기'), findsNothing);
  });
}
