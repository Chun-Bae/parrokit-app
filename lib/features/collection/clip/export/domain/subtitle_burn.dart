// 클립에 자막을 구워 새 영상을 만드는 데 쓰는 계산들(5차, 사용자 요청).
//
// 백업과는 다른 일이다. 백업은 앱으로 되돌리는 것이고, 이것은 앱 밖으로
// 가지고 나가는 것이다. 한 번 구우면 자막을 고칠 수 없고 영상도 다시
// 인코딩되므로, 클립 하나씩 따로 한다.
//
// 여기에는 파일을 건드리는 코드가 없다. 글자 만들기와 명령 조립만 두고
// 테스트한다. 실제 실행은 SubtitleBurnService가 한다.

import 'package:parrokit/core/content/text_language.dart';
import 'package:parrokit/core/content/word_test_sheet.dart';
import 'package:parrokit/data/local/app_database.dart';

/// 자막에 무엇을 넣을지. 처음에는 원문과 해석 둘만 둔다(설정이 늘면 화면이 커진다).
class SubtitleBurnOptions {
  const SubtitleBurnOptions({
    this.includeTranslation = true,
    this.includePronunciation = false,
  });

  final bool includeTranslation;
  final bool includePronunciation;
}

/// 한 구간이 자막으로 보일 글자. 원문이 비면 빈 문자열.
String subtitleTextOf(Segment segment, SubtitleBurnOptions options) {
  final lines = <String>[
    segment.original.trim(),
    if (options.includePronunciation) segment.pron.trim(),
    if (options.includeTranslation) segment.trans.trim(),
  ].where((line) => line.isNotEmpty).toList();
  return lines.join('\n');
}

/// SRT가 쓰는 시각 표기(00:00:01,500).
String srtTimestamp(int milliseconds) {
  final ms = milliseconds < 0 ? 0 : milliseconds;
  String two(int v) => v.toString().padLeft(2, '0');
  final hours = ms ~/ 3600000;
  final minutes = (ms % 3600000) ~/ 60000;
  final seconds = (ms % 60000) ~/ 1000;
  final millis = (ms % 1000).toString().padLeft(3, '0');
  return '${two(hours)}:${two(minutes)}:${two(seconds)},$millis';
}

/// 구간들을 SRT 글자로 만든다. 글자가 없는 구간과 길이가 0인 구간은 건너뛴다.
///
/// 번호는 1부터 다시 센다. 건너뛴 구간 때문에 번호가 비면 플레이어에 따라
/// 자막을 통째로 버리는 것이 있다.
///
/// [styled]는 자막 한 줄에 글꼴을 입힌다([withBurnFonts]).
String buildSrt(
  List<Segment> segments,
  SubtitleBurnOptions options, {
  String Function(String line)? styled,
}) {
  final sorted = [...segments]..sort((a, b) => a.startMs.compareTo(b.startMs));
  final blocks = <String>[];
  for (final segment in sorted) {
    final text = subtitleTextOf(segment, options);
    if (text.isEmpty || segment.endMs <= segment.startMs) continue;
    blocks.add('${blocks.length + 1}\n'
        '${srtTimestamp(segment.startMs)} --> ${srtTimestamp(segment.endMs)}\n'
        '${styled == null ? text : text.split('\n').map(styled).join('\n')}');
  }
  return blocks.isEmpty ? '' : '${blocks.join('\n\n')}\n';
}

final RegExp _kana = RegExp('[\u3041-\u30FF\u31F0-\u31FF\uFF66-\uFF9F]');
final RegExp _hangul = RegExp('[\u1100-\u11FF\u3130-\u318F\uAC00-\uD7A3]');

/// 앱 글꼴에 없는 글자 [rune]을 그릴 글꼴. 어느 글꼴에도 없는 것(이모지)은 null.
WordTestExtraFont? _extraFontOf(int rune, {required bool japanese}) {
  if (isCjkRune(rune)) {
    return japanese ? WordTestExtraFont.japanese : WordTestExtraFont.chinese;
  }
  // 악센트 붙은 라틴 글자, 그리스·키릴 글자, 베트남어.
  final latin =
      (rune >= 0x80 && rune <= 0x052F) || (rune >= 0x1E00 && rune <= 0x1FFF);
  return latin ? WordTestExtraFont.latin : null;
}

