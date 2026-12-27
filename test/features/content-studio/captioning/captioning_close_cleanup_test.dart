// 클립 편집 화면을 저장 없이 닫으면 스테이징 영상을 지운다(안드로이드 점검
// 100번, 12-21).
//
// 저장하면 finalize가 옮기며 지우지만, '나가기'로 닫으면 남았다. 5분 영상을
// 두 번 골랐다 버리니 임시 파일이 324MB가 됐다. 저장 중(finalize가 아직
// 읽는 중)에는 지우면 안 된다. 공급자를 띄우려면 플러그인이 많아 글자로 본다.
//
// 실행: flutter test test/features/content-studio/captioning/captioning_close_cleanup_test.dart
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

void main() {
  test('dispose가 저장 중이거나 만들던 것을 남길 때는 스테이징 영상을 안 지운다', () {
    final source = File(
            'lib/features/content-studio/captioning/presentation/providers/captioning_provider.dart')
        .readAsStringSync();
    final at = source.indexOf('void dispose() {');
    expect(at, greaterThan(0));
    final body = source.substring(at, source.indexOf('\n  }', at));
    expect(
        body, contains('discardStagedOnClose(keepPicked: isSaving || kept);'));
  });

  // 앱이 편집 중에 죽으면 닫을 때 지우는 길을 못 탄다. 오래된 것은 편집기를
  // 열 때 치운다(102번 — sweepOld를 부르는 곳이 없었다).
  test('편집기를 열 때 오래된 스테이징 영상을 치운다', () {
    final source = File(
            'lib/features/content-studio/captioning/presentation/providers/captioning_provider.dart')
        .readAsStringSync();
    final at = source.indexOf('void _init() {');
    expect(at, greaterThan(0));
    final body = source.substring(at, source.indexOf('\n  }', at));
    expect(body, contains('_swept = staging.sweepOld();'));
  });
}
