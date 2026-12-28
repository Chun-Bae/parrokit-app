import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:parrokit/core/content/sentence_transfer.dart';
import 'package:parrokit/features/collection/shell/presentation/widgets/sentence_import_sheet.dart';

const items = [
  ImportedSentence(text: 'One', translation: '하나', language: '영어'),
  ImportedSentence(text: 'Two', translation: '둘'),
  ImportedSentence(text: 'Three', translation: '셋', language: '일본어'),
];

Future<void> openSheet(
  WidgetTester tester, {
  required Future<String?> Function(ImportedSentence) addOne,
  required Future<void> Function(String) removeOne,
  required void Function(SentenceImportResult?) onResult,
  Set<String> existingKeys = const {},
}) async {
  await tester.pumpWidget(MaterialApp(
    home: Builder(
      builder: (context) => Scaffold(
        body: TextButton(
          onPressed: () async => onResult(await showSentenceImportSheet(
            context,
            items: items,
            defaultLanguage: '영어',
            existingKeys: existingKeys,
            // 한 문장씩 옮길 때의 말과 차례를 본다. 묶음은 맨 아래에서 본다.
            batchSize: 1,
            addSome: (items) async => [await addOne(items.single)],
            removeSome: (ids) => removeOne(ids.single),
          )),
          child: const Text('열기'),
        ),
      ),
    ),
  ));
  await tester.tap(find.text('열기'));
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('외국어는 문장 오른쪽 칩으로 보인다', (tester) async {
    await openSheet(
      tester,
      addOne: (_) async => 'id',
      removeOne: (_) async {},
      onResult: (_) {},
    );
    final chips = find.byKey(const ValueKey('import-language-chip'));
    expect(chips, findsNWidgets(3));
    expect(find.descendant(of: chips.at(0), matching: find.text('영어')),
        findsOneWidget);
    // 언어가 없는 문장은 화면에서 고른 언어(영어)를 쓴다.
    expect(find.descendant(of: chips.at(1), matching: find.text('영어')),
        findsOneWidget);
    expect(find.descendant(of: chips.at(2), matching: find.text('일본어')),
        findsOneWidget);
    // 칩은 문장보다 오른쪽에 있다.
    expect(tester.getTopLeft(chips.at(0)).dx,
        greaterThan(tester.getTopLeft(find.text('One')).dx));
  });

  testWidgets('옮기는 도중 취소하면 멈추고 여기까지 가져온 문장만 보여준 뒤 선택하게 한다', (tester) async {
    final gates = [for (var i = 0; i < 3; i++) Completer<String?>()];
    final started = <String>[];
    final removed = <String>[];
    SentenceImportResult? result;
    var finished = false;
    await openSheet(
      tester,
      addOne: (item) {
        started.add(item.text);
        return gates[started.length - 1].future;
      },
      removeOne: (id) async => removed.add(id),
      onResult: (value) {
        result = value;
        finished = true;
      },
    );
    await tester.tap(find.byKey(const ValueKey('import-start')));
    await tester.pump();
    // 첫 문장은 옮겨졌고 두 번째를 옮기는 중에 취소를 누른다.
    gates[0].complete('a');
    await tester.pump();
    await tester.pump();
    expect(started, ['One', 'Two']);
    await tester.tap(find.byKey(const ValueKey('import-running-cancel')));
    await tester.pump();
    expect(find.textContaining('멈추는 중'), findsOneWidget);

    gates[1].complete('b');
    await tester.pumpAndSettle();

    // 세 번째는 시작하지 않았고 시트는 그대로 열려 있다. 아직 아무것도 지우지 않았다.
    expect(started, ['One', 'Two']);
    expect(removed, isEmpty);
    expect(finished, isFalse);
    expect(find.text('여기까지 가져왔어요'), findsOneWidget);
    expect(find.textContaining('여기까지 2개를 가져왔어요'), findsOneWidget);
    expect(find.textContaining('나머지 1개는 가져오지 않았어요'), findsOneWidget);
    // 옮긴 두 문장만 목록에 남는다.
    expect(find.text('One'), findsOneWidget);
    expect(find.text('Two'), findsOneWidget);
    expect(find.text('Three'), findsNothing);

    // 단추가 하는 일을 이름으로 적는다. 전에는 '취소'라 적고 그 위에 '"완료"는
    // 여기까지 가져온 문장을 남기고, "취소"는 되돌리고 목록으로 돌아가요.'라고
    // 풀어 적었다(12-28).
    expect(
        find.descendant(
            of: find.byKey(const ValueKey('import-undo')),
            matching: find.text(importUndoLabel)),
        findsOneWidget);
    expect(importUndoLabel, '되돌리기');
    expect(find.textContaining('목록으로 돌아가요'), findsNothing);
    expect(find.text('취소'), findsNothing);

    // 여기서 되돌리면 여기까지 가져온 문장을 되돌리고, 닫지 않고 고르는 목록으로 돌아간다.
    await tester.tap(find.byKey(const ValueKey('import-undo')));
    await tester.pumpAndSettle();
    expect(removed, ['a', 'b']);
    expect(finished, isFalse);
    expect(find.byKey(const ValueKey('import-sheet')), findsOneWidget);
    expect(find.text('가져올 문장 3개'), findsOneWidget);
    expect(find.text('3개 가져오기'), findsOneWidget);
    expect(find.text('Three'), findsOneWidget);

    // 고른 상태가 그대로라서 잘못 고른 문장만 빼고 다시 가져올 수 있다.
    await tester.tap(find.byKey(const ValueKey('import-item-0')));
    await tester.pump();
    expect(find.text('2개 가져오기'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('import-cancel')));
    await tester.pumpAndSettle();
    expect(finished, isTrue);
    expect(result, isNull);
  });

  testWidgets('도중에 멈춘 뒤 완료하면 여기까지 가져온 문장을 남긴다', (tester) async {
    final gates = [for (var i = 0; i < 3; i++) Completer<String?>()];
    var count = 0;
    final removed = <String>[];
    SentenceImportResult? result;
    await openSheet(
      tester,
      addOne: (item) => gates[count++].future,
      removeOne: (id) async => removed.add(id),
      onResult: (value) => result = value,
    );
    await tester.tap(find.byKey(const ValueKey('import-start')));
    await tester.pump();
    await tester.tap(find.byKey(const ValueKey('import-running-cancel')));
    await tester.pump();
    gates[0].complete('a');
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const ValueKey('import-done')));
    await tester.pumpAndSettle();
    expect(removed, isEmpty);
    expect(result?.added, 1);
  });

  // 고르는 단계(정리 잡 반복 483): 전체 선택·해제, 이미 있는 문장 빼기,
  // 하나도 안 골랐을 때의 안내.
  group('고르기', () {
    bool checked(WidgetTester tester, int index) =>
        tester
            .widget<CheckboxListTile>(
                find.byKey(ValueKey('import-item-$index')))
            .value ??
        false;

    testWidgets('처음엔 모두 골라져 있고, 전체 해제·전체 선택이 오간다', (tester) async {
      await openSheet(tester,
          addOne: (_) async => 'id', removeOne: (_) async {}, onResult: (_) {});
      expect([0, 1, 2].map((i) => checked(tester, i)), everyElement(isTrue));
      expect(find.text('3개 가져오기'), findsOneWidget);

      await tester.tap(find.text('전체 해제'));
      await tester.pump();
      expect([0, 1, 2].map((i) => checked(tester, i)), everyElement(isFalse));
      expect(find.text('0개 가져오기'), findsOneWidget);

      await tester.tap(find.text('전체 선택'));
      await tester.pump();
      expect([0, 1, 2].map((i) => checked(tester, i)), everyElement(isTrue));
    });

    testWidgets('하나를 풀면 그만큼 줄고, 하나도 없이 누르면 가져오지 않고 까닭을 적는다', (tester) async {
      final added = <String>[];
      await openSheet(tester, addOne: (item) async {
        added.add(item.text);
        return 'id';
      }, removeOne: (_) async {}, onResult: (_) {});
      await tester.tap(find.byKey(const ValueKey('import-item-1')));
      await tester.pump();
      expect(find.text('2개 가져오기'), findsOneWidget);
      expect(find.text('전체 선택'), findsOneWidget, reason: '다 고르지 않았다');

      // 전체 선택 → 전체 해제로 하나도 안 고른 상태로.
      await tester.tap(find.byKey(const ValueKey('import-toggle-all')));
      await tester.pump();
      await tester.tap(find.byKey(const ValueKey('import-toggle-all')));
      await tester.pump();
      expect(find.text('0개 가져오기'), findsOneWidget);
      expect(find.byKey(const ValueKey('import-pick-hint')), findsNothing);
      await tester.tap(find.byKey(const ValueKey('import-start')));
      await tester.pump();
      expect(find.text(importNeedsPickHint), findsOneWidget);
      expect(added, isEmpty);

      // 하나를 고르면 안내는 사라진다.
      await tester.tap(find.byKey(const ValueKey('import-item-0')));
      await tester.pump();
      expect(find.byKey(const ValueKey('import-pick-hint')), findsNothing);
    });

    // 전에는 늘 '빼고 싶은 문장은 체크를 풀어주세요.'가 적혀 있었다. 줄마다의 체크
    // 칸과 옆의 '전체 해제'가 같은 말을 한다(12-28).
    testWidgets('겹치는 것이 없으면 제목 아래에 안내 줄이 없다', (tester) async {
      await openSheet(tester,
          addOne: (_) async => 'id', removeOne: (_) async {}, onResult: (_) {});
      expect(find.text('가져올 문장 3개'), findsOneWidget);
      expect(
          find.byKey(const ValueKey('import-duplicates-note')), findsNothing);
      expect(find.textContaining('체크를 풀어'), findsNothing);
      expect(find.text('전체 해제'), findsOneWidget);
    });

    testWidgets('이미 있는 문장은 빼고 고를 수도 없고, 전체 선택도 그것을 빼고 센다', (tester) async {
      await openSheet(tester,
          addOne: (_) async => 'id',
          removeOne: (_) async {},
          onResult: (_) {},
          existingKeys: {sentenceImportKey('영어', 'Two')});
      // 체크를 풀라는 말은 따로 적지 않는다. 겹쳐서 빠지는 수만 알린다(12-28).
      expect(find.text('이미 있는 1개는 제외돼요.'), findsOneWidget);
      expect(find.textContaining('체크를 풀어'), findsNothing);
      expect(checked(tester, 1), isFalse);
      expect(
          tester
              .widget<CheckboxListTile>(
                  find.byKey(const ValueKey('import-item-1')))
              .onChanged,
          isNull);
      expect(find.text('2개 가져오기'), findsOneWidget);
      expect(find.text('전체 해제'), findsOneWidget, reason: '고를 수 있는 것은 다 골랐다');

      await tester.tap(find.text('전체 해제'));
      await tester.pump();
      await tester.tap(find.text('전체 선택'));
      await tester.pump();
      expect(checked(tester, 1), isFalse, reason: '이미 있는 것은 전체 선택에도 안 들어간다');
      expect(find.text('2개 가져오기'), findsOneWidget);
    });

    // 고른 것은 집합(넣은 차례)이라 풀었다 다시 고른 문장은 맨 뒤로 간다.
    // 가져오기는 그래도 **파일 차례**로 돌아야 한다(정리 잡 반복 566). 그
    // 줄 세우기를 빼도 다른 테스트는 다 통과했다 - 모두 고른 차례 그대로였다.
    testWidgets('풀었다 다시 고른 문장도 파일 차례대로 가져온다', (tester) async {
      final added = <String>[];
      await openSheet(tester, addOne: (item) async {
        added.add(item.text);
        return 'id-${item.text}';
      }, removeOne: (_) async {}, onResult: (_) {});
      await tester.tap(find.byKey(const ValueKey('import-item-0')));
      await tester.pump();
      await tester.tap(find.byKey(const ValueKey('import-item-0')));
      await tester.pump();
      expect(find.text('3개 가져오기'), findsOneWidget);

      await tester.tap(find.byKey(const ValueKey('import-start')));
      await tester.pumpAndSettle();
      expect(added, ['One', 'Two', 'Three']);
    });
  });

  // 반복 662: 아래 셋은 `&&`↔`||`를 바꿔도 통과했다.
  group('표시와 닫기 막기', () {
    // '이미 있어요'는 고르는 동안, 이미 있는 문장에만 붙는다. `selecting &&
    // duplicate`를 `||`로 바꾸면 모든 줄에 붙는다.
    testWidgets('이미 있어요는 이미 있는 문장 줄에만 붙는다', (tester) async {
      await openSheet(tester,
          addOne: (_) async => 'id',
          removeOne: (_) async {},
          onResult: (_) {},
          existingKeys: {sentenceImportKey('영어', 'Two')});
      expect(find.textContaining('이미 있어요'), findsOneWidget);
      expect(find.text('둘 · 이미 있어요'), findsOneWidget);
    });

    // 옮기는 중에는 '멈추는 중'이 아니라 진행 수만 보인다. 그리고 옮기는 동안은
    // 뒤로 가기로 닫히지 않는다(`_busy`가 `running || undoing`). 둘 다 바꿔도
    // 통과했다 - 기존 테스트는 취소를 누른 뒤의 글만 봤다.
    testWidgets('옮기는 중엔 진행 수만 보이고 뒤로 가기로 닫히지 않는다', (tester) async {
      final gate = Completer<String?>();
      var finished = false;
      await openSheet(tester,
          addOne: (_) => gate.future,
          removeOne: (_) async {},
          onResult: (_) => finished = true);
      await tester.tap(find.byKey(const ValueKey('import-start')));
      await tester.pump();

      expect(find.textContaining('멈추는 중'), findsNothing);
      expect(find.text('0 / 3'), findsOneWidget);

      await tester.binding.handlePopRoute();
      await tester.pump();
      expect(find.byKey(const ValueKey('import-sheet')), findsOneWidget);
      expect(finished, isFalse);

      gate.complete('a');
      await tester.pumpAndSettle();
    });
  });

  // 반복 702: 아래 셋은 `==`↔`!=`를 바꿔도 통과했다.
  group('진행과 결과 글', () {
    testWidgets('옮기는 중 진행 막대는 0에서 시작한다', (tester) async {
      final gate = Completer<String?>();
      await openSheet(tester,
          addOne: (_) => gate.future,
          removeOne: (_) async {},
          onResult: (_) {});
      await tester.tap(find.byKey(const ValueKey('import-start')));
      await tester.pump();

      final bar = tester.widget<LinearProgressIndicator>(
          find.byType(LinearProgressIndicator));
      expect(bar.value, 0);

      gate.complete('a');
      await tester.pumpAndSettle();
    });

    // 진행 수는 끝낸 문장 수다(정리 잡 반복 837, `+ 1`↔`- 1` 바꾸기). 있던 테스트는
    // 시작할 때의 '0 / 3'만 봐서 `_processed = position + 1`(가져오기)과
    // `i + 1`(되돌리기)을 `- 1`로 바꿔도 통과했다 - 그러면 하나를 끝냈는데
    // '-1 / 3'이 뜨고 막대가 거꾸로 간다.
    testWidgets('하나 끝낼 때마다 진행 수가 하나씩 오른다(가져오기·되돌리기)', (tester) async {
      String count() => tester
          .widget<Text>(find.byKey(const ValueKey('import-progress-count')))
          .data!;
      final adds = [for (var i = 0; i < 3; i++) Completer<String?>()];
      final removes = [for (var i = 0; i < 3; i++) Completer<void>()];
      var added = 0;
      var removed = 0;
      await openSheet(tester,
          addOne: (_) => adds[added++].future,
          removeOne: (_) => removes[removed++].future,
          onResult: (_) {});
      await tester.tap(find.byKey(const ValueKey('import-start')));
      await tester.pump();
      expect(count(), '0 / 3');
      adds[0].complete('a');
      await tester.pump();
      await tester.pump();
      expect(count(), '1 / 3');
      adds[1].complete('b');
      await tester.pump();
      await tester.pump();
      expect(count(), '2 / 3');
      adds[2].complete('c');
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const ValueKey('import-undo')));
      await tester.pump();
      expect(count(), '0 / 3');
      removes[0].complete();
      await tester.pump();
      await tester.pump();
      expect(count(), '1 / 3');
      removes[1].complete();
      removes[2].complete();
      await tester.pumpAndSettle();
    });

    testWidgets('건너뛴 것과 못 가져온 것을 따로 세고, 건너뛴 줄에만 이미 있어요를 단다', (tester) async {
      await openSheet(tester,
          addOne: (item) async => switch (item.text) {
                'One' => 'a',
                'Two' => null,
                _ => throw StateError('x'),
              },
          removeOne: (_) async {},
          onResult: (_) {});
      await tester.tap(find.byKey(const ValueKey('import-start')));
      await tester.pumpAndSettle();

      expect(
          tester
              .widget<Text>(find.byKey(const ValueKey('import-summary')))
              .data,
          '1개를 가져왔어요. 이미 있는 1개는 건너뛰었어요. 1개는 가져오지 못했어요.');
      expect(find.text('둘 · 이미 있어요'), findsOneWidget);
      expect(find.textContaining('이미 있어요'), findsOneWidget);
    });

    testWidgets('되돌리는 중에도 뒤로 가기로 닫히지 않는다', (tester) async {
      final gate = Completer<void>();
      var finished = false;
      await openSheet(tester,
          addOne: (_) async => 'id',
          removeOne: (_) => gate.future,
          onResult: (_) => finished = true);
      await tester.tap(find.byKey(const ValueKey('import-start')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('import-undo')));
      await tester.pump();

      await tester.binding.handlePopRoute();
      await tester.pump();
      expect(find.byKey(const ValueKey('import-sheet')), findsOneWidget);
      expect(finished, isFalse);

      gate.complete();
      await tester.pumpAndSettle();
    });
  });

  // 한 문장마다 서버를 다시 읽어 30개에 18초가 걸렸다(12-26, 손님 눈 목록 37
  // '레2'). 이제 50개씩 묶어 옮긴다.
  group('묶어서 옮기기', () {
    final many = [
      for (var i = 0; i < 120; i++)
        ImportedSentence(text: 'Line $i', language: '영어'),
    ];

    Future<void> openMany(
      WidgetTester tester, {
      required Future<List<String?>> Function(List<ImportedSentence>) addSome,
      Future<void> Function(Set<String>)? removeSome,
      void Function(SentenceImportResult?)? onResult,
    }) async {
      await tester.pumpWidget(MaterialApp(
        home: Builder(
          builder: (context) => Scaffold(
            body: TextButton(
              onPressed: () async {
                final result = await showSentenceImportSheet(
                  context,
                  items: many,
                  defaultLanguage: '영어',
                  existingKeys: const {},
                  addSome: addSome,
                  removeSome: removeSome ?? (_) async {},
                );
                onResult?.call(result);
              },
              child: const Text('열기'),
            ),
          ),
        ),
      ));
      await tester.tap(find.text('열기'));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('import-start')));
      await tester.pump();
    }

    List<String?> idsOf(List<ImportedSentence> part) =>
        [for (final item in part) 'id-${item.text}'];

    testWidgets('50개씩 나눠 부르고, 되돌릴 때도 나눠 지운다', (tester) async {
      final parts = <int>[];
      final removed = <Set<String>>[];
      await openMany(tester,
          addSome: (part) async {
            parts.add(part.length);
            return idsOf(part);
          },
          removeSome: (ids) async => removed.add(ids));
      await tester.pumpAndSettle();
      expect(parts, [50, 50, 20]);
      expect(find.text('120개를 가져왔어요.'), findsOneWidget);

      await tester.tap(find.byKey(const ValueKey('import-undo')));
      await tester.pumpAndSettle();
      expect(removed.map((ids) => ids.length), [50, 50, 20]);
      expect(removed.expand((ids) => ids).toSet(), idsOf(many).toSet());
    });

    testWidgets('취소하면 옮기던 묶음까지만 남긴다', (tester) async {
      final gate = Completer<void>();
      var calls = 0;
      SentenceImportResult? result;
      await openMany(tester,
          addSome: (part) async {
            calls++;
            await gate.future;
            return idsOf(part);
          },
          onResult: (value) => result = value);
      await tester.tap(find.byKey(const ValueKey('import-running-cancel')));
      gate.complete();
      await tester.pumpAndSettle();
      expect(calls, 1);
      expect(find.text('도중에 멈췄어요. 여기까지 50개를 가져왔어요. 나머지 70개는 가져오지 않았어요.'),
          findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('import-done')));
      await tester.pumpAndSettle();
      expect(result?.added, 50);
    });

    testWidgets('한 묶음이 실패해도 나머지는 계속하고, 못 가져온 수를 말한다', (tester) async {
      var calls = 0;
      await openMany(tester, addSome: (part) async {
        if (++calls == 2) throw StateError('denied');
        return idsOf(part);
      });
      await tester.pumpAndSettle();
      expect(find.text('70개를 가져왔어요. 50개는 가져오지 못했어요.'), findsOneWidget);
    });
  });
}
