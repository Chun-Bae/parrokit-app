import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:parrokit/core/content/sentence_words.dart';
import 'package:parrokit/core/content/text_language.dart';

/// 띄어쓰기가 없는 일본어·중국어 문장을 낱말로 나눈다.
///
/// [sentenceWords]는 띄어쓰기로 나눠서 '昨日友達と映画を見ました。'가 통째로 한
/// 낱말이었다. 영어 말고는 문장이나 자막 줄에서 단어를 골라 담을 수 없었다(손님 눈
/// 목록 40 '카3', 12-27). 안드로이드와 아이폰은 저마다 두 언어의 사전을 갖고 있어
/// 그것으로 나눈다(인터넷·패롯 안 씀).
const wordSplitChannel = MethodChannel('parrokit/word_split');

/// [text]에서 골라 담을 낱말들. 앞에서 [limit]개까지, 같은 낱말은 한 번만
/// ([repeats]면 나온 만큼).
///
/// 한자만 있는 글은 [language]를 보고 어느 사전으로 나눌지 정한다. 기기가 나누지
/// 못하면 [sentenceWords]로 돌아간다.
Future<List<String>> pickableWords(
  String text, {
  required String language,
  int limit = 12,
  bool repeats = false,
}) async {
  if (!needsWordSplit(text)) {
    return sentenceWords(text, limit: limit, repeats: repeats);
  }
  final japanese = countLetters(text).kana > 0 || language == '일본어';
  try {
    final parts = await wordSplitChannel.invokeListMethod<String>(
        'split', {'text': text, 'language': japanese ? 'ja' : 'zh'});
    if (parts != null && parts.isNotEmpty) {
      return joinWordParts(parts,
          text: text, japanese: japanese, limit: limit, repeats: repeats);
    }
  } on PlatformException catch (e) {
    debugPrint('[wordSplit] ${e.code}');
  } on MissingPluginException {/* 테스트나 나누지 못하는 기기. */}
  return sentenceWords(text, limit: limit, repeats: repeats);
}

/// [text]의 낱말들 [words]에서 고른 자리 [picked]를 이은 말('give up').
///
/// 사이에 낀 말은 뺀다 - 'Turn the lights off'에서 Turn과 off를 고르면 'Turn off'다.
/// 띄어쓰기가 없는 글은 이웃한 두 낱말 사이의 조사를 남긴다('気をつけて').
String joinPickedWords(String text, List<String> words, Set<int> picked) {
  final spaced = !needsWordSplit(text);
  final out = StringBuffer();
  var at = 0;
  int? last;
  for (final (i, word) in words.indexed) {
    final found = text.indexOf(word, at);
    if (picked.contains(i)) {
      if (last != null && spaced) out.write(' ');
      if (last == i - 1 && !spaced && found > at) {
        final gap = text.substring(at, found);
        if (_onlyLetters.hasMatch(gap)) out.write(gap);
      }
      out.write(word);
      last = i;
    }
    if (found >= 0) at = found + word.length;
  }
  return '$out';
}

final _onlyLetters = RegExp(r'^\p{L}+$', unicode: true);

/// 띄어쓰기로는 나눌 수 없는 글인지.
bool needsWordSplit(String text) {
  final n = countLetters(text);
  final cjk = n.kana + n.han;
  return cjk > 0 && cjk >= n.latin && cjk > n.hangul;
}

/// 기기가 나눈 조각 [parts]를 담을 만한 낱말로 다듬는다. 일본어는 [japanese]로
/// 어미를 붙이고 조사를 뺀다. 문장부호와 숫자만인 조각은 늘 뺀다.
List<String> joinWordParts(
  List<String> parts, {
  required String text,
  bool japanese = false,
  int limit = 12,
  bool repeats = false,
}) {
  final seen = <String>{};
  final words = <String>[];
  for (final word in japanese ? _joinJapanese(_withGaps(parts, text)) : parts) {
    if (!_letter.hasMatch(word)) continue;
    // 문장이 곧 그 낱말이면 나눠 담을 것이 없다([sentenceWords]와 같다).
    if (word.length == text.trim().length) continue;
    if (seen.add(word.toLowerCase()) || repeats) words.add(word);
    if (words.length >= limit) break;
  }
  return words;
}

/// [text]를 낱말이 시작하는 자리마다 자른다. 이으면 [text] 그대로고, 조사·어미·
/// 문장부호는 앞말에, 여는 괄호와 숫자는 뒷말에 붙는다('友達と|映画を|見ました。').
List<String> sliceAtWords(
  List<String> parts, {
  required String text,
  bool japanese = false,
}) {
  final starts = <int>{0};
  var at = 0;
  for (final word in japanese ? _joinJapanese(_withGaps(parts, text)) : parts) {
    if (!_letter.hasMatch(word)) continue;
    final found = text.indexOf(word, at);
    if (found < 0) continue;
    at = found + word.length;
    var start = found;
    while (start > 0 && _leansForward.hasMatch(text[start - 1])) {
      start--;
    }
    starts.add(start);
  }
  final cuts = [...starts, text.length];
  return [
    for (var i = 0; i + 1 < cuts.length; i++)
      if (text.substring(cuts[i], cuts[i + 1]).trim() case final piece
          when piece.isNotEmpty)
        piece
  ];
}

