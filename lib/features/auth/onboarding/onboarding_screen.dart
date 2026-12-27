import 'package:parrokit/features/auth/nickname_check.dart';
import 'package:flutter/material.dart';
import 'package:parrokit/core/shared/theme/app_tokens.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';
import 'package:parrokit/core/app/router/app_routes.dart';
import 'package:parrokit/core/state/provider/user_provider.dart';
import 'package:parrokit/core/shared/utils/show_toast.dart';
import 'package:parrokit/core/shared/utils/user_error_message.dart';
import 'package:parrokit/core/shared/theme/components/typography/app_texts_theme.dart';
import 'package:parrokit/core/shared/theme/app_radius.dart';
import 'package:parrokit/core/shared/utils/nickname_rule.dart';

class OnboardingScreen extends StatefulWidget {
  const OnboardingScreen({super.key});

  @override
  State<OnboardingScreen> createState() => _OnboardingScreenState();
}

class _OnboardingScreenState extends State<OnboardingScreen> {
  final _nicknameController = TextEditingController();

  bool _isNicknameAvailable = false;
  bool _hasCheckedNickname = false;
  bool _isCheckingNickname = false;
  String? _nicknameCheckMessage;

  @override
  void dispose() {
    _nicknameController.dispose();
    super.dispose();
  }

  bool get _isLoading => context.watch<UserProvider>().isLoading;

  Future<void> _checkNickname() async {
    if (_isCheckingNickname) return;
    final nickname = _nicknameController.text.trim();
    if (nickname.isNotEmpty) {
      setState(() => _isCheckingNickname = true);
    }

    // 세 갈래(빈 이름·중복·실패)를 어떻게 볼지는 nickname_check.dart 한 곳에
    // 있다(반복 104). 전에는 이 37줄이 온보딩과 회원가입에 똑같이 있었다.
    //
    // mounted 검사는 여기 남는다. 네트워크가 흔들리는 사이 뒤로 가면 사라진
    // 화면에 setState가 불려 터진다.
    final result = await checkNicknameAvailability(
      nickname: nickname,
      isAvailable: context.read<UserProvider>().isNicknameAvailable,
    );
    if (!mounted) return;
    setState(() {
      _isCheckingNickname = false;
      _isNicknameAvailable = result.available;
      _hasCheckedNickname = result.checked;
      _nicknameCheckMessage = result.message;
    });
  }

  /// 닉네임을 쓸 수 있는지 확인해 둔다. 아직 안 했으면 여기서 한다.
  ///
  /// 전에는 "'중복 확인'을 먼저 눌러 주세요."라고만 하고 멈춰, 그 단추를 누른
  /// 뒤 이 단추를 또 눌러야 했다(군더더기 덜기, 12-28). 못 쓰는 이름이면 까닭을
  /// 닉네임 칸 아래에 적고 알림으로도 띄운다.
  Future<bool> _nicknameReady() async {
    if (_hasCheckedNickname && _isNicknameAvailable) return true;
    if (_isCheckingNickname) return false;
    final asked = _nicknameController.text.trim();
    await _checkNickname();
    if (!mounted) return false;
    // 묻는 사이 이름을 고쳤으면 그 이름은 아직 확인하지 않은 것이다.
    if (_nicknameController.text.trim() != asked) return false;
    if (_hasCheckedNickname && _isNicknameAvailable) return true;
    final why = _nicknameCheckMessage;
    if (why != null) showToast(why);
    return false;
  }

  Future<void> _onSubmit() async {
    final nickname = _nicknameController.text.trim();

    if (nickname.isEmpty) {
      showToast(nicknameNeededMessage);
      return;
    }

    if (!await _nicknameReady()) return;
    if (!mounted) return;

    try {
      await context.read<UserProvider>().updateDisplayName(nickname);
      if (!mounted) return;
      showToast('이름을 정했어요!');
      // 명시적으로 메인(대시보드)으로 이동
      context.go('/');
    } catch (e) {
      if (!mounted) return;
      // 그 사이 남이 가져갔거나 인터넷이 끊겼으면 그렇게 말한다.
      showToast(userErrorMessage(e, fallback: nicknameSaveFailedMessage));
    }
  }

  /// 쓰던 계정이 따로 있는데 다른 단추를 누른 사람이 돌아갈 길. 전에는 이
  /// 화면에 뒤로 갈 길이 없어, 닉네임을 새로 만들어 빈 앱에 들어가야만
  /// 로그아웃할 수 있었다(손님 눈 목록 37 '에2', 12-26).
  Future<void> _useOtherAccount() async {
    await context.read<UserProvider>().signOut();
    if (mounted) context.go(AppRoutes.signInFullPath);
  }

