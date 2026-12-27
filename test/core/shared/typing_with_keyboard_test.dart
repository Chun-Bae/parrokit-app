// 자판을 올리고 적는 화면과 작은 창(손님 눈 목록 21 '나2', 12-25).
//
// 가로로 눕힌 폰은 자판이 뜨면 200dp쯤만 남는다. 환전소는 자판이 없어도
// '환전하기'가 화면 밖에 있었고 밀리지도 않았다. 프로필 편집, 댓글 고치기,
// 새 폴더, 문장 가져오기 창도 다 안 들어가는데 밀리지 않았다.
//
// 실행: flutter test test/core/shared/typing_with_keyboard_test.dart
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:parrokit/core/shared/theme/app_theme.dart';
import 'package:parrokit/core/state/provider/user_provider.dart';
import 'package:parrokit/data/models/user.dart';
import 'package:parrokit/features/collection/library/presentation/folder_picker_sheet.dart';
import 'package:parrokit/features/collection/shell/presentation/widgets/sentence_import_method_dialog.dart';
import 'package:parrokit/features/community/shared/presentation/comment_edit_dialog.dart';
import 'package:parrokit/features/settings/more/presentation/exchange_screen.dart';
import 'package:parrokit/features/settings/more/presentation/profile_edit_screen.dart';
import 'package:provider/provider.dart';

