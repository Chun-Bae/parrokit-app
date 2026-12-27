import 'package:parrokit/core/content/cloud_write.dart';
import 'package:parrokit/data/models/user.dart';
import 'package:parrokit/core/content/json_list_prefs.dart';
import 'package:parrokit/core/content/pinyin.dart';
import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

import 'default_conversation_sentences.dart';
import 'learning_languages.dart';
import 'loose_match.dart';
import 'my_word_store.dart';
import 'pasted_text.dart';
import 'sentence_activity_store.dart';
import 'sentence_cloud_store.dart';
import 'sentence_import_plan.dart';
import 'shared_sentence_repository.dart';

/// 사용자가 저장하거나 직접 추가한 "내 문장"을 계정별로 보관한다.
///
/// 로그인한 사용자는 [cloud](Firestore)에, 로그인하지 않은 게스트(`guest`)는 이 기기에 저장한다.
/// 앵무새는 기본 문장과 이 저장소의 문장 중 루틴이 켜진 것만 말한다.
/// 루틴 on/off와 말하기·연습 횟수는 [SentenceActivityStore]가 같은 id로 관리한다.
class MySentenceStore {
  MySentenceStore._();

  /// 로그인한 사용자의 문장을 보관하는 서버 저장소. 앱을 시작할 때 연결한다.
  /// 비어 있으면 모든 계정이 이 기기에 저장한다.
  static SentenceCloudStore? cloud;

  static bool _useCloud(String accountId) =>
      // 판단은 user.dart 한 곳에 있다(반복 125).
      cloud != null && isCloudAccountId(accountId);

  static String _key(String accountId) => 'parrokit.my_sentences.v1.$accountId';

  static String idFor(String language, String text) =>
      'my-$language-${text.trim().hashCode.toUnsigned(32)}';

  static Future<List<DefaultConversationSentence>> load(
    String accountId,
  ) async {
    if (_useCloud(accountId)) return cloud!.load(accountId);
    // 읽는 머리는 json_list_prefs.dart 한 곳에 있다(반복 114).
    return loadJsonListFromPrefs(
      _key(accountId),
      (item) => item is Map<String, dynamic> && _isValid(item)
          ? _fromJson(item)
          : null,
    );
  }

  /// 서버를 기다리지 않고 이 기기에 있는 것만 읽는다. 화면을 먼저 채우고
  /// 싶을 때 [load]보다 앞서 부른다. 로그인한 계정이면 받아 둔 것(없거나 못
  /// 읽으면 빈 목록), 아니면 [load]와 같다.
  static Future<List<DefaultConversationSentence>> loadCached(
    String accountId,
  ) async {
    if (!_useCloud(accountId)) return load(accountId);
    try {
      return await cloud!.loadCached(accountId);
    } catch (_) {
      return const [];
    }
  }

  /// 적기 전에 겹치는지 볼 때나, 눌렀으니 바로 무엇이 떠야 할 때 쓴다. 서버가
  /// 1초 안에 답하지 않으면 이 기기에 받아 둔 것으로 본다([checkCloudSoon]).
  static Future<List<DefaultConversationSentence>> loadSoon(
    String accountId,
  ) =>
      _useCloud(accountId)
          ? checkCloudSoon(
              cloud!.load(accountId), () => cloud!.loadCached(accountId))
          : load(accountId);

  /// 화면에 보일 목록. 서버 답이 늦으면 받아 둔 것을 먼저 내준다
  /// ([loadCloudInSteps]). 아직 아무것도 안 보이는 화면은 [empty]로 바로 받는다.
  static Stream<List<DefaultConversationSentence>> loadInSteps(
    String accountId, {
    bool empty = false,
  }) =>
      _useCloud(accountId)
          ? loadCloudInSteps(
              cloud!.loadSure(accountId), () => loadCached(accountId),
              wait: empty ? Duration.zero : cloudCheckWait)
          : Stream.fromFuture(load(accountId));

