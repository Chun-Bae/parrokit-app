/// 이미 가지고 있는 자막 파일(srt·vtt·smi)을 구간으로 바꾼다.
///
/// 전에는 자막 파일이 있어도 넣을 길이 없어, 줄마다 시각과 글을 손으로 옮기거나
/// 패롯을 쓰는 자동 자막을 돌려야 했다(손님 눈 목록 42 '버3', 12-27).
library;

import 'dart:math' as math;

import 'package:parrokit/core/content/text_language.dart';

import '../models/clip_form_data.dart';
import 'caption_line_text.dart';
import 'timecode_service.dart';

/// 자막 파일의 한 줄. 두 언어가 든 파일이면 [original]과 [ko]가 다 있다.
class SubtitleLine {
  const SubtitleLine({
    required this.startMs,
    required this.endMs,
    this.original = '',
    this.pron = '',
    this.ko = '',
  });

  /// 적어 둔 구간 [s]를 [byMs]만큼 옮긴 줄. 시각이 안 갖춰졌으면 null.
  static SubtitleLine? fromSegment(SegmentInput s, {int byMs = 0}) {
    final start = TimecodeService.tryParseToMs(s.start);
    final end = TimecodeService.tryParseToMs(s.end);
    if (start == null || end == null || end <= start) return null;
    return SubtitleLine(
      startMs: start + byMs,
      endMs: end + byMs,
      original: s.original,
      pron: s.pron,
      ko: s.ko,
    );
  }

  final int startMs;
  final int endMs;
  final String original;
  final String pron;
  final String ko;

  bool get hasText => '$original$pron$ko'.trim().isNotEmpty;

  bool overlaps(SubtitleLine other) =>
      startMs < other.endMs && other.startMs < endMs;

  SubtitleLine _at(int startMs, int endMs) => SubtitleLine(
      startMs: startMs, endMs: endMs, original: original, pron: pron, ko: ko);

  SubtitleLine _until(int ms) => _at(startMs, ms);

  SubtitleLine moved(int byMs) =>
      byMs == 0 ? this : _at(startMs + byMs, endMs + byMs);

  SubtitleLine _with(SubtitleLine other) => SubtitleLine(
        startMs: math.min(startMs, other.startMs),
        endMs: math.max(endMs, other.endMs),
        original: _joinOnce(original, other.original),
        ko: _joinOnce(ko, other.ko),
      );

  SegmentInput toSegment() {
    final tc = TimecodeService();
    return SegmentInput(
      start: tc.msToMMSSmmm(startMs),
      end: tc.msToMMSSmmm(endMs),
      original: original,
      pron: pron,
      ko: ko,
    );
  }
}

/// [text]에 든 자막 줄. 시각 차례로 겹치지 않게 준다. 자막 파일이 아니면 비어 있다.
List<SubtitleLine> readSubtitle(String text) {
  final source = text.replaceAll(RegExp('\r\n?'), '\n');
  final cues = _sync.hasMatch(source) ? _readSmi(source) : _readSrt(source);
  final lines = <SubtitleLine>[
    for (final cue in cues)
      if (_toLine(cue) case final line?) line,
  ];
  // 같은 시각의 줄은 파일에 적힌 차례를 지킨다.
  final order = [for (var i = 0; i < lines.length; i++) i]..sort((a, b) {
      final byStart = lines[a].startMs.compareTo(lines[b].startMs);
      return byStart != 0 ? byStart : a.compareTo(b);
    });
  final out = <SubtitleLine>[];
  for (final i in order) {
    final next = lines[i];
    if (out.isEmpty || next.startMs >= out.last.endMs) {
      out.add(next);
      continue;
    }
    final last = out.last;
    if (_belongTogether(last, next)) {
      out.last = last._with(next);
    } else {
      out.last = last._until(next.startMs);
      out.add(next);
    }
  }
  return out;
}

/// 고른 영상의 시각으로 적힌 [lines]를, 그 영상의 [fromMs]부터 [lengthMs]만큼
/// 쓰는 클립의 줄([inside], 클립의 시각)과 나머지([outside], 시각 그대로)로 나눈다.
///
/// 영화에서 12분부터 잘라 쓰는데 자막 파일의 처음 5분이 들어갔다. 말이 전혀 다른데
/// 아무 말도 없었다(손님 눈 목록 50 '니3', 12-27).
({List<SubtitleLine> inside, List<SubtitleLine> outside}) cutSubtitle(
  List<SubtitleLine> lines, {
  int fromMs = 0,
  required int lengthMs,
}) {
  final inside = <SubtitleLine>[];
  final outside = <SubtitleLine>[];
  for (final line in lines) {
    final start = math.max(line.startMs - fromMs, 0);
    final end = math.min(line.endMs - fromMs, lengthMs);
    if (end - start >= math.min(_shortestMs, line.endMs - line.startMs)) {
      inside.add(line._at(start, end));
    } else {
      outside.add(line);
    }
  }
  return (inside: inside, outside: outside);
}