class _User extends ChangeNotifier implements UserProvider {
  @override
  AppUser? get currentUser => AppUser(
      id: 'u1',
      displayName: 'parrot',
      parrots: 9,
      crackers: 4200,
      subParrots: 3);

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

const _screens = [
  ('세로', Size(411, 914), 300.0),
  ('작은 폰', Size(360, 640), 260.0),
  ('가로', Size(914, 411), 210.0),
  ('작은 폰 가로', Size(640, 360), 190.0),
  ('반쪽 화면', Size(411, 452), 0.0),
];

Future<void> _open(
    WidgetTester tester, Size screen, void Function(BuildContext) show) async {
  tester.view.physicalSize = screen;
  tester.view.devicePixelRatio = 1;
  tester.view.padding = const FakeViewPadding(top: 24, bottom: 24);
  addTearDown(tester.view.reset);
  await tester.pumpWidget(ChangeNotifierProvider<UserProvider>.value(
    value: _User(),
    child: MaterialApp(
      theme: AppTheme.light,
      home: Scaffold(
        body: Builder(
          builder: (context) => TextButton(
              onPressed: () => show(context), child: const Text('열기')),
        ),
      ),
    ),
  ));
  await tester.tap(find.text('열기'));
  await tester.pumpAndSettle();
  expect(tester.takeException(), isNull);
}

void _push(BuildContext context, Widget screen) =>
    Navigator.push(context, MaterialPageRoute<void>(builder: (_) => screen));

/// 칸을 누르고 자판을 올린 뒤 적는다. 칸은 자판 위에 온전히 보인다.
Future<void> _type(
    WidgetTester tester, double keyboardTop, Finder field, String text) async {
  await tester.ensureVisible(field);
  await tester.pumpAndSettle();
  await tester.tap(field);
  tester.view.viewInsets =
      FakeViewPadding(bottom: tester.view.physicalSize.height - keyboardTop);
  tester.view.padding = const FakeViewPadding(top: 24);
  await tester.pumpAndSettle();
  expect(tester.takeException(), isNull);
  expect(tester.testTextInput.hasAnyClients, isTrue);
  await tester.enterText(field, text);
  await tester.pumpAndSettle();
  expect(tester.takeException(), isNull);
  _visible(tester, field, keyboardTop);
}

void _visible(WidgetTester tester, Finder finder, double keyboardTop) {
  final rect = tester.getRect(finder);
  expect(rect.top, greaterThanOrEqualTo(0), reason: '$finder');
  expect(rect.bottom, lessThanOrEqualTo(keyboardTop), reason: '$finder');
  expect(finder.hitTestable(), findsOneWidget, reason: '$finder');
}

/// 자판을 둔 채 밀어서라도 누를 수 있다.
Future<void> _reachable(
    WidgetTester tester, Finder finder, double keyboardTop) async {
  await tester.ensureVisible(finder);
  await tester.pumpAndSettle();
  _visible(tester, finder, keyboardTop);
}

void main() {
  for (final (name, screen, keyboard) in _screens) {
    final top = screen.height - keyboard;
    group(name, () {
      testWidgets('환전소', (tester) async {
        await _open(tester, screen, (c) => _push(c, const ExchangeScreen()));
        await _reachable(tester, find.text('환전하기'), screen.height);
        await _type(tester, top, find.byType(TextField), '2');
        await _reachable(tester, find.text('받을 양: 2,000 크래커'), top);
        await _reachable(tester, find.text('환전하기'), top);
      });

      testWidgets('프로필 편집', (tester) async {
        await _open(tester, screen, (c) => _push(c, const ProfileEditScreen()));
        await _type(tester, top, find.byType(TextField), 'newparrot');
        // 칸 아래의 규칙 한 줄까지 자판 위에 보인다. 전에는 옆의 '중복 확인'
        // 단추를 봤는데, '완료'가 확인까지 해서 그 단추를 뺐다(12-28).
        await _reachable(tester, find.text(nicknameCooldownRule), top);
      });

      testWidgets('댓글 고치기', (tester) async {
        String? edited;
        await _open(
            tester,
            screen,
            (c) async =>
                edited = await showCommentEditDialog(c, content: '전에 쓴 댓글'));
        await _type(tester, top,
            find.byKey(const ValueKey('comment-edit-input')), '고침');
        final save = find.byKey(const ValueKey('comment-edit-save'));
        await _reachable(tester, save, top);
        await tester.tap(save);
        await tester.pumpAndSettle();
        expect(edited, '고침');
      });

      testWidgets('새 폴더', (tester) async {
        String? made;
        await _open(tester, screen,
            (c) async => made = await showNewFolderDialog(c, createsNow: true));
        await _type(
            tester, top, find.byKey(const ValueKey('new-folder-name')), '여행');
        final save = find.byKey(const ValueKey('confirm-new-folder'));
        await _reachable(tester, save, top);
        await tester.tap(save);
        await tester.pumpAndSettle();
        expect(made, '여행');
      });

      testWidgets('문장 가져오기', (tester) async {
        await _open(
            tester,
            screen,
            (c) => showDialog<void>(
                context: c,
                builder: (_) => const SentenceImportMethodDialog()));
        _visible(tester, find.byKey(const ValueKey('import-from-file')),
            screen.height);
        await _type(tester, top, find.byKey(const ValueKey('url-import-input')),
            'https://a.b');
        await _reachable(
            tester, find.byKey(const ValueKey('url-import-confirm')), top);
      });
    });
  }

  // 새로 만드는 곳에도 밀 길이 있는지. 작은 창은 AlertDialog마다, 화면은 파일마다.
  test('적는 칸이 있는 창과 화면에는 밀 길이 있다', () {
    final stuck = <String>[];
    for (final file in Directory('lib').listSync(recursive: true)) {
      if (file is! File || !file.path.endsWith('.dart')) continue;
      final source = file.readAsStringSync();
      if (!source.contains('TextField(')) continue;
      for (final dialog in _calls(source, 'AlertDialog(')) {
        if (dialog.contains('TextField(') &&
            !dialog.contains('scrollable: true')) {
          stuck.add('${file.path}: AlertDialog');
        }
      }
      if (source.contains('Scaffold(') &&
          !RegExp(r'ScrollView\(|ListView[.(]').hasMatch(source)) {
        stuck.add('${file.path}: Scaffold');
      }
    }
    expect(stuck, isEmpty);
  });
}

/// [source]에서 [call]로 시작해 괄호가 닫힐 때까지의 글.
Iterable<String> _calls(String source, String call) sync* {
  for (var start = source.indexOf(call);
      start >= 0;
      start = source.indexOf(call, start + 1)) {
    var depth = 0;
    for (var i = start + call.length - 1; i < source.length; i++) {
      if (source[i] == '(') depth++;
      if (source[i] == ')' && --depth == 0) {
        yield source.substring(start, i + 1);
        break;
      }
    }
  }
}