  /// 이 계정에 문장이 정말 하나도 없는지. 서버에 묻지 못했으면 null -
  /// '없다'와 '모른다'를 가려야 하는 곳(처음 온 사람 안내)에서 쓴다.
  static Future<bool?> confirmedEmpty(String accountId) async {
    if (!_useCloud(accountId)) return (await load(accountId)).isEmpty;
    try {
      return await cloud!
          .isEmptyOnServer(accountId)
          .timeout(const Duration(seconds: 8));
    } catch (_) {
      return null;
    }
  }

  static Future<List<DefaultConversationSentence>> loadFor(
    String accountId,
    String language,
  ) async {
    final all = await load(accountId);
    return all.where((s) => s.language == language).toList(growable: false);
  }

  /// 같은 언어의 같은 문장을 찾는다. 없으면 null.
  static Future<DefaultConversationSentence?> findByText(
    String accountId,
    String language,
    String text,
  ) async {
    final trimmed = text.trim();
    // 방금 담은 문장도 이걸로 찾는다. 이 기기에 적은 것은 답을 기다리지 않아도 있다.
    for (final item in await loadSoon(accountId)) {
      if (item.language != language) continue;
      if (item.text.trim() == trimmed) return item;
    }
    return null;
  }

  /// 같은 언어에 같은 문장이 이미 있으면 추가하지 않고 false를 돌려준다.
  /// 그 언어에 같은 문장이 이미 있으면 그 문장([sameSentenceKey]). 글자까지 똑같은
  /// 것을 먼저 고른다. [exceptId]는 견주지 않는다.
  static Future<DefaultConversationSentence?> findSame(
    String accountId, {
    required String language,
    required String text,
    String? exceptId,
  }) async {
    final typed = tidyPastedText(text);
    final key = sameSentenceKey(typed);
    if (key.isEmpty) return null;
    DefaultConversationSentence? close;
    for (final item in await loadSoon(accountId)) {
      if (item.language != language || item.id == exceptId) continue;
      if (item.text.trim() == typed) return item;
      if (close == null && sameSentenceKey(item.text) == key) close = item;
    }
    return close;
  }

  static Future<bool> add(
    String accountId, {
    required String language,
    required String text,
    String translation = '',
    String pronunciation = '',
    String topic = '내 문장',
    String author = '',
    String authorId = '',
    String sourceSharedId = '',
  }) async {
    // 다른 앱에서 붙여 넣은 글은 줄바꿈이 섞여 온다. 한 줄로 다듬어 넣는다.
    final trimmed = tidyPastedText(text);
    translation = tidyPastedText(translation);
    pronunciation = tidyPronunciation(pronunciation, language);
    if (trimmed.isEmpty) return false;
    if (_useCloud(accountId)) {
      final added = await cloud!.add(
        accountId,
        language: language,
        text: trimmed,
        translation: translation,
        pronunciation: pronunciation,
        topic: topic,
        author: author,
        authorId: authorId,
        sourceSharedId: sourceSharedId,
      );
      if (added) SentenceActivityStore.revision.value++;
      return added;
    }
    final id = idFor(language, trimmed);
    final all = await load(accountId);
    if (all.any((s) => s.id == id)) return false;
    all.add(DefaultConversationSentence(
      id: id,
      language: language,
      text: trimmed,
      translation: translation.trim(),
      pronunciation: pronunciation.trim(),
      topic: topic,
      author: author.trim(),
      addedAt: DateTime.now(),
    ));
    await _save(accountId, all);
    return true;
  }

  /// 여러 문장을 한꺼번에 넣는다(파일·백업 불러오기). 넣은 수를 돌려준다.
  ///
  /// [items]의 id는 보지 않는다. 같은 언어에 같은 문장이 이미 있거나 파일
  /// 안에서 겹치면 건너뛴다. [add]를 문장마다 부르면 그때마다 내 문장을 모두
  /// 다시 읽어서, 많이 모은 사람의 파일은 몇 분이 걸렸다.
  static Future<int> addMany(
    String accountId,
    List<DefaultConversationSentence> items,
  ) async {
    if (items.isEmpty) return 0;
    items = [for (final item in items) _tidied(item)];
    if (_useCloud(accountId)) {
      final added = await cloud!.addMany(accountId, items);
      if (added > 0) SentenceActivityStore.revision.value++;
      return added;
    }
    return (await _addOnDevice(accountId, items)).nonNulls.length;
  }

