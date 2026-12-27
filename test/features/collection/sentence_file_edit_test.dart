// 문장을 엑셀로 내보내 고친 뒤 다시 들여오는 사람(손님 눈 목록 44 '모3', 12-27).
//
// 전에는 문장이 같으면 '이미 있어요'로 빼 버려서 엑셀에서 채운 뜻이 사라졌고,
// 문장을 고치면 고치기 전 것과 둘이 됐다. 주제는 파일에 아예 없었다.
//
// 실행: flutter test test/features/collection/sentence_file_edit_test.dart
import 'dart:convert';

import 'package:archive/archive.dart';
import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:parrokit/core/content/default_conversation_sentences.dart';
import 'package:parrokit/core/content/my_sentence_store.dart';
import 'package:parrokit/core/content/sentence_activity_store.dart';
import 'package:parrokit/core/content/sentence_cloud_store.dart';
import 'package:parrokit/core/content/sentence_import_plan.dart';
import 'package:parrokit/core/content/sentence_transfer.dart';
import 'package:parrokit/core/content/shared_sentence_repository.dart';
import 'package:parrokit/features/collection/shell/presentation/widgets/sentence_collection_preview.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../support/sentence_seed.dart';

DefaultConversationSentence saved(
  String id,
  String text, {
  String translation = '',
  String pronunciation = '',
  String topic = '내 문장',
  String language = '영어',
}) =>
    DefaultConversationSentence(
      id: id,
      language: language,
      text: text,
      translation: translation,
      pronunciation: pronunciation,
      topic: topic,
    );

