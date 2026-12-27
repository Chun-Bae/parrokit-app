// lib/data/models/post.dart
import 'package:parrokit/core/content/kst_day.dart';
import 'package:parrokit/data/models/vote_option.dart';

/// 글과 댓글이 **어느 게시판 것인지** 적는 칸(정리 잡 반복 144).
///
/// 값은 `'board'`·`'vote'`·`'question'` 셋이다. 이 칸 하나가 목록을 가른다.
///
/// 어긋나면 **조용하다.**
/// - 읽는 쪽은 `.where(postTypeField, ...)`로 **조회**한다(게시판 목록,
///   내가 쓴 글, 활동 목록). Firestore의 `where`는 그 칸이 없는 문서를
///   **안 돌려준다** - 쓰는 쪽이 이름을 바꾸면 **목록이 통째로 빈다**.
///   글은 멀쩡히 올라갔는데 어디에도 안 보인다
/// - 읽을 때 칸이 없으면 `'board'`로 본다 - 이름이 어긋나면 **투표·질문이
///   전부 게시판 글로** 보인다
///
/// 알림 문서는 같은 뜻을 `boardType`이라는 **다른 이름**으로 적는다
/// (`community_notification_model.dart`). 둘을 섞지 않는다.
const String postTypeField = 'postType';

/// 글·댓글을 쓴 사람(정리 잡 반복 158).
///
/// **보안 규칙이 이 이름으로 막는다** - 글·댓글을 만들 때
/// `request.resource.data.authorId == request.auth.uid`, 고치고 지울 때
/// `resource.data.authorId == request.auth.uid`. 앱이 다른 이름으로 쓰면 **글쓰기
/// 자체가 막힌다.** 활동의 '내가 쓴 글·댓글'도 이 칸으로 거른다.
///
/// 공개 문장 문서에도 같은 이름의 칸이 있지만 **다른 문서**라 여기 값과 묶지
/// 않는다(`sentence_cloud_store.dart`).
const String authorIdField = 'authorId';

/// 게시판 종류 값 셋(정리 잡 반복 145).
///
/// `postTypeField`에 들어가는 값이고, **조회에도 그대로 들어간다**
/// (`.where(postTypeField, isEqualTo: ...)`). 오타 하나면 목록이 조용히
/// 빈다 - 터지지 않는다.
///
/// 읽을 때 칸이 없으면 [boardPostType]으로 본다. 옛 글(칸이 없던 시절)이
/// 게시판 목록에 그대로 남게 하려는 것이라, **이 기울기를 바꾸면 옛 글이
/// 사라진다.**
///
/// 아직 화면·provider 여럿이 이 값을 손으로 적는다. 한 번에 못 옮겨서
/// 저장·조회 길부터 꿰는 중이다(`refactor-notes.md` 반복 145).
const String boardPostType = 'board';
const String votePostType = 'vote';
const String questionPostType = 'question';

/// 질문 상태 값 셋(정리 잡 반복 406). `questionStatus` 칸에 들어간다.
///
/// 서버(`functions/src/questions.ts`의 채택·마감)도 **같은 글자**를 쓴다.
/// 오타 하나면 그 화면만 조용히 틀린다 - 필터가 비거나, 채택한 질문에
/// 답변 단추가 다시 뜬다. 값을 바꾸면 옛 글을 못 읽는다.
///
/// 읽을 때 칸이 없으면 [questionWaiting]으로 본다.
const String questionWaiting = 'waiting';
const String questionResolved = 'resolved';
const String questionExpired = 'expired';

class Post {
  final String id;
  final String postType;
  final String category;
  final String? targetLanguage;
  final String title;
  final String content;
  final List<String> tags;
  final String authorId;
  final String authorNickname;
  final String? authorAvatarUrl;
  final String snippet;
  final bool hasImage;
  final List<String> imageUrls;
  final int viewCount;
  final int likeCount;
  final int commentCount;
  final int scrapCount;
  final String status;
  final int reportCount;
  final DateTime? createdAt;
  final DateTime? updatedAt;
  final List<DateTime> editHistory;
  final List<VoteOption>? voteOptions;
  final DateTime? voteEndTime;

  // --- Q&A 전용 필드 ---
  final String
      questionStatus; // [questionWaiting]·[questionResolved]·[questionExpired]
  final String? acceptedCommentId;
  final int rewardCrackers;
  final DateTime? expireAt;

  const Post({
    required this.id,
    required this.postType,
    required this.category,
    this.targetLanguage,
    required this.title,
    required this.content,
    this.tags = const [],
    required this.authorId,
    required this.authorNickname,
    this.authorAvatarUrl,
    required this.snippet,
    this.hasImage = false,
    this.imageUrls = const [],
    this.viewCount = 0,
    this.likeCount = 0,
    this.commentCount = 0,
    this.scrapCount = 0,
    this.status = 'active',
    this.reportCount = 0,
    this.createdAt,
    this.updatedAt,
    this.editHistory = const [],
    this.voteOptions,
    this.voteEndTime,
    this.questionStatus = questionWaiting,
    this.acceptedCommentId,
    this.rewardCrackers = 0,
    this.expireAt,
  });