/// 한쪽 글만 든 자막 [lines]를 적어 둔 구간 [written]의 빈 쪽에 넣는다.
/// 옆에 넣을 자리가 아니면(두 언어가 다 들었거나 짝이 될 글이 없으면) null.
///
/// 영어 자막과 한국어 자막을 따로 받은 사람은 파일을 두 번 고른다. 두 번째
/// 파일이 첫 번째 것을 지우면 안 된다.
({List<SegmentInput> segments, int filled, bool isKo})? fillBeside(
    List<SegmentInput> written, List<SubtitleLine> lines) {
  final hasOriginal = written.any((s) => s.original.trim().isNotEmpty);
  final hasKo = written.any((s) => s.ko.trim().isNotEmpty);
  final isKo = lines.every((l) => l.original.isEmpty);
  final isOriginal = lines.every((l) => l.ko.isEmpty);
  if (!(isKo && hasOriginal) && !(isOriginal && hasKo && !hasOriginal)) {
    return null;
  }
  final found = _textBeside(
      [for (final s in written) SubtitleLine.fromSegment(s)], lines,
      isKo: isKo);
  return (
    segments: [
      for (final (i, s) in written.indexed)
        switch (found[i]) {
          null => s,
          final text =>
            isKo ? s.copyWith(ko: text) : s.copyWith(original: text),
        },
    ],
    filled: found.length,
    isKo: isKo,
  );
}

/// 지금 쓰는 부분 밖에 둔 줄 [held]에도 같은 파일의 글을 짝지어 둔다.
List<SubtitleLine> fillHeld(List<SubtitleLine> held, List<SubtitleLine> lines,
    {required bool isKo}) {
  final found = _textBeside(held, lines, isKo: isKo);
  return [
    for (final (i, line) in held.indexed)
      SubtitleLine(
        startMs: line.startMs,
        endMs: line.endMs,
        original: isKo ? line.original : found[i] ?? line.original,
        pron: line.pron,
        ko: isKo ? found[i] ?? line.ko : line.ko,
      ),
  ];
}

/// [lines]의 글을 가장 오래 겹치는 [spans]의 자리에 모은다.
Map<int, String> _textBeside(
    List<SubtitleLine?> spans, List<SubtitleLine> lines,
    {required bool isKo}) {
  final found = <int, String>{};
  for (final line in lines) {
    int? best;
    int bestMs = 0;
    for (final (i, span) in spans.indexed) {
      if (span == null) continue;
      final int shared = math.min(span.endMs, line.endMs) -
          math.max(span.startMs, line.startMs);
      if (shared > bestMs) {
        best = i;
        bestMs = shared;
      }
    }
    if (best == null) continue;
    final text = isKo ? line.ko : line.original;
    found[best] = _joinOnce(found[best] ?? '', text);
  }
  return found;
}

/// 이보다 짧게 남는 줄은 읽을 수 없다.
const _shortestMs = 300;

/// 시각이 겹친 두 줄이 한 구간의 글인지. 같은 때 뜨는 두 줄이거나, 같은 말의
/// 원문과 해석이면 한 구간이다. 끝이 조금 겹친 앞뒤 줄은 아니다.
bool _belongTogether(SubtitleLine a, SubtitleLine b) {
  if (b.startMs - a.startMs < _shortestMs) return true;
  final pair =
      a.ko.isEmpty && b.original.isEmpty || a.original.isEmpty && b.ko.isEmpty;
  final shared = math.min(a.endMs, b.endMs) - b.startMs;
  final shorter = math.min(a.endMs - a.startMs, b.endMs - b.startMs);
  return pair && shared * 2 >= shorter;
}

String _joinOnce(String a, String b) => a == b ? a : joinLineText(a, b);

typedef _Cue = ({int start, int end, List<String> lines});

SubtitleLine? _toLine(_Cue cue) {
  if (cue.end <= cue.start) return null;
  var original = '', ko = '';
  for (final raw in cue.lines) {
    for (final part in _plain(raw).split('\n')) {
      final line = part.replaceAll(_spaces, ' ').trim();
      if (line.isEmpty) continue;
      if (countLetters(line).hangul > 0) {
        ko = joinLineText(ko, line);
      } else {
        original = joinLineText(original, line);
      }
    }
  }
  if (original.isEmpty && ko.isEmpty) return null;
  return SubtitleLine(
      startMs: cue.start, endMs: cue.end, original: original, ko: ko);
}