final _leansForward = RegExp(r'[\p{Ps}\p{Pi}\p{Nd}¥￥$]', unicode: true);

/// 아이폰은 문장부호를 빼고 준다. 그 자리를 빈칸으로 되살려, 부호를 사이에 둔
/// 두 말이 붙지 않게 한다.
List<String> _withGaps(List<String> parts, String text) {
  final out = <String>[];
  var at = 0;
  for (final part in parts) {
    final found = text.indexOf(part, at);
    if (found > at) out.add(' ');
    out.add(part);
    if (found >= 0) at = found + part.length;
  }
  return out;
}

/// 일본어 조각을 낱말로 잇는다.
///
/// 폰마다 용언을 다르게 쪼갠다. '食べられなかった'를 아이폰은 '食べ|られ|なかっ|た'로,
/// 안드로이드는 '食|べら|れ|なか|っ|た'로 준다. 그래서 히라가나 사이의 경계는 믿지
/// 않고, 한자 뒤의 히라가나를 조사나 다른 말이 나올 때까지 이어 붙인다.
List<String> _joinJapanese(List<String> given) {
  final parts = _mend(given);
  final words = <String>[];
  var i = 0;
  while (i < parts.length) {
    final part = parts[i++];
    if (!_letter.hasMatch(part)) continue;

    if (_hiragana.hasMatch(part)) {
      if (_particle.hasMatch(part)) continue;
      var word = part;
      // 'あれ|ば'는 '저것'이 아니다.
      if (i < parts.length && parts[i] == 'ば') word += parts[i++];
      while (!_alone.contains(word) &&
          i < parts.length &&
          _fragment.hasMatch(parts[i])) {
        word += parts[i++];
      }
      if (word.length > 1) words.add(word);
      continue;
    }

    final tail = StringBuffer();
    for (var j = i; j < parts.length && _hiragana.hasMatch(parts[j]); j++) {
      tail.write(parts[j]);
    }
    // '勉強して'의 する는 어미까지 버려 '勉強'만 남긴다.
    final suru =
        _nounLike.hasMatch(part) && _suru.matchAsPrefix('$tail') != null;
    var used = suru || _han.hasMatch(part) ? _endingLength(part, '$tail') : 0;
    words.add(suru ? part : part + '$tail'.substring(0, used));
    while (used > 0) {
      if (parts[i].length <= used) {
        used -= parts[i++].length;
      } else {
        parts[i] = parts[i].substring(used);
        used = 0;
      }
    }
  }
  return words;
}

/// 폰이 한 낱말 안에서 잘못 자른 곳을 먼저 잇는다. 12-27에 두 폰이 생활 문장
/// 서른 개를 나눈 것을 보고 적었다.
List<String> _mend(List<String> given) {
  final out = <String>[];
  for (final part in given) {
    if (out.isEmpty) {
      out.add(part);
      continue;
    }
    final last = out.last;
    final startsRun = out.length == 1 ||
        !_letter.hasMatch(out[out.length - 2]) ||
        _particle.hasMatch(out[out.length - 2]);
    if (last.endsWith('ま') && part == 'すか') {
      out.last = '$lastす';
      out.add('か'); // ありま|すか
    } else if ((last == 'お' || last == 'ご') &&
            _han.matchAsPrefix(part) != null ||
        last == 'も' && part.startsWith('ら') || // も|ら|え|ます
        last == 'や' && part.startsWith('っ') || // や|って
        last == 'しか' && part == 'っ' || // う|れ|しか|っ|た
        _number.hasMatch(last) && _counter.hasMatch(part) || // 何|時, 一|度
        part == '語' && _nounEnd.hasMatch(last) || // 日本|語
        startsRun &&
            last.length == 1 &&
            _hiragana.hasMatch(last) &&
            !_particle.hasMatch(last) &&
            part.length > 1 &&
            _hiragana.hasMatch(part) &&
            !_fragment.hasMatch(part)) {
      out.last = last + part; // す|ごく
    } else {
      out.add(part);
    }
  }
  return out;
}

/// [head] 뒤의 히라가나 [tail]에서 앞 몇 글자까지가 [head]의 어미인지.
int _endingLength(String head, String tail) {
  for (var k = 0; k < tail.length; k++) {
    final before = k > 0 ? tail[k - 1] : head[head.length - 1];
    if (_stopsAt(tail.substring(k),
        before: before, first: k == 0, head: head)) {
      return k;
    }
  }
  return tail.length;
}

