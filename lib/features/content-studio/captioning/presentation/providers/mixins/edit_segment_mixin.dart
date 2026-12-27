// ============================================================================
// lib/features/content-studio/captioning/presentation/providers/mixins/edit_segment_mixin.dart
// ============================================================================
//
// [역할]
// 세그먼트 관리 mixin.
//
// [레이어]
// Presentation Layer > Provider > Mixin
// ============================================================================

import 'dart:math' as math;

import 'package:flutter/material.dart';

import 'package:parrokit/core/shared/utils/show_toast.dart';
import '../../../domain/models/clip_form_data.dart';
import '../../../domain/utils/caption_line_text.dart';
import '../../../domain/utils/subtitle_file.dart';
import '../../../domain/utils/timecode_service.dart';
import '../../../domain/validators/clip_validator.dart';
import '../../models/edit_state.dart';

/// 구간끼리, 그리고 구간의 A·B 사이에 두는 가장 짧은 틈(ms).
///
/// 시작 끌기·끝 끌기·검사 세 곳이 `const gapMs = 50;`을 따로 적고 있었다
/// (정리 잡 반복 291). 한 곳만 바꾸면 끌기는 막는데 검사는 다시 옮기는 식으로
/// 어긋난다.
const int minSegmentGapMs = 50;

/// 하나 남은 구간을 지우려 할 때 하는 말. 구간 화면과 이 믹스인이 다른 말을
/// 따로 적고 있었다(반복 379에서 찾음, 2026-12-03 하나로 맞춤).
const String lastSegmentDeleteBlockedMessage = '마지막 구간은 지울 수 없어요.';

/// 고른 파일에서 자막을 하나도 읽지 못했을 때.
const String subtitleUnreadableMessage =
    '자막을 읽지 못했어요. srt, vtt, smi 파일을 골라 주세요.';

/// 자막은 읽었는데 이 영상의 시각과 하나도 안 맞을 때.
const String subtitleOutOfRangeMessage = '이 영상 시각에 맞는 자막이 없어요.';

/// 긴 영상에서 잘라 쓰는 부분([part], '12:00~17:00')의 자막이 파일에 없을 때.
String subtitleOutOfPartMessage(String part) => '자막 파일에 이 부분($part)의 자막이 없어요.';