  @override
  Widget build(BuildContext context) {
    final WidgetStateColor iconColor = WidgetStateColor.resolveWith((states) {
      if (states.contains(WidgetState.focused)) {
        return context.tokens.primary;
      }
      return context.tokens.textTertiary;
    });

    return Scaffold(
      backgroundColor: context.tokens.surface,
      appBar: AppBar(
        backgroundColor: context.tokens.surface,
        elevation: 0,
        scrolledUnderElevation: 0,
        title: Text(
          '프로필 설정',
          style: context.texts.titleLarge
              .copyWith(color: context.tokens.textPrimary),
        ),
        centerTitle: true,
        // 뒤로가기 방지 (필수 관문)
        automaticallyImplyLeading: false,
      ),
      body: SafeArea(
        child: Align(
          alignment: Alignment.topCenter,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 480),
            child: SingleChildScrollView(
              padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 24),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  // 위에 '환영합니다! 🎉'라는 인사가 있었다. 할 일을 말하는 아래
                  // 한 줄만 둔다(군더더기 덜기, 12-28).
                  Text(
                    '커뮤니티에서 사용할 멋진 닉네임을 설정해 주세요.',
                    style: context.texts.bodyMedium.copyWith(
                        color: context.tokens.textSecondary,
                        letterSpacing: -0.5),
                  ),
                  const SizedBox(height: 48),
                  // 닉네임 입력칸
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(
                        child: TextFormField(
                          controller: _nicknameController,
                          maxLength: nicknameMaxLength,
                          onChanged: (val) {
                            setState(() {
                              _hasCheckedNickname = false;
                              _nicknameCheckMessage = null;
                            });
                          },
                          decoration: InputDecoration(
                            labelText: '닉네임',
                            labelStyle: TextStyle(
                                color: context.tokens.textTertiary,
                                fontWeight: FontWeight.w500),
                            floatingLabelStyle: TextStyle(
                                color: context.tokens.primary,
                                fontWeight: FontWeight.bold),
                            prefixIconColor: iconColor,
                            prefixIcon: const Icon(Icons.badge),
                            enabledBorder: UnderlineInputBorder(
                              borderSide: BorderSide(
                                  color: context.tokens.borderStrong),
                            ),
                            focusedBorder: UnderlineInputBorder(
                              borderSide: BorderSide(
                                  color: context.tokens.primary, width: 2),
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Padding(
                        padding: const EdgeInsets.only(top: 12),
                        child: ElevatedButton(
                          onPressed: _isCheckingNickname ||
                                  _nicknameController.text.trim().isEmpty
                              ? null
                              : _checkNickname,
                          style: ElevatedButton.styleFrom(
                            backgroundColor: context.tokens.primary,
                            foregroundColor: Colors.white,
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(AppRadius.sm),
                            ),
                          ),
                          child: const Text('중복 확인'),
                        ),
                      ),
                    ],
                  ),
                  if (_nicknameCheckMessage != null)
                    Padding(
                      padding: const EdgeInsets.only(top: 8, left: 4),
                      child: Align(
                        alignment: Alignment.centerLeft,
                        child: Text(
                          _nicknameCheckMessage!,
                          style: context.texts.bodySmall.copyWith(
                              color: _isNicknameAvailable
                                  ? context.tokens.success
                                  : context.tokens.danger),
                        ),
                      ),
                    ),
                  const SizedBox(height: 48),
                  SizedBox(
                    width: double.infinity,
                    height: 56,
                    child: ElevatedButton(
                      onPressed: _isLoading ? null : _onSubmit,
                      style: ElevatedButton.styleFrom(
                        backgroundColor: context.tokens.primary,
                        foregroundColor: Colors.white,
                        elevation: 0,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(32),
                        ),
                      ),
                      child: _isLoading
                          ? const SizedBox(
                              width: 24,
                              height: 24,
                              child: CircularProgressIndicator(
                                  color: Colors.white, strokeWidth: 2),
                            )
                          : Text(
                              '시작하기',
                              // 글 스타일 색이 단추의 흰 글자색을 덮었다(12-20). 흰색을 직접 준다.
                              style: context.texts.titleMedium
                                  .copyWith(color: Colors.white),
                            ),
                    ),
                  ),
                  const SizedBox(height: 12),
                  TextButton(
                    onPressed: _isLoading ? null : _useOtherAccount,
                    style:
                        TextButton.styleFrom(minimumSize: const Size(48, 48)),
                    child: Text(
                      '다른 계정으로 로그인',
                      style: context.texts.labelMedium
                          .copyWith(color: context.tokens.primary),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