/// [lines] 가운데 한자를 일본어 모양으로 그릴 줄. 나머지는 중국어 모양이다.
/// 한자만 있는 줄은 다른 줄들을 보고 정한다([guessLanguages]).
Set<String> japaneseLines(List<String> lines) {
  final usual = lines.any(_kana.hasMatch) ? '일본어' : '중국어';
  final languages = guessLanguages(lines, language: usual);
  return {
    for (final (i, line) in lines.indexed)
      if (languages[i] == '일본어' || (languages[i] != '중국어' && usual == '일본어'))
        line,
  };
}

/// [lines]를 자막으로 그리는 데 앱 글꼴 말고 더 있어야 하는 글꼴.
///
/// 앱 글꼴에는 가나와 한자, é가 없다. 화면에서는 폰 글꼴이 대신 그려 멀쩡한데,
/// 자막을 넣은 영상에서는 모두 빈 네모로 나왔다(손님 눈 목록 48 '그3', 12-27).
Set<WordTestExtraFont> burnExtraFonts(
  List<String> lines, {
  required bool Function(int rune) hasGlyph,
}) {
  final japanese = japaneseLines(lines);
  return {
    for (final line in lines)
      for (final rune in line.runes)
        if (rune > 0x20 && !hasGlyph(rune))
          if (_extraFontOf(rune, japanese: japanese.contains(line))
              case final font?)
            font,
  };
}

/// 자막 한 줄 [line]에서 앱 글꼴에 없는 글자에 [names]의 글꼴을 입힌다. 한글이
/// 없는 줄은 글자 모양이 섞이지 않게 줄 전체에 입힌다.
String withBurnFonts(
  String line, {
  required bool Function(int rune) hasGlyph,
  required Map<WordTestExtraFont, String> names,
  bool japanese = false,
}) {
  WordTestExtraFont? fontOf(int rune) {
    if (rune <= 0x20 || hasGlyph(rune)) return null;
    final font = _extraFontOf(rune, japanese: japanese);
    return names.containsKey(font) ? font : null;
  }

  String wear(WordTestExtraFont? font, String text) =>
      font == null ? text : '<font face="${names[font]}">$text</font>';

  final needed = line.runes.map(fontOf).nonNulls.toSet();
  if (needed.isEmpty) return line;
  final font = needed.first;
  final coversLine = needed.length == 1 &&
      !_hangul.hasMatch(line) &&
      line.runes.every((rune) =>
          rune < 0x80 ||
          fontOf(rune) == font ||
          (font != WordTestExtraFont.latin && isCjkRune(rune)));
  if (coversLine) return wear(font, line);

  final out = StringBuffer();
  final run = StringBuffer();
  WordTestExtraFont? now;
  for (final rune in line.runes) {
    final next = fontOf(rune);
    if (next != now) {
      out.write(wear(now, run.toString()));
      run.clear();
      now = next;
    }
    run.writeCharCode(rune);
  }
  out.write(wear(now, run.toString()));
  return out.toString();
}

