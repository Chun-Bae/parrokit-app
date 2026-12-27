import 'dart:async';

import 'package:parrokit/core/shared/utils/nickname_rule.dart';
import 'package:parrokit/core/shared/utils/action_failed_text.dart';
import 'package:flutter/foundation.dart';
import 'package:parrokit/core/shared/utils/app_logger.dart';
import 'package:parrokit/core/shared/utils/network_error.dart';
import 'package:parrokit/core/shared/utils/user_error_message.dart';
import 'package:parrokit/core/content/shared_sentence_repository.dart';
import 'package:parrokit/core/state/provider/user_provider.dart';
import 'package:parrokit/data/models/user.dart';
import 'package:parrokit/features/community/block/data/repositories/block_repository_impl.dart';
import 'package:parrokit/features/community/block/domain/entities/blocked_user.dart';
import 'package:parrokit/features/community/block/domain/usecases/block_user_usecase.dart';
import 'package:parrokit/features/community/block/domain/usecases/load_blocked_users_usecase.dart';
import 'package:parrokit/features/community/block/domain/usecases/unblock_user_usecase.dart';
import 'package:parrokit/features/community/shared/presentation/community_error_text.dart';

class BlockProvider extends ChangeNotifier {
  final BlockRepositoryImpl _repository;
  final UserProvider _userProvider;
  late final LoadBlockedUsersUseCase _loadBlockedUsersUseCase;
  late final BlockUserUseCase _blockUserUseCase;
  late final UnblockUserUseCase _unblockUserUseCase;

  BlockProvider(this._repository, this._userProvider) {
    _loadBlockedUsersUseCase = LoadBlockedUsersUseCase(_repository);
    _blockUserUseCase = BlockUserUseCase(_repository);
    _unblockUserUseCase = UnblockUserUseCase(_repository);
  }

  final List<BlockedUser> _blockedUsers = [];
  bool _isLoading = false;
  String? _errorMessage;

  /// 차단 목록을 못 불러온 까닭. 차단·풀기의 [errorMessage]와 따로 둔다.
  Object? _loadError;

  List<BlockedUser> get blockedUsers => List.unmodifiable(_blockedUsers);
  bool get isLoading => _isLoading;
  String? get errorMessage => _errorMessage;

  /// 목록을 못 불러왔는지. 이때는 '차단한 사용자가 없어요'라고 하지 않는다.
  /// 전에는 인터넷이 끊긴 채 열면 차단한 사람이 모두 풀린 것처럼 보였다
  /// (손님 눈 목록 35 '지2', 12-26).
  bool get loadFailed => _loadError != null && _blockedUsers.isEmpty;

  /// 인터넷이 끊겨서 못 불러왔는지.
  bool get loadFailedOffline => switch (_loadError) {
        null => false,
        TimeoutException() => true,
        final error => looksOffline(error),
      };

  List<String> get blockedUserIds =>
      _userProvider.currentUser?.blockedUserIds ?? const [];

  Future<void> loadBlockedUsers() async {
    final currentUser = _userProvider.currentUser;
    if (currentUser == null) {
      _blockedUsers.clear();
      _loadError = null;
      notifyListeners();
      return;
    }

    _isLoading = true;
    _errorMessage = null;
    _loadError = null;
    notifyListeners();

    try {
      final users =
          await _loadBlockedUsersUseCase.execute(currentUser.blockedUserIds);
      _blockedUsers
        ..clear()
        ..addAll(users);
    } catch (e, st) {
      AppLogger.e('차단 목록 불러오기 실패', error: e, stackTrace: st);
      _errorMessage = userErrorMessage(e, fallback: '차단 목록을 불러오지 못했어요.');
      _loadError = e;
    } finally {
      _isLoading = false;
      notifyListeners();
    }
  }

  Future<bool> blockUserByDisplayName(String displayName) async {
    final currentUser = _requireSignedIn();
    if (currentUser == null) return false;

    final trimmedDisplayName = displayName.trim();
    if (trimmedDisplayName.isEmpty) {
      _errorMessage = nicknameNeededMessage;
      notifyListeners();
      return false;
    }

    if (currentUser.displayName != null &&
        currentUser.displayName!.trim() == trimmedDisplayName) {
      _errorMessage = '내 닉네임은 차단할 수 없어요.';
      notifyListeners();
      return false;
    }

    return _guarded(() async {
      final blockedUserId = await _blockUserUseCase.executeByDisplayName(
        uid: currentUser.id,
        blockedUserIds: currentUser.blockedUserIds,
        displayName: trimmedDisplayName,
      );
      if (blockedUserId == null) {
        _errorMessage = '차단할 사용자를 찾지 못했어요.';
        return false;
      }

      await _syncCurrentUser(
        currentUser.copyWith(
          blockedUserIds:
              _appendBlockedUserId(currentUser.blockedUserIds, blockedUserId),
          updatedAt: DateTime.now(),
        ),
      );
      await loadBlockedUsers();
      return true;
    });
  }