  /// 나눠 넣는 동안 겹치는지 볼 목록([addPart]). 한 번만 읽는다.
  static Future<Set<String>> keysNow(String accountId) async => {
        for (final s in await loadSoon(accountId)) _keyOf(s.language, s.text),
      };

  /// 문장 가져오기가 파일을 나눠 넣을 때 쓴다. 넣은 문장의 id를 [items]와 같은
  /// 차례로 돌려주고, 이미 있어 넘긴 것은 null이다. 넣은 것은 [seen]에 더한다.
  ///
  /// [add]를 문장마다 부르면 그때마다 내 문장을 서버에서 모두 다시 읽어, 문장이
  /// 358개인 사람이 30개를 가져오는 데 18초가 걸렸다(손님 눈 목록 37 '레2',
  /// 12-26). 여기서는 [SentenceActivityStore.revision]도 올리지 않는다 - 다
  /// 넣고 부르는 쪽이 한 번 올린다.
  static Future<List<String?>> addPart(
    String accountId,
    List<DefaultConversationSentence> items,
    Set<String> seen,
  ) async {
    items = [for (final item in items) _tidied(item)];
    if (!_useCloud(accountId)) return _addOnDevice(accountId, items);
    final freshKeys = <String>{};
    final fresh = [
      for (final item in items)
        if (item.text.trim().isNotEmpty &&
            !seen.contains(_keyOf(item.language, item.text)) &&
            freshKeys.add(_keyOf(item.language, item.text)))
          item,
    ];
    // 조금씩 넣으니 하나 넣을 때만큼만 기다린다. 묶음의 10초를 다 기다리면
    // 인터넷이 없을 때 세 문장에 12초가 걸렸다. 적은 것은 이미 이 기기에 있다.
    final ids = await cloud!.putAll(accountId, fresh, wait: cloudWriteWait);
    seen.addAll(freshKeys);
    final idOf = Map.identity()..addAll(Map.fromIterables(fresh, ids));
    return [for (final item in items) idOf[item] as String?];
  }

  static String _keyOf(String language, String text) =>
      '$language|${text.trim()}';

  /// 다른 앱에서 붙여 넣은 글은 줄바꿈이 섞여 온다. 한 줄로 다듬는다.
  static DefaultConversationSentence _tidied(
          DefaultConversationSentence item) =>
      DefaultConversationSentence(
        id: item.id,
        language: item.language,
        text: tidyPastedText(item.text),
        translation: tidyPastedText(item.translation),
        pronunciation: tidyPronunciation(item.pronunciation, item.language),
        topic: item.topic,
        author: item.author,
        authorId: item.authorId,
        sourceSharedId: item.sourceSharedId,
      );

  /// 이 기기에 넣는다. 넣은 문장의 id를 같은 차례로 돌려주고, 이미 있으면 null.
  static Future<List<String?>> _addOnDevice(
    String accountId,
    List<DefaultConversationSentence> items,
  ) async {
    final all = await load(accountId);
    final ids = {for (final s in all) s.id};
    final now = DateTime.now();
    final added = <String?>[];
    for (final item in items) {
      final trimmed = item.text.trim();
      final id = idFor(item.language, trimmed);
      if (trimmed.isEmpty || !ids.add(id)) {
        added.add(null);
        continue;
      }
      all.add(DefaultConversationSentence(
        id: id,
        language: item.language,
        text: trimmed,
        translation: item.translation.trim(),
        pronunciation: item.pronunciation.trim(),
        topic: item.topic,
        author: item.author.trim(),
        // 넣은 차례가 남게 조금씩 뒤로 둔다.
        addedAt: now.add(Duration(microseconds: added.length)),
      ));
      added.add(id);
    }
    if (added.nonNulls.isNotEmpty) await _save(accountId, all);
    return added;
  }

