// 돈이 깎이는 청을 다시 눌렀을 때 **같은 장부 키**를 보내는지 지킨다(6차 반복 56).
//
// 서버는 자막과 TTS 값을 만들기 전에 깎고, 같은 키가 또 오면 다시 깎지 않는다
// (functions/src의 caption_{requestId}, tts_{requestId}). 그런데 앱이 부를 때마다
// 새 uuid를 만들면 그 멱등 장치가 아무 일도 하지 않는다. 시간 초과로 끊겼는데
// 서버에서는 이미 깎인 경우, 다시 누르면 패롯이 두 번 깎인다.
//
// 환전(반복 44)·질문 등록(반복 55)에서 같은 것을 고쳤다. 두 서비스는 Firebase와
// 파일이 다 있어야 돌아서 통째로 부르는 테스트를 두기 어렵다. 그래서 '들고
// 있다가 다시 쓰고 끝나면 지운다'는 자리가 사라지지 않았는지 본다.
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

String _code(String path) => File(path).readAsStringSync();

void main() {
  group('TTS', () {
    final src = _code('lib/features/content-studio/tts/data/data_sources/'
        'tts_remote_data_source.dart');

    test('끝나지 않은 청의 id를 들고 있다', () {
      expect(
          src.contains('final Map<String, String> _pendingRequestIds'), isTrue);
    });

    test('같은 청이면 같은 id를 다시 쓴다', () {
      expect(
        src.contains(
            "_pendingRequestIds[cacheKey] ??= newLedgerRequestId('tts')"),
        isTrue,
      );
    });

    test('부를 때마다 새로 만들지 않는다', () {
      expect(src.contains('Uuid('), isFalse);
      // 반복 178부터 칸 이름은 상수로 싣는다(`request_id_field_test`).
      expect(src.contains('requestIdField: requestId'), isTrue);
    });

    test('끝나면 지운다', () {
      expect(src.contains('_pendingRequestIds.remove(cacheKey)'), isTrue);
    });
  });

  group('자동 자막', () {
    final src = _code('lib/features/content-studio/captioning/data/services/'
        'remote_caption_draft_service.dart');

    test('끝나지 않은 청의 id를 들고 있다', () {
      expect(
          src.contains('final Map<String, String> _pendingRequestIds'), isTrue);
    });

    test('같은 파일이면 같은 id를 다시 쓴다', () {
      expect(
        src.contains('_requestIdFor(user.uid, pendingKey)'),
        isTrue,
        reason: '메모리 → 기기에 적은 것 → 새 id 차례로 본다',
      );
    });

    test('부를 때마다 새로 만들지 않는다', () {
      expect(src.contains('Uuid('), isFalse);
      expect(src.contains('_uuid'), isFalse);
    });

    test('끝나면 지운다', () {
      expect(src.contains('_pendingRequestIds.remove(pendingKey)'), isTrue);
    });
  });
}
