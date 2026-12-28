// 클립의 폴더·제목·태그를 적는 칸(정리 잡 반복 380).
//
// 클립을 만들거나 고칠 때 **어느 폴더에 넣을지**를 여기서 정한다
// (`metadata_inputs_section` 246줄, 화면 테스트 없음 — 있던 것은 태그 로직과
// 소스 글자만 본다). 틀리면 조용하다:
// - 고르기 창을 그냥 닫았는데 폴더가 비워진다
// - 고른 폴더가 아니라 다른 폴더로 들어간다
// - 태그를 지웠는데 옆 태그가 지워진다
//
// 태그 로직은 진짜(`EditTagMixin`)를 쓰고 나머지 Provider는 비워 둔다.
//
// 실행: flutter test test/features/content_studio/metadata_inputs_section_test.dart
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:parrokit/core/shared/theme/app_theme.dart';
import 'package:parrokit/core/shared/utils/show_toast.dart';
import 'package:parrokit/features/content-studio/captioning/data/constants/edit_strings.dart';
import 'package:parrokit/features/content-studio/captioning/presentation/providers/captioning_provider.dart';
import 'package:parrokit/features/content-studio/captioning/presentation/providers/mixins/edit_tag_mixin.dart';
import 'package:parrokit/features/content-studio/captioning/presentation/sections/metadata_inputs_section.dart';

class _Vm extends ChangeNotifier
    with EditTagMixin
    implements CaptioningProvider {
  @override
  final titleCtl = TextEditingController();
  @override
  final collectionNameCtl = TextEditingController();
  @override
  final tagsCtl = TextEditingController();

  @override
  List<String> allCollectionNames = ['여행', '여행/일본', '드라마'];
  @override
  List<String> usedTagNames = [];

  @override
  dynamic noSuchMethod(Invocation i) =>
      throw UnsupportedError('${i.memberName}');
}

