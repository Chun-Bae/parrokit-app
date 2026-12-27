// 순서 맞추기에 쓸 조각(손님 눈 목록 45 '호3', 12-27).
//
// 일본어·중국어 조각은 아이폰·안드로이드가 실제로 나눈 꼴이다('|'로 가름).
//
// 실행: flutter test test/core/content/sentence_pieces_test.dart
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:parrokit/core/content/sentence_pieces.dart';
import 'package:parrokit/core/content/word_split.dart';

String _slice(String parts, String text, {bool japanese = true}) =>
    sliceAtWords(parts.split('|'), text: text, japanese: japanese).join('|');

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
  tearDown(() => messenger.setMockMethodCallHandler(wordSplitChannel, null));

  test('띄어 쓰는 글은 낱말마다, 홀로 선 부호는 앞말에', () async {
    expect(await sentencePieces("I'd like a coffee, please.", language: '영어'),
        ["I'd", 'like', 'a', 'coffee,', 'please.']);
    expect(await sentencePieces('Wait - what is " this " ?', language: '영어'),
        ['Wait -', 'what', 'is "', 'this " ?']);
    expect(await sentencePieces(' Hello! ', language: '영어'), ['Hello!']);
  });

  test('긴 문장은 이웃끼리 묶어 여덟 조각까지', () async {
    final text = [for (var i = 1; i <= 20; i++) 'w$i'].join(' ');
    final pieces = await sentencePieces(text, language: '영어');
    expect(pieces, hasLength(8));
    expect(pieces.join(' '), text);
    expect(pieces.map((one) => one.split(' ').length),
        everyElement(inInclusiveRange(2, 3)));
  });

  test('일본어는 조사·어미를 앞말에 붙인다(두 폰 모두)', () {
    for (final (iphone, android, text, want) in [
      (
        '昨日|友達|と|映画|を|見|まし|た',
        '昨日|友達|と|映画|を|見|ま|した|。',
        '昨日友達と映画を見ました。',
        '昨日|友達と|映画を|見ました。'
      ),
      ('薬|を|もらえ|ます|か', '薬|を|も|ら|え|ます|か', '薬をもらえますか?', '薬を|もらえますか?'),
      ('席|を|お|願い|し|ます', '席|を|お願い|し|ます', '席をお願いします。', '席を|お願いします。'),
      (
        '毎日|日本|語|を|勉強|し|て|い|ます',
        '毎日|日本語|を|勉強|し|てい|ます',
        '毎日日本語を勉強しています。',
        '毎日|日本語を|勉強しています。'
      ),
      ('明日|3|時|に|「|駅|」|で', '明日|3|時|に|「|駅|」|で', '明日3時に「駅」で', '明日|3時に|「駅」で'),
    ]) {
      expect(_slice(iphone, text), want, reason: '아이폰');
      expect(_slice(android, text), want, reason: '안드로이드');
    }
  });

  test('중국어는 낱말마다', () {
    expect(_slice('我|想|明天|去|北京|看|朋友|。', '我想明天去北京看朋友。', japanese: false),
        '我|想|明天|去|北京|看|朋友。');
    expect(_slice('你好|吗|？|我|很好', '你好吗？我很好', japanese: false), '你好|吗？|我|很好');
    expect(_slice('我|有|3|个', '我有3个', japanese: false), '我|有|3个');
  });

  test('기기가 나눈 대로 쓰고, 못 나누면 한 조각이다', () async {
    messenger.setMockMethodCallHandler(wordSplitChannel, (call) async {
      expect((call.arguments as Map)['language'], 'ja');
      return ['駅', 'は', 'どこ', 'です', 'か', '?'];
    });
    expect(await sentencePieces('駅はどこですか?', language: '일본어'), ['駅は', 'どこですか?']);
    messenger.setMockMethodCallHandler(
        wordSplitChannel, (_) => throw PlatformException(code: 'no'));
    expect(await sentencePieces('駅はどこですか?', language: '일본어'), ['駅はどこですか?']);
    messenger.setMockMethodCallHandler(wordSplitChannel, null);
    expect(await sentencePieces('駅はどこですか?', language: '일본어'), ['駅はどこですか?']);
  });
}
