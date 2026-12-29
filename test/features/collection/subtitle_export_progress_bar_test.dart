// 자막 넣어 내보내기의 진행 막대(반복 741).
//
// 아직 0이면 도는 막대, 진행이 오면 그만큼 찬 막대(`progress == 0`이면
// null). `!=`로 바꿔도 통과했다 - 있던 테스트는 '40%' 글만 봤다. 뒤집으면
// 시작하자마자 막대가 0으로 멈춰 있고, 진행이 와도 계속 돌기만 한다.
//
// 실행: flutter test test/features/collection/subtitle_export_progress_bar_test.dart
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:parrokit/core/shared/theme/app_theme.dart';
import 'package:parrokit/data/local/app_database.dart';
import 'package:parrokit/features/collection/clip/export/data/subtitle_burn_service.dart';
import 'package:parrokit/features/collection/clip/export/domain/subtitle_burn.dart';
import 'package:parrokit/features/collection/clip/export/presentation/subtitle_export_sheet.dart';

/// 굽지 않고 진행만 흘려 보내는 가짜. 끝은 [done]이 정한다.
class _Burn implements SubtitleBurnService {
  final done = Completer<SubtitleBurnResult>();
  void Function(double)? report;

  @override
  Future<SubtitleBurnResult> burn({
    required String videoPath,
    required List<Segment> segments,
    required String clipTitle,
    required Duration videoLength,
    SubtitleBurnOptions options = const SubtitleBurnOptions(),
    void Function(double progress)? onProgress,
  }) {
    report = onProgress;
    return done.future;
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  testWidgets('처음엔 도는 막대, 진행이 오면 그만큼 찬 막대', (tester) async {
    final burn = _Burn();
    await tester.pumpWidget(MaterialApp(
      theme: AppTheme.light,
      home: Scaffold(
        body: SubtitleExportSheet(
          videoPath: '/tmp/in.mp4',
          segments: const [],
          clipTitle: '카페에서',
          videoLength: const Duration(minutes: 1),
          service: burn,
        ),
      ),
    ));
    double? bar() => tester
        .widget<LinearProgressIndicator>(
            find.byKey(const ValueKey('subtitle-export-progress')))
        .value;
    expect(bar(), isNull, reason: '아직 0이면 돈다');

    burn.report!(0.4);
    await tester.pump();
    expect(bar(), 0.4);

    burn.done.complete(const SubtitleBurnResult(path: '/tmp/out.mp4'));
    await tester.pump();
  });
}
