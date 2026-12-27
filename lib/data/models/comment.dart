// lib/data/models/comment.dart
import 'package:parrokit/core/content/kst_day.dart';
import 'package:parrokit/data/models/post.dart';

/// 지운 댓글 자리에 **서버에 적어 두는** 글.
///
/// 댓글은 지우지 않고 `status`만 'deleted'로 바꾸고 이 글을 넣는다
/// (`firestore.rules`가 댓글 delete를 막는다). 전에는 이 글이 세 곳에
/// 손으로 적혀 있었다 - 서버에 쓰는 자리, 지운 직후 목록을 고치는 자리,
/// 가짜 글. 한 곳만 다듬으면 **지운 직후와 다시 읽은 뒤가 달라진다.**
///
/// 화면에 보이는 글은 이것이 아니라 `deletedCommentText`다. 화면은
/// `status == 'deleted'`만 보고 그 말을 쓴다. 이 글은 **이미 서버에 쌓여
/// 있는 값**이므로 바꾸면 옛 댓글과 어긋난다.
const String deletedCommentContent = '이 댓글은 삭제된 댓글입니다.';

/// 지운 댓글의 `status` 값.
const String deletedCommentStatus = 'deleted';

class Comment {
  final String id;
  final String authorId;
  final String authorNickname;
  final String? authorAvatarUrl;
  final String content;
  final String? parentId;
  final String? replyToNickname;
  final String postId;
  final String postType;
  final int likeCount;
  final String status;
  final bool isAccepted;
  final DateTime? createdAt;
  final DateTime? updatedAt;

  const Comment({
    required this.id,
    required this.authorId,
    required this.authorNickname,
    this.authorAvatarUrl,
    required this.content,
    this.parentId,
    this.replyToNickname,
    this.postId = '',
    this.postType = boardPostType,
    this.likeCount = 0,
    this.status = 'active',
    this.isAccepted = false,
    this.createdAt,
    this.updatedAt,
  });

  Comment copyWith({
    String? id,
    String? authorId,
    String? authorNickname,
    String? authorAvatarUrl,
    bool clearAuthorAvatarUrl = false,
    String? content,
    String? parentId,
    bool clearParentId = false,
    String? replyToNickname,
    bool clearReplyToNickname = false,
    String? postId,
    String? postType,
    int? likeCount,
    String? status,
    bool? isAccepted,
    DateTime? createdAt,
    DateTime? updatedAt,
  }) {
    return Comment(
      id: id ?? this.id,
      authorId: authorId ?? this.authorId,
      authorNickname: authorNickname ?? this.authorNickname,
      authorAvatarUrl: clearAuthorAvatarUrl
          ? null
          : (authorAvatarUrl ?? this.authorAvatarUrl),
      content: content ?? this.content,
      parentId: clearParentId ? null : (parentId ?? this.parentId),
      replyToNickname: clearReplyToNickname
          ? null
          : (replyToNickname ?? this.replyToNickname),
      postId: postId ?? this.postId,
      postType: postType ?? this.postType,
      likeCount: likeCount ?? this.likeCount,
      status: status ?? this.status,
      isAccepted: isAccepted ?? this.isAccepted,
      createdAt: createdAt ?? this.createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
    );
  }

  factory Comment.fromJson(Map<String, dynamic> json) {
    return Comment(
      id: json['id'] as String? ?? '',
      authorId: json[authorIdField] as String? ?? '',
      authorNickname: json['authorNickname'] as String? ?? '',
      authorAvatarUrl: json['authorAvatarUrl'] as String?,
      content: json['content'] as String? ?? '',
      parentId: json['parentId'] as String?,
      replyToNickname: json['replyToNickname'] as String?,
      postId: json['postId'] as String? ?? '',
      postType: json[postTypeField] as String? ?? boardPostType,
      likeCount: (json['likeCount'] as num?)?.toInt() ?? 0,
      status: json['status'] as String? ?? 'active',
      isAccepted: json['isAccepted'] as bool? ?? false,
      createdAt: _parseDateTime(json['createdAt']),
      updatedAt: _parseDateTime(json['updatedAt']),
    );
  }

  /// 지운 댓글인가.
  ///
  /// 전에는 화면 셋(게시판·투표·질문)이 저마다 `status == 'deleted'`를 손으로
  /// 적고 있었다. 5차 404가 **질문 화면만 그 검사를 빠뜨려** 지운 답변에
  /// 이름·시간·메뉴가 그대로 뜨고 서버가 넣어 둔 글이 보인 것이다.
  /// 묶어 두면 다음 화면이 또 빠뜨릴 자리가 없다.
  bool get isDeleted => status == deletedCommentStatus;

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      authorIdField: authorId,
      'authorNickname': authorNickname,
      'authorAvatarUrl': authorAvatarUrl,
      'content': content,
      'parentId': parentId,
      'replyToNickname': replyToNickname,
      'postId': postId,
      postTypeField: postType,
      'likeCount': likeCount,
      'status': status,
      'isAccepted': isAccepted,
      'createdAt': createdAt == null ? null : kstStamp(createdAt!),
      'updatedAt': updatedAt == null ? null : kstStamp(updatedAt!),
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
