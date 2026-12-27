// 자동 채우기 실패를 말로 바꾸는 갈래가 **한 곳**에 있다(정리 잡 반복 108).
//
// 5차 517이 바로 이 갈래의 결함이었다. 예문 한도와 뜻·발음 한도는 다른 축인데
// 서버가 둘 다 resource-exhausted로 돌려준다. 어느 쪽을 다 썼는지는
// SentenceAssistQuotaExceeded.examples에만 있다. 다섯 곳이 저마다 적고 있었고,
// **그중 둘은 그 칸을 보지 않았다.**
//
// 실행: flutter test test/core/content/assist_error_note_test.dart
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:parrokit/core/content/assist_error_note.dart';
import 'package:parrokit/core/content/assist_usage_text.dart';
import 'package:parrokit/core/content/sentence_assist.dart';

void main() {
  const fallback = '뜻을 채우지 못했어요. 직접 적어 주세요.';

  test('뜻·발음 한도를 다 썼으면 그 말을 적는다', () {
    expect(
        assistErrorNote(const SentenceAssistQuotaExceeded(),
            fallback: fallback),
        assistQuotaExhaustedMessage);
  });

  // 다 쓴 쪽을 적어야 한다. 전에는 두 곳이 늘 뜻·발음 쪽 말을 적었다.
  test('예문 한도를 다 썼으면 예문 쪽 말을 적는다', () {
    expect(
        assistErrorNote(const SentenceAssistQuotaExceeded(examples: true),
            fallback: fallback),
        exampleQuotaExhaustedText);
    expect(exampleQuotaExhaustedText, isNot(assistQuotaExhaustedMessage),
        reason: '두 한도가 같은 말이면 어느 쪽을 다 썼는지 알 수 없다');
  });

  test('막혔으면 서버가 준 까닭을 그대로 적는다', () {
    expect(
        assistErrorNote(const SentenceAssistUnavailable('로그인하면 쓸 수 있어요.'),
            fallback: fallback),
        '로그인하면 쓸 수 있어요.');
    // 까닭을 안 주면 기본 까닭이 온다.
    expect(
        assistErrorNote(const SentenceAssistUnavailable(), fallback: fallback),
        const SentenceAssistUnavailable().reason);
  });

  test('글이 길면 몇 글자까지인지 적는다', () {
    expect(
        assistErrorNote(const SentenceAssistTooLong(80), fallback: fallback),
        assistTooLongMessage(80));
    expect(assistTooLongMessage(80), contains('80글자'));
  });

  test('그 밖의 실패는 화면이 준 말을 적는다', () {
    expect(assistErrorNote(Exception('network'), fallback: fallback), fallback);
    expect(assistErrorNote('문자열도 온다', fallback: fallback), fallback);
  });

  group('손으로 적어 둔 곳이 없다', () {
    String code(String path) => File(path)
        .readAsLinesSync()
        .where((line) => !line.trimLeft().startsWith('//'))
        .join('\n');

    // 자리를 이름으로 적으면 목록 밖에 거리가 남아도 통과한다(반복 101).
    // lib 전체를 본다.
    test('한도 갈래를 가르는 곳이 lib 전체에 한 곳뿐이다', () {
      final offenders = Directory('lib')
          .listSync(recursive: true)
          .whereType<File>()
          .where((file) => file.path.endsWith('.dart'))
          .where((file) =>
              file.path != 'lib/core/content/assist_error_note.dart' &&
              // 예외를 **던지고 선언하는** 자리는 당연히 이름을 쓴다.
              file.path != 'lib/core/content/sentence_assist.dart' &&
              file.path != 'lib/core/content/cloud_sentence_assist.dart' &&
              // 이 컨트롤러는 말이 아니라 **상태(enum)로** 바꾼다. 화면이
              // 그 상태를 보고 제 말을 고르므로 같은 갈래가 아니다.
              file.path != 'lib/core/content/add_sentence_controller.dart')
          .where((file) =>
              code(file.path).contains('on SentenceAssistQuotaExceeded'))
          .map((file) => file.path)
          .toList();
      expect(offenders, isEmpty);
    });

    test('다섯 자리가 공용 함수를 부른다', () {
      final calls = {
        'lib/features/collection/shell/presentation/widgets/sentence_collection_preview.dart': 1,
        'lib/features/collection/shell/presentation/widgets/word_edit_sheet.dart': 2,
        'lib/features/collection/shell/presentation/widgets/word_collection_preview.dart': 2,
      };
      calls.forEach((path, count) {
        final source = code(path);
        expect('assistErrorNote('.allMatches(source).length, count,
            reason: path);
      });
    });
  });
}