/// ffmpeg 필터 안에 넣을 때 탈 나는 글자를 피한다.
/// 경로에 따옴표나 콜론이 있으면 필터가 끊긴다.
String escapeForFilter(String path) => path
    .replaceAll(r'\', r'\\')
    .replaceAll("'", r"\'")
    .replaceAll(':', r'\:')
    .replaceAll(',', r'\,')
    .replaceAll('[', r'\[')
    .replaceAll(']', r'\]');

/// 자막에 쓸 글꼴 이름. **파일 안에 적힌 이름과 한 글자도 달라서는 안 된다.**
///
/// 'IBM Plex Sans KR'로 넘겼더니 libass가 못 찾아 다른 글꼴로 떨어졌고,
/// 그 글꼴에 한글이 없는 기기에서는 자막이 깨져 나왔다(5차, 사용자 신고).
/// 시뮬레이터에는 한글 글꼴이 있어 멀쩡해 보여서 늦게 드러났다.
const String burnFontFamily = 'IBM Plex Sans KR SemiBold';

/// 안드로이드에서 영상을 다시 담을 인코더.
///
/// 정하지 않으면 안드로이드 ffmpeg는 하드웨어 `h264_mediacodec`을 고르는데,
/// 에뮬레이터에서 영상 프레임을 하나도 못 만들고도 성공으로 끝나 소리만 든
/// 파일이 나왔다(안드로이드 점검 46번, 12-21: `frame=0`, `video:0kB`). 앱에 든
/// ffmpeg(full-gpl)에는 libx264가 있어 그것을 쓴다. 아이폰은 지금대로 둔다.
/// `-pix_fmt yuv420p`는 휴대폰 재생기가 못 여는 4:4:4로 나가지 않게 한다.
const List<String> androidBurnVideoCodec = [
  '-c:v',
  'libx264',
  '-preset',
  'veryfast',
  '-pix_fmt',
  'yuv420p',
];

/// 자막을 구울 ffmpeg 인자.
///
/// - 글꼴은 앱이 들고 있는 것을 쓴다. 기기 글꼴을 찾게 두면 한글이 깨진다
/// - 소리는 그대로 옮긴다(-c:a copy). 다시 인코딩할 까닭이 없다
/// - 이미 있는 파일은 덮어쓴다(-y). 같은 클립을 두 번 내보낼 수 있다
List<String> burnArguments({
  required String inputPath,
  required String subtitlePath,
  required String fontsDir,
  required String outputPath,
  String fontName = burnFontFamily,
  int fontSize = 18,
  List<String> videoCodec = const [],
}) {
  final style = 'FontName=$fontName,FontSize=$fontSize,'
      'PrimaryColour=&H00FFFFFF,OutlineColour=&H80000000,'
      'BorderStyle=3,Outline=2,Shadow=0,Alignment=2,MarginV=36';
  final filter = "subtitles='${escapeForFilter(subtitlePath)}'"
      ":fontsdir='${escapeForFilter(fontsDir)}'"
      ":force_style='$style'";
  return [
    '-y',
    '-i',
    inputPath,
    '-vf',
    filter,
    ...videoCodec,
    '-c:a',
    'copy',
    '-movflags',
    '+faststart',
    outputPath,
  ];
}

/// 내보낼 파일 이름. 제목이 비었거나 파일 이름에 못 쓰는 글자면 걸러 낸다.
String exportFileName(String clipTitle, {DateTime? at}) {
  final cleaned = clipTitle
      .replaceAll(RegExp(r'[\\/:*?"<>|\n\r\t]'), ' ')
      .replaceAll(RegExp(r'\s+'), ' ')
      .trim();
  final time = at ?? DateTime.now();
  String two(int v) => v.toString().padLeft(2, '0');
  final stamp = '${time.year}${two(time.month)}${two(time.day)}'
      '_${two(time.hour)}${two(time.minute)}';
  final base = cleaned.isEmpty ? '클립' : cleaned;
  // 이름이 너무 길면 파일 시스템이 거부한다.
  final short = base.length > 40 ? base.substring(0, 40).trim() : base;
  return '$short _자막 $stamp.mp4'.replaceAll(' _', '_');
}

/// 얼마나 남았는지. 지금까지 [progress](0~1)만큼 하는 데 [spent]이 들었다.
/// 아직 알 수 없으면 null.
///
/// 전에는 영상 길이의 절반이라고 어림해 시작할 때 '3분쯤 걸려요'라고 했다. 기기마다
/// 빠르기가 달라, 몇십 초면 끝나는 영상에도 그랬다(12-29).
String? burnTimeLeft(Duration spent, double progress) {
  // 처음에는 글꼴을 놓고 영상을 여느라 빠르기가 들쭉날쭉하다.
  if (progress < 0.05 || progress >= 1 || spent.inSeconds < 2) return null;
  final seconds = spent.inMilliseconds * (1 - progress) / progress / 1000;
  if (seconds > 55) return '${(seconds / 60).ceil()}분쯤 남았어요';
  // 1초씩 오르내리면 어지럽다.
  return '${(seconds / 5).ceil() * 5}초쯤 남았어요';
}
