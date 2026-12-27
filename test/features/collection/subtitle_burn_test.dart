// 자막을 구워 내보낼 때 쓰는 계산들(5차, 사용자 요청).

import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:parrokit/core/content/word_test_sheet.dart';
import 'package:parrokit/data/local/app_database.dart';
import 'package:parrokit/features/collection/clip/export/domain/subtitle_burn.dart';

Segment seg({
  int id = 1,
  int start = 0,
  int end = 1000,
  String original = 'Hello',
  String pron = '헬로',
  String trans = '안녕',
}) =>
    Segment(
      id: id,
      clipId: 1,
      startMs: start,
      endMs: end,
      original: original,
      pron: pron,
      trans: trans,
    );

void main() {
  test('기본은 원문과 해석만 넣는다', () {
    expect(subtitleTextOf(seg(), const SubtitleBurnOptions()), 'Hello\n안녕');
  });

  test('발음을 켜면 원문 아래에 넣는다', () {
    expect(
        subtitleTextOf(
            seg(), const SubtitleBurnOptions(includePronunciation: true)),
        'Hello\n헬로\n안녕');
  });

  test('빈 줄은 넣지 않는다', () {
    expect(
        subtitleTextOf(seg(trans: '  '), const SubtitleBurnOptions()), 'Hello');
    expect(
        subtitleTextOf(
            seg(original: '', trans: '안녕'), const SubtitleBurnOptions()),
        '안녕');
  });

  test('시각은 SRT 표기로 적는다', () {
    expect(srtTimestamp(0), '00:00:00,000');
    expect(srtTimestamp(1500), '00:00:01,500');
    expect(srtTimestamp(3661001), '01:01:01,001');
    expect(srtTimestamp(-5), '00:00:00,000', reason: '음수는 0으로 본다');
  });

  test('구간을 SRT로 만든다. 순서가 뒤섞여 있어도 시간순으로', () {
    final srt = buildSrt([
      seg(id: 2, start: 2000, end: 3000, original: 'Second', trans: '둘'),
      seg(id: 1, start: 0, end: 1000, original: 'First', trans: '하나'),
    ], const SubtitleBurnOptions());

    expect(srt, '''
1
00:00:00,000 --> 00:00:01,000
First
하나

2
00:00:02,000 --> 00:00:03,000
Second
둘
''');
  });

  test('글자가 없거나 길이가 0인 구간은 건너뛰고 번호를 다시 센다', () {
    final srt = buildSrt([
      seg(id: 1, start: 0, end: 0, original: 'Zero', trans: ''),
      seg(id: 2, start: 1000, end: 2000, original: '', pron: '', trans: ''),
      seg(id: 3, start: 3000, end: 4000, original: 'Third', trans: '셋'),
    ], const SubtitleBurnOptions());

    expect(srt.trim().split('\n').first, '1', reason: '번호가 비면 안 된다');
    expect(srt, contains('Third'));
    expect(srt, isNot(contains('Zero')));
  });

  test('넣을 자막이 하나도 없으면 빈 글자', () {
    expect(buildSrt(const [], const SubtitleBurnOptions()), '');
  });

  test('필터에 넣을 경로의 특수문자를 피한다', () {
    expect(escapeForFilter('/tmp/a b/sub.srt'), '/tmp/a b/sub.srt');
    expect(escapeForFilter("/tmp/it's:1.srt"), r"/tmp/it\'s\:1.srt");
  });

  test('ffmpeg 인자: 소리는 그대로 옮기고 앱 글꼴을 쓴다', () {
    final args = burnArguments(
      inputPath: '/tmp/in.mp4',
      subtitlePath: '/tmp/sub.srt',
      fontsDir: '/tmp/fonts',
      outputPath: '/tmp/out.mp4',
    );

    expect(args.first, '-y');
    expect(args, containsAllInOrder(['-i', '/tmp/in.mp4']));
    expect(args, containsAllInOrder(['-c:a', 'copy']));
    expect(args.last, '/tmp/out.mp4');
    final filter = args[args.indexOf('-vf') + 1];
    expect(filter, contains('subtitles='));
    expect(filter, contains('fontsdir='));
    expect(filter, contains('IBM Plex Sans KR'));
  });

  // 안드로이드 ffmpeg가 스스로 고른 h264_mediacodec은 영상 프레임 0개로
  // 성공해 소리만 든 파일이 나왔다(안드로이드 점검 46번). 인코더를 받아 넣는다.
  test('ffmpeg 인자: 받은 인코더를 필터 뒤에 넣고, 안 받으면 넣지 않는다', () {
    final base = burnArguments(
      inputPath: '/tmp/in.mp4',
      subtitlePath: '/tmp/sub.srt',
      fontsDir: '/tmp/fonts',
      outputPath: '/tmp/out.mp4',
    );
    expect(base, isNot(contains('-c:v')));

    final android = burnArguments(
      inputPath: '/tmp/in.mp4',
      subtitlePath: '/tmp/sub.srt',
      fontsDir: '/tmp/fonts',
      outputPath: '/tmp/out.mp4',
      videoCodec: androidBurnVideoCodec,
    );
    expect(android, containsAllInOrder(['-vf', '-c:v', 'libx264', '-c:a']));
    expect(android, containsAllInOrder(['-pix_fmt', 'yuv420p']));
    expect(android.last, '/tmp/out.mp4');
  });

  test('파일 이름은 제목을 쓰되 못 쓰는 글자를 걸러 낸다', () {
    final at = DateTime(2026, 11, 15, 22, 5);
    expect(exportFileName('카페에서/주문', at: at), '카페에서 주문_자막 20261115_2205.mp4');
    expect(exportFileName('   ', at: at), '클립_자막 20261115_2205.mp4');
    expect(exportFileName('가' * 60, at: at).length, lessThan(70));
  });

  test('얼마나 걸릴지 어림해서 알린다', () {
    expect(burnTimeHint(const Duration(seconds: 8)), '10초쯤 걸려요.');
    expect(burnTimeHint(const Duration(seconds: 60)), '30초쯤 걸려요.');
    expect(burnTimeHint(const Duration(minutes: 3)), '2분쯤 걸려요.');
  });

  test('글꼴 이름이 실제 글꼴 파일에 적힌 이름과 같다', () {
    // 이름이 한 글자라도 다르면 libass가 못 찾고 다른 글꼴로 떨어진다.
    // 그 글꼴에 한글이 없으면 자막이 깨져 나온다(5차, 사용자 신고).
    final bytes = File('assets/fonts/IBMPlexSansKR/IBMPlexSansKR-SemiBold.ttf')
        .readAsBytesSync();
    // 글꼴 이름표는 UTF-16(BE)로 들어 있다.
    final wanted = <int>[];
    for (final unit in burnFontFamily.codeUnits) {
      wanted.addAll([unit >> 8, unit & 0xFF]);
    }
    var found = false;
    for (var i = 0; i + wanted.length <= bytes.length && !found; i++) {
      var same = true;
      for (var j = 0; j < wanted.length && same; j++) {
        if (bytes[i + j] != wanted[j]) same = false;
      }
      found = same;
    }
    expect(found, isTrue, reason: "글꼴 파일에 '$burnFontFamily'가 없다");
  });

  test('명령에 그 이름이 그대로 들어간다', () {
    final args = burnArguments(
      inputPath: '/tmp/in.mp4',
      subtitlePath: '/tmp/sub.srt',
      fontsDir: '/tmp/fonts',
      outputPath: '/tmp/out.mp4',
    );
    final filter = args[args.indexOf('-vf') + 1];
    expect(filter, contains('FontName=$burnFontFamily'));
  });

  group('앱 글꼴에 없는 글자에 글꼴 입히기', () {
    // 앱 글꼴에 있는 것: 기본 라틴, 한글, 둥근 마침표.
    bool has(int rune) =>
        rune < 0x80 || (rune >= 0xAC00 && rune <= 0xD7A3) || rune == 0x3002;

    test('한자만 있으면 중국어, 가나가 섞이면 일본어 글꼴이다', () {
      Set<WordTestExtraFont> need(List<String> lines) =>
          burnExtraFonts(lines, hasGlyph: has);
      expect(need(['请给我。']), {WordTestExtraFont.chinese});
      expect(need(['本日', 'は休み']), {WordTestExtraFont.japanese});
      // 두 언어가 섞인 클립은 줄마다 다르다.
      expect(need(['请给我', 'は休み']),
          {WordTestExtraFont.chinese, WordTestExtraFont.japanese});
      expect(
          japaneseLines(['请给我', '本日', 'は休み', '오늘 本日']), {'本日', 'は休み', '오늘 本日'});
      expect(need(['café', 'Привет']), {WordTestExtraFont.latin});
      expect(need(['Hello', '안녕하세요', '😀']), isEmpty);
    });

    test('한글이 없는 줄은 줄째로, 있으면 그 글자에만 입힌다', () {
      const names = {
        WordTestExtraFont.chinese: 'SC',
        WordTestExtraFont.latin: 'LT',
      };
      String wear(String line) =>
          withBurnFonts(line, hasGlyph: has, names: names);
      expect(wear('我 like 咖啡。'), '<font face="SC">我 like 咖啡。</font>');
      expect(wear('The café'), '<font face="LT">The café</font>');
      expect(wear('카페 café요'), '카페 caf<font face="LT">é</font>요');
      expect(wear('我爱café'),
          '<font face="SC">我爱</font>caf<font face="LT">é</font>');
      expect(wear('안녕 Hello'), '안녕 Hello');
      expect(wear('Hi 😀'), 'Hi 😀');
    });
  });
}
