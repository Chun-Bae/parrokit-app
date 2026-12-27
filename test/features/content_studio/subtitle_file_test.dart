// 가지고 있던 자막 파일(srt·vtt·smi)을 구간으로 바꾸기(손님 눈 목록 42 '버3').
//
// 틀리면 시각이 밀리거나, 번호·꾸밈 표시가 문장에 섞이거나, 해석이 원문 칸에
// 들어간다.
//
// 실행: flutter test test/features/content_studio/subtitle_file_test.dart
import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:parrokit/features/content-studio/captioning/data/services/subtitle_file_reader.dart';
import 'package:parrokit/features/content-studio/captioning/domain/models/clip_form_data.dart';
import 'package:parrokit/features/content-studio/captioning/domain/utils/subtitle_file.dart';

void main() {
  /// 줄마다 '시작-끝 원문/해석'.
  List<String> read(String text) => [
        for (final l in readSubtitle(text))
          '${l.startMs}-${l.endMs} ${l.original}/${l.ko}',
      ];

  group('srt', () {
    test('번호와 시각을 떼고 글만 담는다. 두 줄로 나뉜 글은 잇는다', () {
      expect(
        read('1\r\n00:00:01,000 --> 00:00:02,500\r\nHow are\r\nyou?\r\n\r\n'
            '2\r\n00:00:03,000 --> 00:00:04,000\r\n1984\r\n\r\n'),
        ['1000-2500 How are you?/', '3000-4000 1984/'],
      );
    });

    test('BOM, 빈 줄 없이 붙은 줄, 꾸밈 표시, 빈 자막', () {
      expect(
        read('\uFEFF1\n00:00:01,000 --> 00:00:02,000\n<i>Hi</i> &amp; bye\n2\n'
            '00:00:03,000 --> 00:00:04,000 X1:10 Y1:20\n{\\an8}I <3 you\\Ntoo\n\n'
            '3\n00:00:05,000 --> 00:00:06,000\n<b></b>\n'),
        ['1000-2000 Hi & bye/', '3000-4000 I <3 you too/'],
      );
    });

    test('한 줄 안의 한국어는 해석으로 간다. 일본어는 띄우지 않고 잇는다', () {
      expect(
        read('1\n00:00:01,000 --> 00:00:02,000\nLet me help.\n내가 도와줄게.\n\n'
            '2\n00:00:03,000 --> 00:00:04,000\n大丈夫、\n行こう\n괜찮아, 가자\n'),
        ['1000-2000 Let me help./내가 도와줄게.', '3000-4000 大丈夫、行こう/괜찮아, 가자'],
      );
    });

    test('두 언어를 따로 적은 줄은 시각이 조금 달라도 한 구간이 된다', () {
      expect(
        read('1\n00:00:01,000 --> 00:00:03,000\nHello.\n\n'
            '2\n00:00:01,400 --> 00:00:03,100\n안녕.\n\n'
            '3\n00:00:04,000 --> 00:00:06,000\nBye.\n\n'
            '4\n00:00:04,000 --> 00:00:06,000\n잘 가.\n'),
        ['1000-3100 Hello./안녕.', '4000-6000 Bye./잘 가.'],
      );
    });

    test('끝이 겹친 앞뒤 줄은 앞줄을 줄이고, 차례가 뒤섞여도 시각대로 놓는다', () {
      expect(
        read('2\n00:00:03,000 --> 00:00:05,000\nTwo\n\n'
            '1\n00:00:01,000 --> 00:00:03,200\nOne\n'),
        ['1000-3000 One/', '3000-5000 Two/'],
      );
    });

    test('자막이 아닌 글은 비어 있다', () {
      expect(readSubtitle('안녕하세요.\n1:30에 만나요 -> 좋아요'), isEmpty);
      expect(readSubtitle(''), isEmpty);
      expect(readSubtitle('1\n00:00:05,000 --> 00:00:02,000\n거꾸로\n'), isEmpty);
    });
  });

  test('vtt: 시간 없는 시각, 이름, 메모, 낱말 시각', () {
    expect(
      read(
          'WEBVTT\n\nNOTE 만든 사람\n\nintro\n00:01.000 --> 00:02.000 align:start\n'
          'Good <00:00:01.500><c>morning</c>\n\nNOTE 여기는 뺀다\n\n'
          'second line\n00:03.5 --> 00:04.000\nBye\n'),
      ['1000-2000 Good morning/', '3500-4000 Bye/'],
    );
  });

  group('smi', () {
    test('다음 줄이 뜰 때까지가 그 줄이다. &nbsp;는 지우는 줄이다', () {
      expect(
        read('<SAMI><HEAD><STYLE>P { color: white }</STYLE></HEAD><BODY>\n'
            '<SYNC Start=1000><P Class=KRCC>\n안녕<br>하세요\n'
            '<SYNC Start=2500><P Class=KRCC>&nbsp;\n'
            '<SYNC Start=4000><P Class=KRCC><font color="#fff">잘 가</font>\n'
            '</BODY></SAMI>'),
        ['1000-2500 /안녕 하세요', '4000-9000 /잘 가'],
      );
    });

    test('두 언어가 든 파일은 원문과 해석이 짝이 된다', () {
      expect(
        read('<SYNC Start=1000><P Class=ENCC>Hello.<P Class=KRCC>안녕.'
            '<SYNC Start=2000><P Class=ENCC>&nbsp;<P Class=KRCC>&nbsp;'
            '<SYNC Start="3000"><P Class="ENCC">Bye.'
            '<SYNC Start="3000"><P Class="KRCC">잘 가.'
            '<SYNC Start="4000"><P Class="ENCC">&nbsp;'
            '<SYNC Start="4000"><P Class="KRCC">&nbsp;'),
        ['1000-2000 Hello./안녕.', '3000-4000 Bye./잘 가.'],
      );
    });
  });

  test('영상보다 뒤의 줄은 빼고, 끝에 걸친 줄은 영상 끝에서 끊는다', () {
    const lines = [
      SubtitleLine(startMs: 0, endMs: 2000, original: 'a'),
      SubtitleLine(startMs: 4000, endMs: 9000, original: 'b'),
      SubtitleLine(startMs: 5900, endMs: 9000, original: 'c'),
      SubtitleLine(startMs: 7000, endMs: 9000, original: 'd'),
    ];
    final fit = cutSubtitle(lines, lengthMs: 6000).inside;
    expect([
      for (final l in fit) (l.original, l.endMs)
    ], [
      ('a', 2000),
      ('b', 6000),
    ]);
  });

  test('두 시간 가까운 곳에서 자른 부분의 줄은 그 부분의 시각이 된다', () {
    const from = 110 * 60000;
    const lines = [
      SubtitleLine(startMs: 1000, endMs: 3000, original: '처음'),
      SubtitleLine(startMs: from - 1000, endMs: from + 200, original: '꼬리만'),
      SubtitleLine(startMs: from - 1000, endMs: from + 900, original: '걸친'),
      SubtitleLine(startMs: from + 2000, endMs: from + 2200, original: '짧은'),
      SubtitleLine(startMs: from + 9000, endMs: from + 12000, original: '끝'),
      SubtitleLine(startMs: from + 10000, endMs: from + 12000, original: '뒤'),
    ];
    final (:inside, :outside) =
        cutSubtitle(lines, fromMs: from, lengthMs: 10000);
    expect([
      for (final l in inside) (l.original, l.startMs, l.endMs)
    ], [
      ('걸친', 0, 900),
      ('짧은', 2000, 2200),
      ('끝', 9000, 10000),
    ]);
    expect(outside, [lines[0], lines[1], lines[5]], reason: '시각은 그대로');
  });

  group('적어 둔 구간 옆에 넣기', () {
    const written = [
      SegmentInput(start: '00:01.000', end: '00:03.000', original: 'One'),
      SegmentInput(start: '00:04.000', end: '00:06.000', original: 'Two'),
      SegmentInput(start: '00:07.000', end: '00:09.000', original: 'Three'),
    ];
    const korean = [
      SubtitleLine(startMs: 900, endMs: 2000, ko: '하'),
      SubtitleLine(startMs: 2000, endMs: 3100, ko: '나'),
      SubtitleLine(startMs: 3500, endMs: 6500, ko: '둘'),
      SubtitleLine(startMs: 20000, endMs: 21000, ko: '없음'),
    ];

    test('한국어 자막은 시각이 가장 많이 겹치는 원문의 해석이 된다', () {
      final beside = fillBeside(written, korean)!;
      expect(beside.isKo, isTrue);
      expect(beside.filled, 2);
      expect([for (final s in beside.segments) '${s.original}/${s.ko}'],
          ['One/하 나', 'Two/둘', 'Three/']);
      expect(beside.segments.first.start, '00:01.000');
    });

    test('해석만 있던 구간에는 원문이 들어간다', () {
      final beside = fillBeside(
        const [SegmentInput(start: '00:01.000', end: '00:03.000', ko: '하나')],
        const [SubtitleLine(startMs: 1000, endMs: 3000, original: 'One')],
      )!;
      expect(beside.isKo, isFalse);
      expect(beside.segments.single.original, 'One');
      expect(beside.segments.single.ko, '하나');
    });

    test('짝이 될 글이 없거나 두 언어가 다 든 파일은 옆에 넣지 않는다', () {
      expect(fillBeside(const [SegmentInput()], korean), isNull);
      expect(
        fillBeside(written, const [
          SubtitleLine(startMs: 0, endMs: 1, original: 'a', ko: '가'),
        ]),
        isNull,
      );
      expect(
        fillBeside(written, const [
          SubtitleLine(startMs: 0, endMs: 1, original: 'a'),
        ]),
        isNull,
      );
    });
  });

  group('글자표', () {
    TestWidgetsFlutterBinding.ensureInitialized();
    final asked = <MethodCall>[];

    setUp(() {
      asked.clear();
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(koreanTextChannel, (call) async {
        asked.add(call);
        return '안녕';
      });
    });
    tearDown(() => TestDefaultBinaryMessengerBinding
        .instance.defaultBinaryMessenger
        .setMockMethodCallHandler(koreanTextChannel, null));

    test('UTF-8과 UTF-16은 다트가 읽는다', () async {
      expect(await decodeSubtitle(utf8.encode('안녕 é')), '안녕 é');
      expect(
          await decodeSubtitle(
              Uint8List.fromList([0xFF, 0xFE, 0x48, 0xC5, 0x55, 0xB1])),
          '안녕');
      expect(
          await decodeSubtitle(
              Uint8List.fromList([0xFE, 0xFF, 0xC5, 0x48, 0xB1, 0x55])),
          '안녕');
      expect(asked, isEmpty);
    });

    test('옛 한국어 글자표는 기기에 맡긴다', () async {
      // CP949로 적은 'A 안녕'.
      final bytes = Uint8List.fromList([0x41, 0x20, 0xBE, 0xC8, 0xB3, 0xE7]);
      expect(await decodeSubtitle(bytes), '안녕');
      expect(asked.single.method, 'decode');
      expect(asked.single.arguments, bytes);
    });

    test('영어 자막의 둥근 따옴표와 é는 서유럽 글자표로 읽는다', () async {
      final bytes = Uint8List.fromList([
        ...ascii.encode('I don'),
        0x92,
        ...ascii.encode('t know caf'),
        0xE9
      ]);
      expect(await decodeSubtitle(bytes), 'I don’t know café');
      expect(asked, isEmpty);
    });

    test('모르는 글자표는 깨진 글로 넣지 않는다', () async {
      // Shift_JIS로 적은 'ありがとう'.
      final bytes = Uint8List.fromList(
          [0x82, 0xA0, 0x82, 0xE8, 0x82, 0xAA, 0x82, 0xC6, 0x82, 0xA4]);
      expect(await decodeSubtitle(bytes), isNull);
      expect(asked, isEmpty);
    });
  });
}
