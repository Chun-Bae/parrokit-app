// 엑셀에서 저장한 xlsx 읽기(정리 잡 반복 549).
//
// 앱이 내보낸 xlsx(글을 칸 안에 바로 적는 inlineStr)는
// `sentence_transfer_test`가 본다. 진짜 엑셀은 다르게 적는다:
// - 글을 `sharedStrings.xml`에 한 번씩 모아 두고 칸에는 번호만 적는다(t="s")
// - 빈 칸은 아예 적지 않는다(A1 다음이 C1일 수 있다). 칸 자리(r="C1")로
//   맞춰 넣어야 발음이 뜻 자리로 밀리지 않는다
// - 숫자는 종류 없이 값만 적는다
// - 시트가 없으면 읽을 수 없다고 한다
//
// 실행: flutter test test/core/content/sentence_transfer_excel_test.dart
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:parrokit/core/content/default_conversation_sentences.dart';
import 'package:parrokit/core/content/sentence_transfer.dart';

/// 엑셀처럼 공유 글 표를 쓰는 xlsx. [rows]의 칸은 (자리, 글 번호 또는 숫자 값).
Uint8List _excel(
    List<String> shared, List<List<(String, String, String?)>> rows,
    {bool withSheet = true}) {
  final sst = StringBuffer(
      '<?xml version="1.0" encoding="UTF-8"?><sst xmlns="http://schemas.openxmlformats.org/spreadsheetml/2006/main">');
  for (final s in shared) {
    sst.write('<si><t>$s</t></si>');
  }
  sst.write('</sst>');
  final sheet = StringBuffer(
      '<?xml version="1.0" encoding="UTF-8"?><worksheet xmlns="http://schemas.openxmlformats.org/spreadsheetml/2006/main"><sheetData>');
  for (var r = 0; r < rows.length; r++) {
    sheet.write('<row r="${r + 1}">');
    for (final (ref, value, type) in rows[r]) {
      final t = type == null ? '' : ' t="$type"';
      sheet.write('<c r="$ref${r + 1}"$t><v>$value</v></c>');
    }
    sheet.write('</row>');
  }
  sheet.write('</sheetData></worksheet>');
  final archive = Archive()
    ..add(ArchiveFile.string('xl/sharedStrings.xml', sst.toString()));
  if (withSheet) {
    archive
        .add(ArchiveFile.string('xl/worksheets/sheet1.xml', sheet.toString()));
  }
  return Uint8List.fromList(ZipEncoder().encode(archive));
}