  /// 저장해 둔 문장을 고친다(5차, 사용자 요청).
  ///
  /// id는 그대로 두므로 연습 기록·루틴 켜짐·친밀도가 따라온다. 같은 언어에
  /// 같은 문장이 이미 있으면 고치지 않고 false를 돌려준다.
  ///
  /// [language]를 주면 그 언어로 옮긴다(6차 반복 71, 사용자 요청). 보던 언어
  /// 탭으로 저장되므로 엉뚱한 언어에 들어간 문장을 옮길 길이 없었다. 단어
  /// 쪽과 같은 결로 맞춘다: **id는 그대로 둔다**(기록이 id에 묶여 있다),
  /// 아는 언어가 아니면 옮기지 않고, 옮기려는 언어에 같은 문장이 있으면
  /// 막는다.
  ///
  /// [from]은 고치기 창을 열 때 보이던 문장이다. 주면 거기서 **바뀐 칸만** 적고
  /// 나머지는 지금 저장된 것을 둔다. 창을 연 채로 다른 기기에서 뜻을 고치면,
  /// 여기서 발음만 고쳐도 옛 뜻으로 되돌아갔다(손님 눈 목록 40 '아3', 12-26).
  ///
  /// [topic]을 주지 않으면 주제는 그대로 둔다.
  static Future<bool> update(
    String accountId,
    String id, {
    DefaultConversationSentence? from,
    required String text,
    required String language,
    String pronunciation = '',
    String translation = '',
    String? topic,
  }) async {
    var trimmed = tidyPastedText(text);
    translation = tidyPastedText(translation);
    pronunciation = tidyPronunciation(pronunciation, language);
    if (trimmed.isEmpty) return false;

    final all = await loadSoon(accountId);
    final index = all.indexWhere((s) => s.id == id);
    if (index < 0) return false;
    final before = all[index];
    // 아는 언어가 아니면 옮기지 않는다. 목록·연습이 모두 이 값으로 고른다.
    var target = knownLearningLanguage(language) ? language : before.language;
    final newText = from == null || trimmed != tidyPastedText(from.text);
    final newSound = from == null ||
        pronunciation != tidyPronunciation(from.pronunciation, language);
    final newMeaning =
        from == null || translation != tidyPastedText(from.translation);
    final newLanguage = from == null || target != from.language;
    final newTopic = topic != null && (from == null || topic != from.topic);
    if (!newText) trimmed = before.text.trim();
    if (!newSound) pronunciation = before.pronunciation;
    if (!newMeaning) translation = before.translation;
    if (!newLanguage) target = before.language;
    final duplicated = all.any(
        (s) => s.id != id && s.language == target && s.text.trim() == trimmed);
    if (duplicated) return false;

    if (_useCloud(accountId)) {
      await cloud!.update(
        id,
        text: newText ? trimmed : null,
        language: newLanguage ? target : null,
        pronunciation: newSound ? pronunciation : null,
        translation: newMeaning ? translation : null,
        topic: newTopic ? topic : null,
      );
      await _wordsFollow(accountId, [(before, trimmed, translation)]);
      SentenceActivityStore.revision.value++;
      // 공개한 문장이면 둘러보기에 보이는 글도 같이 바뀐다.
      SharedSentenceRepository.revision.value++;
      return true;
    }

    all[index] = DefaultConversationSentence(
      id: before.id,
      language: target,
      text: trimmed,
      translation: translation.trim(),
      pronunciation: pronunciation.trim(),
      topic: newTopic ? topic : before.topic,
      author: before.author,
      addedAt: before.addedAt,
    );
    await _save(accountId, all);
    await _wordsFollow(accountId, [(before, trimmed, translation)]);
    return true;
  }

  /// 고친 문장에서 담은 단어의 예문도 같이 고친다.
  static Future<void> _wordsFollow(
    String accountId,
    Iterable<(DefaultConversationSentence before, String text, String meaning)>
        edits,
  ) =>
      MyWordStore.followSentences(accountId, {
        for (final (before, text, meaning) in edits)
          if (text != before.text || meaning != before.translation)
            before.id: (
              before: WordExample(
                  text: before.text, translation: before.translation),
              after: WordExample(text: text, translation: meaning),
            ),
      });

