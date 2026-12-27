// 단어 칸 길이를 앱과 firestore.rules가 같은 값으로 본다(6차 반복 82).
//
// **어긋나면 조용히 이 기기에만 남는다.** 규칙의 validWord가 거절하면
// MyWordStore.add는 예외를 삼키고 WordAddResult.savedOnDevice로 돌아선다.
// 사용자에게는 저장된 것처럼 보이지만 다른 기기에서는 없다. 5차에 이미 한 번
// 겪은 결함이다(문장에서 단어를 저장하면 예문에 긴 글이 들어가 규칙에 걸렸고,
// 그 단어는 서버에 못 올라갔다. my_word_store.dart의 add 주석에 적혀 있다).
//
// 앱은 올리기 전에 clip*으로 줄인다. 그 길이가 규칙보다 **크면** 거절되고,
// **작으면** 사용자가 적은 글이 쓸데없이 잘린다. 둘 다 조용하다.
//
// 실행: flutter test test/core/content/word_limits_parity_test.dart
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:parrokit/core/content/my_word_store.dart';

void main() {
  late String validWord;

  setUp(() {
    final rules = File('firestore.rules')
        .readAsStringSync()
        .replaceAll(RegExp(r'\s+'), ' ');
    final at = rules.indexOf('function validWord(d)');
    expect(at, greaterThan(0), reason: 'validWord를 찾지 못했다');
    // 함수 하나만 본다. 규칙 전체에서 찾으면 다른 컬렉션의 한도가 걸린다
    // (6차 반복 70·71·75·77·78·80에서 여섯 번 겪었다).
    final end = rules.indexOf('allow read, delete:', at);
    expect(end, greaterThan(at));
    validWord = rules.substring(at, end);
  });

  /// validWord 안에서 `key`에 걸린 길이 한도를 읽는다.
  ///
  /// 규칙은 칸을 두 꼴로 적는다 - 꼭 있는 칸은 `d.word`, 없을 수 있는 칸은
  /// `d.get('meaning', '')`. 한 꼴만 보면 못 찾는다(처음에 그렇게 썼다).
  int ruleLimit(String key) {
    for (final pattern in [
      RegExp("d\\.$key\\.size\\(\\) <= (\\d+)"),
      RegExp("d\\.get\\('$key', ''\\)\\.size\\(\\) <= (\\d+)"),
    ]) {
      final m = pattern.firstMatch(validWord);
      if (m != null) return int.parse(m.group(1)!);
    }
    fail('$key 한도를 찾지 못했다');
  }

  int ruleCount(String key) {
    final m = RegExp("get\\('$key', \\[\\]\\)\\.size\\(\\) <= (\\d+)")
        .firstMatch(validWord);
    expect(m, isNotNull, reason: '$key 개수 한도를 찾지 못했다');
    return int.parse(m!.group(1)!);
  }

  test('글자 수 한도가 같다', () {
    expect(wordMaxLength, ruleLimit('word'));
    expect(meaningMaxLength, ruleLimit("meaning"));
    // 발음은 뜻과 같은 한도를 쓴다(앱이 meaningMaxLength로 줄인다).
    expect(meaningMaxLength, ruleLimit('pronunciation'));
    expect(exampleMaxLength, ruleLimit('example'));
    expect(exampleMaxLength, ruleLimit('exampleTranslation'));
    expect(topicMaxLength, ruleLimit('topic'));
  });

  test('개수 한도가 같다', () {
    expect(examplesMaxCount, ruleCount('examples'));
    expect(synonymsMaxCount, ruleCount('synonyms'));
  });

  // 값이 맞아도 줄이는 쪽이 빠지면 규칙이 거절한다.
  test('올리기 전에 그 길이로 줄인다', () {
    final source = File('lib/core/content/my_word_store.dart')
        .readAsStringSync()
        .replaceAll(RegExp(r'\s+'), ' ');
    // **add 안만 본다.** 파일 전체에서 찾으면 saveEdits의 같은 줄이 걸려,
    // add에서 줄이기를 빼도 통과한다(일부러 망가뜨려 보고 알았다. 이 자리에서
    // 일곱 번째로 걸렸다).
    final at = source.indexOf('static Future<WordAddResult> add(');
    expect(at, greaterThan(0));
    final store = source.substring(
        at, source.indexOf('static Future<bool> setMeaning(', at));
    for (final call in [
      'clipToLength(trimmed, wordMaxLength)',
      'clipToLength(meaning.trim(), meaningMaxLength)',
      'clipToLength( tidyPronunciation(pronunciation, language), meaningMaxLength)',
      'clipToLength(topic, topicMaxLength)',
    ]) {
      expect(store, contains(call), reason: call);
    }
    // add는 예문·유의어를 clipWordExamples·clipWordSynonyms에 맡긴다.
    expect(store, contains('clipWordExamples(given)'));
    expect(store, contains('clipWordSynonyms(synonyms)'));

    // 그 두 함수가 실제로 그 한도로 줄이는지.
    for (final call in [
      'clipToLength(e.text.trim(), exampleMaxLength)',
      'clipToLength(e.translation.trim(), exampleMaxLength)',
      '.take(examplesMaxCount)',
      'synonymsMaxCount',
    ]) {
      expect(source, contains(call), reason: call);
    }
  });

  // 입력칸의 한도도 같은 상수에서 꺼내야 한다(6차 반복 84).
  //
  // 손으로 적어 두면 상수를 **좁힐** 때 칸은 그대로여서, 사용자가 200자를
  // 적고 저장하면 clipToLength가 말없이 잘라 낸다. **넓힐** 때는 칸이 먼저
  // 막아 왜 안 써지는지 알 수 없다. 둘 다 조용하다.
  test('입력칸 한도를 상수에서 꺼낸다', () {
    for (final path in [
      'lib/features/collection/shell/presentation/widgets/word_collection_preview.dart',
      'lib/features/collection/shell/presentation/widgets/word_edit_sheet.dart',
    ]) {
      final source = File(path).readAsStringSync();
      // 손으로 적은 숫자가 하나라도 남으면 안 된다.
      final bare = RegExp(r'maxLength: \d+').allMatches(source);
      expect(bare, isEmpty,
          reason: '$path에 손으로 적은 maxLength가 ${bare.length}개 남았다');
    }

    final add = File(
            'lib/features/collection/shell/presentation/widgets/word_collection_preview.dart')
        .readAsStringSync()
        .replaceAll(RegExp(r'\s+'), ' ');
    final edit = File(
            'lib/features/collection/shell/presentation/widgets/word_edit_sheet.dart')
        .readAsStringSync()
        .replaceAll(RegExp(r'\s+'), ' ');

    /// `key` 칸이 쓰는 한도 이름을 집는다.
    String limitOf(String source, String key) {
      final at = source.indexOf("ValueKey('$key')");
      expect(at, greaterThan(0), reason: '$key 칸이 없다');
      final m = RegExp(r'maxLength: (\w+)').firstMatch(source.substring(at));
      expect(m, isNotNull, reason: '$key 칸에 한도가 없다');
      return m!.group(1)!;
    }

    // 추가 시트
    expect(limitOf(add, 'word-input'), 'wordMaxLength');
    expect(limitOf(add, 'word-meaning'), 'meaningMaxLength');
    expect(limitOf(add, 'word-pronunciation'), 'meaningMaxLength');
    // 고치기 시트
    expect(limitOf(edit, 'edit-word-word-input'), 'wordMaxLength');
    expect(limitOf(edit, 'edit-word-meaning-input'), 'meaningMaxLength');
    expect(limitOf(edit, 'edit-word-pronunciation-input'), 'meaningMaxLength');
  });

  // 규칙이 거절하면 사용자는 저장된 줄 알고 넘어간다. 그 길이 자체가
  // 어긋나지 않는지를 위에서 보고, 여기서는 **삼키는 길이 그대로 있는지**만
  // 확인한다. 조용한 쪽이 왜 위험한지 적어 두는 자리다.
  test('서버가 거절하면 이 기기에만 남는다', () {
    final store = File('lib/core/content/my_word_store.dart')
        .readAsStringSync()
        .replaceAll(RegExp(r'\s+'), ' ');
    final at = store.indexOf('static Future<WordAddResult> add(');
    expect(at, greaterThan(0));
    final body = store.substring(
        at, store.indexOf('static Future<bool> setMeaning(', at));
    expect(body, contains('result = WordAddResult.savedOnDevice'));
  });
}