  Future<bool> blockUserByUid(String blockedUserId) async {
    final currentUser = _requireSignedIn();
    if (currentUser == null) return false;

    return _guarded(() async {
      final resolvedUserId = await _blockUserUseCase.executeByUid(
        uid: currentUser.id,
        blockedUserIds: currentUser.blockedUserIds,
        blockedUserId: blockedUserId,
      );
      if (resolvedUserId == null) {
        _errorMessage = '차단할 사용자를 찾지 못했어요.';
        return false;
      }

      await _syncCurrentUser(
        currentUser.copyWith(
          blockedUserIds:
              _appendBlockedUserId(currentUser.blockedUserIds, resolvedUserId),
          updatedAt: DateTime.now(),
        ),
      );
      await loadBlockedUsers();
      return true;
    });
  }

  Future<bool> unblockUser(String blockedUserId) async {
    final currentUser = _requireSignedIn();
    if (currentUser == null) return false;

    return _guarded(() async {
      await _unblockUserUseCase.execute(
          uid: currentUser.id, blockedUserId: blockedUserId);

      await _syncCurrentUser(
        currentUser.copyWith(
          blockedUserIds: currentUser.blockedUserIds
              .where((id) => id != blockedUserId)
              .toList(),
          updatedAt: DateTime.now(),
        ),
      );
      await loadBlockedUsers();
      return true;
    });
  }

  Future<void> _syncCurrentUser(AppUser user) async {
    await _userProvider.updateUser(user);
    // 둘러보기 문장도 차단한 사람 것을 뺀다(SharedSentenceRepository가 읽을 때
    // 내 차단 목록으로 거른다). 목록에 다시 읽으라고 알린다 - 안 그러면 다시
    // 열 때까지 방금 차단한 사람의 문장이 그대로 보인다(2026-12-15).
    SharedSentenceRepository.revision.value++;
  }

  List<String> _appendBlockedUserId(
      List<String> blockedUserIds, String blockedUserId) {
    final updated = List<String>.from(blockedUserIds);
    if (!updated.contains(blockedUserId)) {
      updated.add(blockedUserId);
    }
    return updated;
  }

  /// 로그인한 사람을 집는다. 없으면 **까닭을 적고** null(정리 잡 반복 119).
  ///
  /// 전에는 이 여섯 줄이 차단 세 곳에 같게 있었다.
  AppUser? _requireSignedIn() {
    final currentUser = _userProvider.currentUser;
    if (currentUser == null) {
      _errorMessage = communityLoginRequiredText;
      notifyListeners();
    }
    return currentUser;
  }

  /// 차단·차단 해제를 **감싸서** 돌린다(정리 잡 반복 119).
  ///
  /// 돌기 전에 로딩을 켜고 지난 까닭을 지운다. 터지면 **예외 원문을 그대로
  /// 띄우지 않고**(5차) 사람에게 적을 말로 바꾼다. 끝나면 어떤 길로 끝나든
  /// 로딩을 끄고 화면을 깨운다.
  ///
  /// 전에는 이 열다섯 줄이 **차단(닉네임)·차단(uid)·차단 해제 셋에 글자까지
  /// 같게** 있었다. 한 곳만 `finally`를 빠뜨리면 **그 동작이 실패했을 때
  /// 로딩이 영영 돌고**, `catch`를 빠뜨리면 예외 원문이 사람에게 그대로 뜬다.
  ///
  /// `loadBlockedUsers`는 **묶지 않았다** — 적는 말과 로그 꼬리표가 다르고
  /// (목록 불러오기) 돌려주는 것도 없다.
  Future<bool> _guarded(Future<bool> Function() action) async {
    _isLoading = true;
    _errorMessage = null;
    notifyListeners();

    try {
      return await action();
    } catch (e, st) {
      // 예외 원문(e.toString())을 토스트에 그대로 띄웠다(5차).
      AppLogger.e('차단·차단 해제 실패', error: e, stackTrace: st);
      _errorMessage = userErrorMessage(e, fallback: actionFailedMessage);
      return false;
    } finally {
      _isLoading = false;
      notifyListeners();
    }
  }
}