void main() {
  test('공유 글 표의 번호로 글을 찾아 읽는다', () {
    final bytes = _excel(
      ['문장', '뜻', '발음', 'Hello', '안녕', '헬로'],
      [
        [('A', '0', 's'), ('B', '1', 's'), ('C', '2', 's')],
        [('A', '3', 's'), ('B', '4', 's'), ('C', '5', 's')],
      ],
    );
    final got = SentenceTransfer.parse(bytes, 'from-excel.xlsx').single;
    expect(got.text, 'Hello');
    expect(got.translation, '안녕');
    expect(got.pronunciation, '헬로');
  });

  test('빈 칸을 건너뛴 줄도 칸 자리대로 맞춘다(발음이 뜻 자리로 안 밀린다)', () {
    final bytes = _excel(
      ['문장', '뜻', '발음', 'Hello', '헬로'],
      [
        [('A', '0', 's'), ('B', '1', 's'), ('C', '2', 's')],
        [('A', '3', 's'), ('C', '4', 's')], // B(뜻)가 비었다
      ],
    );
    final got = SentenceTransfer.parse(bytes, 'gap.xlsx').single;
    expect(got.text, 'Hello');
    expect(got.translation, '');
    expect(got.pronunciation, '헬로');
  });

  // 칸이 자리 순서대로 오지 않아도(뒤 칸이 먼저) 제 자리에 넣는다. 앞에서
  // 빈 칸으로 채워 둔 자리를 나중 칸이 덮어야 한다(반복 556).
  test('칸이 뒤섞여 와도 제 자리에 넣는다', () {
    final bytes = _excel(
      ['문장', '뜻', '발음', 'Hello', '안녕', '헬로'],
      [
        [('A', '0', 's'), ('B', '1', 's'), ('C', '2', 's')],
        [('C', '5', 's'), ('A', '3', 's'), ('B', '4', 's')],
      ],
    );
    final got = SentenceTransfer.parse(bytes, 'shuffled.xlsx').single;
    expect(got.text, 'Hello');
    expect(got.translation, '안녕');
    expect(got.pronunciation, '헬로');
  });

  test('숫자 칸은 값 그대로 글로 읽는다', () {
    final bytes = _excel(
      ['문장', '뜻'],
      [
        [('A', '0', 's'), ('B', '1', 's')],
        [('A', '2024', null), ('B', '1', 's')],
      ],
    );
    final got = SentenceTransfer.parse(bytes, 'num.xlsx').single;
    expect(got.text, '2024');
    expect(got.translation, '뜻');
  });

  test('시트가 없으면 읽을 수 없다고 한다', () {
    final bytes = _excel(['문장'], const [], withSheet: false);
    expect(
        () => SentenceTransfer.parse(bytes, 'empty.xlsx'),
        throwsA(isA<FormatException>()
            .having((e) => e.message, 'message', '시트를 찾지 못했어요.')));
  });

  // 칸 자리(r)가 없는 시트(2026-12-07, 사용자 승인으로 고침). 엑셀·구글 시트는
  // 자리를 적지만 다른 도구로 만든 파일은 아닐 수 있다. 전에는 모든 칸이 첫
  // 칸을 덮어써서 '[뜻|, 안녕|]'처럼 읽었다.
  test('칸 자리(r)가 없으면 차례대로 다음 칸에 넣는다', () {
    String cell(String text) => '<c t="inlineStr"><is><t>$text</t></is></c>';
    final sheet = '<?xml version="1.0" encoding="UTF-8"?>'
        '<worksheet xmlns="http://schemas.openxmlformats.org/spreadsheetml/2006/main"><sheetData>'
        '<row>${cell('문장')}${cell('뜻')}</row>'
        '<row>${cell('Hello')}${cell('안녕')}</row>'
        '</sheetData></worksheet>';
    final bytes = Uint8List.fromList(ZipEncoder().encode(
        Archive()..add(ArchiveFile.string('xl/worksheets/sheet1.xml', sheet))));

    final got = SentenceTransfer.parse(bytes, 'no-ref.xlsx').single;
    expect([got.text, got.translation], ['Hello', '안녕']);
  });

  // 시트가 여럿이면 첫 시트(정리 잡 반복 905). 시트가 하나뿐인 테스트만 있어서
  // 이름 순으로 줄 세운 시트 목록의 `.first`를 `.last`로 바꿔도 통과했다 - 그러면
  // 시트를 더 둔 파일에서 엉뚱한(뒤) 시트를 읽는다.
  test('시트가 여럿이면 첫 시트(sheet1)를 읽는다', () {
    String sheetOf(String text) => '<?xml version="1.0" encoding="UTF-8"?>'
        '<worksheet xmlns="http://schemas.openxmlformats.org/spreadsheetml/2006/main"><sheetData>'
        '<row><c t="inlineStr"><is><t>문장</t></is></c></row>'
        '<row><c t="inlineStr"><is><t>$text</t></is></c></row>'
        '</sheetData></worksheet>';
    final bytes = Uint8List.fromList(ZipEncoder().encode(Archive()
      ..add(ArchiveFile.string('xl/worksheets/sheet2.xml', sheetOf('Second')))
      ..add(ArchiveFile.string('xl/worksheets/sheet1.xml', sheetOf('First')))));

    expect(SentenceTransfer.parse(bytes, 'two.xlsx').single.text, 'First');
  });

  // 값(v)이 없는 칸과 표에 없는 글 번호(정리 잡 반복 851). 위 테스트들은 칸마다
  // 값을 적고 번호도 표 안에 있어서, 빈 칸의 `?? ''`을 `?? 'x'`로 바꿔도
  // 통과했다 - 그러면 엑셀이 서식만 남긴 빈 칸과 깨진 번호 칸이 'x'로 들어온다.
  test('값이 없는 칸과 표에 없는 글 번호는 빈 칸으로 읽는다', () {
    String text(String ref, String value) =>
        '<c r="$ref" t="inlineStr"><is><t>$value</t></is></c>';
    final sheet = '<?xml version="1.0" encoding="UTF-8"?>'
        '<worksheet xmlns="http://schemas.openxmlformats.org/spreadsheetml/2006/main"><sheetData>'
        '<row r="1">${text('A1', '문장')}${text('B1', '뜻')}${text('C1', '발음')}</row>'
        '<row r="2">${text('A2', 'Hello')}<c r="B2" s="1"/>'
        '<c r="C2" t="s"><v>99</v></c></row>'
        '</sheetData></worksheet>';
    final sst = '<?xml version="1.0" encoding="UTF-8"?>'
        '<sst xmlns="http://schemas.openxmlformats.org/spreadsheetml/2006/main">'
        '<si><t>only</t></si></sst>';
    final bytes = Uint8List.fromList(ZipEncoder().encode(Archive()
      ..add(ArchiveFile.string('xl/worksheets/sheet1.xml', sheet))
      ..add(ArchiveFile.string('xl/sharedStrings.xml', sst))));

    final got = SentenceTransfer.parse(bytes, 'blank-cells.xlsx').single;
    expect(got.text, 'Hello');
    expect(got.translation, '');
    expect(got.pronunciation, '');
  });

  // Z(90)는 열 이름의 마지막 글자다. 끝 경계를 '보다 작다'로 잘못 두면 Z를
  // 글자가 아닌 것으로 보아 멈추고 A 열로 읽는다(정리 잡 반복 759).
  test('Z 열과 AA 열을 제자리로 읽는다', () {
    final bytes = _excel(
      ['문장', '뜻', '발음', 'Hello', '안녕', '헬로'],
      [
        [('A', '0', 's'), ('Z', '1', 's'), ('AA', '2', 's')],
        [('A', '3', 's'), ('Z', '4', 's'), ('AA', '5', 's')],
      ],
    );
    final got = SentenceTransfer.parse(bytes, 'wide.xlsx').single;
    expect(
        [got.text, got.translation, got.pronunciation], ['Hello', '안녕', '헬로']);
  });

  // 내보낸 xlsx의 줄·칸 자리(정리 잡 반복 832, `+ 1`↔`- 1` 바꾸기). 왕복 테스트는
  // 머리글로 열을 찾아서, 줄 번호를 `r - 1`로(첫 줄이 -1) 바꾸거나 열 이름을
  // 두 칸 밀어도 통과했다 - 그러면 앱끼리는 읽히지만 엑셀·구글 시트에서는 자리가
  // 틀린(또는 열리지 않는) 파일이 나간다.
  test('내보낸 xlsx는 줄을 1부터, 칸을 A열부터 적는다', () {
    final bytes = SentenceTransfer.exportXlsx(const [
      DefaultConversationSentence(
          id: 'my-1',
          language: '영어',
          text: 'Hello',
          translation: '안녕',
          pronunciation: '헬로',
          topic: '내 문장'),
    ]);
    final sheet = ZipDecoder()
        .decodeBytes(bytes)
        .files
        .singleWhere((f) => f.name == 'xl/worksheets/sheet1.xml');
    final xml = String.fromCharCodes(sheet.content as List<int>);
    expect(RegExp(r'<row r="(-?\d+)">').allMatches(xml).map((m) => m[1]),
        ['1', '2']);
    expect(RegExp(r'<c r="([A-Z]+-?\d+)"').allMatches(xml).map((m) => m[1]), [
      for (final row in [1, 2])
        for (final column in 'ABCDEF'.split('')) '$column$row'
    ]);
  });

  // 칸 자리의 열 글자는 A가 0번이다. 머리글과 값 줄이 같은 꼴이면 열 번호가 통째로
  // 밀려도 서로 맞아서 `_columnIndex`의 `index - 1`을 `+ 1`로 바꿔도 통과했다.
  // 머리글에는 자리가 없고 값 줄에만 있으면 어긋난다.
  test('머리글에 자리가 없고 값 줄에만 있어도 A열이 첫 칸이다', () {
    const sheet = '<?xml version="1.0" encoding="UTF-8"?>'
        '<worksheet xmlns="http://schemas.openxmlformats.org/spreadsheetml/2006/main"><sheetData>'
        '<row><c t="inlineStr"><is><t>문장</t></is></c>'
        '<c t="inlineStr"><is><t>뜻</t></is></c></row>'
        '<row r="2"><c r="A2" t="inlineStr"><is><t>Hello</t></is></c>'
        '<c r="B2" t="inlineStr"><is><t>안녕</t></is></c></row>'
        '</sheetData></worksheet>';
    final bytes = Uint8List.fromList(ZipEncoder().encode(
        Archive()..add(ArchiveFile.string('xl/worksheets/sheet1.xml', sheet))));

    final got = SentenceTransfer.parse(bytes, 'mixed-ref.xlsx').single;
    expect([got.text, got.translation], ['Hello', '안녕']);
  });
}
