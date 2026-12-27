import 'dart:math';

import 'package:drift/drift.dart';

import 'package:parrokit/data/local/app_database.dart';

// 클립에 태그를 붙이는 일(정리 잡 반복 313).
//
// '이름으로 태그를 찾고 없으면 만들기'가 두 파일에(`clip_repository_impl`,
// `clip_remote_library_sync_datasource`) 똑같이, '클립에 붙이기(이미 붙었으면
// 그대로)'가 세 자리에(클립 만들기·고치기, 원격 목록 받기) 똑같이 있었다.
// 한 길만 겹침 무시(insertOrIgnore)를 빠뜨리면 같은 태그를 두 번 단 클립에서
// 그 길로 저장할 때만 넘어진다.

const _tagQueryChunk = 500;

/// 이름이 [name]인 태그 id. 없으면 만든다.
Future<int> ensureTagId(AppDatabase db, String name) async {
  final found = await (db.select(db.tags)..where((t) => t.name.equals(name)))
      .getSingleOrNull();
  if (found != null) return found.id;
  return db.into(db.tags).insert(TagsCompanion.insert(name: name));
}

/// [clipId] 클립에 이름이 [name]인 태그를 붙인다. 이미 붙어 있으면 그대로다.
Future<void> attachTagToClip(AppDatabase db, int clipId, String name) async {
  final tagId = await ensureTagId(db, name);
  await db.into(db.clipTags).insert(
        ClipTagsCompanion.insert(clipId: clipId, tagId: tagId),
        mode: InsertMode.insertOrIgnore,
      );
}

/// 클립마다 붙은 태그(정리 잡 반복 335). 태그가 없는 클립은 열쇠가 없다.
///
/// 목록에 띄울 클립 묶음을 만드는 세 곳(보관함 Provider, 목록 datasource,
/// 쇼츠)이 같은 조회를 글자까지 같게 따로 적고 있었다. 한 곳만 어긋나면 그
/// 화면에서만 클립의 태그가 안 보이거나 남의 클립 태그가 섞인다.
///
/// 클립 하나씩 묻지 않고 한 번에 읽는다. [clipIds]가 비면 묻지 않는다.
Future<Map<int, List<Tag>>> tagsByClipId(
  AppDatabase db,
  Iterable<int> clipIds,
) async {
  final tagsByClip = <int, List<Tag>>{};
  final ids = clipIds.toList();
  if (ids.isEmpty) return tagsByClip;

  final jt = db.clipTags;
  // SQLite 변수 개수 제한을 넘지 않게 나눠 묻는다(DbClipSegmentSource와 같게).
  for (var i = 0; i < ids.length; i += _tagQueryChunk) {
    final part = ids.sublist(i, min(i + _tagQueryChunk, ids.length));
    final rows = await (db.select(db.tags).join([
      innerJoin(jt, jt.tagId.equalsExp(db.tags.id)),
    ])
          ..where(jt.clipId.isIn(part)))
        .get();

    for (final row in rows) {
      final tag = row.readTable(db.tags);
      final ct = row.readTable(jt);
      tagsByClip.putIfAbsent(ct.clipId, () => []).add(tag);
    }
  }
  return tagsByClip;
}
