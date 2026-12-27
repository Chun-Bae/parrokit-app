// 띄어쓰기 없는 일본어·중국어 문장에서 단어를 골라 담는다(손님 눈 목록 40 '카3',
// 12-27).
//
// 전에는 띄어쓰기로만 나눠서 '昨日友達と映画を見ました。'가 통째로 한 낱말이었다.
// 조각은 아이폰·안드로이드가 실제로 나눈 꼴 그대로 적었다('|'로 가름).
//
// 실행: flutter test test/core/content/word_split_test.dart
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:parrokit/core/content/word_split.dart';

/// [parts]의 '|'를 빼면 원래 문장이다. '_'는 폰이 빼고 준 문장부호.
List<String> _join(String parts, {bool japanese = true, int limit = 12}) =>
    joinWordParts(
      [for (final part in parts.split('|')) part.replaceAll('_', '')],
      text: '${parts.replaceAll('|', '').replaceAll('_', '、')}。',
      japanese: japanese,
      limit: limit,
    );

void main() {
  final messenger =
      TestWidgetsFlutterBinding.ensureInitialized().defaultBinaryMessenger;
  final asked = <Map<Object?, Object?>>[];
  Object? reply;

  setUp(() {
    asked.clear();
    messenger.setMockMethodCallHandler(wordSplitChannel, (call) async {
      asked.add(call.arguments as Map<Object?, Object?>);
      final answer = reply;
      if (answer is Exception) throw answer;
      return answer;
    });
  });
  tearDown(() => messenger.setMockMethodCallHandler(wordSplitChannel, null));

  group('기기가 나눈 조각 다듬기', () {
    // 같은 문장을 아이폰과 안드로이드가 나눈 꼴. 둘 다 같은 낱말이 나와야 한다.
    const japanese = {
      ('昨日|友達|と|映画|を|見|まし|た', '昨日|友達|と|映画|を|見|ま|した|。'): '昨日 友達 映画 見ました',
      ('水|を|ください', '水|を|くだ|さい|。'): '水 ください',
      ('彼|は|本|を|読ん|で|いる', '彼|は|本|を|読|んで|いる'): '彼 本 読んでいる',
      ('食べ|られ|なかっ|た|ん|です|か', '食|べら|れ|なか|っ|たん|です|か|？'): '食べられなかった',
      ('LINE|で|連絡|し|て|ください', 'LINE|で|連絡|し|て|くだ|さい|。'): 'LINE 連絡 ください',
      ('この|部屋|は|静か|です|ね', 'この|部屋|は|静か|です|ね'): 'この 部屋 静か',
      ('ありがとう|ござい|ます', 'ありがとう|ご|ざ|い|ます'): 'ありがとう ございます',
      ('ちょっと|待っ|て|ください', 'ちょっと|待|って|くだ|さい'): 'ちょっと 待って ください',
      ('もう|帰ら|なけれ|ば|なり|ませ|ん', 'もう|帰|ら|な|け|れ|ば|なり|ま|せん'): 'もう 帰らなければ なりません',
      ('楽しかっ|た|です', '楽|しか|っ|た|です'): '楽しかった',
      ('写真|を|撮っ|て|も|いい|です|か', '写真|を|撮|って|も|いい|です|か'): '写真 撮って いい',
      ('わかり|ませ|ん', 'わか|り|ま|せん'): 'わかりません',
      ('子供|の|頃_|よく|ここ|で|遊ん|だ', '子供|の|頃|、|よく|ここ|で|遊|ん|だ'): '子供 頃 よく ここ 遊んだ',
      ('きれい|な|花|です|ね', 'きれい|な|花|です|ね'): 'きれい 花',
      ('雨|が|降り|そう|だ|から|傘|を|持っ|て|行こう', '雨|が|降り|そう|だ|から|傘|を|持|って|行|こう'):
          '雨 降り そう 傘 持って 行こう',
    };
    for (final MapEntry(key: (iphone, android), value: words)
        in japanese.entries) {
      test(iphone.replaceAll('|', ''), () {
        expect(_join(iphone).join(' '), words, reason: '아이폰');
        expect(_join(android).join(' '), words, reason: '안드로이드');
      });
    }

    // 폰이 낱말 한가운데를 자른 것.
    test('잘못 잘린 곳을 잇는다', () {
      for (final (iphone, android, words) in [
        ('薬|を|もらえ|ます|か', '薬|を|も|ら|え|ます|か', '薬 もらえます'),
        ('すごく|美味しかっ|た', 'す|ごく|美味|しか|っ|た', 'すごく 美味しかった'),
        ('質問|が|あり|ます|か', '質問|が|ありま|すか', '質問 あります'),
        ('席|を|お|願い|し|ます', '席|を|お願い|し|ます', '席 お願いします'),
        ('わかり|ませ|ん|でし|た', 'わか|り|ま|せん|で|した', 'わかりません'),
        ('どう|やっ|て|行け|ば', 'どう|や|って|行|け|ば', 'どう やって 行けば'),
        ('もう|一|度|会議|は|何|時', 'もう|一度|会議|は|何時', 'もう 一度 会議 何時'),
        ('毎日|日本|語|を', '毎日|日本語|を', '毎日 日本語'),
        ('質問|が|あれ|ば|教え|て', '質問|が|あれ|ば|教|えて', '質問 あれば 教えて'),
        ('友達|に|会え|て|うれしかっ|た', '友達|に|会|えて|う|れ|しか|っ|た', '友達 会えて うれしかった'),
      ]) {
        expect(_join(iphone).join(' '), words, reason: '아이폰');
        expect(_join(android).join(' '), words, reason: '안드로이드');
      }
    });

    test('어미와 조사를 가른다', () {
      for (final (parts, words) in [
        // 폰이 '東京タワー'를 붙여 주기도 한다.
        ('東京タワー|に|行き|たい|です', '東京タワー 行きたい'),
        ('毎日|日本語|を|勉強|し|てい|ます', '毎日 日本語 勉強'),
        ('何時|に|起|き|ます|か', '何時 起きます'),
        ('分|から|ない', '分からない'),
        ('明日|から|始|まる', '明日 始まる'),
        ('歩|き|ながら|話|そう', '歩きながら 話そう'),
        ('今日|いい|天気|です|ね', '今日 いい 天気'),
        ('学校|で|まだ|ない', '学校 まだ ない'),
        ('新|しい|コピー|を|する', '新しい コピー する'),
        ('行く|ん|です|けど', '行く'),
      ]) {
        expect(_join(parts).join(' '), words, reason: parts);
      }
    });

    test('중국어는 조각 그대로', () {
      for (final (parts, words) in [
        ('我|想|明天|去|北京|看|朋友|。', '我 想 明天 去 北京 看 朋友'),
        ('你好|吗|？|我|很好', '你好 吗 我 很好'),
        ('今天|天气|真|不错', '今天 天气 真 不错'),
      ]) {
        expect(_join(parts, japanese: false).join(' '), words, reason: parts);
      }
    });

    test('같은 낱말은 한 번만, 정한 수까지만', () {
      expect(_join('好|好|学习|天天|向上', japanese: false), ['好', '学习', '天天', '向上']);
      expect(_join('我|想|明天|去', japanese: false, limit: 2), ['我', '想']);
    });

    test('숫자와 부호뿐인 조각은 뺀다', () {
      expect(_join('3|月|「|花|」|100'), ['月', '花']);
    });

    test('문장이 곧 그 낱말이면 없다', () {
      expect(joinWordParts(['没关系'], text: '没关系'), isEmpty);
      expect(joinWordParts(['没关系', '。'], text: '没关系。'), ['没关系']);
    });
  });

  test('일본어·중국어만 기기에 묻는다', () async {
    reply = ['水', 'を', 'ください', '。'];
    expect(await pickableWords('See you at noon.', language: '일본어'),
        ['See', 'you', 'at', 'noon']);
    expect(await pickableWords('물 좀 주세요', language: '일본어'), ['물', '좀', '주세요']);
    expect(asked, isEmpty);
    expect(await pickableWords('水をください。', language: '영어'), ['水', 'ください']);
    expect(asked.single, {'text': '水をください。', 'language': 'ja'});
  });

  test('한자만 있으면 담을 언어의 사전으로 나눈다', () async {
    reply = ['了解'];
    await pickableWords('了解です', language: '중국어');
    await pickableWords('了解', language: '일본어');
    await pickableWords('了解', language: '중국어');
    expect([for (final one in asked) one['language']], ['ja', 'ja', 'zh']);
  });

  test('기기가 못 나누면 띄어쓰기로 돌아간다', () async {
    reply = PlatformException(code: 'x');
    expect(await pickableWords('水を ください。', language: '일본어'), ['水を', 'ください']);
    messenger.setMockMethodCallHandler(wordSplitChannel, null);
    expect(await pickableWords('水を ください。', language: '일본어'), ['水を', 'ください']);
  });
}
