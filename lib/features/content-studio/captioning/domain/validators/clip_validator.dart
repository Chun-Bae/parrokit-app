// ============================================================================
// lib/features/content-studio/captioning/domain/validators/clip_validator.dart
// ============================================================================
//
// [역할]
// 클립 폼 유효성 검증 로직. UI 독립적인 순수 비즈니스 로직.
//
// [레이어]
// Domain Layer
// ============================================================================

import '../models/clip_form_data.dart';

class ValidationResult {
  final bool isValid;
  final String? errorMessage;

  /// 고쳐야 할 구간의 자리(0부터). 구간 탓이 아니면 null.
  final int? segment;

  const ValidationResult.valid()
      : isValid = true,
        errorMessage = null,
        segment = null;

  const ValidationResult.invalid(this.errorMessage, {this.segment})
      : isValid = false;
}

class ClipValidator {
  static const int maxDurationMs = 5 * 60 * 1000;

  /// 길이가 넘칠 때. 분 수를 손으로 적지 않고 [maxDurationMs]에서 만든다.
  /// 전에는 서비스 쪽이 '자동 자막은 5분 이하 파일만 처리할 수 있습니다.'를
  /// 따로 적어, 한도를 바꾸면 한쪽만 바뀔 판이었다(5차 434).
  static String tooLongMessage([int ms = maxDurationMs]) =>
      '${ms ~/ 60000}분 이하 영상만 넣을 수 있어요.';
  static final RegExp timecodePattern = RegExp(r'^\d{2}:\d{2}\.\d{3}$');

  /// 지금 저장할 수 없는 까닭. 저장 버튼을 끄고 버튼 아래에 적을 때 쓴다.
  ///
  /// 막는 까닭은 [validateForm]이 쓰는 말과 똑같이 둔다. 버튼 아래 안내와
  /// 눌렀을 때 토스트가 다른 말이면 더 헷갈린다(5차).
  ///
  /// [segments]와 [durationMs]를 주면 구간까지 본다. 전에는 영상·폴더·제목만
  /// 봐서, 구간이 비어 있어도 버튼이 파랗게 켜져 있었다. 눌러도 화면은
  /// 그대로고 잠깐 뜨는 토스트만 알려 줬다(5차).
  static String? blockedReason({
    required String filePath,
    required String folder,
    required String title,
    List<SegmentInput>? segments,
    int? durationMs,
  }) {
    if (filePath.trim().isEmpty) return noFileMessage;
    // 고를 때 막지만 다른 길로 들어온 것도 먼저 알린다. 전에는 저장을 눌러야
    // 토스트로 떴다.
    if (durationMs != null && durationMs > maxDurationMs) {
      return tooLongMessage();
    }
    if (folder.trim().isEmpty) return noFolderMessage;
    if (title.trim().isEmpty) return noTitleMessage;
    if (segments == null || durationMs == null || durationMs <= 0) return null;
    final result = ClipValidator().validateSegments(segments, durationMs);
    return result.isValid ? null : result.errorMessage;
  }

  static const noFileMessage = '영상을 먼저 골라 주세요.';

  /// 자막을 만드는 중이라 아직 저장할 수 없을 때(5차 318).
  /// 전에는 이때 저장 단추가 말없이 꺼져 있어, 왜 안 눌리는지 알 수 없었다.
  static const sttRunningMessage = '자막을 만드는 중이에요. 끝나면 저장할 수 있어요.';
  static const noFolderMessage = '폴더를 골라 주세요.';
  static const noTitleMessage = '클립 제목을 적어 주세요.';

  ValidationResult validateForm(ClipFormData form) {
    if (form.filePath == null || form.filePath!.isEmpty) {
      return const ValidationResult.invalid(noFileMessage);
    }

    if (form.collectionName == null || form.collectionName!.trim().isEmpty) {
      return const ValidationResult.invalid(noFolderMessage);
    }

    if (form.clipTitle.trim().isEmpty) {
      return const ValidationResult.invalid(noTitleMessage);
    }

    if (form.durationMs == null || form.durationMs! <= 0) {
      return const ValidationResult.invalid('영상 길이를 읽지 못했어요. 영상을 다시 골라 주세요.');
    }
    if (form.durationMs! > maxDurationMs) {
      return ValidationResult.invalid(tooLongMessage());
    }

    final segmentResult = validateSegments(form.segments, form.durationMs!);
    if (!segmentResult.isValid) {
      return segmentResult;
    }

    return const ValidationResult.valid();
  }

