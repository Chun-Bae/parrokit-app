// 문장 내보내기·가져오기 형식(5차 357). 사용자 파일을 다루는 곳이라 규칙을
// 테스트로 묶어 둔다. 전에는 화면 테스트만 있었고 형식 자체는 덮이지 않았다.

import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:parrokit/core/content/default_conversation_sentences.dart';
import 'package:parrokit/core/content/sentence_transfer.dart';

DefaultConversationSentence sentence({
  String language = '영어',
  String text = 'Hello there!',
  String translation = '안녕하세요!',
  String pronunciation = '헬로 데어',
}) =>
    DefaultConversationSentence(
      id: 'my-$language-$text',
      language: language,
      text: text,
      translation: translation,
      pronunciation: pronunciation,
      topic: '내 문장',
    );

Uint8List csvBytes(String raw) => Uint8List.fromList(utf8.encode(raw));

void main() {
  group('CSV 내보내기', () {
    test('머리글과 열 차례를 지킨다', () {
      final csv = SentenceTransfer.exportCsv([sentence()]);
      final lines = csv.replaceFirst('﻿', '').trim().split('\r\n');
      expect(lines.first, '언어,문장,뜻,발음,주제,관리 번호');
      expect(lines[1], '영어,Hello there!,안녕하세요!,헬로 데어,,my-영어-Hello there!');
    });

    test('엑셀에서 한글이 깨지지 않게 BOM을 붙인다', () {
      expect(SentenceTransfer.exportCsv([]).startsWith('﻿'), isTrue);
    });

    test('쉼표·따옴표·줄바꿈이 든 칸은 따옴표로 감싸고 따옴표는 두 번 적는다', () {
      final csv = SentenceTransfer.exportCsv([
        sentence(text: 'He said "hi", then left', translation: '첫 줄\n둘째 줄'),
      ]);
      expect(csv, contains('"He said ""hi"", then left"'));
      expect(csv, contains('"첫 줄\n둘째 줄"'));
    });
  });

  group('CSV 가져오기', () {
    test('내보낸 파일을 그대로 다시 읽는다(왕복)', () {
      final csv = SentenceTransfer.exportCsv([
        sentence(),
        sentence(
            language: '일본어',
            text: 'ありがとう',
            translation: '고마워요',
            pronunciation: '아리가토'),
      ]);

      final parsed = SentenceTransfer.parse(csvBytes(csv), 'my.csv');

      expect(parsed.map((e) => e.text), ['Hello there!', 'ありがとう']);
      expect(parsed.first.language, '영어');
      expect(parsed.last.translation, '고마워요');
    });

    test('머리글 이름이 달라도(영어·순서 바뀜) 찾아 읽는다', () {
      final parsed = SentenceTransfer.parse(
        csvBytes('meaning,sentence,language\n좋은 아침,Good morning,영어\n'),
        'x.csv',
      );
      expect(parsed.single.text, 'Good morning');
      expect(parsed.single.translation, '좋은 아침');
      expect(parsed.single.language, '영어');
    });

    test('머리글이 없으면 문장·뜻·발음 차례로 읽는다', () {
      final parsed = SentenceTransfer.parse(
        csvBytes('Good morning,좋은 아침,굿모닝\n'),
        'x.csv',
      );
      expect(parsed.single.text, 'Good morning');
      expect(parsed.single.pronunciation, '굿모닝');
      expect(parsed.single.language, '', reason: '비면 고른 언어를 쓴다');
    });

    test('빈 줄과 문장이 없는 줄은 건너뛴다', () {
      final parsed = SentenceTransfer.parse(
        csvBytes('문장,뜻\n\nGood morning,좋은 아침\n,뜻만 있는 줄\n'),
        'x.csv',
      );
      expect(parsed.map((e) => e.text), ['Good morning']);
    });

    test('따옴표 안의 쉼표와 줄바꿈을 한 칸으로 읽는다', () {
      final parsed = SentenceTransfer.parse(
        csvBytes('문장,뜻\n"He said ""hi"", then left","첫 줄\n둘째 줄"\n'),
        'x.csv',
      );
      expect(parsed.single.text, 'He said "hi", then left');
      expect(parsed.single.translation, '첫 줄\n둘째 줄');
    });

    test('탭으로 나눈 파일도 읽는다', () {
      final parsed = SentenceTransfer.parse(
        csvBytes('문장\t뜻\nGood morning\t좋은 아침\n'),
        'x.csv',
      );
      expect(parsed.single.text, 'Good morning');
      expect(parsed.single.translation, '좋은 아침');
    });
  });

  group('엑셀(xlsx)', () {
    test('내보낸 엑셀을 그대로 다시 읽는다(왕복)', () {
      final bytes = SentenceTransfer.exportXlsx([
        sentence(),
        sentence(
            language: '중국어',
            text: '谢谢',
            translation: '고마워요',
            pronunciation: '셰셰'),
      ]);

      final parsed = SentenceTransfer.parse(bytes, 'my.xlsx');

      expect(parsed.map((e) => e.text), ['Hello there!', '谢谢']);
      expect(parsed.last.language, '중국어');
      expect(parsed.last.pronunciation, '셰셰');
    });

    test('주소로 받은 파일은 이름이 없어도 엑셀인지 알아본다', () {
      final bytes = SentenceTransfer.exportXlsx([sentence()]);
      expect(
          SentenceTransfer.parseDownloaded(bytes).single.text, 'Hello there!');

      final csv = SentenceTransfer.exportCsv([sentence(text: 'From CSV')]);
      expect(SentenceTransfer.parseDownloaded(csvBytes(csv)).single.text,
          'From CSV');
    });
  });

  // 칸과 줄의 앞뒤 공백. `.trim()` 넷을 하나씩 빼도 이 파일을 부르는 테스트가
  // 다 통과했다(정리 잡 반복 576). 빠지면 공백 줄이 머리글 자리를 차지해
  // '문장' 머리글이 문장으로 들어오거나, 공백 붙은 글이 그대로 들어온다.
  group('앞뒤 공백', () {
    List<ImportedSentence> parseCsv(String csv) =>
        SentenceTransfer.parse(Uint8List.fromList(utf8.encode(csv)), 'a.csv');

    test('가져온 칸은 공백을 뗀다', () {
      final got = parseCsv('문장,뜻\n Hello , 안녕 \n').single;
      expect([got.text, got.translation], ['Hello', '안녕']);
    });

    test('머리글 이름에 공백이 붙어도 알아본다', () {
      final got = parseCsv(' 문장 , 뜻 \nHello,안녕\n');
      expect(got.map((s) => s.text), ['Hello']);
    });

    test('공백뿐인 줄은 건너뛴다(머리글 자리를 차지하지 않는다)', () {
      final got = parseCsv('  ,  \n문장,뜻\nHello,안녕\n');
      expect(got.map((s) => s.text), ['Hello']);
    });

    test('내보낼 때 앞뒤 공백이 있는 칸은 따옴표로 감싼다', () {
      const s = DefaultConversationSentence(
          id: 'a',
          language: '영어',
          text: ' Hi ',
          translation: '안녕',
          pronunciation: '',
          topic: '');
      final csv = SentenceTransfer.exportCsv([s]);
      expect(csv, contains('" Hi "'));
      expect(csv, contains(',안녕,'));
    });
  });

  // 대소문자(정리 잡 반복 579). `.toLowerCase()`를 빼도 다 통과했다. 빠지면
  // 'Sentences.XLSX'를 CSV로 읽어 깨진 글이 들어오거나, 'TEXT' 머리글을 못
  // 알아봐 머리글 줄이 문장으로 들어온다.
  group('대소문자', () {
    const s = DefaultConversationSentence(
        id: 'a',
        language: '영어',
        text: 'Hello',
        translation: '안녕',
        pronunciation: '',
        topic: '');

    test('확장자가 대문자인 xlsx도 xlsx로 읽는다', () {
      final bytes = SentenceTransfer.exportXlsx([s]);
      final got = SentenceTransfer.parse(bytes, 'Sentences.XLSX').single;
      expect([got.text, got.translation], ['Hello', '안녕']);
    });

    test('대문자 머리글도 알아본다', () {
      final got = SentenceTransfer.parse(
          Uint8List.fromList(utf8.encode('TEXT,MEANING\nHello,안녕\n')), 'a.csv');
      expect(got.map((g) => g.text), ['Hello']);
      expect(got.single.translation, '안녕');
    });
  });

  // 줄바꿈 없이 끝나는 파일의 마지막 줄(정리 잡 반복 622). 끝에 남은 글을
  // 마지막 줄로 넣는 조건(`cell.isNotEmpty || row.isNotEmpty`)의 둘을 각각
  // 뒤집어도 다 통과했다 - 칸이 하나뿐인 마지막 줄, 쉼표로 끝나는 마지막 줄이
  // 사라진다.
  group('줄바꿈 없이 끝나는 마지막 줄', () {
    List<ImportedSentence> parseCsv(String csv) =>
        SentenceTransfer.parse(Uint8List.fromList(utf8.encode(csv)), 'a.csv');

    test('칸이 하나뿐이어도 읽는다', () {
      expect(parseCsv('문장\nHello').map((s) => s.text), ['Hello']);
    });

    test('쉼표로 끝나도 읽는다(빈 뜻)', () {
      final got = parseCsv('문장,뜻\nHello,').single;
      expect([got.text, got.translation], ['Hello', '']);
    });
  });
}
