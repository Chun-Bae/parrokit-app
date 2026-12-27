import 'dart:async';

import 'package:parrokit/features/auth/auth_result_text.dart';
import 'package:parrokit/features/auth/auth_fields.dart';
import 'package:parrokit/features/auth/auth_input_text.dart';
import 'package:parrokit/features/auth/legal_consent_notice.dart';
import 'package:parrokit/features/auth/sign_in_way.dart';
import 'package:parrokit/core/shared/utils/user_error_message.dart';
import 'package:parrokit/core/shared/utils/app_logger.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:parrokit/core/shared/theme/app_tokens.dart';
import 'package:go_router/go_router.dart';
import 'package:parrokit/core/app/router/app_routes.dart';
import 'package:parrokit/core/shared/utils/show_toast.dart';
import 'package:provider/provider.dart';
import 'package:parrokit/core/state/provider/user_provider.dart';
import 'package:parrokit/core/infrastructure/services/sso/naver_sso_service.dart';
import 'package:parrokit/core/shared/theme/components/typography/app_texts_theme.dart';

class SignInScreen extends StatefulWidget {
  const SignInScreen({super.key});

  @override
  State<SignInScreen> createState() => _SignInScreenState();
}

class _SignInScreenState extends State<SignInScreen> {
  final _emailController = TextEditingController();
  final _passwordController = TextEditingController();
  final _formKey = GlobalKey<FormState>();

  /// 한 번 막힌 뒤에는 고치는 대로 다시 본다. 전에는 칸을 채워도 빨간
  /// '적어 주세요'가 단추를 다시 누를 때까지 남았다(안드로이드 점검 12-23).
  var _autovalidate = AutovalidateMode.disabled;

  /// 이메일이나 비밀번호가 틀렸을 때. 고쳐 치면 사라진다. 전에는 잠깐 뜨는
  /// 알림뿐이라, 구글로 가입한 사람이 비밀번호를 거듭 치다 막혔다(12-26).
  bool _wrongAccount = false;

  /// 이 폰에서 로그아웃한 사람이 들어왔던 길. 처음이면 null.
  String? _lastWay;

  @override
  void initState() {
    super.initState();
    unawaited(_loadLastWay());
    _emailController.addListener(_clearWrongAccount);
    _passwordController.addListener(_clearWrongAccount);
  }

  Future<void> _loadLastWay() async {
    try {
      final way = await loadLastSignInWay();
      if (mounted && way != null) setState(() => _lastWay = way);
    } catch (e) {
      AppLogger.w('[Auth] 마지막 로그인 길을 못 읽음: $e');
    }
  }

  void _clearWrongAccount() {
    if (_wrongAccount) setState(() => _wrongAccount = false);
  }

  @override
  void dispose() {
    _emailController.dispose();
    _passwordController.dispose();
    super.dispose();
  }

  bool get _isLoading => context.watch<UserProvider>().isLoading;

  /// 적던 이메일을 들고 가고, 거기서 고친 것을 들고 온다.
  Future<void> _openFindPassword() async {
    final email = await context.pushNamed<String>(AppRoutes.findPw,
        extra: _emailController.text.trim());
    if (!mounted || email == null || email.isEmpty) return;
    if (email != _emailController.text.trim()) _emailController.text = email;
  }

  Future<void> _onSubmit() async {
    // 키보드의 '완료'로도 들어온다.
    if (context.read<UserProvider>().isLoading) return;
    if (!_formKey.currentState!.validate()) {
      setState(() => _autovalidate = AutovalidateMode.onUserInteraction);
      return;
    }

    final email = _emailController.text.trim();
    final password = _passwordController.text;
    final userProvider = context.read<UserProvider>();

    try {
      await userProvider.signInWithEmail(email: email, password: password);
      // 맞은 비밀번호만 폰에 저장할지 묻게 한다.
      TextInput.finishAutofillContext();
      if (!mounted) return;
      showToast(signedInMessage());
    } on FirebaseAuthException catch (e) {
      if (!mounted) return;
      switch (e.code) {
        case 'invalid-credential':
        case 'wrong-password':
          setState(() => _wrongAccount = true);
        case 'user-not-found':
          showToast(emailNotFoundMessage);
        default:
          showToast(userErrorMessage(e, fallback: signInFailedMessage()));
      }
    } catch (e) {
      // FirebaseAuthException만 잡고 있었다. Firestore 쓰기 실패나 타임아웃처럼
      // 다른 예외가 나면 아무 데도 안 잡혀서 토스트도 안 뜬다. 사용자 눈에는
      // 버튼을 눌러도 아무 일이 없는 것으로 보인다. SSO 경로는 이미 이렇게
      // 일반 catch를 두고 있다.
      AppLogger.e('[Auth] 이메일 로그인 실패', error: e);
      if (!mounted) return;
      showToast(signInFailedMessage());
    }
  }

