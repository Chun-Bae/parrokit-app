// ============================================================================
// lib/features/content-studio/captioning/presentation/models/edit_state.dart
// ============================================================================
//
// [역할]
// 캡션링 화면 상태 및 폼 모델.
//
// [레이어]
// Presentation Layer > Models
// ============================================================================

import 'package:flutter/material.dart';

/// 저장 상태.
enum EditSaveState {
  idle,
  saving,
  success,
  error,
}

/// STT 처리 진행 상태.
enum SttProcessState {
  idle,
  extracting,
  transcribing,
  translating,
  done,
  error,
}

/// 세그먼트 폼 데이터 (TextEditingController 포함).
class SegmentFormData {
  /// 앞뒤와 맞춰 본 시각이 한 번이라도 들어갔는지. 아니면 새로 더한 구간이다.
  bool placed = false;

  final TextEditingController startCtl;
  final TextEditingController endCtl;
  final TextEditingController originalCtl;
  final TextEditingController pronCtl;
  final TextEditingController koCtl;

  SegmentFormData({
    required this.startCtl,
    required this.endCtl,
    required this.originalCtl,
    required this.pronCtl,
    required this.koCtl,
  });

  factory SegmentFormData.empty() => SegmentFormData(
        startCtl: TextEditingController(),
        endCtl: TextEditingController(),
        originalCtl: TextEditingController(),
        pronCtl: TextEditingController(),
        koCtl: TextEditingController(),
      );

  void dispose() {
    startCtl.dispose();
    endCtl.dispose();
    originalCtl.dispose();
    pronCtl.dispose();
    koCtl.dispose();
  }
}