void main() {
  late _Vm vm;

  setUp(() => vm = _Vm());

  Future<void> open(WidgetTester tester,
      {double width = 440, double textScale = 1, Widget? below}) async {
    tester.view.physicalSize = Size(width, 1000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    tester.platformDispatcher.textScaleFactorTestValue = textScale;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    await tester.pumpWidget(MaterialApp(
      theme: AppTheme.light,
      scaffoldMessengerKey: scaffoldMessengerKey,
      home: Scaffold(
        body: SingleChildScrollView(
          child: ListenableBuilder(
            listenable: vm,
            builder: (context, _) => Column(children: [
              MetadataInputsSection(vm: vm),
              if (below != null) below,
            ]),
          ),
        ),
      ),
    ));
  }

  Future<void> tapKey(WidgetTester tester, String key) async {
    await tester.tap(find.byKey(ValueKey(key)));
    await tester.pumpAndSettle();
  }

  Future<void> openPicker(WidgetTester tester) =>
      tapKey(tester, 'caption-folder-field');

  /// 그 이름표가 붙은 줄의 입력칸.
  Finder fieldOf(String label) => find.descendant(
      of: find.ancestor(of: find.text(label), matching: find.byType(Row)).first,
      matching: find.byType(TextField));

  group('폴더', () {
    testWidgets('아직 안 골랐으면 고르라고 적는다', (tester) async {
      await open(tester);

      expect(find.text(EditStrings.collectionLabel), findsOneWidget);
      expect(find.text(EditStrings.collectionHint), findsOneWidget);
    });

    testWidgets('고른 폴더를 적고 그 위의 길은 아래에 적는다', (tester) async {
      vm.collectionNameCtl.text = ' 여행 / 일본 / 오사카 ';
      await open(tester);

      expect(find.text('오사카'), findsOneWidget);
      expect(find.text('여행 › 일본'), findsOneWidget);
      expect(find.text(EditStrings.collectionHint), findsNothing);
    });

    testWidgets('누르면 있는 폴더가 뜨고 지금 고른 것에 표시가 있다', (tester) async {
      vm.collectionNameCtl.text = '여행/일본';
      await open(tester);
      await openPicker(tester);

      expect(find.text('폴더 고르기'), findsOneWidget);
      for (final path in ['여행', '여행/일본', '드라마']) {
        expect(find.byKey(ValueKey('pick-folder-$path')), findsOneWidget);
      }
      expect(
          find.descendant(
              of: find.byKey(const ValueKey('pick-folder-여행/일본')),
              matching: find.byIcon(Icons.check_rounded)),
          findsOneWidget);
      expect(find.byIcon(Icons.check_rounded), findsOneWidget);
    });

    testWidgets('아직 안 골랐으면 표시가 없다', (tester) async {
      await open(tester);
      await openPicker(tester);

      expect(find.byKey(const ValueKey('pick-folder-여행')), findsOneWidget);
      expect(find.byIcon(Icons.check_rounded), findsNothing);
    });

    testWidgets('폴더를 누르면 그 길이 들어가고 창이 닫힌다', (tester) async {
      vm.collectionNameCtl.text = '드라마';
      await open(tester);
      await openPicker(tester);
      await tapKey(tester, 'pick-folder-여행/일본');

      expect(vm.collectionNameCtl.text, '여행/일본');
      expect(find.text('폴더 고르기'), findsNothing);
      expect(find.text('일본'), findsOneWidget);
      expect(find.text('여행'), findsOneWidget);
    });

    testWidgets('안 고르고 닫으면 골라 둔 폴더가 그대로다', (tester) async {
      vm.collectionNameCtl.text = '드라마';
      await open(tester);
      await openPicker(tester);
      await tester.tapAt(const Offset(20, 20));
      await tester.pumpAndSettle();

      expect(find.text('폴더 고르기'), findsNothing);
      expect(vm.collectionNameCtl.text, '드라마');
      expect(find.text('드라마'), findsOneWidget);
    });

    testWidgets('폴더 안에 새 폴더를 만들면 그 아래 길이 들어간다', (tester) async {
      await open(tester);
      await openPicker(tester);
      await tapKey(tester, 'new-folder-in-여행');
      await tester.enterText(
          find.byKey(const ValueKey('new-folder-name')), '유럽');
      await tapKey(tester, 'confirm-new-folder');

      expect(vm.collectionNameCtl.text, '여행/유럽');
      expect(find.text('유럽'), findsOneWidget);
      expect(find.text('여행'), findsOneWidget);

      // 첫 클립을 저장하기 전이라도 다시 열면 고른 채로 있고, 그 안에 또 만들 수
      // 있다.
      await openPicker(tester);
      expect(
          find.descendant(
              of: find.byKey(const ValueKey('pick-folder-여행/유럽')),
              matching: find.byIcon(Icons.check_rounded)),
          findsOneWidget);
      await tapKey(tester, 'new-folder-in-여행/유럽');
      await tester.enterText(
          find.byKey(const ValueKey('new-folder-name')), '파리');
      await tapKey(tester, 'confirm-new-folder');
      expect(vm.collectionNameCtl.text, '여행/유럽/파리');
    });

    testWidgets('맨 위에 새 폴더를 만들면 그 이름이 들어간다', (tester) async {
      vm.collectionNameCtl.text = '드라마';
      await open(tester);
      await openPicker(tester);
      await tapKey(tester, 'new-root-folder');
      await tester.enterText(
          find.byKey(const ValueKey('new-folder-name')), '강의');
      await tapKey(tester, 'confirm-new-folder');

      expect(vm.collectionNameCtl.text, '강의');
    });
  });

  testWidgets('제목 칸에 적은 글이 제목으로 들어간다', (tester) async {
    await open(tester);
    await tester.enterText(fieldOf(EditStrings.clipTitleLabel), '도쿄 타워');

    expect(vm.titleCtl.text, '도쿄 타워');
    expect(vm.tagsCtl.text, isEmpty);
    expect(find.text(EditStrings.clipTitleHint), findsOneWidget);
  });

  group('태그', () {
    final addButton = find.byKey(const ValueKey('caption-add-tag'));

    Future<void> type(WidgetTester tester, String text) async {
      await tester.enterText(fieldOf(EditStrings.tagsLabel), text);
      await tester.pump();
    }

    testWidgets('적은 것이 있을 때만 추가가 나온다', (tester) async {
      await open(tester);
      expect(addButton, findsNothing);
      expect(find.byType(Chip), findsNothing);

      await type(tester, '   ');
      expect(addButton, findsNothing);

      await type(tester, '풍경');
      expect(addButton, findsOneWidget);
    });

    group('다른 클립에 붙여 둔 태그(12-29)', () {
      final used = find.byKey(const ValueKey('caption-used-tags'));
      Finder tag(String name) => find.byKey(ValueKey('use-tag-$name'));

      Future<void> focus(WidgetTester tester) async {
        await tester.tap(fieldOf(EditStrings.tagsLabel));
        await tester.pumpAndSettle();
      }

      testWidgets('칸을 눌러야 뜨고, 누르면 붙고 자판은 열린 채다', (tester) async {
        vm.usedTagNames = ['토익', '여행', '드라마'];
        vm.addTag('여행');
        await open(tester);
        expect(used, findsNothing);

        await focus(tester);
        expect(tag('토익'), findsOneWidget);
        expect(tag('여행'), findsNothing, reason: '이미 붙인 것');
        await tester.tap(tag('토익'));
        await tester.pumpAndSettle();
        expect(vm.tags, ['여행', '토익']);
        expect(tag('토익'), findsNothing);
        expect(tag('드라마'), findsOneWidget, reason: '이어서 더 붙일 수 있다');

        // 다른 칸으로 가면 사라진다.
        await tester.tap(fieldOf(EditStrings.clipTitleLabel));
        await tester.pumpAndSettle();
        expect(used, findsNothing);
      });

      testWidgets('적으면 그 글이 든 것만 남고, 누르면 적던 글은 지워진다', (tester) async {
        vm.usedTagNames = ['토익', 'TOEIC 듣기', '드라마'];
        await open(tester);
        await focus(tester);
        await type(tester, '#toe');
        expect(tag('TOEIC 듣기'), findsOneWidget);
        expect(tag('토익'), findsNothing);
        await tester.tap(tag('TOEIC 듣기'));
        await tester.pumpAndSettle();
        expect(vm.tags, ['TOEIC 듣기']);
        expect(vm.tagsCtl.text, isEmpty);

        await type(tester, '없는 태그');
        expect(used, findsNothing);
      });

      // 다른 곳을 누르면 칸이 닫히며 아래가 위로 올라온다. 그래도 누르던 '저장'은
      // 눌린다.
      testWidgets('태그가 떠 있을 때 아래 단추를 한 번에 누를 수 있다', (tester) async {
        vm.usedTagNames = ['토익'];
        var saved = 0;
        await open(tester,
            below: FilledButton(
                onPressed: () => saved++, child: const Text('저장')));
        await focus(tester);
        final before = tester.getCenter(find.text('저장'));
        final press = await tester.startGesture(before);
        await tester.pump(const Duration(milliseconds: 100));
        await press.up();
        await tester.pumpAndSettle();
        expect(used, findsNothing);
        expect(tester.getCenter(find.text('저장')).dy, lessThan(before.dy));
        expect(saved, 1);
      });

      testWidgets('적기 시작해도 아래가 밀리지 않는다', (tester) async {
        vm.usedTagNames = ['토익'];
        await open(tester);
        await focus(tester);
        final before = tester.getTopLeft(tag('토익'));
        await type(tester, '토');
        expect(addButton, findsOneWidget);
        expect(tester.getTopLeft(tag('토익')), before);
      });

      testWidgets('붙여 둔 태그가 없으면 아무것도 안 뜬다', (tester) async {
        await open(tester);
        await focus(tester);
        expect(used, findsNothing);
      });
    });

    testWidgets('추가를 누르면 태그가 붙고 칸이 비워진다', (tester) async {
      await open(tester);
      await type(tester, ' 풍경 ');
      await tapKey(tester, 'caption-add-tag');

      expect(vm.tags, ['풍경']);
      expect(find.widgetWithText(Chip, '#풍경'), findsOneWidget);
      expect(vm.tagsCtl.text, isEmpty);
      expect(vm.titleCtl.text, isEmpty);
    });

    testWidgets('자판의 완료로도 붙는다', (tester) async {
      await open(tester);
      await type(tester, '야경');
      await tester.testTextInput.receiveAction(TextInputAction.done);
      await tester.pumpAndSettle();

      expect(vm.tags, ['야경']);
      expect(vm.tagsCtl.text, isEmpty);
    });

    testWidgets('이미 넣은 태그는 다시 붙이지 않고 알린다', (tester) async {
      vm.addTag('풍경');
      await open(tester);
      await type(tester, '풍경');
      await tapKey(tester, 'caption-add-tag');

      expect(vm.tags, ['풍경']);
      expect(find.text(EditStrings.duplicateTagMessage), findsOneWidget);
      expect(vm.tagsCtl.text, isEmpty);
    });

    testWidgets('새 태그를 붙일 때는 겹쳤다고 하지 않는다', (tester) async {
      vm.addTag('풍경');
      await open(tester);
      await type(tester, '야경');
      await tapKey(tester, 'caption-add-tag');

      expect(vm.tags, ['풍경', '야경']);
      expect(find.text(EditStrings.duplicateTagMessage), findsNothing);
    });

    // 하나 넣을 때마다 자판이 닫혀 칸을 다시 눌러야 했다(손님 눈 목록 39 '라3').
    testWidgets('넣은 뒤에도 자판이 열려 있어 이어서 적고, 빈 칸에서 완료면 닫힌다', (tester) async {
      await open(tester);
      bool focused() => tester
          .widget<TextField>(fieldOf(EditStrings.tagsLabel))
          .focusNode!
          .hasFocus;
      await tester.showKeyboard(fieldOf(EditStrings.tagsLabel));
      await type(tester, '풍경');
      await tester.testTextInput.receiveAction(TextInputAction.done);
      await tester.pumpAndSettle();
      expect(focused(), isTrue);

      await type(tester, '야경');
      await tapKey(tester, 'caption-add-tag');
      expect(vm.tags, ['풍경', '야경']);
      expect(focused(), isTrue);

      await tester.testTextInput.receiveAction(TextInputAction.done);
      await tester.pumpAndSettle();
      expect(focused(), isFalse);
      expect(vm.tags, hasLength(2));
    });

    testWidgets('#과 쉼표로 적은 태그는 나눠 붙이고, 대소문자만 다르면 겹친 것이다', (tester) async {
      await open(tester);
      await type(tester, '#가족, trip');
      await tapKey(tester, 'caption-add-tag');
      expect(vm.tags, ['가족', 'trip']);

      await type(tester, 'Trip');
      await tapKey(tester, 'caption-add-tag');
      expect(vm.tags, ['가족', 'trip']);
      expect(find.text(EditStrings.duplicateTagMessage), findsOneWidget);
    });

    testWidgets('빼기 단추는 어느 태그인지 읽어 준다', (tester) async {
      vm.addTag('풍경');
      await open(tester);
      expect(find.byTooltip('풍경 태그 빼기'), findsOneWidget);
    });

    testWidgets('태그의 x를 누르면 그 태그만 지운다', (tester) async {
      for (final tag in ['풍경', '야경', '성']) {
        vm.addTag(tag);
      }
      await open(tester);
      expect(find.byType(Chip), findsNWidgets(3));

      await tester.tap(find.descendant(
          of: find.widgetWithText(Chip, '#야경'),
          matching: find.byIcon(Icons.close_rounded)));
      await tester.pumpAndSettle();

      expect(vm.tags, ['풍경', '성']);
      expect(find.widgetWithText(Chip, '#야경'), findsNothing);
    });
  });

  // 너비 320dp에 큰 글씨(1.3배)면 흐린 안내 글이 '눌러서 폴더 고…', '클립 제목을
  // 적어 주…', '태그를 적…'으로 잘렸다(손님 눈 목록 15 '히', 12-24 에뮬레이터 —
  // 실제 화면은 양옆 여백 16씩이 있어 여기서는 288로 잰다).
  group('좁고 글씨가 클 때의 안내 글', () {
    for (final hint in [
      EditStrings.collectionHint,
      EditStrings.clipTitleHint,
      EditStrings.tagsHint,
    ]) {
      testWidgets('자르지 않고 줄여서 다 보인다: $hint', (tester) async {
        await open(tester, width: 288, textScale: 1.3);
        expect(tester.takeException(), isNull);

        final text = find.text(hint);
        final paragraph = tester.renderObject<RenderParagraph>(text);
        expect(paragraph.didExceedMaxLines, isFalse, reason: '…으로 잘렸다');
        expect(paragraph.size.height, lessThan(40), reason: '두 줄로 꺾였다');
        // 줄어든 글이 제 칸 안에 다 들어 있다.
        final row = tester
            .getRect(find.ancestor(of: text, matching: find.byType(Row)).first);
        expect(tester.getRect(text).right, lessThanOrEqualTo(row.right + 0.5));
        expect(tester.getRect(text).left, greaterThanOrEqualTo(row.left));
      });
    }

    testWidgets('넓으면 안내 글 크기는 전과 같다', (tester) async {
      await open(tester);
      for (final hint in [
        EditStrings.collectionHint,
        EditStrings.clipTitleHint,
        EditStrings.tagsHint,
      ]) {
        final text = find.text(hint);
        expect(
            tester.getRect(text).width,
            closeTo(
                tester.renderObject<RenderParagraph>(text).size.width, 0.01),
            reason: hint);
      }
    });
  });
}