  /// 소셜 로그인 단추 넷의 손잡이. [signIn]으로 로그인하고, 사람이 걸리면
  /// '[name]로 로그인했어요', 취소면(사람 없음) 아무 말도 하지 않는다.
  ///
  /// Firebase 오류는 영어 원문 대신 코드에 맞는 안내로(5차), 그 밖은 '[name]
  /// 로그인을 마치지 못했어요'로 알린다. 같은 메일로 다른 길에 가입돼
  /// 있다는 [NaverEmailInUseException]은 네이버만 던지므로 다른 셋에는 닿지
  /// 않는다.
  ///
  /// 네 손잡이가 이 열다섯 줄을 이름만 바꿔 따로 적고 있었다(정리 잡 반복
  /// 310). 한 길만 어긋나면 그 단추로 실패했을 때 영어 원문이 뜨거나 아무
  /// 말도 없다.
  Future<void> _runSocialSignIn(
    String name,
    Future<void> Function(UserProvider users) signIn,
  ) async {
    final userProvider = context.read<UserProvider>();
    try {
      await signIn(userProvider);
      if (!mounted) return;
      if (userProvider.currentUser != null) {
        showToast(userProvider.createdAccount
            ? signedUpMessage(name)
            : signedInMessage(name));
      }
    } on NaverEmailInUseException catch (e) {
      if (!mounted) return;
      showToast(e.message);
    } on FirebaseAuthException catch (e) {
      if (!mounted) return;
      showToast(userErrorMessage(e, fallback: signInFailedMessage(name)));
    } catch (e) {
      if (!mounted) return;
      showToast(signInFailedMessage(name));
    }
  }

  Future<void> _onGoogleSignIn() =>
      _runSocialSignIn('구글', (users) => users.signInWithGoogle());

  Future<void> _onKakaoSignIn() =>
      _runSocialSignIn('카카오', (users) => users.signInWithKakao());

  Future<void> _onNaverSignIn() =>
      _runSocialSignIn('네이버', (users) => users.signInWithNaver());

