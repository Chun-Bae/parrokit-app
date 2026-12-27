import 'package:parrokit/features/auth/legal_consent_notice.dart';
import 'package:parrokit/features/auth/nickname_check.dart';
import 'package:parrokit/features/auth/auth_result_text.dart';
import 'package:parrokit/features/auth/auth_fields.dart';
import 'package:parrokit/features/auth/auth_input_text.dart';
import 'package:parrokit/core/shared/utils/user_error_message.dart';
import 'package:parrokit/core/shared/utils/app_logger.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:parrokit/core/shared/theme/app_tokens.dart';
import 'package:go_router/go_router.dart';
import 'package:parrokit/core/shared/utils/show_toast.dart';
import 'package:provider/provider.dart';
import 'package:parrokit/core/state/provider/user_provider.dart';
import 'package:parrokit/core/shared/theme/components/typography/app_texts_theme.dart';
import 'package:parrokit/core/shared/theme/app_radius.dart';
import 'package:parrokit/core/shared/utils/nickname_rule.dart';

class SignUpScreen extends StatefulWidget {
  const SignUpScreen({super.key});

  @override
  State<SignUpScreen> createState() => _SignUpScreenState();
}

class _SignUpScreenState extends State<SignUpScreen> {
  final _emailController = TextEditingController();
  final _passwordController = TextEditingController();
  final _passwordConfirmController = TextEditingController();
  final _nicknameController = TextEditingController();
  final _formKey = GlobalKey<FormState>();

  /// 한 번 막힌 뒤에는 고치는 대로 다시 본다. 전에는 칸을 채워도 빨간
  /// '적어 주세요'가 단추를 다시 누를 때까지 남았다(안드로이드 점검 12-23).
  var _autovalidate = AutovalidateMode.disabled;

  bool _isNicknameAvailable = false;
  bool _hasCheckedNickname = false;
  bool _isCheckingNickname = false;
  String? _nicknameCheckMessage;

  @override
  void dispose() {
    _emailController.dispose();
    _passwordController.dispose();
    _passwordConfirmController.dispose();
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
    // 키보드의 '완료'로도 들어온다.
    if (context.read<UserProvider>().isLoading) return;
    if (!_formKey.currentState!.validate()) {
      setState(() => _autovalidate = AutovalidateMode.onUserInteraction);
      return;
    }

    if (!await _nicknameReady()) return;
    if (!mounted) return;

    final email = _emailController.text.trim();
    final password = _passwordController.text;
    final nickname = _nicknameController.text.trim();
    final userProvider = context.read<UserProvider>();

    try {
      await userProvider.signUpWithEmail(
          email: email, password: password, nickname: nickname);
      TextInput.finishAutofillContext();
      if (!mounted) return;
      showToast('가입했어요. 보낸 인증 메일을 확인해 주세요.');
      context.pop(); // Go back to sign in
    } on FirebaseAuthException catch (e) {
      if (!mounted) return;
      switch (e.code) {
        case 'email-already-in-use':
          showToast(emailTakenMessage);
        case 'weak-password':
          showToast(passwordShortMessage);
        case 'invalid-email':
          showToast(emailInvalidMessage);
        default:
          showToast(userErrorMessage(e, fallback: signUpFailedMessage));
      }
    } catch (e) {
      // FirebaseAuthException만 잡고 있었다. 계정은 만들어졌는데 Firestore
      // 문서 쓰기가 실패하는 식의 예외는 아무 데도 안 잡혀서 토스트조차 안
      // 뜬다. 사용자 눈에는 가입 버튼이 먹통인 것으로 보인다.
      AppLogger.e('[Auth] 이메일 회원가입 실패', error: e);
      if (!mounted) return;
      showToast('가입하지 못했어요. 잠시 뒤 다시 시도해 주세요.');
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: context.tokens.surface,
      appBar: AppBar(
        backgroundColor: context.tokens.surface,
        elevation: 0,
        scrolledUnderElevation: 0,
        leading: IconButton(
          tooltip: '뒤로',
          icon: Icon(Icons.arrow_back_ios_new_rounded,
              color: context.tokens.textPrimary),
          onPressed: () => context.pop(),
        ),
        title: Text(
          '회원가입',
          style: context.texts.titleLarge
              .copyWith(color: context.tokens.textPrimary),
        ),
        centerTitle: true,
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
                  // 맨 위에 '패로킷을 설치해 주셔서 고마워요.'라는 인사가 있었다.
                  // 제목이 '회원가입'이라 바로 칸부터 둔다(군더더기 덜기, 12-28).
                  Form(
                    key: _formKey,
                    autovalidateMode: _autovalidate,
                    child: AutofillGroup(
                      onDisposeAction: AutofillContextAction.cancel,
                      child: _buildFormFields(),
                    ),
                  ),
                  const SizedBox(height: 48),
                  _buildSubmitButton(),
                  const SizedBox(height: 16),
                  const LegalConsentNotice(action: '가입하면'),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildFormFields() {
    return Column(
      children: [
        AuthEmailField(
          controller: _emailController,
          autofillHints: const [
            AutofillHints.newUsername,
            AutofillHints.email,
          ],
          validator: emailFieldError,
        ),
        const SizedBox(height: 16),
        // 닉네임 입력 및 중복 확인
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
                textInputAction: TextInputAction.next,
                decoration: authFieldDecoration(context,
                    label: '닉네임', icon: Icons.badge),
                validator: (value) {
                  if (value == null || value.trim().isEmpty) {
                    return nicknameNeededMessage;
                  }
                  return null;
                },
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
        const SizedBox(height: 16),
        AuthPasswordField(
          controller: _passwordController,
          autofillHints: const [AutofillHints.newPassword],
          validator: passwordFieldError,
        ),
        const SizedBox(height: 16),
        AuthPasswordField(
          controller: _passwordConfirmController,
          label: '비밀번호 확인',
          autofillHints: const [AutofillHints.newPassword],
          textInputAction: TextInputAction.done,
          onSubmitted: _onSubmit,
          validator: (value) {
            if (value == null || value.isEmpty) {
              return passwordAgainNeededMessage;
            }
            if (value != _passwordController.text) return '비밀번호가 서로 달라요.';
            return null;
          },
        ),
      ],
    );
  }

  Widget _buildSubmitButton() {
    return SizedBox(
      width: double.infinity,
      height: 56,
      child: ElevatedButton(
        onPressed: _isLoading ? null : _onSubmit,
        style: ElevatedButton.styleFrom(
          backgroundColor: context.tokens.primary, // 파란색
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
                '회원가입',
                // 글 스타일 색이 단추의 흰 글자색을 덮었다(12-20). 흰색을 직접 준다.
                style: context.texts.titleMedium.copyWith(color: Colors.white),
              ),
      ),
    );
  }
}
