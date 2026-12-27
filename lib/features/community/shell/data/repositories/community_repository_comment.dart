part of 'community_repository.dart';

mixin CommunityRepositoryComment {
  FirebaseFirestore get _firestore;
  Future<void> _writeNow(void Function(Transaction transaction) write,
      {DocumentReference? on});
  Future<Map<String, String>> _getAuthorNicknames(Set<String> authorIds);

  Future<List<Comment>> getComments(String postId) async {
    try {
      final snapshot = await _firestore
          .collection('posts')
          .doc(postId)
          .collection(commentsCollection)
          .orderBy('createdAt', descending: false)
          .getList();

      final docs = snapshot.docs;
      final authorIds = <String>{};
      for (final doc in docs) {
        final data = doc.data();
        final authorId = data[authorIdField] as String?;
        if (authorId != null) {
          authorIds.add(authorId);
        }
      }

      final nicknames = await _getAuthorNicknames(authorIds);

      return docs.map((doc) {
        final data = doc.data();
        data['id'] = doc.id;
        final authorId = data[authorIdField] as String?;
        if (authorId != null && nicknames.containsKey(authorId)) {
          data['authorNickname'] = nicknames[authorId];
        }
        return Comment.fromJson(data);
      }).toList();
    } catch (e) {
      throw Exception('댓글을 불러오는데 실패했습니다: $e');
    }
  }

  Future<Comment> addComment(String postId, Comment comment) async {
    try {
      final docRef = _firestore
          .collection('posts')
          .doc(postId)
          .collection(commentsCollection)
          .doc();

      final now = await syncServerClock();
      final newComment =
          comment.copyWith(id: docRef.id, createdAt: now, updatedAt: now);

      // 댓글 문서 쓰기와 commentCount 올리기를 하나로 묶는다. 전에는 따로
      // 보내서, 댓글은 써지고 카운트 올리기가 실패하면 예외만 올라갔다.
      // 호출한 쪽은 "댓글 등록에 실패했습니다"를 띄우는데 댓글은 이미 올라가
      // 있어서, 사용자가 다시 쓰면 같은 댓글이 두 개 남았다.
      // 같은 파일의 toggleCommentLike도 이런 짝을 트랜잭션으로 묶고 있다.
      final postRef = _firestore.collection('posts').doc(postId);
      await _writeNow(on: postRef, (t) {
        t.set(docRef, newComment.toJson());
        t.update(postRef, {'commentCount': FieldValue.increment(1)});
      });

      return newComment;
    } catch (e) {
      throw Exception('댓글 등록에 실패했습니다: $e');
    }
  }

  /// 내 댓글의 글만 고친다(6차 반복 75, 사용자 요청).
  ///
  /// 전에는 고칠 길이 없어서, 오타를 바로잡으려면 지우고 다시 써야 했다.
  /// 그런데 지우기는 **흔적을 남긴다**(아래 deleteComment가 status만 바꾼다).
  /// 그래서 오타 하나에 '삭제된 댓글입니다'가 영구히 남고 좋아요 수도 잃었다.
  ///
  /// 규칙(firestore.rules의 comments)은 글쓴이에게
  /// `['status', 'content', 'updatedAt']`만 열어 준다. **글에 있는
  /// `editHistory`는 댓글에 쓸 수 없다** - 그래서 '(수정됨)' 표시는 못 붙인다.
  /// `updatedAt`으로 짐작하면 안 된다. 답변 채택도 그 칸을 건드리므로
  /// 채택된 답변이 고쳐진 것처럼 보인다.
  Future<void> updateComment(
    String postId,
    String commentId,
    String content,
  ) async {
    try {
      final commentRef = _firestore
          .collection('posts')
          .doc(postId)
          .collection(commentsCollection)
          .doc(commentId);
      await _writeNow(
          on: commentRef,
          (t) => t.update(commentRef, {
                'content': content,
                'updatedAt': kstStamp(serverNow()),
              }));
    } catch (e) {
      throw Exception('댓글 수정에 실패했습니다: $e');
    }
  }

  Future<void> deleteComment(String postId, String commentId) async {
    try {
      final commentRef = _firestore
          .collection('posts')
          .doc(postId)
          .collection(commentsCollection)
          .doc(commentId);
      await _writeNow(
          on: commentRef,
          (t) => t.update(commentRef, {
                'status': deletedCommentStatus,
                'content': deletedCommentContent,
                'updatedAt': kstStamp(serverNow()),
              }));
    } catch (e) {
      throw Exception('댓글 삭제에 실패했습니다: $e');
    }
  }

  Future<void> toggleCommentLike(
    String postId,
    String commentId,
    String userId,
    bool isLiked,
  ) async {
    try {
      final commentRef = _firestore
          .collection('posts')
          .doc(postId)
          .collection(commentsCollection)
          .doc(commentId);
      final likeDocId = '${postId}_$commentId';
      final likeRef = _firestore
          .collection('users')
          .doc(userId)
          .collection(commentLikesCollection)
          .doc(likeDocId);

      await _firestore.transactNow((transaction) async {
        if (isLiked) {
          transaction.set(likeRef, {
            'postId': postId,
            'commentId': commentId,
            'createdAt': FieldValue.serverTimestamp(),
          });
          transaction
              .update(commentRef, {'likeCount': FieldValue.increment(1)});
        } else {
          transaction.delete(likeRef);
          transaction
              .update(commentRef, {'likeCount': FieldValue.increment(-1)});
        }
      });
    } catch (e) {
      throw Exception('댓글 좋아요 처리에 실패했습니다: $e');
    }
  }

  Future<Set<String>> getLikedCommentIds(String userId) async {
    try {
      final snap = await _firestore
          .collection('users')
          .doc(userId)
          .collection(commentLikesCollection)
          .get();
      return snap.docs.map((doc) {
        final data = doc.data();
        final commentId = data['commentId'] as String?;
        if (commentId != null && commentId.isNotEmpty) {
          return commentId;
        }
        return doc.id;
      }).toSet();
    } catch (e) {
      // 실패하면 좋아요가 전부 안 눌린 것처럼 보인다. 조용히 넘기지는 않는다.
      AppLogger.w('[CommunityRepository] 댓글 좋아요 목록 불러오기 실패 userId=$userId: $e');
      return {};
    }
  }
}