  Future<void> _onAppleSignIn() =>
      _runSocialSignIn('애플', (users) => users.signInWithApple());

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: context.tokens.surface,
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 480),
            child: SingleChildScrollView(
              padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 48),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  // 로고 영역
                  Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      // 화면 안에서는 배경 없는 그림을 쓴다(사용자 요청).
                      // 앱 아이콘은 배경까지 들어간 것을 쓰지만, 글자 옆에
                      // 놓을 때는 네모 배경이 보여서 어울리지 않는다.
                      //
                      // 원본이 1254px이라 64px 자리에 그대로 풀면 메모리를
                      // 6MB 넘게 쓴다. 3배 화면에 맞춰 192px로만 푼다.
                      Image.asset('assets/icons/new_app_icon.png',
                          width: 64,
                          height: 64,
                          cacheWidth: 192,
                          cacheHeight: 192),
                      const SizedBox(width: 8),
                      Text(
                        '패로킷',
                        style: context.texts.headlineLarge
                            .copyWith(letterSpacing: -1),
                      ),
                    ],
                  ),
                  if (_lastWay case final way?) ...[
                    const SizedBox(height: 24),
                    Text(
                      lastSignInWayText(way),
                      textAlign: TextAlign.center,
                      style: context.texts.bodyMedium
                          .copyWith(color: context.tokens.textSecondary),
                    ),
                    const SizedBox(height: 32),
                  ] else
                    const SizedBox(height: 64),
                  // 입력 폼
                  Form(
                    key: _formKey,
                    autovalidateMode: _autovalidate,
                    child: AutofillGroup(
                      onDisposeAction: AutofillContextAction.cancel,
                      child: _buildFormFields(),
                    ),
                  ),
                  // '자동 로그인' 체크 상자가 있었지만 값이 어디에도 쓰이지
                  // 않았다. 꺼 두어도 로그인 상태는 그대로 남아서, 끄면 안
                  // 남는 줄 알았던 사람에게는 거짓말이었다. 지금 로그인은
                  // 늘 유지되므로 상자를 뺀다(5차).
                  const SizedBox(height: 32),
                  // 로그인 버튼
                  _buildSubmitButton(),
                  const SizedBox(height: 16),
                  // 비밀번호 재설정 | 회원가입
                  Row(
                    mainAxisAlignment: MainAxisAlignment.end,
                    children: [
                      _buildTextLink('비밀번호를 잊으셨나요?', _openFindPassword),
                      // 꾸밈 구분선이라 화면 읽기에서 뺀다 — TalkBack이 '|'를 따로 읽었다(12-20).
                      ExcludeSemantics(
                        child: Text('|',
                            style:
                                TextStyle(color: context.tokens.textTertiary)),
                      ),
                      _buildTextLink(
                          '회원가입', () => context.pushNamed(AppRoutes.signUp)),
                    ],
                  ),
                  const SizedBox(height: 16),
                  // 또는 구분선
                  Row(
                    children: [
                      const Expanded(child: Divider()),
                      Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 16),
                        child: Text('또는',
                            style: context.texts.bodyMedium
                                .copyWith(color: context.tokens.textTertiary)),
                      ),
                      const Expanded(child: Divider()),
                    ],
                  ),
                  const SizedBox(height: 32),
                  // 소셜 로그인 아이콘
                  Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      _buildSocialIcon('assets/icons/google_icon.png',
                          label: '구글로 로그인', onTap: _onGoogleSignIn),
                      const SizedBox(width: 32),
                      _buildSocialIcon('assets/icons/kakao_icon.png',
                          label: '카카오로 로그인', onTap: _onKakaoSignIn),
                      const SizedBox(width: 32),
                      _buildSocialIcon('assets/icons/naver_icon.png',
                          label: '네이버로 로그인', onTap: _onNaverSignIn),
                      // 안드로이드의 애플 로그인은 웹 로그인 설정(애플 Service ID와
                      // Firebase 콘솔)이 있어야 하는데 아직 없어 누르면 늘
                      // 실패했다(점검 12-23). 설정하면 이 조건을 지운다.
                      if (defaultTargetPlatform != TargetPlatform.android) ...[
                        const SizedBox(width: 32),
                        _buildSocialIcon('assets/icons/apple_icon.png',
                            label: '애플로 로그인', onTap: _onAppleSignIn),
                      ],
                    ],
                  ),
                  const SizedBox(height: 32),
                  const LegalConsentNotice(action: '로그인하면'),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  /// 글자만 있는 단추. 누르는 자리가 글자 높이(17)뿐이라 자꾸 빗나갔다(12-26).
  Widget _buildTextLink(String text, VoidCallback onPressed) => TextButton(
        onPressed: onPressed,
        style: TextButton.styleFrom(
          minimumSize: const Size(48, 48),
          padding: const EdgeInsets.symmetric(horizontal: 10),
        ),
        child: Text(
          text,
          style:
              context.texts.labelMedium.copyWith(color: context.tokens.primary),
        ),
      );

  Widget _buildFormFields() {
    return Column(
      children: [
        AuthEmailField(
          controller: _emailController,
          validator: emailFieldError,
        ),
        const SizedBox(height: 16),
        AuthPasswordField(
          controller: _passwordController,
          autofillHints: const [AutofillHints.password],
          textInputAction: TextInputAction.done,
          onSubmitted: _onSubmit,
          validator: passwordFieldError,
        ),
        if (_wrongAccount)
          Padding(
            padding: const EdgeInsets.only(top: 12),
            child: Semantics(
              liveRegion: true,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                    wrongAccountMessage,
                    style: context.texts.bodyMedium
                        .copyWith(color: context.tokens.danger),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    otherWayHint,
                    style: context.texts.bodySmall
                        .copyWith(color: context.tokens.textSecondary),
                  ),
                ],
              ),
            ),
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
            // 글 스타일의 어두운 색이 단추의 흰 글자색을 덮어 파란 바탕에 검은 글이
            // 됐다(안드로이드 점검 12-20). 흰색을 직접 준다.
            : Text(
                '로그인',
                style: context.texts.titleMedium.copyWith(color: Colors.white),
              ),
      ),
    );
  }

  /// 소셜 로그인 단추. 그림만 있어서 화면 읽기로는 무엇인지 알 수 없었고
  /// 길게 눌러도 이름이 안 떴다(5차, 다른 아이콘 단추와 같게 맞춘다).
  Widget _buildSocialIcon(String assetPath,
      {required String label, VoidCallback? onTap}) {
    return Tooltip(
      message: label,
      child: Semantics(
        button: true,
        label: label,
        child: GestureDetector(
          onTap: _isLoading ? null : onTap,
          child: Container(
            width: 50,
            height: 50,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withValues(alpha: 0.05),
                  blurRadius: 8,
                  offset: const Offset(0, 4),
                ),
              ],
            ),
            child: ClipOval(
              child: Image.asset(
                assetPath,
                fit: BoxFit.cover,
              ),
            ),
          ),
        ),
      ),
    );
  }
}