  /// 저장할 구간들. 글도 끝 시각도 없는 빈 구간은 뺀다.
  ///
  /// 손으로 적다 '+ 추가'를 한 번 더 누르면 빈 구간이 남는데, 그것 때문에 저장이
  /// 막혔다(손님 눈 목록 34 '디2', 12-26). 다 비었으면 그대로 둬서 무엇을 적을지
  /// 알린다.
  List<SegmentInput> written(List<SegmentInput> segments) {
    final used = [
      for (final s in segments)
        if (!_isUntouched(s)) s
    ];
    return used.isEmpty ? segments : used;
  }

  /// 구간에 적은 것이 하나도 없는지.
  bool nothingWritten(List<SegmentInput> segments) =>
      segments.every(_isUntouched);

  bool _isUntouched(SegmentInput s) =>
      s.hasNoText && _parseTimecode(s.end) <= _parseTimecode(s.start);

  // 화면은 '구간', 'A·B', '원문·해석·발음'이라고 부르는데 오류 문구만 '세그먼트',
  // '필드', '시작·종료'라서 무엇을 고칠지 알기 어려웠다(5차). 화면 말로 맞춘다.
  ValidationResult validateSegments(
      List<SegmentInput> segments, int durationMs) {
    if (segments.isEmpty) {
      return const ValidationResult.invalid('구간을 하나 이상 만들어 주세요.');
    }

    final used = written(segments);
    for (int i = 0; i < segments.length; i++) {
      final seg = segments[i];
      final idx = i + 1;
      if (!used.contains(seg)) continue;

      if (seg.original.isEmpty || seg.ko.isEmpty) {
        return ValidationResult.invalid('구간 $idx: 원문과 해석을 적어 주세요.', segment: i);
      }
      // 시각 칸은 비어 있어도 화면에 00:00.000으로 보인다. 글을 다 적었는데
      // '원문과 해석을 적어 주세요'라고 했다(손님 눈 목록 34 '디2', 12-26).
      if (seg.end.isEmpty || seg.end == '00:00.000') {
        return ValidationResult.invalid('구간 $idx: 끝나는 시각(B)을 넣어 주세요.',
            segment: i);
      }

      if (!timecodePattern.hasMatch(seg.start)) {
        return ValidationResult.invalid('구간 $idx: A 시각을 다시 확인해 주세요.',
            segment: i);
      }
      if (!timecodePattern.hasMatch(seg.end)) {
        return ValidationResult.invalid('구간 $idx: B 시각을 다시 확인해 주세요.',
            segment: i);
      }

      final startMs = _parseTimecode(seg.start);
      final endMs = _parseTimecode(seg.end);

      if (endMs <= startMs) {
        return ValidationResult.invalid('구간 $idx: B가 A보다 뒤여야 해요.', segment: i);
      }
      if (startMs < 0 || endMs > durationMs) {
        return ValidationResult.invalid('구간 $idx: 영상 길이를 넘어요.', segment: i);
      }
    }

    // 시작 시각 차례로 줄 세워 이웃끼리 겹치는지 본다. 알려 주는 번호는
    // 화면에 보이는 구간 번호다(2026-12-07, 사용자 승인). 전에는 줄 세운 뒤의
    // 자리를 알려 줘서, 화면 차례와 시각 차례가 다르면 엉뚱한 구간을 짚었다.
    final order = [
      for (int i = 0; i < segments.length; i++)
        if (used.contains(segments[i])) i
    ]..sort((a, b) => _parseTimecode(segments[a].start)
        .compareTo(_parseTimecode(segments[b].start)));

    for (int i = 1; i < order.length; i++) {
      final prev = order[i - 1], curr = order[i];
      final prevEnd = _parseTimecode(segments[prev].end);
      final currStart = _parseTimecode(segments[curr].start);
      if (currStart < prevEnd) {
        final first = prev < curr ? prev : curr;
        final second = prev < curr ? curr : prev;
        return ValidationResult.invalid(
            '겹치는 구간이 있어요: ${first + 1}번, ${second + 1}번',
            segment: second);
      }
    }

    return const ValidationResult.valid();
  }

  int _parseTimecode(String tc) {
    final parts = tc.split(':');
    if (parts.length != 2) return 0;
    final min = int.tryParse(parts[0]) ?? 0;
    final secParts = parts[1].split('.');
    if (secParts.length != 2) return min * 60 * 1000;
    final sec = int.tryParse(secParts[0]) ?? 0;
    final ms = int.tryParse(secParts[1]) ?? 0;
    return (min * 60 + sec) * 1000 + ms;
  }
}
