// 게임 밖의 듣기 단추도 소리를 못 낼 때 시트 안에 알린다(사용자 결정
// 2026-12-14). 전에는 토스트로 띄워, 복습 창·문장 상세·단어 상세(모두 바닥
// 시트) 뒤에 깔려 보이지 않았다 - 눌러도 아무 일이 없는 것처럼 보였다.
//
// 실행: flutter test test/features/collection/review_sound_notice_test.dart
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:parrokit/core/content/my_word_store.dart';
import 'package:parrokit/core/shared/theme/app_theme.dart';
import 'package:parrokit/core/shared/utils/show_toast.dart';
import 'package:parrokit/core/shared/utils/system_settings.dart';
import 'package:parrokit/core/shared/utils/undo_toast.dart';
import 'package:parrokit/core/shared/widgets/speak_controls.dart';
import 'package:parrokit/features/collection/shell/presentation/widgets/notice_state.dart';
import 'package:parrokit/features/collection/shell/presentation/widgets/word_collection_preview.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  const channel = MethodChannel('flutter_tts');

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    // 그 언어의 음성이 기기에 없다.
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, (call) async {
      if (call.method == 'isLanguageAvailable') return false;
      return 1;
    });
  });

  tearDown(() => TestDefaultBinaryMessengerBinding
      .instance.defaultBinaryMessenger
      .setMockMethodCallHandler(channel, null));

  testWidgets('단어 복습 창: 듣기를 누르면 창 안에 알리고, 누르면 지운다', (tester) async {
    await tester.pumpWidget(MaterialApp(
      theme: AppTheme.light,
      home: Scaffold(
        body: WordReviewSheet(accountId: 'guest', words: [
          MyWord(id: 'a', language: '일본어', word: '食べる', meaning: '먹다'),
        ]),
      ),
    ));
    await tester.pumpAndSettle();
    final notice = find.byKey(const ValueKey('word-review-notice'));
    expect(notice, findsNothing);

    await tester.tap(find.byKey(const ValueKey('speak-review-word')));
    await tester.pumpAndSettle();
    expect(tester.widget<Text>(notice).data, ttsNoVoiceHint);

    await tester.tap(notice);
    await tester.pump();
    expect(notice, findsNothing);
  });

  // 삼성 폰의 기본 음성은 일본어·중국어를 따로 받아야 한다. 전에는 '기기 설정에서
  // 받을 수 있어요'라는 글뿐이었다(손님 눈 목록 43 '터3', 12-27).
  testWidgets('음성이 없다는 알림 옆의 단추로 음성 받는 화면을 연다', (tester) async {
    final opened = <String>[];
    var canOpen = true;
    tester.binding.defaultBinaryMessenger
        .setMockMethodCallHandler(systemSettingsChannel, (call) async {
      opened.add(call.method);
      return canOpen;
    });
    addTearDown(() => tester.binding.defaultBinaryMessenger
        .setMockMethodCallHandler(systemSettingsChannel, null));
    await tester.pumpWidget(MaterialApp(
      theme: AppTheme.light,
      scaffoldMessengerKey: scaffoldMessengerKey,
      home: Scaffold(
        body: WordReviewSheet(accountId: 'guest', words: [
          MyWord(id: 'a', language: '일본어', word: '食べる', meaning: '먹다'),
        ]),
      ),
    ));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('speak-review-word')));
    await tester.pumpAndSettle();
    final download = find.byKey(const ValueKey('download-voice'));
    if (defaultTargetPlatform == TargetPlatform.iOS) {
      expect(download, findsNothing, reason: '아이폰에는 바로 가는 길이 없다');
      expect(ttsNoVoiceHint, contains('기기 설정에서'));
      await tester.pump(NoticeState.noticeDuration);
      return;
    }
    // 누를 단추가 있으니 다른 알림보다 오래 남는다.
    await tester.pump(NoticeState.noticeDuration);
    await tester.tap(download);
    await tester.pump();
    expect(opened, ['openVoiceDownload']);
    expect(find.text(voiceDownloadFailedHint), findsNothing);

    canOpen = false;
    await tester.tap(download);
    await tester.pump();
    expect(find.text(voiceDownloadFailedHint), findsOneWidget);
    await tester.pump(undoToastDuration);
    expect(download, findsNothing);
  },
      variant: const TargetPlatformVariant(
          {TargetPlatform.android, TargetPlatform.iOS}));

  // 문장 상세·단어 상세는 이미 시트 안의 알림(NoticeState)을 갖고 있어 넘기기만
  // 하면 된다. 문장 복습 창은 단어 복습 창과 같은 알림 줄을 쓴다.
  test('문장 상세·단어 상세·문장 복습 창도 듣기 알림을 시트 안으로 넘긴다', () {
    String code(String name) =>
        File('lib/features/collection/shell/presentation/widgets/$name')
            .readAsStringSync()
            .replaceAll(RegExp(r'\s+'), ' ');
    for (final (file, key) in const [
      (
        'sentence_collection_preview.dart',
        "speakKey: const ValueKey('speak-sentence')"
      ),
      (
        'word_collection_preview.dart',
        "speakKey: const ValueKey('speak-word')"
      ),
      (
        'sentence_review_sheet.dart',
        "speakKey: const ValueKey('speak-review-sentence')"
      ),
    ]) {
      final text = code(file);
      final at = text.indexOf(key);
      expect(at, isNonNegative, reason: file);
      // 그 듣기 단추의 인자 안(바로 뒤 몇 줄)에 있어야 한다.
      final call = text.substring(at, (at + 400).clamp(0, text.length));
      expect(call, contains('onNotice: showNotice'), reason: file);
    }
    expect(code('sentence_review_sheet.dart'),
        contains("ValueKey('sentence-review-notice')"));
  });
}
