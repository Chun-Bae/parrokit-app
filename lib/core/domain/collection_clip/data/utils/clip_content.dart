import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:drift/drift.dart';
import 'package:flutter/foundation.dart';

import 'package:parrokit/data/local/app_database.dart';

/// 클립에서 사용자가 고칠 수 있는 것: 제목·길이·폴더·자막·태그.
///
/// 서버에 백업한 클립을 고치면 기기 DB에만 적었다. 다른 기기에는 끝내 안 가고,
/// 새 폰에서는 고치기 전 것이 나왔다(손님 눈 목록 40 '아3', 12-26). 고친 칸만
/// 골라 보내고 받으려고 기기 것과 서버 것을 같은 모양으로 읽는다.
class ClipContent {
  const ClipContent({
    required this.title,
    required this.durationMs,
    required this.folder,
    required this.folderRemoteId,
    required this.segments,
    required this.tags,
  });

  /// 폴더 없이 받은 클립을 넣어 두는 폴더. 서버에는 '폴더 없음'으로 적는다.
  static const uncategorized = '미분류';

  /// 이 기기에서 고친 때(서버 시계). 이 칸이 없는 문서는 올린 뒤 아무도 고친
  /// 것을 보내지 않은 문서다. `updatedAt`은 올릴 때도 적혀서 가를 수 없다.
  static const editedAtField = 'editedAt';

  final String title;
  final int durationMs;

  /// 폴더 이름. 없으면 ''.
  final String folder;
  final String? folderRemoteId;
  final List<Map<String, Object>> segments;
  final Set<String> tags;

  factory ClipContent.fromServer(Map<String, dynamic> data) {
    final folder = (data['collectionName'] as String?)?.trim() ?? '';
    final rawSegments = data['segments'];
    final rawTags = data['tags'];
    return ClipContent(
      title: (data['title'] as String?) ?? '제목 없음',
      durationMs: (data['durationMs'] as num?)?.toInt() ?? 0,
      folder: folder == uncategorized ? '' : folder,
      folderRemoteId: data['collectionRemoteId'] as String?,
      segments: _sorted([
        if (rawSegments is List)
          for (final raw in rawSegments)
            if (raw is Map)
              {
                'startMs': (raw['startMs'] as num?)?.toInt() ?? 0,
                'endMs': (raw['endMs'] as num?)?.toInt() ?? 0,
                'original': (raw['original'] as String?) ?? '',
                'pron': (raw['pron'] as String?) ?? '',
                'trans': (raw['trans'] as String?) ?? '',
              },
      ]),
      tags: {
        if (rawTags is List)
          for (final raw in rawTags)
            if (raw is String && raw.isNotEmpty) raw,
      },
    );
  }

  /// 이 기기에 적힌 [clipId] 클립. 없으면 null.
  static Future<ClipContent?> onDevice(AppDatabase db, int clipId) async {
    final clip = await (db.select(db.clips)..where((c) => c.id.equals(clipId)))
        .getSingleOrNull();
    if (clip == null) return null;
    final collectionId = clip.collectionId;
    final folder = collectionId == null
        ? null
        : await db.collectionsDao.findById(collectionId);
    final name = folder?.name.trim() ?? '';
    final segments = await (db.select(db.segments)
          ..where((s) => s.clipId.equals(clipId)))
        .get();
    final tags = await (db.select(db.tags).join([
      innerJoin(db.clipTags, db.clipTags.tagId.equalsExp(db.tags.id)),
    ])
          ..where(db.clipTags.clipId.equals(clipId)))
        .get();
    return ClipContent(
      title: clip.title,
      durationMs: clip.durationMs,
      folder: name == uncategorized ? '' : name,
      folderRemoteId: name == uncategorized ? null : folder?.remoteId,
      segments: _sorted([
        for (final s in segments)
          {
            'startMs': s.startMs,
            'endMs': s.endMs,
            'original': s.original,
            'pron': s.pron,
            'trans': s.trans,
          },
      ]),
      tags: {
        for (final row in tags)
          if (row.readTable(db.tags).name.isNotEmpty)
            row.readTable(db.tags).name,
      },
    );
  }

  static List<Map<String, Object>> _sorted(List<Map<String, Object>> list) =>
      list
        ..sort((a, b) {
          for (final key in const ['startMs', 'endMs']) {
            final order = (a[key]! as int).compareTo(b[key]! as int);
            if (order != 0) return order;
          }
          for (final key in const ['original', 'pron', 'trans']) {
            final order = (a[key]! as String).compareTo(b[key]! as String);
            if (order != 0) return order;
          }
          return 0;
        });

  bool sameFolder(ClipContent other) {
    if (folder == other.folder) return true;
    // 폴더 이름만 바뀐 것이다. 이름은 폴더 문서가 따로 맞춘다.
    final id = folderRemoteId ?? '';
    return id.isNotEmpty && id == other.folderRemoteId;
  }

  bool sameSegments(ClipContent other) =>
      segments.length == other.segments.length &&
      Iterable<int>.generate(segments.length)
          .every((i) => mapEquals(segments[i], other.segments[i]));

  bool sameTags(ClipContent other) => setEquals(tags, other.tags);

  /// [before]와 달라진 칸만 서버에 적을 꼴로. 같으면 빈 맵이다.
  ///
  /// 통째로 보내면 폰에서 제목을, 태블릿에서 태그를 고쳤을 때 나중 것이 앞의
  /// 것을 되돌린다.
  Map<String, Object> changesFrom(ClipContent before) => {
        if (title != before.title) 'title': title,
        if (durationMs != before.durationMs) 'durationMs': durationMs,
        if (!sameFolder(before)) ...{
          'collectionName': folder.isEmpty ? FieldValue.delete() : folder,
          'collectionRemoteId': folderRemoteId ?? FieldValue.delete(),
        },
        if (!sameSegments(before)) 'segments': segments,
        if (!sameTags(before)) 'tags': tags.toList()..sort(),
      };

  /// 서버에서 **마지막으로 고친 때**. 고친 적이 없으면 null.
  static DateTime? editedAt(Map<String, dynamic> data) =>
      _time(data[editedAtField]);

  /// 이 문서를 받았다고 적어 둘 때. 기기 시계가 틀려도 되게 서버 시계를 쓴다.
  static DateTime? serverTime(Map<String, dynamic> data) =>
      editedAt(data) ?? _time(data['updatedAt']);

  static DateTime? _time(Object? raw) => raw is Timestamp ? raw.toDate() : null;
}