  /// 여러 문장의 주제를 한꺼번에 바꾼다. [topics]는 문장 id와 새 주제다. 바꾼
  /// id를 돌려준다.
  static Future<Set<String>> setTopics(
    String accountId,
    Map<String, String> topics,
  ) async {
    if (topics.isEmpty) return {};
    final changed = await updateMany(accountId, {
      for (final MapEntry(key: id, value: topic) in topics.entries)
        id: SentenceChange(topic: topic),
    });
    if (_useCloud(accountId)) notifyUpdated();
    return changed;
  }

  /// 여러 문장을 한꺼번에 고친다. [changes]는 문장 id와 바꿀 칸이다. 바꾼 id를
  /// 돌려준다. 같은 문장이 되는지는 부르는 쪽이 본다([planImportEdits]).
  ///
  /// 나눠 부를 수 있게 [notifyUpdated]는 부르지 않는다. 다 고친 뒤 한 번 부른다.
  static Future<Set<String>> updateMany(
    String accountId,
    Map<String, SentenceChange> changes,
  ) async {
    if (changes.isEmpty) return {};
    // 주제만 바꿀 때는 단어 예문이 바뀌지 않으니 읽지 않는다.
    final rewrites = changes.values
        .any((change) => change.text != null || change.translation != null);
    final before = {
      if (rewrites)
        for (final s in await loadSoon(accountId))
          if (changes.containsKey(s.id)) s.id: s,
    };
    final changed = await _updateMany(accountId, changes);
    await _wordsFollow(accountId, [
      for (final id in changed)
        if (before[id] case final s?)
          (
            s,
            changes[id]!.text ?? s.text,
            changes[id]!.translation ?? s.translation,
          ),
    ]);
    return changed;
  }

  static Future<Set<String>> _updateMany(
    String accountId,
    Map<String, SentenceChange> changes,
  ) async {
    if (_useCloud(accountId)) return cloud!.updateMany(changes);
    final all = await load(accountId);
    final changed = <String>{};
    for (final (index, s) in all.indexed) {
      final change = changes[s.id];
      if (change == null) continue;
      changed.add(s.id);
      all[index] = change.applyTo(s);
    }
    if (changed.isNotEmpty) await _save(accountId, all);
    return changed;
  }

  /// 목록과 홈이 다시 읽게 한다. 공개한 문장이면 둘러보기도 같이 바뀐다.
  static void notifyUpdated() {
    SentenceActivityStore.revision.value++;
    SharedSentenceRepository.revision.value++;
  }

  /// 지금 둘러보기에 공개 중인 문장 id들. 기기에만 두는 게스트는 없다
  /// (공개는 로그인해야 한다).
  static Future<Set<String>> publishedIds(String accountId) async {
    if (!_useCloud(accountId)) return <String>{};
    return cloud!.publishedIds(accountId);
  }

  /// 이 문장이 지금 둘러보기에 공개돼 있는지. 못 읽으면 아니라고 본다.
  static Future<bool> isPublished(String accountId, String id) async {
    try {
      return (await publishedIds(accountId)).contains(id);
    } catch (_) {
      return false;
    }
  }

  static Future<void> remove(String accountId, String id) async {
    if (_useCloud(accountId)) {
      await cloud!.remove(id);
      SentenceActivityStore.revision.value++;
      // 내가 공개한 문장이면 같은 문서가 지워져서 둘러보기에서도 사라진다.
      SharedSentenceRepository.revision.value++;
      return;
    }
    final all = await load(accountId);
    final next = all.where((s) => s.id != id).toList();
    if (next.length == all.length) return;
    await _save(accountId, next);
  }

  /// 방금 [remove]로 지운 문장을 있던 자리에 되돌린다(12-26). 연습 기록·메모·
  /// 친밀도는 지울 때 함께 지우지 않고 id에 묶어 두므로, 같은 id로 돌아오면
  /// 그대로 이어진다. 그사이 같은 문장을 다시 넣었으면 아무것도 하지 않는다.
  static Future<void> restore(
    String accountId,
    DefaultConversationSentence sentence,
  ) async {
    final all = await loadSoon(accountId);
    final text = sentence.text.trim();
    if (all.any((s) =>
        s.id == sentence.id ||
        (s.language == sentence.language && s.text.trim() == text))) {
      return;
    }
    if (_useCloud(accountId)) {
      await cloud!.restore(accountId, sentence);
      SentenceActivityStore.revision.value++;
      return;
    }
    final addedAt = sentence.addedAt;
    final later = addedAt == null
        ? -1
        : all.indexWhere((s) => s.addedAt?.isAfter(addedAt) ?? false);
    all.insert(later < 0 ? all.length : later, sentence);
    await _save(accountId, all);
  }