/// 세그먼트 관리 mixin.
mixin EditSegmentMixin on ChangeNotifier {
  // 의존성 (추상 getter)
  TextEditingController get durationCtl;

  // ─────────────────────────────────────────────────────────────────
  // 상태
  // ─────────────────────────────────────────────────────────────────
  final List<SegmentFormData> segmentForms = [];
  final List<_SegmentStep> _steps = [];

  /// 화면의 영상이 고른 영상의 어디서 시작하는지. 통째로 쓰면 0.
  int get linesFromMs => 0;

  /// 잘라 쓰는 부분. 통째로 쓰면 null.
  String? get partLabel => null;

  /// 고른 영상에는 있지만 지금 쓰는 부분 밖이라 뺀 줄. 시각은 고른 영상의 것이다.
  /// 부분을 다시 고르거나 같은 영상으로 하나 더 만들면 맞는 것이 들어간다.
  List<SubtitleLine> _held = const [];

  /// 자막 파일의 시각에 더하면 고른 영상의 시각이 되는 값. 다른 앱에서 잘라 온
  /// 영상은 원래 영상의 어디였는지 몰라서, 손으로 맞춘 값을 여기 적어 둔다. 같은
  /// 영상에 해석 파일을 또 넣을 때 쓴다. 자막 파일을 안 넣었으면 null.
  int? _fileShiftMs;

  /// 자막 파일의 시각에 더하면 화면의 영상의 시각이 되는 값.
  int get fileToClipMs => (_fileShiftMs ?? 0) - linesFromMs;

  /// 통째로 밀 만큼 줄이 있는지. 한 줄이면 그 줄의 시각을 고치면 된다.
  bool get canShiftLines =>
      segmentForms.where((f) => f.placed).length + _held.length > 1;

  /// 적어 둔 구간과 빼 둔 줄. 시각은 자막 파일의 것이다.
  List<SubtitleLine> get linesInFile => [
        for (final s in _lines)
          if (SubtitleLine.fromSegment(s, byMs: -fileToClipMs) case final line?)
            line,
        for (final line in _held) line.moved(-(_fileShiftMs ?? 0)),
      ]..sort((a, b) => a.startMs.compareTo(b.startMs));

  /// 보여 달라고 한 구간의 자리(0부터). 구간 칸이 받아 열고 비운다.
  ///
  /// 줄이 많으면 고칠 줄을 찾아 구간 줄을 끝까지 밀어야 했다. 플레이어에서
  /// 듣던 구간과 저장을 막은 구간은 바로 연다(손님 눈 목록 29 '무2', 12-26).
  final segmentToShow = ValueNotifier<int?>(null);

  /// 원문을 적어 둔 구간 수.
  int get writtenSegments =>
      segmentForms.where((f) => f.originalCtl.text.trim().isNotEmpty).length;

  int get _maxDurationMs {
    final text = durationCtl.text.trim();
    if (text.isNotEmpty) {
      final ms = int.tryParse(text);
      if (ms != null && ms > 0) {
        return ms;
      }
    }
    return 2147483647;
  }

  // ─────────────────────────────────────────────────────────────────
  // 세그먼트 관리
  // ─────────────────────────────────────────────────────────────────

  /// 초기 세그먼트(폼) 하나를 추가 생성합니다.
  void initSegmentForms() {
    segmentForms.add(SegmentFormData.empty());
  }

  /// 새로운 세그먼트 폼을 추가합니다.
  /// 이전 세그먼트의 종료 시간을 새 세그먼트의 시작 시간으로 자동 입력합니다.
  void addSegment() {
    final nf = SegmentFormData.empty();
    if (segmentForms.isNotEmpty) {
      nf.startCtl.text = segmentForms.last.endCtl.text;
    }
    segmentForms.add(nf);
    notifyListeners();
  }

  /// 특정 인덱스의 세그먼트를 제거합니다.
  /// (최소 1개는 유지해야 합니다) [undoSegments]로 되돌릴 수 있다.
  void removeSegment(int index) {
    if (segmentForms.length <= 1) {
      showToast(lastSegmentDeleteBlockedMessage);
      return;
    }
    _replaceSegments(index, 1, const []);
  }

  /// [index] 구간을 [atMs]에서 둘로 나눈다. 글은 시각에 맞춰 나눠 담는다.
  /// 나눌 자리가 구간 안이 아니면 알리고 그대로 둔다. 뒤 구간의 자리를 준다.
  int? splitSegment(int index, int atMs) {
    if (index < 0 || index >= segmentForms.length) return null;
    final line = _lineAt(index);
    final startMs = _parseMs(line.start);
    final endMs = _parseMs(line.end);
    if (startMs == null ||
        endMs == null ||
        atMs < startMs + minSegmentGapMs ||
        atMs > endMs - 2 * minSegmentGapMs) {
      showToast('구간 안에서 나눌 자리에 멈추고 눌러 주세요.');
      return null;
    }
    final ratio = (atMs - startMs) / (endMs - startMs);
    final (original, original2) = splitLineText(line.original, ratio);
    final (pron, pron2) = splitLineText(line.pron, ratio);
    final (ko, ko2) = splitLineText(line.ko, ratio);
    final tc = TimecodeService();
    _replaceSegments(index, 1, [
      SegmentInput(
          start: line.start,
          end: tc.msToMMSSmmm(atMs),
          original: original,
          pron: pron,
          ko: ko),
      SegmentInput(
          start: tc.msToMMSSmmm(atMs + minSegmentGapMs),
          end: line.end,
          original: original2,
          pron: pron2,
          ko: ko2),
    ]);
    return index + 1;
  }

  /// [index] 구간과 바로 뒤 구간을 하나로 합친다.
  void mergeWithNext(int index) {
    if (index < 0 || index + 1 >= segmentForms.length) return;
    final a = _lineAt(index), b = _lineAt(index + 1);
    // 뒤 구간이 아직 시각을 안 넣은 새 구간이면 앞 구간의 끝을 그대로 둔다.
    final endA = _parseMs(a.end) ?? 0, endB = _parseMs(b.end) ?? 0;
    _replaceSegments(index, 2, [
      SegmentInput(
        start: a.start,
        end: endB > endA ? b.end : a.end,
        original: joinLineText(a.original, b.original),
        pron: joinLineText(a.pron, b.pron),
        ko: joinLineText(a.ko, b.ko),
      ),
    ]);
  }

  /// 되돌릴 것이 있는지. 나누거나 합친 줄을 그 뒤에 고쳤으면 되돌리지 않는다.
  /// 되돌리면 고친 글이 사라진다.
  bool get canUndoSegments {
    if (_steps.isEmpty) return false;
    final step = _steps.last;
    if (step.at + step.after.length > segmentForms.length) return false;
    for (var i = 0; i < step.after.length; i++) {
      if (!_lineAt(step.at + i).sameAs(step.after[i])) return false;
    }
    return true;
  }

  /// 마지막으로 지우거나 나누거나 합친 것, 자동 자막이 덮은 것을 되돌린다.
  /// 보여 줄 구간의 자리를 준다.
  ///
  /// 자동 자막은 패롯을 쓴 것이라, 되돌린 뒤 한 번 더 누르면 다시 나온다.
  int? undoSegments() {
    if (!canUndoSegments) return null;
    final step = _steps.removeLast();
    _swapLines(step.at, step.after.length, step.before);
    _held = step.outsideBefore.held;
    _fileShiftMs = step.outsideBefore.fileShiftMs;
    if (step.all) {
      _steps.add(_SegmentStep(0, step.after, step.before,
          all: true,
          outsideBefore: step.outsideAfter,
          outsideAfter: step.outsideBefore));
    }
    notifyListeners();
    return step.at;
  }

  /// 새로 더한 [index] 구간에 끝만 찍었으면 시작을 앞 구간 바로 뒤로 채운다.
  ///
  /// 듣고 멈추고 '끝'만 찍으며 내려가는 사람이 많다. 전에는 화면에 00:00.000이
  /// 보여도 시각이 비어 있거나 앞 구간과 겹쳐서 저장이 막혔다(손님 눈 목록 34
  /// '디2', 12-26).
  void fillNewSegmentStart(int index) {
    final form = segmentForms[index];
    final endMs = _parseMs(form.endCtl.text) ?? 0;
    if (form.placed || endMs == 0) return;
    var startMs = _parseMs(form.startCtl.text) ?? 0;
    for (final f in segmentForms) {
      if (f == form || !f.placed) continue;
      final s = _parseMs(f.startCtl.text);
      final e = _parseMs(f.endCtl.text);
      if (s == null || e == null || e + 2 * minSegmentGapMs > endMs) continue;
      // 시작을 안 넣었으면 앞에 있는 구간 모두, 넣었으면 그 시작을 덮은 구간만.
      final unset = (_parseMs(form.startCtl.text) ?? 0) == 0;
      if (unset || (startMs > s - 2 * minSegmentGapMs && startMs < e)) {
        startMs = math.max(startMs, e + minSegmentGapMs);
      }
    }
    final text = TimecodeService().msToMMSSmmm(startMs);
    if (form.startCtl.text != text) form.startCtl.text = text;
  }

  /// 새로 더한 [index] 구간의 시작이 놓인 다른 구간. 빈 곳이면 null.
  int? segmentUnderNew(int index) {
    final form = segmentForms[index];
    final startMs = _parseMs(form.startCtl.text);
    if (form.placed || startMs == null) return null;
    for (var i = 0; i < segmentForms.length; i++) {
      if (i == index) continue;
      final s = _parseMs(segmentForms[i].startCtl.text);
      final e = _parseMs(segmentForms[i].endCtl.text);
      if (s == null || e == null) continue;
      if (startMs > s - 2 * minSegmentGapMs && startMs < e) return i;
    }
    return null;
  }

  /// 새로 더한 [index] 구간을 시작 시각의 차례로 옮기고, 옮긴 뒤의 자리를 준다.
  ///
  /// '+ 추가'는 맨 뒤에만 더해서, 자동 자막이 빠뜨린 줄을 가운데에 넣으면
  /// 시각이 맨 끝으로 밀려났다(손님 눈 목록 32 '츠2', 12-26). 시각이 이미 있던
  /// 구간은 잘못 친 숫자일 수 있어 옮기지 않는다.
  int placeNewSegment(int index) {
    final form = segmentForms[index];
    final startMs = _parseMs(form.startCtl.text);
    if (form.placed || startMs == null) return index;
    segmentForms.removeAt(index);
    bool isLater(SegmentFormData f) =>
        f.placed && (_parseMs(f.startCtl.text) ?? 0) > startMs;
    // 이미 차례가 맞으면 그대로 둔다. 시각을 안 넣은 구간은 세지 않는다. 전에는
    // 첫 줄에 시각을 넣으면 아직 빈 둘째 줄 뒤로 밀려났다(12-26).
    final inOrder = !segmentForms.take(index).any(isLater) &&
        segmentForms.skip(index).every((f) => !f.placed || isLater(f));
    final later = segmentForms.indexWhere(isLater);
    final to = inOrder
        ? index
        : later < 0
            ? segmentForms.lastIndexWhere((f) => f.placed) + 1
            : later;
    segmentForms.insert(to, form);
    if (to != index) {
      _steps.clear();
      notifyListeners();
    }
    return to;
  }

  /// 자막 파일의 글 [source]로 구간을 채우고, 무엇을 했는지 알리는 말을 준다.
  ///
  /// 한국어만 든 파일은 적어 둔 원문 옆의 해석으로 들어간다. 다른 파일은 구간을
  /// 모두 바꾼다. 어느 쪽이든 되돌릴 수 있다.
  ///
  /// 손으로 시각을 맞췄으면([askWhere]) 그 값을 [toClipMs]로 준다.
  String placeSubtitle(String source, {int? toClipMs}) {
    final shift = (toClipMs ?? fileToClipMs) + linesFromMs;
    final read = [
      for (final line in readSubtitle(source)) line.moved(shift),
    ];
    if (read.isEmpty) return subtitleUnreadableMessage;
    final part = partLabel;
    final missing = part == null
        ? subtitleOutOfRangeMessage
        : subtitleOutOfPartMessage(part);
    final (inside: lines, :outside) =
        cutSubtitle(read, fromMs: linesFromMs, lengthMs: clipLengthMs);
    if (lines.isEmpty) return missing;
    final beside = fillBeside(_lines, lines);
    if (beside != null) {
      if (beside.filled == 0) return missing;
      replaceAllSegments(beside.segments,
          held: fillHeld(_held, read, isKo: beside.isKo), fileShiftMs: shift);
      segmentToShow.value = 0;
      return '${beside.isKo ? '해석' : '원문'} ${beside.filled}개를 넣었어요.';
    }
    replaceAllSegments([for (final line in lines) line.toSegment()],
        held: outside, fileShiftMs: shift);
    segmentToShow.value = 0;
    // 영화 한 편의 자막에서 한 부분만 쓰는 것은 당연하니, 뺀 수는 통째로 쓸 때만
    // 알린다.
    return '자막 ${lines.length}개를 넣었어요.'
        '${part == null && toClipMs == null && outside.isNotEmpty ? ' 영상보다 뒤에 있는 ${outside.length}개는 뺐어요.' : ''}';
  }

  /// 자막 파일 [source]의 줄이 거의 다 이 영상 밖이면 그 줄들. 어느 말이 어디서
  /// 나오는지 물어야 한다. 아니면 null.
  ///
  /// 사진 앱에서 잘라 온 장면에 영화 전체의 자막 파일을 넣으면 영화의 처음 몇 초가
  /// 들어갔다(손님 눈 목록 50 '티3', 12-27).
  List<SubtitleLine>? askWhere(String source) {
    if (partLabel != null) return null;
    final read = readSubtitle(source);
    final cut =
        cutSubtitle(read, fromMs: -fileToClipMs, lengthMs: clipLengthMs);
    return cut.outside.length > cut.inside.length ? read : null;
  }

  /// 적어 둔 구간과 빼 둔 줄을 통째로 밀어, 자막 파일의 시각에 [toClipMs]를 더한
  /// 것이 이 영상의 시각이 되게 한다. 되돌릴 수 있다.
  String? shiftLines(int toClipMs) {
    final byMs = toClipMs - fileToClipMs;
    if (byMs == 0) return null;
    final fit = _fit(writtenFromMs: linesFromMs + byMs, held: [
      for (final line in _held) line.moved(byMs),
    ]);
    if (fit.lines.isEmpty) return null;
    final before = _fileShiftMs;
    replaceAllSegments(fit.lines,
        held: fit.held, fileShiftMs: before == null ? null : before + byMs);
    segmentToShow.value = 0;
    return _saidOf(fit, '영상');
  }

  int get clipLengthMs => math.min(_maxDurationMs, ClipValidator.maxDurationMs);

  List<SegmentInput> get _lines =>
      [for (var i = 0; i < segmentForms.length; i++) _lineAt(i)];

  /// 같은 영상에서 쓸 부분만 바뀌었다. 적어 둔 구간을 새 부분의 시각으로 옮기고,
  /// 밖으로 나간 것은 빼 두고, 빼 둔 것 가운데 들어오는 것은 넣는다. 들고 난 것이
  /// 있으면 알릴 말을 준다.
  ///
  /// 전에는 시각이 앞 부분 그대로여서, 시작을 10초만 당겨도 모든 구간이 10초씩
  /// 어긋났다(손님 눈 목록 50 '니3', 12-27).
  String? moveLinesToPart({required int fromBefore}) {
    final fit = _fit(writtenFromMs: fromBefore, held: _held);
    if (fit.came == 0 &&
        (fit.lines.isEmpty && fit.gone == 0 ||
            fromBefore == linesFromMs && fit.same)) {
      return null;
    }
    _held = fit.held;
    _swapLines(0, segmentForms.length, fit.lines);
    if (segmentForms.isEmpty) initSegmentForms();
    _steps.clear();
    segmentToShow.value = 0;
    notifyListeners();
    return _saidOf(fit, '이 부분');
  }

  /// 적어 둔 구간과 [held]에서 화면의 영상에 드는 것과 밖의 것을 가른다. 적어 둔
  /// 구간의 0초는 고른 영상의 [writtenFromMs]다. [same]은 적어 둔 것이 하나도 안
  /// 나가고 안 잘렸는지.
  _Fit _fit({required int writtenFromMs, required List<SubtitleLine> held}) {
    final written = _lines;
    final dated = [
      for (final s in written)
        if (SubtitleLine.fromSegment(s, byMs: writtenFromMs) case final line?)
          line,
    ];
    bool free(SubtitleLine line) => !dated.any(line.overlaps);
    ({List<SubtitleLine> inside, List<SubtitleLine> outside}) cut(
            Iterable<SubtitleLine> lines) =>
        cutSubtitle(lines.toList(),
            fromMs: linesFromMs, lengthMs: clipLengthMs);
    final kept = cut(dated);
    final back = cut(held.where(free));
    final gone = kept.outside.where((line) => line.hasText).toList();
    final lines = [...kept.inside, ...back.inside]
      ..sort((a, b) => a.startMs.compareTo(b.startMs));
    return (
      lines: [
        for (final line in lines) line.toSegment(),
        // 시각을 아직 다 안 넣은 글은 뒤에 그대로 둔다.
        for (final s in written)
          if (SubtitleLine.fromSegment(s) == null && !s.hasNoText)
            s.copyWith(start: '', end: ''),
      ],
      held: [
        ...back.outside,
        ...gone,
        for (final line in held)
          if (!free(line)) line,
      ],
      came: back.inside.length,
      gone: gone.length,
      same: kept.outside.isEmpty &&
          dated.every((l) => l.endMs <= linesFromMs + clipLengthMs),
    );
  }

  /// 들고 난 줄을 알리는 말. 없으면 null.
  static String? _saidOf(_Fit fit, String where) {
    final said = [
      if (fit.came > 0) '자막 ${fit.came}개를 넣었어요.',
      if (fit.gone > 0) '$where 밖의 자막 ${fit.gone}개는 뺐어요.',
    ];
    return said.isEmpty ? null : said.join(' ');
  }

  /// 적어 둔 구간을 빼 둔다. 같은 영상으로 하나 더 만들려고 칸을 비우기 전에 부른다.
  void holdLines() {
    final written = [
      for (final s in _lines)
        if (SubtitleLine.fromSegment(s, byMs: linesFromMs) case final line?
            when line.hasText)
          line,
    ];
    _held = [
      for (final line in _held)
        if (!written.any(line.overlaps)) line,
      ...written,
    ];
  }

  /// 다른 영상이 걸렸다. 앞 영상의 줄은 맞지 않는다.
  void dropHeldLines() {
    _held = const [];
    _fileShiftMs = null;
  }

  /// 자동 자막 결과로 구간을 모두 바꾼다. 적어 둔 것은 되돌릴 수 있다.
  /// [held]를 주면 부분 밖에 둔 줄도 함께 바꾸고, 함께 되돌린다.
  void replaceAllSegments(List<SegmentInput> lines,
      {List<SubtitleLine>? held, int? fileShiftMs}) {
    final hadText = _lines.any((line) => !line.hasNoText);
    _replaceSegments(0, segmentForms.length, lines,
        all: true, held: held, fileShiftMs: fileShiftMs);
    if (!hadText) _steps.clear();
  }

  void _replaceSegments(int at, int count, List<SegmentInput> lines,
      {bool all = false, List<SubtitleLine>? held, int? fileShiftMs}) {
    // 앞의 일이 못 되돌리게 됐으면 그보다 앞의 일도 자리가 맞지 않는다.
    if (_steps.isNotEmpty && !canUndoSegments) _steps.clear();
    final before = [for (var i = 0; i < count; i++) _lineAt(at + i)];
    final wasOutside = (held: _held, fileShiftMs: _fileShiftMs);
    _held = held ?? _held;
    _fileShiftMs = fileShiftMs ?? _fileShiftMs;
    _steps.add(_SegmentStep(at, before, lines,
        all: all,
        outsideBefore: wasOutside,
        outsideAfter: (held: _held, fileShiftMs: _fileShiftMs)));
    _swapLines(at, count, lines);
    notifyListeners();
  }

  void _swapLines(int at, int count, List<SegmentInput> lines) {
    for (var i = 0; i < count; i++) {
      segmentForms.removeAt(at).dispose();
    }
    for (final (i, line) in lines.indexed) {
      final form = SegmentFormData.empty();
      form.startCtl.text = line.start;
      form.endCtl.text = line.end;
      form.originalCtl.text = line.original;
      form.pronCtl.text = line.pron;
      form.koCtl.text = line.ko;
      segmentForms.insert(at + i, form);
      _markPlaced(at + i);
    }
  }

  SegmentInput _lineAt(int index) {
    final f = segmentForms[index];
    return SegmentInput(
      start: f.startCtl.text,
      end: f.endCtl.text,
      original: f.originalCtl.text,
      pron: f.pronCtl.text,
      ko: f.koCtl.text,
    );
  }

  /// 세그먼트 폼의 개수를 [count]개로 맞춥니다 (추가/삭제).
  /// 자동 생성(STT 등) 시 사용됩니다.
  void ensureSegmentFormsLength(int count) {
    _steps.clear();
    if (segmentForms.length < count) {
      while (segmentForms.length < count) {
        final nf = SegmentFormData.empty();
        if (segmentForms.isNotEmpty) {
          nf.startCtl.text = segmentForms.last.endCtl.text;
        }
        segmentForms.add(nf);
      }
    } else if (segmentForms.length > count) {
      while (segmentForms.length > count) {
        final removed = segmentForms.removeLast();
        removed.dispose();
      }
    }
    notifyListeners();
  }

  /// 특정 인덱스의 세그먼트 값을 설정합니다. (STT 결과 반영 등)
  void setSegmentAt(
    int index, {
    required String start,
    required String end,
    required String original,
    required String pron,
    required String ko,
  }) {
    final f = segmentForms[index];
    f.startCtl.text = start;
    f.endCtl.text = end;
    f.originalCtl.text = original;
    f.pronCtl.text = pron;
    f.koCtl.text = ko;
    _markPlaced(index);
    notifyListeners();
  }

  /// 특정 인덱스의 시작/종료 구간을 밀리초 기준으로 갱신합니다.
  void updateSegmentRange(
    int index, {
    required int startMs,
    required int endMs,
  }) {
    if (index < 0 || index >= segmentForms.length) return;

    final tc = TimecodeService();
    final startText = tc.msToMMSSmmm(startMs);
    final endText = tc.msToMMSSmmm(endMs);
    final f = segmentForms[index];
    f.startCtl.value = TextEditingValue(
      text: startText,
      selection: TextSelection.collapsed(offset: startText.length),
    );
    f.endCtl.value = TextEditingValue(
      text: endText,
      selection: TextSelection.collapsed(offset: endText.length),
    );
    notifyListeners();
  }

  /// 시작 경계를 드래그할 때, 현재 구간만 이동하며 이전 구간을 침범하지 않도록 제한한다.
  void adjustSegmentStartConstrained(
    int index,
    int deltaMs,
  ) {
    if (index < 0 || index >= segmentForms.length || deltaMs == 0) return;

    final form = segmentForms[index];
    final startMs = _parseMs(form.startCtl.text);
    final endMs = _parseMs(form.endCtl.text);
    if (startMs == null || endMs == null) return;

    var newStartMs = startMs + deltaMs;
    const gapMs = minSegmentGapMs;
    var lowerBound = 0;

    if (index > 0) {
      final prevEndMs = _parseMs(segmentForms[index - 1].endCtl.text);
      if (prevEndMs != null) {
        lowerBound = prevEndMs + gapMs;
      }
    }

    if (newStartMs < lowerBound) {
      newStartMs = lowerBound;
    }
    if (newStartMs > endMs - gapMs) {
      newStartMs = endMs - gapMs;
    }

    _writeSegmentRange(index, newStartMs, endMs);
    notifyListeners();
  }

  /// 끝 경계를 드래그할 때, 현재 구간만 이동하며 이후 구간을 침범하지 않도록 제한한다.
  void adjustSegmentEndConstrained(
    int index,
    int deltaMs,
  ) {
    if (index < 0 || index >= segmentForms.length || deltaMs == 0) return;

    final form = segmentForms[index];
    final startMs = _parseMs(form.startCtl.text);
    final endMs = _parseMs(form.endCtl.text);
    if (startMs == null || endMs == null) return;

    var newEndMs = endMs + deltaMs;
    const gapMs = minSegmentGapMs;
    var upperBound = _maxDurationMs;

    if (index < segmentForms.length - 1) {
      final nextStartMs = _parseMs(segmentForms[index + 1].startCtl.text);
      if (nextStartMs != null) {
        upperBound = nextStartMs - gapMs;
      }
    }

    if (newEndMs > upperBound) {
      newEndMs = upperBound;
    }
    if (newEndMs < startMs + gapMs) {
      newEndMs = startMs + gapMs;
    }

    _writeSegmentRange(index, startMs, newEndMs);
    notifyListeners();
  }

  /// [validateSegmentAt]이 시각을 고친 이유. 입력값([startMs], [endMs])과 앞뒤
  /// 구간·영상 길이로 정한 범위([lowerBound]~[upperBound])로 판단한다.
  @visibleForTesting
  static String adjustReasonFor(
      int startMs, int endMs, int lowerBound, int upperBound,
      {required bool upperIsVideoEnd}) {
    if (endMs <= startMs) return 'B는 A보다 뒤여야 해서 B를 A 바로 뒤로 옮겼어요.';
    if (endMs > upperBound && upperIsVideoEnd) {
      return '영상 길이에 맞춰 B를 옮겼어요.';
    }
    return '앞뒤 구간과 겹치지 않게 시각을 옮겼어요.';
  }

  String _adjustReason(
          int startMs, int endMs, int lowerBound, int upperBound) =>
      adjustReasonFor(startMs, endMs, lowerBound, upperBound,
          upperIsVideoEnd: upperBound == _maxDurationMs);

  /// 편집 중인 특정 세그먼트를 검증하고, 겹치면 자동 보정합니다.
  bool validateSegmentAt(int index) {
    if (index < 0 || index >= segmentForms.length) return true;

    final form = segmentForms[index];
    final startMs = _parseMs(form.startCtl.text);
    final endMs = _parseMs(form.endCtl.text);
    if (startMs == null || endMs == null) {
      return true;
    }
    // 새 구간에 시작만 넣었다. 끝을 넣을 때 맞춘다. 전에는 첫 구간의 끝이 시작
    // 바로 뒤로 끌려와 0.05초짜리가 됐다.
    if (!form.placed && endMs == 0) return true;
    if (startMs < 0 || endMs < 0) {
      showToast('구간 시간 형식을 다시 확인해 주세요.');
      return false;
    }

    const gapMs = minSegmentGapMs;
    var adjustedStart = startMs;
    var adjustedEnd = endMs;
    var lowerBound = 0;
    var upperBound = _maxDurationMs;

    if (index > 0) {
      final prevEndMs = _parseMs(segmentForms[index - 1].endCtl.text);
      if (prevEndMs != null) {
        lowerBound = prevEndMs + gapMs;
      }
    }

    if (index < segmentForms.length - 1) {
      final nextStartMs = _parseMs(segmentForms[index + 1].startCtl.text);
      if (nextStartMs != null) {
        upperBound = nextStartMs - gapMs;
      }
    }

    if (upperBound - lowerBound < gapMs) {
      // 앞뒤 줄 사이에 끼인 짧은 줄. 틈을 빼고 맞추고, 그래도 자리가 없으면
      // 그대로 둔다(저장할 때 겹친다고 알린다). 전에는 여기서 터졌다.
      if (index > 0) lowerBound -= gapMs;
      if (index < segmentForms.length - 1) upperBound += gapMs;
      if (upperBound - lowerBound < gapMs) return true;
    }

    if (adjustedStart < lowerBound) {
      adjustedStart = lowerBound;
    }
    if (adjustedStart > upperBound - gapMs) {
      adjustedStart = upperBound - gapMs;
    }
    if (adjustedStart < lowerBound) {
      adjustedStart = lowerBound;
    }

    adjustedEnd = adjustedEnd.clamp(adjustedStart + gapMs, upperBound);
    if (adjustedEnd <= adjustedStart) {
      adjustedEnd = math.min(upperBound, adjustedStart + gapMs);
    }
    if (adjustedEnd <= adjustedStart) {
      adjustedStart = math.max(lowerBound, upperBound - gapMs);
      adjustedEnd = math.min(upperBound, adjustedStart + gapMs);
    }

    final tc = TimecodeService();
    final startText = tc.msToMMSSmmm(adjustedStart);
    final endText = tc.msToMMSSmmm(adjustedEnd);
    final changed =
        startText != form.startCtl.text || endText != form.endCtl.text;
    form.startCtl.value = TextEditingValue(
      text: startText,
      selection: TextSelection.collapsed(offset: startText.length),
    );
    form.endCtl.value = TextEditingValue(
      text: endText,
      selection: TextSelection.collapsed(offset: endText.length),
    );
    _markPlaced(index);
    // 자동 자막은 줄끼리 딱 붙어 와서, 한 시각만 고쳐도 반대쪽이 틈만큼
    // 움직이며 '옮겼어요'가 떴다. 들리지 않는 만큼은 말하지 않는다.
    final moved =
        math.max((adjustedStart - startMs).abs(), (adjustedEnd - endMs).abs());
    if (changed && (moved > gapMs || endMs <= startMs)) {
      // 예전엔 이유와 상관없이 '겹침 방지' 문구였다. B가 A보다 앞이어서 고친
      // 것인데도 겹쳤다고 해서 헷갈렸다(5차). 고친 이유를 그대로 말한다.
      showToast(_adjustReason(startMs, endMs, lowerBound, upperBound));
    }
    notifyListeners();
    return true;
  }

  /// 모든 세그먼트 폼 리소스를 해제합니다.
  void disposeSegmentForms() {
    for (final f in segmentForms) {
      f.dispose();
    }
    segmentForms.clear();
    _steps.clear();
  }

  void _markPlaced(int index) {
    final form = segmentForms[index];
    final startMs = _parseMs(form.startCtl.text);
    final endMs = _parseMs(form.endCtl.text);
    form.placed = startMs != null && endMs != null && endMs > startMs;
  }

  void _writeSegmentRange(int index, int startMs, int endMs) {
    if (index < 0 || index >= segmentForms.length) return;
    final tc = TimecodeService();
    final startText = tc.msToMMSSmmm(math.max(0, startMs));
    final endText = tc.msToMMSSmmm(math.max(0, endMs));
    final form = segmentForms[index];
    form.startCtl.value = TextEditingValue(
      text: startText,
      selection: TextSelection.collapsed(offset: startText.length),
    );
    form.endCtl.value = TextEditingValue(
      text: endText,
      selection: TextSelection.collapsed(offset: endText.length),
    );
    _markPlaced(index);
  }

  // 바꾸는 일은 TimecodeService.tryParseToMs 한 곳에 있다(반복 116).
  int? _parseMs(String value) => TimecodeService.tryParseToMs(value);
}

/// 화면의 영상에 맞춰 가른 줄. [came]은 빼 둔 것에서 들어온 수, [gone]은 나간 수.
typedef _Fit = ({
  List<SegmentInput> lines,
  List<SubtitleLine> held,
  int came,
  int gone,
  bool same,
});

/// 영상 밖에 둔 줄과, 자막 파일의 시각을 얼마나 밀었는지.
typedef _Outside = ({List<SubtitleLine> held, int? fileShiftMs});

/// 되돌릴 일 하나. [at]부터의 [after]를 [before]로 되돌린다.
class _SegmentStep {
  const _SegmentStep(this.at, this.before, this.after,
      {this.all = false,
      required this.outsideBefore,
      required this.outsideAfter});

  final int at;
  final List<SegmentInput> before;
  final List<SegmentInput> after;

  /// 구간을 모두 바꾼 일(자동 자막).
  final bool all;

  final _Outside outsideBefore;
  final _Outside outsideAfter;
}
