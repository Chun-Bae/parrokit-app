import 'package:parrokit/core/shared/utils/photo_metadata.dart';
import 'package:parrokit/core/shared/utils/action_failed_text.dart';
import 'package:parrokit/core/shared/utils/user_error_message.dart';
import 'dart:async';
import 'dart:io';
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:parrokit/core/infrastructure/services/cloud/user_file_storage.dart';
import 'package:parrokit/core/state/provider/user_provider.dart';
import 'package:parrokit/core/shared/utils/show_toast.dart';
import 'package:provider/provider.dart';
import 'package:parrokit/features/settings/more/presentation/widgets/editable_avatar.dart';
import 'package:parrokit/core/shared/theme/components/typography/app_texts_theme.dart';
import 'package:parrokit/core/shared/theme/app_tokens.dart';
import 'package:parrokit/core/shared/theme/app_radius.dart';
import 'package:parrokit/core/shared/utils/app_logger.dart';
import 'package:parrokit/core/content/sentence_mastery.dart';
import 'package:parrokit/core/shared/utils/nickname_rule.dart';

class ProfileEditScreen extends StatefulWidget {
  const ProfileEditScreen({super.key});

  @override
  State<ProfileEditScreen> createState() => _ProfileEditScreenState();
}

class _ProfileEditScreenState extends State<ProfileEditScreen> {
  final _nicknameController = TextEditingController();
  bool _isLoading = false;

  // 닉네임 변경 쿨타임 관련 상태
  bool _canChangeNickname = true;
  int _remainingDays = 0;
  DateTime? _lastChangedAt;

  // 프로필 사진 로컬 상태
  String? _selectedPhotoUrl;