/// srt와 vtt. 둘은 시각 줄의 모양이 거의 같다.
List<_Cue> _readSrt(String source) {
  final isVtt = source.trimLeft().startsWith('WEBVTT');
  final rows = source.split('\n');
  final times = [
    for (final (i, row) in rows.indexed)
      if (_arrow.firstMatch(row) case final m?) (row: i, match: m),
  ];
  return [
    for (final (i, time) in times.indexed)
      (
        start: _ms(time.match, 1),
        end: _ms(time.match, 5),
        lines: _body(
          rows.sublist(
              time.row + 1, i + 1 < times.length ? times[i + 1].row : null),
          isLast: i + 1 == times.length,
          isVtt: isVtt,
        ),
      ),
  ];
}

/// 시각 줄과 다음 시각 줄 사이의 글. 다음 줄의 번호와 이름은 뺀다.
List<String> _body(List<String> rows,
    {required bool isLast, required bool isVtt}) {
  if (!isLast && rows.isNotEmpty) {
    final last = rows.last.trim();
    final alone = rows.length > 1 && rows[rows.length - 2].trim().isEmpty;
    if (_digits.hasMatch(last) || alone) {
      rows = rows.sublist(0, rows.length - 1);
    }
  }
  if (!isVtt) return rows;
  // vtt는 빈 줄 뒤에 메모(NOTE)나 꾸밈(STYLE)이 올 수 있다.
  final blank = rows.indexWhere((r) => r.trim().isEmpty);
  return blank < 0 ? rows : rows.sublist(0, blank);
}

int _ms(RegExpMatch m, int from) {
  int part(int i) => int.parse(m.group(from + i) ?? '0');
  final fraction = (m.group(from + 3) ?? '').padRight(3, '0');
  return (part(0) * 60 + part(1)) * 60000 +
      part(2) * 1000 +
      int.parse(fraction);
}

/// smi. 끝 시각이 없어, 같은 언어의 다음 줄(보통 빈 줄)이 뜰 때까지로 본다.
List<_Cue> _readSmi(String source) {
  final syncs = _sync.allMatches(source).toList();
  final byLanguage = <String, List<({int start, String text})>>{};
  for (final (i, sync) in syncs.indexed) {
    final end = i + 1 < syncs.length ? syncs[i + 1].start : source.length;
    final body = source.substring(sync.end, end);
    final start = int.parse(sync.group(1)!);
    final parts = _paragraph.allMatches(body).toList();
    if (parts.isEmpty) {
      byLanguage.putIfAbsent('', () => []).add((start: start, text: body));
    }
    for (final (j, p) in parts.indexed) {
      final to = j + 1 < parts.length ? parts[j + 1].start : body.length;
      byLanguage
          .putIfAbsent((p.group(1) ?? '').toUpperCase(), () => [])
          .add((start: start, text: body.substring(p.end, to)));
    }
  }
  return [
    for (final rows in byLanguage.values)
      for (final (i, row) in rows.indexed)
        (
          start: row.start,
          end: i + 1 < rows.length ? rows[i + 1].start : row.start + 5000,
          // smi의 줄바꿈은 <br>뿐이다.
          lines: [
            row.text.replaceAll('\n', ' ').replaceAll(_lineBreak, '\n'),
          ],
        ),
  ];
}

/// 꾸밈 표시를 걷어 낸 글.
String _plain(String text) => text
        .replaceAll(r'\N', '\n')
        .replaceAll(_style, '')
        .replaceAll(_tag, '')
        .replaceAllMapped(_entity, (m) {
      final code = m.group(1);
      if (code != null) return String.fromCharCode(int.parse(code));
      return _entities[m.group(2)!.toLowerCase()] ?? m.group(0)!;
    }).replaceAll(_invisible, '');

const _entities = {
  'nbsp': ' ',
  'amp': '&',
  'lt': '<',
  'gt': '>',
  'quot': '"',
  'apos': "'",
};

const _clock = r'(?:(\d{1,3}):)?(\d{1,2}):(\d{1,2})(?:[.,](\d{1,3}))?';
final _arrow = RegExp('$_clock\\s*-->\\s*$_clock');
final _digits = RegExp(r'^\d+$');
final _sync =
    RegExp(r'''<SYNC\s+Start\s*=\s*["']?(\d+)[^>]*>''', caseSensitive: false);
final _paragraph = RegExp(
    r'''<P(?=[\s>])(?:[^>]*?Class\s*=\s*["']?(\w+))?[^>]*>''',
    caseSensitive: false);
final _lineBreak = RegExp(r'<br\s*/?>', caseSensitive: false);
final _style = RegExp(r'\{\\[^}]*\}');
final _tag = RegExp(r'</?[A-Za-z!][^<>]*>|<\d[\d:.]*>');
final _entity = RegExp('&(?:#(\\d{1,6})|([A-Za-z]{2,6}));');
final _invisible = RegExp('[\uFEFF\u200B-\u200F\u202A-\u202E]');
final _spaces = RegExp(r'\s+');
