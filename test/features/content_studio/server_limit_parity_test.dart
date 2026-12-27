// 앱이 손으로 적어 둔 한도가 서버가 받아 주는 한도와 같은지(정리 잡 반복 109).
//
// 아래 둘은 서버에도 같은 숫자가 있고, **앱 쪽에는 그걸 묶는 테스트가
// 없었다.** 서버만 바꾸면 앱은 옛 숫자로 막거나 통과시킨다.
//
// - 자막 길이: `ClipValidator.maxDurationMs` ↔ `MAX_CAPTION_DURATION_MS`
// - 태그 수·길이: `PostValidator.maxTags`·`maxTagLength` ↔
//   `MAX_TAGS`·`MAX_TAG_LENGTH`
//
// 어긋나면 **다 적어 놓고 올리기를 누른 뒤에** 거절된다(앱이 더 느슨할 때).
// 앱이 더 엄하면 서버가 받아 주는 것을 앱이 막는다. 5차 434가 자막 길이
// 쪽에서 같은 꼴로 났다 — 그때는 **앱 안에서** 두 곳이 어긋났다.
//
// 실행: flutter test test/features/content_studio/server_limit_parity_test.dart
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:parrokit/core/content/add_sentence_controller.dart';
import 'package:parrokit/core/content/my_word_store.dart';
import 'package:parrokit/features/community/shell/domain/validators/post_validator.dart';
import 'package:parrokit/features/content-studio/captioning/data/services/remote_caption_draft_service.dart';
import 'package:parrokit/features/content-studio/captioning/domain/validators/clip_validator.dart';

/// `const NAME = 5 * 60 * 1000;` 꼴에서 숫자를 읽는다(`export`도 받는다).
int serverConst(String path, String name) {
  final ts = File(path).readAsStringSync();
  final m =
      RegExp('(?:export )?const $name = ([^;]+);').firstMatch(ts);
  expect(m, isNotNull, reason: '$path의 $name을 찾지 못했다');
  return m!
      .group(1)!
      .trim()
      .split('*')
      .map((part) => int.parse(part.trim()))
      .reduce((a, b) => a * b);
}

void main() {
  group('자막 길이', () {
    test('앱이 막는 길이가 서버가 받는 길이와 같다', () {
      expect(ClipValidator.maxDurationMs,
          serverConst('functions/src/captioningAi.ts', 'MAX_CAPTION_DURATION_MS'));
    });

    // 5차 434: 서비스 쪽이 '5분 이하'를 따로 적고 있었다. 지금은 한 곳에서
    // 꺼낸다. 되돌아가면 서버와 맞춰 봐야 할 자리가 둘로 늘어난다.
    test('앱 안에서도 한 곳에서 꺼낸다', () {
      expect(RemoteCaptionDraftService.maxCaptionDurationMs,
          ClipValidator.maxDurationMs);
      final source = File(
              'lib/features/content-studio/captioning/data/services/remote_caption_draft_service.dart')
          .readAsStringSync();
      expect(source, contains('ClipValidator.maxDurationMs'));
    });

    // 사람에게 적는 분 수도 그 값에서 만든다. 손으로 적으면 한도를 바꿀 때
    // 말만 옛 숫자로 남는다.
    test('안내 글의 분 수도 그 값에서 만든다', () {
      expect(ClipValidator.tooLongMessage(),
          contains('${ClipValidator.maxDurationMs ~/ 60000}분'));
      expect(ClipValidator.tooLongMessage(3 * 60 * 1000), contains('3분'));
    });
  });

  test('자막 파일 크기 한도가 서버와 같다', () {
    expect(RemoteCaptionDraftService.maxUploadBytes,
        serverConst('functions/src/captioningAi.ts', 'MAX_CAPTION_FILE_BYTES'));
  });

  // 문장은 200자까지 적게 해 놓고 서버는 80자에서 말없이 잘랐다(손님 눈 목록 31
  // '그2'). 뒤쪽 뜻이 빠진 채 채워져도 아무도 몰랐다.
  test('자동 채우기는 적을 수 있는 문장을 통째로 받는다', () {
    const server = 'functions/src/sentenceAssist.ts';
    expect(serverConst(server, 'MAX_TEXT_LENGTH'), sentenceMaxLength);
    expect(serverConst(server, 'MAX_MEANING_LENGTH'), meaningMaxLength);
    expect(File(server).readAsStringSync(), isNot(contains('slice(0, 80)')));
  });

  group('태그', () {
    test('태그 수와 길이가 서버와 같다', () {
      expect(PostValidator.maxTags,
          serverConst('functions/src/questionInput.ts', 'MAX_TAGS'));
      expect(PostValidator.maxTagLength,
          serverConst('functions/src/questionInput.ts', 'MAX_TAG_LENGTH'));
    });

    // 화면이 숫자를 손으로 적으면 한도를 바꿀 때 안내만 옛 숫자로 남는다.
    test('글쓰기 화면이 그 값에서 꺼낸다', () {
      final source = File(
              'lib/features/community/board/presentation/board_write_screen.dart')
          .readAsStringSync();
      expect(source, contains('PostValidator.maxTags'));
      expect(source, contains('PostValidator.maxTagLength'));
      // 20·10을 손으로 적어 두면 안 된다.
      expect(source, isNot(contains('태그는 10글자까지')));
      expect(source, isNot(contains('/20')));
    });
  });
}