  // 중복 확인 관련 상태
  bool _isCheckingDuplicate = false;
  bool _isNicknameAvailable = false;
  String? _checkedNickname;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final user = context.read<UserProvider>().currentUser;
      if (user != null) {
        _nicknameController.text = user.displayName ?? '';
        _checkedNickname = user.displayName;
        _isNicknameAvailable = true; // 본인의 기존 닉네임은 항상 통과 상태
        _lastChangedAt = user.lastNicknameChangedAt;
        _selectedPhotoUrl = user.photoUrl;

        // 쿨타임 계산(날수는 nicknameChangeCooldownDays)
        if (_lastChangedAt != null) {
          final diff = DateTime.now().difference(_lastChangedAt!);
          if (diff.inDays < nicknameChangeCooldownDays) {
            _canChangeNickname = false;
            _remainingDays = nicknameChangeCooldownDays - diff.inDays;
          }
        }
        setState(() {});
      }
    });
  }

  @override
  void dispose() {
    _nicknameController.dispose();
    super.dispose();
  }

  Future<void> _checkDuplicate() async {
    final nickname = _nicknameController.text.trim();
    if (nickname.isEmpty) {
      showToast(nicknameNeededMessage);
      return;
    }

    final user = context.read<UserProvider>().currentUser;
    // 기존 닉네임과 동일하면 중복 검사 패스
    if (user?.displayName == nickname) {
      setState(() {
        _isNicknameAvailable = true;
        _checkedNickname = nickname;
      });
      showToast('지금 쓰고 있는 이름이에요.');
      return;
    }

    // 쓸 수 없는 글자가 든 이름은 서버에 묻지 않는다(손님 눈 목록 31 '느2').
    final problem = nicknameProblem(nickname);
    if (problem != null) {
      showToast(problem);
      return;
    }

    setState(() => _isCheckingDuplicate = true);
    try {
      final isAvailable =
          await context.read<UserProvider>().isNicknameAvailable(nickname);
      if (!mounted) return;
      setState(() {
        _isNicknameAvailable = isAvailable;
        _checkedNickname = nickname;
      });
      if (isAvailable) {
        showToast(nicknameAvailableMessage);
      } else {
        showToast(nicknameTakenMessage);
      }
    } catch (e) {
      if (!mounted) return;
      showToast('확인하지 못했어요. 다시 시도해 주세요.');
    } finally {
      if (mounted) setState(() => _isCheckingDuplicate = false);
    }
  }

  Future<void> _saveProfile() async {
    final newNickname = _nicknameController.text.trim();
    if (newNickname.isEmpty) {
      showToast(nicknameNeededMessage);
      return;
    }

    // 중복 확인 여부 검증
    if (newNickname != _checkedNickname || !_isNicknameAvailable) {
      showToast(nicknameCheckNeededMessage);
      return;
    }

    setState(() => _isLoading = true);

    try {
      final userProvider = context.read<UserProvider>();
      final currentUser = userProvider.currentUser;

      // 사진이 변경되었을 때만 업데이트
      if (currentUser?.photoUrl != _selectedPhotoUrl) {
        String? finalPhotoUrl = _selectedPhotoUrl;

        // 1. 로컬 경로일 경우 (기기에서 갤러리로 선택한 경우) Storage 에 새로 업로드
        //
        // 전에는 기존 프사를 먼저 지우고 나서 올렸다. 업로드가 실패하면
        // 예전 사진은 이미 사라졌는데 새 사진은 안 올라가서, 사용자가
        // 프로필 사진을 통째로 잃었다. 올리고 저장이 끝난 뒤에 지운다.
        if (finalPhotoUrl != null &&
            (finalPhotoUrl.startsWith('/') ||
                finalPhotoUrl.startsWith('file://'))) {
          final file = File(finalPhotoUrl);
          // 파일명에 타임스탬프를 붙여 중복 방지 (확장자는 편의상 jpg 처리, 원한다면 추출 로직 추가 가능)
          // 찍은 곳은 빼고 올린다. 프로필 사진은 커뮤니티에서 누구나 본다.
          final uploaded = await withCleanPhoto(
            file,
            (photo) => UserFileStorage.instance.uploadFile(
              photo,
              path:
                  'users/${currentUser!.id}/profile_${DateTime.now().millisecondsSinceEpoch}.jpg',
              contentType: 'image/jpeg',
            ),
          );
          finalPhotoUrl = uploaded.url;
        }

        // 2. 빈 문자열 '' 은 기본 프사(제거)를 의미합니다
        await userProvider
            .updatePhotoUrl(finalPhotoUrl == '' ? null : finalPhotoUrl);

        // 3. 저장까지 끝났으면 예전 프사를 지운다 (용량 절약)
        // 카카오·애플 프로필 사진 같은 바깥 주소는 서버가 "관리 안 함"으로
        // 답하고 지우지 않는다. 실패해도 진행은 계속된다.
        //
        // 기다리지 않는다. R2로 옮긴 뒤로 지우기도 Cloud Function이라,
        // 찬 함수가 깨어나는 20초를 사용자가 빈 화면으로 서서 기다렸다.
        // 올리기 20초 + 지우기 20초로 사진 한 장 바꾸는 데 1분이 걸렸다
        // (5차 511). 결과는 화면에 쓰이지 않고 deleteQuietly는 던지지도
        // 않으니, 띄워 두고 저장을 끝낸다.
        final previousPhotoUrl = currentUser?.photoUrl;
        if (previousPhotoUrl != null &&
            previousPhotoUrl.startsWith('https://')) {
          unawaited(
              UserFileStorage.instance.deleteQuietly(url: previousPhotoUrl));
        }
      }

      // 닉네임이 실제로 변경되었을 때만 업데이트 (null과 빈 문자열 동일 취급)
      final currentDisplayName = currentUser?.displayName ?? '';
      if (currentDisplayName != newNickname) {
        await userProvider.updateDisplayName(newNickname);
      }

      if (!mounted) return;
      showToast('프로필을 바꿨어요.');
      context.pop();
    } catch (e, st) {
      AppLogger.e('프로필 업데이트 실패', error: e, stackTrace: st);
      if (!mounted) return;
      showToast(userErrorMessage(e, fallback: '프로필을 저장하지 못했어요. 다시 시도해 주세요.'));
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final userProvider = context.watch<UserProvider>();
    final user = userProvider.currentUser;

    final currentInput = _nicknameController.text.trim();
    final effectivePhotoUrl =
        _selectedPhotoUrl == '' ? null : _selectedPhotoUrl;

    // 각각 변경되었는지 여부 확인
    final hasNicknameChanged = (user?.displayName ?? '') != currentInput;
    final hasPhotoChanged = user?.photoUrl != effectivePhotoUrl;
    final hasChanges = hasNicknameChanged || hasPhotoChanged;

    // 닉네임 저장이 가능한 상태인지 판별
    final isVerified =
        _isNicknameAvailable && (_checkedNickname ?? '') == currentInput;
    // 1) 닉네임이 안 바뀌었으면 조건 통과
    // 2) 닉네임이 바뀌었다면 -> 중복확인 완료(isVerified) + 쿨타임 통과(_canChangeNickname) 둘 다 만족해야 함
    final isNicknameValidToSave =
        !hasNicknameChanged || (isVerified && _canChangeNickname);

    // 저장 버튼 활성화 조건: 변경 사항이 있고, 닉네임 저장 조건이 충족될 때
    final canSave = hasChanges && isNicknameValidToSave;

    return Scaffold(
      backgroundColor: cs.surface,
      appBar: AppBar(
        // 더보기에서 누르는 줄 이름과 같게 둔다('프로필 편집', 5차).
        title: const Text('프로필 편집'),
        centerTitle: true,
        backgroundColor: cs.surface,
        elevation: 0,
        actions: [
          TextButton(
            // 꺼진 '완료'를 눌러도 아무 일이 없으면 왜 안 되는지 알 수 없다
            // (5차, 플레이어·환전소와 같게). 눌리면 까닭을 말해 준다.
            onPressed: _isLoading
                ? null
                : canSave
                    ? _saveProfile
                    : () => showToast(profileSaveBlockedReason(
                          hasChanges: hasChanges,
                          hasNicknameChanged: hasNicknameChanged,
                          nicknameChecked: isVerified,
                          canChangeNickname: _canChangeNickname,
                        )),
            child: _isLoading
                ? const SizedBox(
                    width: 20,
                    height: 20,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : Text(
                    '완료',
                    style: context.texts.titleMedium.copyWith(
                        color: !canSave
                            ? cs.onSurface.withValues(alpha: 0.3)
                            : context.tokens.primary),
                  ),
          ),
          const SizedBox(width: 8),
        ],
      ),
      body: Stack(
        children: [
          SafeArea(
            // 자판이 뜨거나 폰을 눕히면 다 안 들어간다. 전에는 밀리지 않아
            // 닉네임 칸이 잘렸다(12-25).
            child: SingleChildScrollView(
              padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 32),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  // 1. 프로필 사진 수정 (EditableAvatar 재사용)
                  Center(
                    child: EditableAvatar(
                      photoUrl:
                          _selectedPhotoUrl == '' ? null : _selectedPhotoUrl,
                      size: 100, // 더 크게 표시
                      onSelected: (url) {
                        setState(() {
                          _selectedPhotoUrl = url;
                        });
                      },
                    ),
                  ),
                  const SizedBox(height: 12),
                  Center(
                    child: Text(
                      // 바로 아래 안내가 '바꿀 수 있어요'·'바꾼 날'·'바꾸면'
                      // 인데 여기만 '변경'이었다(5차 490).
                      '사진을 눌러 바꾸기',
                      style: context.texts.labelMedium
                          .copyWith(color: cs.onSurface.withValues(alpha: 0.5)),
                    ),
                  ),
                  const SizedBox(height: 48),

                  // 2. 닉네임 입력 폼
                  Text(
                    '닉네임',
                    style: theme.textTheme.titleSmall?.copyWith(
                      fontWeight: FontWeight.w600,
                      color: cs.onSurface.withValues(alpha: 0.7),
                    ),
                  ),
                  const SizedBox(height: 8),

                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(
                        child: TextField(
                          controller: _nicknameController,
                          maxLength: nicknameMaxLength,
                          enabled: _canChangeNickname, // 쿨타임 시 비활성화
                          onChanged: (_) =>
                              setState(() {}), // 상태 반영 (확인 버튼 상태용)
                          decoration: InputDecoration(
                            hintText: '새 닉네임을 적어 주세요',
                            border: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(AppRadius.md),
                            ),
                            filled: true,
                            fillColor: cs.surfaceContainerHighest
                                .withValues(alpha: 0.3),
                            counterText: '',
                          ),
                          onSubmitted: (_) =>
                              _canChangeNickname ? _checkDuplicate() : null,
                        ),
                      ),
                      const SizedBox(width: 8),
                      SizedBox(
                        height: 52, // TextField와 비슷한 높이로 맞춤
                        child: FilledButton.tonal(
                          onPressed:
                              (!_canChangeNickname || _isCheckingDuplicate)
                                  ? null
                                  : _checkDuplicate,
                          style: FilledButton.styleFrom(
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(AppRadius.md),
                            ),
                            backgroundColor: isVerified
                                ? context.tokens.success.withValues(alpha: 0.2)
                                : null,
                          ),
                          child: _isCheckingDuplicate
                              ? const SizedBox(
                                  width: 20,
                                  height: 20,
                                  child:
                                      CircularProgressIndicator(strokeWidth: 2),
                                )
                              : Text(
                                  // 온보딩·회원가입과 같은 띄어쓰기로(5차).
                                  isVerified ? '확인됨' : '중복 확인',
                                  style: TextStyle(
                                    color: isVerified
                                        ? context.tokens.success
                                        : null,
                                    fontWeight: isVerified
                                        ? FontWeight.bold
                                        : FontWeight.normal,
                                  ),
                                ),
                        ),
                      ),
                    ],
                  ),

                  // 3. 쿨타임 안내 문구. 예전엔 기다리는 중을 빨간 오류처럼
                  // 한 줄로 보여 좁은 화면에서 넘칠 수 있었고, 바꿀 수 있을 때는
                  // 쿨타임 규칙을 알리지 않았다(5차).
                  const SizedBox(height: 8),
                  if (!_canChangeNickname)
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Icon(Icons.schedule_rounded,
                            size: 16, color: cs.onSurfaceVariant),
                        const SizedBox(width: 4),
                        Expanded(
                          child: Text(
                            nicknameCooldownNote(_remainingDays),
                            style: context.texts.bodySmall
                                .copyWith(color: cs.onSurfaceVariant),
                          ),
                        ),
                      ],
                    )
                  else if (_lastChangedAt != null)
                    Text(
                      nicknameReadyNote(DateTime.now(), _lastChangedAt!),
                      style: context.texts.bodySmall
                          .copyWith(color: cs.onSurface.withValues(alpha: 0.4)),
                    )
                  else
                    Text(
                      nicknameCooldownRule,
                      style: context.texts.bodySmall
                          .copyWith(color: cs.onSurface.withValues(alpha: 0.4)),
                    ),
                ],
              ),
            ),
          ),
          if (_isLoading)
            Container(
              color: Colors.black.withValues(alpha: 0.3),
              child: const Center(
                child: CircularProgressIndicator(),
              ),
            ),
        ],
      ),
    );
  }
}

