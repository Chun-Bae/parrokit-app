import 'default_conversation_sentences.dart';
import 'learning_languages.dart';
import 'pasted_text.dart';
import 'pinyin.dart';
import 'sentence_topic_label.dart';
import 'sentence_transfer.dart';
import 'text_language.dart';

/// 저장한 문장에서 바꿀 칸. null인 칸은 그대로 둔다.
class SentenceChange {
  const SentenceChange({
    this.language,
    this.text,
    this.translation,
    this.pronunciation,
    this.topic,
  });

  final String? language;
  final String? text;
  final String? translation;
  final String? pronunciation;
  final String? topic;

  DefaultConversationSentence applyTo(DefaultConversationSentence s) =>
      DefaultConversationSentence(
        id: s.id,
        language: language ?? s.language,
        text: text ?? s.text,
        translation: translation ?? s.translation,
        pronunciation: pronunciation ?? s.pronunciation,
        topic: topic ?? s.topic,
        author: s.author,
        authorId: s.authorId,
        sourceSharedId: s.sourceSharedId,
        addedAt: s.addedAt,
      );
}

/// 파일의 한 줄이 이미 저장한 문장을 고치는 것일 때, 그 문장과 바뀌는 칸.
///
/// 전에는 문장이 같으면 '이미 있어요'로 빼 버려서 엑셀에서 채운 뜻이 말없이
/// 사라졌고, 문장을 고치면 고치기 전 것과 둘이 됐다(손님 눈 목록 44 '모3',
/// 12-27).
class SentenceImportEdit {
  const SentenceImportEdit(this.before, this.change, {required this.own});

  final DefaultConversationSentence before;
  final SentenceChange change;

  /// 이 계정에서 내보낸 파일의 줄인지. 관리 번호로 안다.
  final bool own;

  List<(String, String, String)> get _fields => [
        if (change.text case final v?) ('문장', before.text, v),
        if (change.translation case final v?) ('뜻', before.translation, v),
        if (change.pronunciation case final v?) ('발음', before.pronunciation, v),
        if (change.topic case final v?)
          ('주제', before.topic == myOwnSentenceTopic ? '' : before.topic, v),
        if (change.language case final v?) ('언어', before.language, v),
      ];

  /// 비어 있던 칸만 채우는지. 잃는 것이 없다.
  bool get onlyFills => _fields.every((field) => field.$2.trim().isEmpty);

  /// 처음부터 골라 둘지. 남이 만든 파일이 내가 적은 뜻을 덮으려 하면 고르지 않은
  /// 채로 보여 준다.
  bool get safe => own || onlyFills;

  /// 고치기 전으로 되돌리는 값.
  SentenceChange get undo => SentenceChange(
        language: change.language == null ? null : before.language,
        text: change.text == null ? null : before.text,
        translation: change.translation == null ? null : before.translation,
        pronunciation:
            change.pronunciation == null ? null : before.pronunciation,
        topic: change.topic == null ? null : before.topic,
      );

  /// 목록에 적는 말. 예: '뜻·주제 바꿈 · 곧 봐요 → 또 봐요'
  String get label {
    final fields = _fields;
    final (_, from, to) = fields.first;
    return '${fields.map((field) => field.$1).join('·')} '
        '${onlyFills ? '추가' : '바꿈'} · '
        '${from.trim().isEmpty ? to : '$from → $to'}';
  }
}

/// 파일에서 읽은 글을 저장할 모양으로 다듬는다. 저장할 때와 같게 다듬어야 이미
/// 있는 문장인지 맞게 가린다.
///
/// 언어 칸이 없는 파일은 보던 언어로 담았다. 영어를 보다가 일본어 목록을 가져오면
/// 모두 영어에 들어가, 하나씩 옮겨야 했다(12-26).
List<ImportedSentence> tidyImported(
  List<ImportedSentence> items, {
  required List<DefaultConversationSentence> saved,
  required String language,
}) {
  final byId = {for (final s in saved) s.id: s};
  final guessed =
      guessLanguages([for (final item in items) item.text], language: language);
  // 모르는 언어 이름을 그대로 담으면 어느 언어의 목록에도 안 나온다.
  String languageOf(int i, ImportedSentence item) =>
      learningLanguageNamed(item.language) ??
      byId[item.id]?.language ??
      guessed[i];
  return [
    for (final (i, item) in items.indexed)
      ImportedSentence(
        id: item.id,
        text: tidyPastedText(item.text),
        translation: tidyPastedText(item.translation),
        pronunciation:
            tidyPronunciation(item.pronunciation, languageOf(i, item)),
        topic: pickableSentenceTopics.contains(item.topic) ||
                item.topic == myOwnSentenceTopic
            ? item.topic
            : '',
        language: languageOf(i, item),
      ),
  ];
}

/// [items]의 몇 번째 줄이 저장한 문장([saved])을 고치는지. [tidyImported]를 거친
/// 것을 준다. 그대로이거나 새 문장인 줄은 없다.
///
/// 관리 번호가 같으면 문장을 고쳤어도 같은 문장으로 본다. 번호가 없으면 언어와
/// 문장이 똑같은 것을 찾는다. 빈 칸은 지우라는 뜻으로 보지 않는다 - 그 열이 없는
/// 파일도 많다.
Map<int, SentenceImportEdit> planImportEdits(
  List<ImportedSentence> items,
  List<DefaultConversationSentence> saved,
) {
  String key(String language, String text) => '$language\u0000${text.trim()}';
  final byId = {for (final s in saved) s.id: s};
  final byText = {for (final s in saved) key(s.language, s.text): s};
  final taken = <String>{};
  final found = <int, DefaultConversationSentence>{};
  // 문장이 똑같은 줄부터 짝짓는다. 줄을 복사해 새 문장을 적으면 번호가 같은 줄이
  // 둘이 되는데, 그때 원래 줄이 제 번호를 갖고 나머지는 새 문장이 된다.
  for (final (i, item) in items.indexed) {
    final same = byText[key(item.language, item.text)];
    if (same == null) continue;
    // 다른 문장과 같아지게 고친 줄은 이미 있는 문장이다.
    if (byId.containsKey(item.id) && item.id != same.id) continue;
    if (taken.add(same.id)) found[i] = same;
  }
  for (final (i, item) in items.indexed) {
    final own = byId[item.id];
    if (own == null || byText.containsKey(key(item.language, item.text))) {
      continue;
    }
    if (taken.add(own.id)) found[i] = own;
  }

  String? changed(String now, String before) =>
      now.isEmpty || now == before.trim() ? null : now;
  final edits = <int, SentenceImportEdit>{};
  for (final MapEntry(key: i, value: before) in found.entries) {
    final item = items[i];
    final change = SentenceChange(
      language: changed(item.language, before.language),
      text: changed(item.text, before.text),
      translation: changed(item.translation, before.translation),
      pronunciation: changed(item.pronunciation, before.pronunciation),
      topic: changed(item.topic, before.topic),
    );
    final edit = SentenceImportEdit(before, change, own: item.id == before.id);
    if (edit._fields.isNotEmpty) edits[i] = edit;
  }
  return edits;
}