  /// 여러 문장을 한꺼번에 지운다. 지운 id를 돌려준다.
  ///
  /// 파일로 수백 개를 잘못 들여오면 하나씩 밀어서 지우는 길뿐이었다(손님 눈
  /// 목록 36 '데2', 12-26).
  static Future<Set<String>> removeMany(
    String accountId,
    Set<String> ids,
  ) async {
    if (ids.isEmpty) return {};
    if (_useCloud(accountId)) {
      final removed = await cloud!.removeMany(ids);
      SentenceActivityStore.revision.value++;
      SharedSentenceRepository.revision.value++;
      return removed;
    }
    final all = await load(accountId);
    final removed = {
      for (final s in all)
        if (ids.contains(s.id)) s.id,
    };
    if (removed.isNotEmpty) {
      await _save(
          accountId, all.where((s) => !removed.contains(s.id)).toList());
    }
    return removed;
  }

  /// [removeMany]로 지운 문장을 [restore]처럼 되돌린다.
  static Future<void> restoreMany(
    String accountId,
    List<DefaultConversationSentence> sentences,
  ) async {
    String keyOf(DefaultConversationSentence s) => _keyOf(s.language, s.text);
    final all = await loadSoon(accountId);
    final ids = {for (final s in all) s.id};
    final keys = {for (final s in all) keyOf(s)};
    final missing = [
      for (final s in sentences)
        if (!ids.contains(s.id) && !keys.contains(keyOf(s))) s,
    ];
    if (missing.isEmpty) return;
    if (_useCloud(accountId)) {
      try {
        await cloud!.restoreMany(accountId, missing);
      } finally {
        SentenceActivityStore.revision.value++;
      }
      return;
    }
    // 넣은 때를 모르는 오래된 문장은 맨 앞에 둔다. 목록은 넣은 차례다.
    final old = DateTime.fromMillisecondsSinceEpoch(0);
    final merged = [...all, ...missing].indexed.toList()
      ..sort((a, b) {
        final byTime = (a.$2.addedAt ?? old).compareTo(b.$2.addedAt ?? old);
        return byTime != 0 ? byTime : a.$1.compareTo(b.$1);
      });
    await _save(accountId, [for (final (_, s) in merged) s]);
  }

  static Future<void> _save(
    String accountId,
    List<DefaultConversationSentence> sentences,
  ) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(
      _key(accountId),
      jsonEncode([for (final s in sentences) _toJson(s)]),
    );
    // 앵무새와 목록 화면이 같은 신호로 다시 읽는다.
    SentenceActivityStore.revision.value++;
  }

  static bool _isValid(Map<String, dynamic> json) =>
      json['id'] is String &&
      json['language'] is String &&
      json['text'] is String &&
      (json['text'] as String).trim().isNotEmpty;

  static Map<String, Object> _toJson(DefaultConversationSentence s) => {
        if (s.addedAt != null) 'addedAt': s.addedAt!.millisecondsSinceEpoch,
        'id': s.id,
        'language': s.language,
        'text': s.text,
        'translation': s.translation,
        'pronunciation': s.pronunciation,
        'topic': s.topic,
        if (s.author.isNotEmpty) 'author': s.author,
      };

  static DefaultConversationSentence _fromJson(Map<String, dynamic> json) =>
      DefaultConversationSentence(
        id: json['id'] as String,
        language: json['language'] as String,
        text: json['text'] as String,
        translation: json['translation'] as String? ?? '',
        pronunciation: json['pronunciation'] as String? ?? '',
        topic: json['topic'] as String? ?? '내 문장',
        author: json['author'] as String? ?? '',
        addedAt: switch (json['addedAt']) {
          final num ms => DateTime.fromMillisecondsSinceEpoch(ms.toInt()),
          _ => null,
        },
      );
}