/// 닉네임을 다시 바꿀 수 있기까지의 날수(6차 반복 85).
///
/// 전에는 이 숫자가 **한 파일에 일곱 자리** 있었다 - 쿨타임을 재는 두 자리와
/// 글귀 다섯 자리. 한쪽만 고치면 '30일에 한 번'이라 적어 두고 14일에 풀리거나,
/// 반대로 적힌 날이 지나도 안 풀린다. **서버·규칙은 이 쿨타임을 보지 않으므로
/// 앱의 이 숫자가 유일한 기준이다.**
const int nicknameChangeCooldownDays = 30;

/// 쿨타임 규칙을 알리는 한 줄. 세 자리가 같은 말을 손으로 적고 있었다
/// (5차 444의 '한 곳에서 꺼낸다'와 같은 결).
const String nicknameCooldownRule =
    '닉네임은 $nicknameChangeCooldownDays일에 한 번 바꿀 수 있어요.';

/// 닉네임을 아직 바꿀 수 없을 때 안내. [remainingDays]일 뒤에 바꿀 수 있다.
@visibleForTesting

/// 30일이 지나 지금 바꿀 수 있을 때의 안내.
///
/// 예전엔 '마지막 변경일: 2026년 5월 27일 · 바꾸면 30일 동안 다시 바꿀 수
/// 없어요'만 적혀서, 지금 바꿀 수 있는지 알 수 없었다. 날짜도 앱의 다른
/// 곳(문장 기록·알림)과 달리 늘 연도를 붙였다(5차).
String nicknameReadyNote(DateTime now, DateTime lastChangedAt) =>
    '지금 바꿀 수 있어요. 마지막으로 바꾼 날은 '
    '${relativeDayLabel(now, lastChangedAt)}이고, '
    '바꾸면 $nicknameChangeCooldownDays일 동안 다시 바꿀 수 없어요.';

/// 꺼진 '완료'를 눌렀을 때 들려줄 까닭. 저장할 수 있으면 부르지 않는다.
@visibleForTesting
String profileSaveBlockedReason({
  required bool hasChanges,
  required bool hasNicknameChanged,
  required bool nicknameChecked,
  required bool canChangeNickname,
}) {
  if (!hasChanges) return noChangesMessage;
  if (hasNicknameChanged && !canChangeNickname) {
    return nicknameCooldownRule;
  }
  if (hasNicknameChanged && !nicknameChecked) {
    return nicknameCheckNeededMessage;
  }
  return '지금은 저장할 수 없어요.';
}

String nicknameCooldownNote(int remainingDays) => remainingDays <= 1
    ? '$nicknameCooldownRule 내일부터 바꿀 수 있어요.'
    : '$nicknameCooldownRule $remainingDays일 뒤에 바꿀 수 있어요.';