Uint8List bytesOf(String text) => Uint8List.fromList(utf8.encode(text));

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  group('파일', () {
    final list = [
      saved('a', 'See you soon', translation: '곧 봐요', topic: '여행'),
      saved('b', 'Good job', pronunciation: '굿 잡'),
    ];

    void same(List<ImportedSentence> read) {
      expect([
        for (final s in read) (s.id, s.text, s.topic, s.pronunciation)
      ], [
        ('a', 'See you soon', '여행', ''),
        ('b', 'Good job', '', '굿 잡'),
      ]);
    }

    test('CSV와 엑셀에 주제와 관리 번호가 남는다', () {
      same(SentenceTransfer.parse(
          bytesOf(SentenceTransfer.exportCsv(list)), 'a.csv'));
      same(SentenceTransfer.parse(SentenceTransfer.exportXlsx(list), 'a.xlsx'));
    });

    test('엑셀에서는 관리 번호가 숨고, 문장 열은 넓다', () {
      final sheet = utf8.decode(ZipDecoder()
          .decodeBytes(SentenceTransfer.exportXlsx(list))
          .findFile('xl/worksheets/sheet1.xml')!
          .readBytes()!);
      expect('hidden="1"'.allMatches(sheet), hasLength(1));
      expect(sheet, contains('<col min="6" max="6" width="24"'));
      expect(sheet, contains('<col min="2" max="2" width="48"'));
      expect(sheet.indexOf('</cols>'), lessThan(sheet.indexOf('<sheetData>')));
    });

    test('엑셀이 같이 적어 둔 일본어 읽는 법은 문장에 붙지 않는다', () {
      final archive = Archive()
        ..add(ArchiveFile.string(
            'xl/sharedStrings.xml',
            '<sst><si><t>문장</t></si><si><t>東京</t><rPh sb="0" eb="2">'
                '<t>トウキョウ</t></rPh></si></sst>'))
        ..add(ArchiveFile.string(
            'xl/worksheets/sheet1.xml',
            '<worksheet><sheetData><row r="1"><c r="A1" t="s"><v>0</v></c></row>'
                '<row r="2"><c r="A2" t="s"><v>1</v></c></row></sheetData>'
                '</worksheet>'));
      final read = SentenceTransfer.parse(
          Uint8List.fromList(ZipEncoder().encode(archive)), 'a.xlsx');
      expect(read.single.text, '東京');
    });
  });

  group('무엇을 고치는지', () {
    final mine = [
      saved('a', 'See you son', translation: '곧 봐요'),
      saved('b', 'Good job'),
      saved('c', 'Where is it?', translation: '어디 있어요?', topic: '여행'),
    ];
    Map<int, SentenceImportEdit> plan(List<ImportedSentence> items) =>
        planImportEdits(tidyImported(items, saved: mine, language: '영어'), mine);

    test('번호가 같으면 문장을 고쳐도 같은 문장이고, 바뀐 칸만 고친다', () {
      final edits = plan(const [
        ImportedSentence(id: 'a', text: 'See you soon', translation: '곧 봐요'),
        ImportedSentence(id: 'b', text: 'Good job', translation: '잘했어'),
        ImportedSentence(
            id: 'c', text: 'Where is it?', translation: '어디 있어요?', topic: '여행'),
      ]);
      expect(edits.keys, unorderedEquals([0, 1]));
      expect(edits[0]!.change.text, 'See you soon');
      expect(edits[0]!.change.translation, isNull);
      expect(edits[0]!.label, '문장 바꿈 · See you son → See you soon');
      expect(edits[1]!.label, '뜻 추가 · 잘했어');
      expect(edits.values.every((e) => e.safe), isTrue);
      expect(edits[0]!.undo.applyTo(edits[0]!.change.applyTo(mine[0])).text,
          'See you son');
    });

    test('빈칸은 지우지 않고, 모르는 주제는 못 본 척한다', () {
      expect(
          plan(const [
            ImportedSentence(id: 'c', text: 'Where is it?'),
            ImportedSentence(id: 'b', text: 'Good job', topic: '우주'),
          ]),
          isEmpty);
    });

    test('번호가 없는 파일이 내 뜻을 덮으려 하면 골라 두지 않는다', () {
      final edits = plan(const [
        ImportedSentence(text: 'Where is it?', translation: '그거 어딨어'),
        ImportedSentence(text: 'Good job', translation: '잘했어', topic: '회사'),
      ]);
      expect(edits[0]!.safe, isFalse);
      expect(edits[0]!.label, '뜻 바꿈 · 어디 있어요? → 그거 어딨어');
      expect(edits[1]!.safe, isTrue, reason: '빈칸을 채우기만 한다');
      expect(edits[1]!.label, '뜻·주제 추가 · 잘했어');
    });

    test('줄을 복사해 새 문장을 적으면 원래 문장은 그대로다', () {
      expect(
          plan(const [
            ImportedSentence(id: 'b', text: 'Good night'),
            ImportedSentence(id: 'b', text: 'Good job'),
          ]),
          isEmpty);
    });

    test('다른 문장과 똑같아지게 고친 줄은 그 문장을 건드리지 않는다', () {
      expect(
          plan(const [
            ImportedSentence(id: 'b', text: 'Where is it?', translation: '잘했어'),
          ]),
          isEmpty);
    });

    test('언어 이름은 영어로 적어도 알아보고, 모르면 문장을 보고 정한다', () {
      final items = tidyImported(const [
        ImportedSentence(text: 'Hi', language: 'Japanese'),
        ImportedSentence(text: 'ありがとう', language: 'jpn'),
        ImportedSentence(text: 'Bye', language: '미국말'),
      ], saved: const [], language: '영어');
      expect([for (final s in items) s.language], ['일본어', '일본어', '영어']);
    });
  });

  group('화면', () {
    Future<void> import(WidgetTester tester, Uint8List file) async {
      await tester.pumpWidget(MaterialApp(
          home: Scaffold(
              body: SentenceCollectionPreview(
        repository: FirestoreSharedSentenceRepository(
            firestore: FakeFirebaseFirestore()),
        urlFetcher: (_) async => file,
      ))));
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('문장 관리'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('문장 가져오기'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byKey(const ValueKey('url-import-input')),
          'https://example.com/a.csv');
      await tester.tap(find.byKey(const ValueKey('url-import-confirm')));
      await tester.pumpAndSettle();
    }

    Future<void> tap(WidgetTester tester, String key) async {
      await tester.tap(find.byKey(ValueKey(key)));
      await tester.pumpAndSettle();
    }

    Future<List<(String, String, String)>> now() async => [
          for (final s in await MySentenceStore.load('guest'))
            (s.text, s.translation, s.topic)
        ];

    testWidgets('내보낸 파일을 고쳐 들여오면 고친 것만 바뀌고, 취소하면 돌아온다', (tester) async {
      MySentenceStore.cloud = null;
      for (final (text, meaning) in const [
        ('Untouched one', '그대로'),
        ('See you son', '곧 봐요'),
        ('Good job', ''),
      ]) {
        await MySentenceStore.add('guest',
            language: '영어', text: text, translation: meaning);
      }
      final before = await now();
      final id = (await MySentenceStore.load('guest'))[1].id;
      await SentenceActivityStore.incrementPractice('guest', id);
      final file =
          SentenceTransfer.exportCsv(await MySentenceStore.load('guest'))
              .replaceFirst('See you son', 'See you soon')
              .replaceFirst('영어,Good job,,,', '영어,Good job,잘했어,,회사');
      await import(tester, bytesOf('$file영어,Brand new,새것,,여행,\r\n'));

      expect(find.text('가져올 문장 3개'), findsOneWidget);
      expect(find.textContaining('이미 있는 1개는 제외돼요'), findsOneWidget);
      expect(find.text('문장 바꿈 · See you son → See you soon'), findsOneWidget);
      expect(find.text('뜻·주제 추가 · 잘했어'), findsOneWidget);
      double top(String text) => tester
          .getTopLeft(find.descendant(
              of: find.byKey(const ValueKey('import-list')),
              matching: find.text(text)))
          .dy;
      expect(top('Untouched one'), greaterThan(top('Brand new')),
          reason: '바뀐 것이 위에 있어야 찾는다');

      await tap(tester, 'import-start');
      expect(find.text('1개를 가져오고 2개를 고쳤어요.'), findsOneWidget);
      expect(await now(), [
        ('Untouched one', '그대로', '내 문장'),
        ('See you soon', '곧 봐요', '내 문장'),
        ('Good job', '잘했어', '회사'),
        ('Brand new', '새것', '여행'),
      ]);
      expect((await MySentenceStore.load('guest'))[1].id, id,
          reason: '연습 기록이 따라온다');

      await tap(tester, 'import-undo');
      expect(await now(), before);

      await tap(tester, 'import-start');
      await tap(tester, 'import-done');
      expect(find.text('문장 1개를 가져오고 2개를 고쳤어요.'), findsOneWidget);
      expect(find.text('See you soon'), findsOneWidget);
      expect(find.text('See you son'), findsNothing);
    });

    testWidgets('남의 파일이 내 뜻을 바꾸려 하면 고르지 않은 채로 보인다', (tester) async {
      MySentenceStore.cloud = null;
      await MySentenceStore.add('guest',
          language: '영어', text: 'Good job', translation: '잘했어');
      await import(tester, bytesOf('문장,뜻\nGood job,수고\nNew one,새것\n'));
      expect(find.text('1개 가져오기'), findsOneWidget);
      await tap(tester, 'import-item-0');
      await tap(tester, 'import-start');
      expect((await now()).first, ('Good job', '수고', '내 문장'));
    });

    testWidgets('엑셀에서 그냥 CSV로 저장한 옛 글자표도 읽는다', (tester) async {
      MySentenceStore.cloud = null;
      const channel = MethodChannel('parrokit/korean_text');
      tester.binding.defaultBinaryMessenger
          .setMockMethodCallHandler(channel, (_) async => '문장,뜻\nHello,안녕\n');
      addTearDown(() => tester.binding.defaultBinaryMessenger
          .setMockMethodCallHandler(channel, null));
      // CP949로 적은 '문장,뜻\nHello,안녕'.
      await import(
          tester,
          Uint8List.fromList([
            0xB9, 0xAE, 0xC0, 0xE5, 0x2C, 0xB6, 0xE6, 0x0A, //
            ...'Hello,'.codeUnits, 0xBE, 0xC8, 0xB3, 0xE7, 0x0A,
          ]));
      expect(find.text('Hello'), findsOneWidget);
      expect(find.text('안녕'), findsOneWidget);
    });
  });

  test('로그인한 사람의 문장도 바꿀 칸만 바뀐다', () async {
    final firestore = FakeFirebaseFirestore();
    await seedSentence(firestore, 'x',
        ownerId: 'u1', text: 'Old', topic: '카페', visibility: 'private');
    MySentenceStore.cloud = SentenceCloudStore(firestore: firestore);
    addTearDown(() => MySentenceStore.cloud = null);
    final before = (await firestore.collection('sentences').doc('x').get());
    expect(
        await MySentenceStore.updateMany(
            'u1', {'x': const SentenceChange(translation: '뜻')}),
        {'x'});
    final after = (await firestore.collection('sentences').doc('x').get());
    expect(after.data(), {...before.data()!, 'translation': '뜻'});
  });
}
