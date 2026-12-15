import 'package:parrokit/core/infrastructure/services/firebase/firebase_user_service.dart';
import 'package:parrokit/features/community/block/domain/entities/blocked_user.dart';
import 'package:parrokit/features/community/block/domain/repositories/block_repository.dart';

/// 차단할 사람을 찾고 차단 목록을 그린다.
///
/// 남의 것은 모두 공개 프로필(`profiles/{uid}`)에서 읽는다(2026-12-15). 전에는
/// 남의 `users/{uid}`를 읽었는데, 그 문서는 이제 주인만 읽는다(email·fcmTokens가
/// 있다). 그대로 두면 **차단이 '찾지 못했어요'로 끝나고 차단 목록이 안 뜬다.**
class BlockRepositoryImpl implements BlockRepository {
  final FirebaseUserService _firebaseUserService;

  BlockRepositoryImpl(this._firebaseUserService);

  @override
  Future<List<BlockedUser>> loadBlockedUsers(
      List<String> blockedUserIds) async {
    if (blockedUserIds.isEmpty) {
      return const [];
    }

    final users = await Future.wait(
      blockedUserIds.map((userId) async {
        final user = await _firebaseUserService.loadPublicProfile(uid: userId);
        if (user == null) {
          return null;
        }
        return BlockedUser(
          id: user.id,
          displayName: user.displayName,
          photoUrl: user.photoUrl,
        );
      }),
    );

    return users.whereType<BlockedUser>().toList();
  }

  @override
  Future<String?> resolveUserIdByDisplayName(String displayName) async {
    if (displayName.isEmpty) return null;

    final byDisplayName =
        await _firebaseUserService.loadPublicProfileByDisplayName(displayName);
    return byDisplayName?.id;
  }

  @override
  Future<String?> resolveUserIdByUid(String uid) async {
    if (uid.isEmpty) return null;

    final byUid = await _firebaseUserService.loadPublicProfile(uid: uid);
    return byUid?.id;
  }

  @override
  Future<void> blockUser({
    required String uid,
    required String blockedUserId,
  }) {
    return _firebaseUserService.blockUser(
        uid: uid, blockedUserId: blockedUserId);
  }

  @override
  Future<void> unblockUser({
    required String uid,
    required String blockedUserId,
  }) {
    return _firebaseUserService.unblockUser(
        uid: uid, blockedUserId: blockedUserId);
  }
}