  Post copyWith({
    String? id,
    String? postType,
    String? category,
    String? targetLanguage,
    bool clearTargetLanguage = false,
    String? title,
    String? content,
    List<String>? tags,
    String? authorId,
    String? authorNickname,
    String? authorAvatarUrl,
    bool clearAuthorAvatarUrl = false,
    String? snippet,
    bool? hasImage,
    List<String>? imageUrls,
    int? viewCount,
    int? likeCount,
    int? commentCount,
    int? scrapCount,
    String? status,
    int? reportCount,
    DateTime? createdAt,
    DateTime? updatedAt,
    List<DateTime>? editHistory,
    List<VoteOption>? voteOptions,
    DateTime? voteEndTime,
    bool clearVoteEndTime = false,
    String? questionStatus,
    String? acceptedCommentId,
    bool clearAcceptedCommentId = false,
    int? rewardCrackers,
    DateTime? expireAt,
    bool clearExpireAt = false,
  }) {
    return Post(
      id: id ?? this.id,
      postType: postType ?? this.postType,
      category: category ?? this.category,
      targetLanguage:
          clearTargetLanguage ? null : (targetLanguage ?? this.targetLanguage),
      title: title ?? this.title,
      content: content ?? this.content,
      tags: tags ?? this.tags,
      authorId: authorId ?? this.authorId,
      authorNickname: authorNickname ?? this.authorNickname,
      authorAvatarUrl: clearAuthorAvatarUrl
          ? null
          : (authorAvatarUrl ?? this.authorAvatarUrl),
      snippet: snippet ?? this.snippet,
      hasImage: hasImage ?? this.hasImage,
      imageUrls: imageUrls ?? this.imageUrls,
      viewCount: viewCount ?? this.viewCount,
      likeCount: likeCount ?? this.likeCount,
      commentCount: commentCount ?? this.commentCount,
      scrapCount: scrapCount ?? this.scrapCount,
      status: status ?? this.status,
      reportCount: reportCount ?? this.reportCount,
      createdAt: createdAt ?? this.createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
      editHistory: editHistory ?? this.editHistory,
      voteOptions: voteOptions ?? this.voteOptions,
      voteEndTime: clearVoteEndTime ? null : (voteEndTime ?? this.voteEndTime),
      questionStatus: questionStatus ?? this.questionStatus,
      acceptedCommentId: clearAcceptedCommentId
          ? null
          : (acceptedCommentId ?? this.acceptedCommentId),
      rewardCrackers: rewardCrackers ?? this.rewardCrackers,
      expireAt: clearExpireAt ? null : (expireAt ?? this.expireAt),
    );
  }

  factory Post.fromJson(Map<String, dynamic> json) {
    return Post(
      id: json['id'] as String? ?? '',
      postType: json[postTypeField] as String? ?? boardPostType,
      category: json['category'] as String? ?? '',
      targetLanguage: json['targetLanguage'] as String?,
      title: json['title'] as String? ?? '',
      content: json['content'] as String? ?? '',
      tags:
          (json['tags'] as List<dynamic>?)?.map((e) => e.toString()).toList() ??
              [],
      authorId: json[authorIdField] as String? ?? '',
      authorNickname: json['authorNickname'] as String? ?? '',
      authorAvatarUrl: json['authorAvatarUrl'] as String?,
      snippet: json['snippet'] as String? ?? '',
      hasImage: json['hasImage'] as bool? ?? false,
      imageUrls: (json['imageUrls'] as List<dynamic>?)
              ?.map((e) => e.toString())
              .toList() ??
          [],
      viewCount: (json['viewCount'] as num?)?.toInt() ?? 0,
      likeCount: (json['likeCount'] as num?)?.toInt() ?? 0,
      commentCount: (json['commentCount'] as num?)?.toInt() ?? 0,
      scrapCount: (json['scrapCount'] as num?)?.toInt() ?? 0,
      status: json['status'] as String? ?? 'active',
      reportCount: (json['reportCount'] as num?)?.toInt() ?? 0,
      createdAt: _parseDateTime(json['createdAt']),
      updatedAt: _parseDateTime(json['updatedAt']),
      editHistory: (json['editHistory'] as List<dynamic>?)
              ?.map((e) => _parseDateTime(e))
              .whereType<DateTime>()
              .toList() ??
          [],
      voteOptions: (json['voteOptions'] as List<dynamic>?)
          ?.map((e) => VoteOption.fromJson(e as Map<String, dynamic>))
          .toList(),
      voteEndTime: _parseDateTime(json['voteEndTime']),
      questionStatus: json['questionStatus'] as String? ?? questionWaiting,
      acceptedCommentId: json['acceptedCommentId'] as String?,
      rewardCrackers: (json['rewardCrackers'] as num?)?.toInt() ?? 0,
      expireAt: _parseDateTime(json['expireAt']),
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      postTypeField: postType,
      'category': category,
      'targetLanguage': targetLanguage,
      'title': title,
      'content': content,
      'tags': tags,
      authorIdField: authorId,
      'authorNickname': authorNickname,
      'authorAvatarUrl': authorAvatarUrl,
      'snippet': snippet,
      'hasImage': hasImage,
      'imageUrls': imageUrls,
      'viewCount': viewCount,
      'likeCount': likeCount,
      'commentCount': commentCount,
      'scrapCount': scrapCount,
      'status': status,
      'reportCount': reportCount,
      'createdAt': createdAt == null ? null : kstStamp(createdAt!),
      'updatedAt': updatedAt == null ? null : kstStamp(updatedAt!),
      'editHistory': editHistory.map(kstStamp).toList(),
      if (voteOptions != null)
        'voteOptions': voteOptions!.map((e) => e.toJson()).toList(),
      if (voteEndTime != null)
        'voteEndTime': voteEndTime!.toUtc().toIso8601String(),
      'questionStatus': questionStatus,
      'acceptedCommentId': acceptedCommentId,
      'rewardCrackers': rewardCrackers,
      if (expireAt != null) 'expireAt': expireAt!.toIso8601String(),
    };
  }

  static DateTime? _parseDateTime(dynamic value) {
    if (value == null) return null;
    if (value is DateTime) return value;
    if (value is String) return parseKstStamp(value);
    if (value is num) return DateTime.fromMillisecondsSinceEpoch(value.toInt());
    return null;
  }
}