/// [rest]가 새 말(조사·다른 낱말)로 시작하는지. [before]는 바로 앞 글자.
bool _stopsAt(
  String rest, {
  required String before,
  required bool first,
  required String head,
}) {
  final oneKanji = head.length == 1;
  if (_word.matchAsPrefix(rest) != null) return true;
  // 帰らなければ|なりません
  if (before == 'ば') return true;
  // 会えて|うれしかった
  if (before == 'て' && _afterTe.matchAsPrefix(rest) != null) return true;
  // '話そう', '飲もう'의 そう·もう는 어미, '降り|そう', '今日|もう'의 것은 다른 말이다.
  if (rest.startsWith('そう') || rest.startsWith('もう')) {
    return !(first && oneKanji);
  }
  final next = rest.length > 1 ? rest[1] : '';
  switch (rest[0]) {
    case 'を' || 'は' || 'へ' || 'の' || 'に':
      return true;
    case 'で': // 読んで, 泳いで
      return rest.startsWith('です') ||
          rest.startsWith('でし') ||
          !'んい'.contains(before);
    case 'だ': // 遊んだ
      return before != 'ん';
    case 'ん': // 行く|んです
      return 'るくすうつぬむぶぐいたな'.contains(before) &&
          (rest.startsWith('んで') || rest.startsWith('んだ'));
    case 'が': // 上がる
      return next.isEmpty || !'るりっらろれ'.contains(next);
    case 'と': // 落とす
      return !first || next.isEmpty || !'すしさせっ'.contains(next);
    case 'も': // 積もる
      return !first || next.isEmpty || !'るりっら'.contains(next);
    case 'や': // 早める·増やす
      return !first || next.isEmpty || !'すしさ'.contains(next);
    case 'か': // 分からない, 楽しかった
      return next.isEmpty ||
          _kara.hasMatch(rest) ||
          !'っるりられろすしさせわいうえけげ'.contains(next);
    case 'よ':
      // '見よう'는 어미, '見る|ような'는 다른 말.
      return rest == 'よ' ||
          rest == 'よね' ||
          (!first && next == 'う' && 'るうくすつむぬぶぐたい'.contains(before));
    case 'な':
      return rest == 'な' || next == 'の' || next == 'ら';
    case 'ね' || 'ぞ' || 'ぜ' || 'わ':
      return rest.length == 1 && !first;
    case 'っ': // 行く|って
      return next == 'て' && (first ? !oneKanji : 'るいうたくよだね'.contains(before));
  }
  return false;
}

final _letter = RegExp(r'\p{L}', unicode: true);
final _han = RegExp(r'[\u4E00-\u9FFF々]');
final _hiragana = RegExp(r'^[\u3041-\u3096]+$');

/// する가 붙는 명사(한자 둘 이상이나 가타카나). 한 글자('見')는 용언 줄기다.
final _nounLike = RegExp(r'^.+[\u4E00-\u9FFF々\u30A1-\u30FAー]$');
final _suru = RegExp('し(?![いくかそ])|す[るれ]|さ[れせ]');

/// 앞말에 붙지 않고 저 혼자 낱말인 것.
final _word = RegExp('くださ|くだ|いい|こと|もの|とき|ところ|ため|ここ|そこ|どこ|これ|それ|あれ|どれ|'
    'この|その|あの|どの|そんな|こんな|どう|いつ|なに|とても|ちょっと|もっと|よく|すぐ|まだ|また|'
    'たち|ずつ|まで|より|だけ|しか(?!っ)|など|ので|のに|けど|けれど|かも|みんな|みたい|らしい|'
    'たくさん|ほしい|くれ|もらっ|もらい|あげ|ありが|ありま|ある');
final _afterTe = RegExp('うれ|よか|よろ|ごめ|すご|すみ|おいし|おも|かわ|びっ|がん');
final _number = RegExp(r'^[一二三四五六七八九十百千何数]+$');
final _counter = RegExp(r'^[時分度人日月年本枚回個杯番階円歳才週匹冊台]$');
final _nounEnd = RegExp(r'[\u4E00-\u9FFF々\u30A1-\u30FAー]$');
final _kara = RegExp(r'^から(?:[はのもでだ]|$)');

/// 낱말로 담지 않는 조사와 です.
final _particle =
    RegExp(r'^(?:[をはへのにがとでもやかねよなだんぞぜわさ]|です|でし|でした|でしょう|だっ|だった|ます|まし|した|'
        r'から|まで|より|だけ|しか|など|ので|のに|けど|けれど|って|には|では|とは|にも|でも)$');

/// 히라가나로만 적은 용언의 잘린 조각('わか|り|ま|せん', 'くだ|さい').
final _fragment = RegExp(
    r'^(?:(?![をはへのにがとでもやかねよなだぞぜわさ])[\u3041-\u3096]|ます|ませ|ません|せん|まし|ました|した|'
    r'たい|たく|ない|なか|なかっ|かっ|しかっ|った|って|たら|さい|しょう|しれ)$');

/// 뒤에 조각이 붙지 않는 말('まだ|ない', 'ありがとう|ご|ざ|い|ます').
const _alone = {
  'まだ', 'もう', 'また', 'とても', 'ちょっと', 'もっと', 'すぐ', 'よく', 'あまり', //
  'たくさん', 'みんな', 'どうして', 'そんな', 'こんな', 'こと', 'もの', 'とき', //
  'ここ', 'そこ', 'どこ', 'これ', 'それ', 'あれ', 'どれ', 'この', 'その', 'あの',
  'どの', 'そう', 'こう', 'どう', 'ありがとう', 'おはよう',
};
