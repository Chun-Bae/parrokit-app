// 여러 문장·단어를 골라 한 번에 지운다(12-26, 손님 눈 목록 36 '데2').
//
// 파일로 수백 개를 잘못 들여오면 하나씩 밀고 확인하는 길뿐이었다.
//
// 실행: flutter test test/features/collection/pick_delete_sheet_test.dart
import 'dart:convert';

import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:parrokit/core/app/config/app_config.dart';
import 'package:parrokit/core/content/my_sentence_store.dart';
import 'package:parrokit/core/content/my_word_store.dart';
import 'package:parrokit/core/content/sentence_activity_store.dart';
import 'package:parrokit/core/content/sentence_cloud_store.dart';
import 'package:parrokit/core/content/shared_sentence_repository.dart';
import 'package:parrokit/core/content/word_cloud_store.dart';
import 'package:parrokit/core/shared/utils/calendar_date_label.dart';
import 'package:parrokit/features/collection/shell/presentation/widgets/pick_delete_sheet.dart';
import 'package:parrokit/features/collection/shell/presentation/widgets/sentence_collection_preview.dart';
import 'package:parrokit/features/collection/shell/presentation/widgets/word_collection_preview.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../support/sentence_seed.dart';

Finder key(String value) => find.byKey(ValueKey(value));

void main() {
  late FakeFirebaseFirestore firestore;

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    AppConfig.homeLanguage = '영어';
    firestore = FakeFirebaseFirestore();
    MySentenceStore.cloud = SentenceCloudStore(firestore: firestore);
    MyWordStore.cloud = FirestoreWordCloud(firestore: firestore);
  });

  tearDown(() {
    MySentenceStore.cloud = null;
    MyWordStore.cloud = null;
  });

  group('저장소', () {
    test('문장 500개를 한 번에 지우고, 되돌리면 차례와 메모가 이어진다', () async {
      await seedSentence(firestore, 'my-keep',
          text: 'Keep me', createdAt: DateTime(2026, 11, 1));
      for (var i = 0; i < 500; i++) {
        await seedSentence(firestore, 'my-$i',
            text: 'Line $i',
            visibility: i == 0 ? 'public' : 'private',
            createdAt: DateTime(2026, 12, 1).add(Duration(seconds: i)));
      }
      await SentenceActivityStore.setMemo('u1', 'my-3', '세 번째');
      final all = await MySentenceStore.load('u1');
      final ids = {
        for (final s in all)
          if (s.id != 'my-keep') s.id,
      };

      expect(await MySentenceStore.removeMany('u1', ids), ids);
      expect((await MySentenceStore.load('u1')).map((s) => s.id), ['my-keep']);

      await MySentenceStore.restoreMany(
          'u1', all.where((s) => ids.contains(s.id)).toList());
      expect((await MySentenceStore.load('u1')).map((s) => s.id),
          all.map((s) => s.id));
      expect((await SentenceActivityStore.load('u1', 'my-3')).memo, '세 번째');
      final shared =
          (await firestore.collection('sentences').doc('my-0').get()).data()!;
      expect(shared['visibility'], 'private', reason: '공유는 꺼진 채 돌아온다');
    });

    test('되돌리기 전에 다시 넣은 문장은 둘로 만들지 않는다', () async {
      await seedSentence(firestore, 'my-a', text: 'First');
      await seedSentence(firestore, 'my-b', text: 'Second');
      final all = await MySentenceStore.load('u1');
      await MySentenceStore.removeMany('u1', {'my-a', 'my-b'});
      await MySentenceStore.add('u1', language: '영어', text: 'First');
      await MySentenceStore.restoreMany('u1', all);
      expect((await MySentenceStore.load('u1')).map((s) => s.text),
          unorderedEquals(['First', 'Second']));
    });

    test('로그인하지 않아도 있던 자리로 돌아온다', () async {
      for (final text in ['One', 'Two', 'Three', 'Four']) {
        await MySentenceStore.add('guest', language: '영어', text: text);
        // 넣은 때는 1000분의 1초까지만 적힌다.
        await Future<void>.delayed(const Duration(milliseconds: 3));
      }
      final all = await MySentenceStore.load('guest');
      final ids = {all[1].id, all[3].id};
      expect(
          await MySentenceStore.removeMany('guest', {...ids, 'no-such'}), ids);
      expect((await MySentenceStore.load('guest')).map((s) => s.text),
          ['One', 'Three']);
      await MySentenceStore.restoreMany('guest', [all[1], all[3]]);
      expect((await MySentenceStore.load('guest')).map((s) => s.text),
          ['One', 'Two', 'Three', 'Four']);
    });

    test('단어는 서버 것과 이 기기에만 남은 것을 함께 지우고 되돌린다', () async {
      for (final word in ['apple', 'pear', 'plum']) {
        await MyWordStore.add('u1', language: '영어', word: word);
      }
      final left =
          MyWord(id: 'left', language: '영어', word: 'left', meaning: '남은');
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(
          'parrokit.my_words.v1.u1', jsonEncode([left.toJson()]));
      final all = await MyWordStore.load('u1');
      expect(all, hasLength(4), reason: '기기에 남은 것까지 보인다');
      final ids = {
        for (final w in all)
          if (w.word != 'pear') w.id,
      };

      expect(await MyWordStore.removeMany('u1', ids), ids);
      expect((await MyWordStore.load('u1')).map((w) => w.word), ['pear']);

      await MyWordStore.restoreMany(
          'u1', all.where((w) => ids.contains(w.id)).toList());
      final back = await MyWordStore.load('u1');
      expect(back.map((w) => w.id).toSet(), all.map((w) => w.id).toSet());
      expect(back.firstWhere((w) => w.id == 'left').meaning, '남은');
    });
  });

  group('창', () {
    final today = DateTime.now();
    final before = today.subtract(const Duration(days: 40));

    List<PickDeleteItem> items({int shared = -1}) => [
          for (var i = 0; i < 3; i++)
            PickDeleteItem(
                id: 't$i',
                title: 'Today $i',
                detail: '오늘 $i',
                addedAt: today,
                shared: i == shared),
          for (var i = 0; i < 2; i++)
            PickDeleteItem(id: 'b$i', title: 'Before $i', addedAt: before),
          const PickDeleteItem(id: 'old', title: 'Old'),
        ];

    Future<List<Set<String>>> open(
      WidgetTester tester, {
      List<PickDeleteItem>? list,
      Future<Set<String>> Function(Set<String>)? remove,
    }) async {
      tester.view.physicalSize = const Size(1080, 2400);
      tester.view.devicePixelRatio = 2.6;
      addTearDown(tester.view.reset);
      final calls = <Set<String>>[];
      await tester.pumpWidget(MaterialApp(
        home: Scaffold(
          body: Builder(
            builder: (context) => TextButton(
              onPressed: () => showPickDeleteSheet(
                context,
                noun: '문장',
                lost: '연습 기록과 메모',
                items: list ?? items(),
                sharedUndone: '공유는 꺼졌어요',
                remove: (ids) async {
                  calls.add(ids);
                  return remove == null ? ids : await remove(ids);
                },
                restore: (ids) async => calls.add({...ids, '되돌림'}),
              ),
              child: const Text('열기'),
            ),
          ),
        ),
      ));
      await tester.tap(find.text('열기'));
      await tester.pumpAndSettle();
      return calls;
    }

    Future<void> confirm(WidgetTester tester) async {
      await tester.tap(key('pick-delete-go'));
      await tester.pumpAndSettle();
      await tester.tap(key('pick-delete-ok'));
      await tester.pumpAndSettle();
    }

    testWidgets('처음에는 아무것도 안 골라져 있고 지울 수 없다', (tester) async {
      await open(tester);
      expect(
          tester.widget<FilledButton>(key('pick-delete-go')).onPressed, isNull);
      // 하나뿐인 날은 날짜만 적는다. 체크가 바로 아래 줄과 같은 일이다(12-29).
      expect(find.text('그 전'), findsOneWidget);
      expect(find.byType(CheckboxListTile), findsNWidgets(6 + 2));
    });

    testWidgets('다 같은 날 넣었으면 그날 체크가 없다', (tester) async {
      await open(tester, list: items().take(3).toList());
      final day = calendarDateLabel(today, today);
      expect(find.text('$day · 3개'), findsOneWidget);
      expect(find.byType(CheckboxListTile), findsNWidgets(3));
    });

    testWidgets('넣은 날을 누르면 그날 것만 모두 골라진다', (tester) async {
      final calls = await open(tester);
      final day = calendarDateLabel(today, today);
      expect(find.text('$day · 3개'), findsOneWidget);
      await tester.tap(key('pick-delete-day-$day'));
      await tester.pump();
      expect(find.text('3개 지우기'), findsOneWidget);

      // 하나를 풀면 그날 칸은 반만 고른 표시가 되고, 다시 누르면 모두 고른다.
      await tester.tap(key('pick-delete-t1'));
      await tester.pump();
      CheckboxListTile dayTile() =>
          tester.widget<CheckboxListTile>(key('pick-delete-day-$day'));
      expect(dayTile().value, isNull);
      expect(find.text('2개 지우기'), findsOneWidget);
      await tester.tap(key('pick-delete-day-$day'));
      await tester.pump();
      expect(dayTile().value, isTrue);
      await tester.tap(key('pick-delete-day-$day'));
      await tester.pump();
      expect(dayTile().value, isFalse);

      await tester.tap(key('pick-delete-day-$day'));
      await tester.pump();
      await confirm(tester);
      expect(calls.single, {'t0', 't1', 't2'});
      expect(key('pick-delete-list'), findsNothing);
      expect(find.text('문장 3개를 지웠어요.'), findsOneWidget);
    });

    testWidgets('묻는 창에서 취소하면 고른 것이 그대로다', (tester) async {
      final calls = await open(tester);
      await tester.tap(key('pick-delete-all'));
      await tester.pump();
      await tester.tap(key('pick-delete-go'));
      await tester.pumpAndSettle();
      expect(find.text('문장 6개를 지울까요?'), findsOneWidget);
      expect(find.text('연습 기록과 메모도 함께 사라져요.'), findsOneWidget);
      await tester.tap(find.text('취소'));
      await tester.pumpAndSettle();
      expect(calls, isEmpty);
      expect(find.text('6개 지우기'), findsOneWidget);
      await tester.tap(find.text('전체 해제'));
      await tester.pump();
      expect(find.text('6개 지우기'), findsNothing);
    });

    testWidgets('공유 중인 것이 있으면 둘러보기에서도 사라진다고 알린다', (tester) async {
      final calls = await open(tester, list: items(shared: 1));
      expect(find.text('공유 중 · 오늘 1'), findsOneWidget);
      await tester.tap(key('pick-delete-all'));
      await tester.pump();
      await tester.tap(key('pick-delete-go'));
      await tester.pumpAndSettle();
      expect(find.textContaining('공유 중인 1개는 둘러보기에서도'), findsOneWidget);
      await tester.tap(key('pick-delete-ok'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('되돌리기'));
      await tester.pumpAndSettle();
      expect(calls.last, contains('되돌림'));
      expect(find.text('공유는 꺼졌어요'), findsOneWidget);
    });

    testWidgets('일부만 지웠으면 몇 개가 남았는지 말한다', (tester) async {
      await open(tester, remove: (ids) async => {'t0'});
      await tester.tap(key('pick-delete-all'));
      await tester.pump();
      await confirm(tester);
      expect(find.text('문장 1개를 지웠고, 5개는 지우지 못했어요.'), findsOneWidget);
    });

    testWidgets('하나도 못 지웠으면 창이 남아 다시 누를 수 있다', (tester) async {
      await open(tester, remove: (ids) async => throw Exception('denied'));
      await tester.tap(key('pick-delete-all'));
      await tester.pump();
      await confirm(tester);
      expect(key('pick-delete-failed'), findsOneWidget);
      expect(find.text('6개 지우기'), findsOneWidget);
      expect(tester.widget<FilledButton>(key('pick-delete-go')).onPressed,
          isNotNull);
    });
  });

  testWidgets('문장 탭 메뉴에서 열어 지우면 목록에서 빠지고, 되돌리면 돌아온다', (tester) async {
    for (final text in ['One', 'Two']) {
      await MySentenceStore.add('guest', language: '영어', text: text);
    }
    await tester.pumpWidget(MaterialApp(
        home: Scaffold(
            body: SentenceCollectionPreview(
                repository:
                    FirestoreSharedSentenceRepository(firestore: firestore)))));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('문장 관리'));
    await tester.pumpAndSettle();
    await tester.tap(find.text(pickDeleteLabel));
    await tester.pumpAndSettle();
    await tester.tap(key('pick-delete-all'));
    await tester.pump();
    await tester.tap(key('pick-delete-go'));
    await tester.pumpAndSettle();
    await tester.tap(key('pick-delete-ok'));
    await tester.pumpAndSettle();
    expect(key('my-sentences-empty'), findsOneWidget);
    await tester.tap(find.text('되돌리기'));
    await tester.pumpAndSettle();
    expect(await MySentenceStore.load('guest'), hasLength(2));
    expect(key('my-sentences-empty'), findsNothing);
  });

  testWidgets('단어 탭에서 거르는 중이면 거른 것만 고르게 한다', (tester) async {
    await MyWordStore.add('guest',
        language: '영어', word: 'apple', meaning: '사과');
    await MyWordStore.add('guest', language: '영어', word: 'blank');
    await tester.pumpWidget(
        const MaterialApp(home: Scaffold(body: WordCollectionPreview())));
    await tester.pumpAndSettle();
    await tester.tap(find.text(wordNoMeaningLabel).first);
    await tester.pumpAndSettle();
    await tester.tap(key('word-manage'));
    await tester.pumpAndSettle();
    await tester.tap(key('word-pick-delete'));
    await tester.pumpAndSettle();
    await tester.tap(key('pick-delete-all'));
    await tester.pump();
    expect(find.text('1개 지우기'), findsOneWidget);
    await tester.tap(key('pick-delete-go'));
    await tester.pumpAndSettle();
    await tester.tap(key('pick-delete-ok'));
    await tester.pumpAndSettle();
    expect((await MyWordStore.load('guest')).map((w) => w.word), ['apple']);
  });
}
