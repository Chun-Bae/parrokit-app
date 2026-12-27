import 'package:parrokit/features/auth/auth_result_text.dart';
import 'package:parrokit/features/auth/auth_fields.dart';
import 'package:parrokit/features/auth/auth_input_text.dart';
import 'package:parrokit/core/shared/utils/user_error_message.dart';
import 'package:parrokit/core/shared/utils/app_logger.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:parrokit/core/shared/theme/app_radius.dart';
import 'package:parrokit/core/shared/theme/app_tokens.dart';
import 'package:go_router/go_router.dart';
import 'package:parrokit/core/shared/utils/show_toast.dart';
import 'package:provider/provider.dart';
import 'package:parrokit/core/state/provider/user_provider.dart';
import 'package:parrokit/core/shared/theme/components/typography/app_texts_theme.dart';

class FindPwScreen extends StatefulWidget {
  const FindPwScreen({super.key, this.initialEmail = ''});

  /// 로그인 화면에서 적던 이메일.
  final String initialEmail;

  @override
  State<FindPwScreen> createState() => _FindPwScreenState();
}

class _FindPwScreenState extends State<FindPwScreen> {
  late final _emailController =
      TextEditingController(text: widget.initialEmail);
  final _formKey = GlobalKey<FormState>();

  /// 한 번 막힌 뒤에는 고치는 대로 다시 본다. 전에는 칸을 채워도 빨간
  /// '적어 주세요'가 단추를 다시 누를 때까지 남았다(안드로이드 점검 12-23).
  var _autovalidate = AutovalidateMode.disabled;

  /// 메일을 보낸 이메일. 칸의 이메일을 고치면 아직 안 보낸 것이다.
  String? _sentTo;

  @override
  void dispose() {
    _emailController.dispose();
    super.dispose();
  }

  bool get _isLoading => context.watch<UserProvider>().isLoading;

  Future<void> _onSubmit() async {
    // 키보드의 '완료'로도 들어온다.
    if (context.read<UserProvider>().isLoading) return;
    if (!_formKey.currentState!.validate()) {
      setState(() => _autovalidate = AutovalidateMode.onUserInteraction);
      return;
    }

    final email = _emailController.text.trim();
    final userProvider = context.read<UserProvider>();

    try {
      await userProvider.sendPasswordResetEmail(email);
      if (!mounted) return;
      if (_sentTo == email) showToast(resetMailSentAgainMessage);
      FocusScope.of(context).unfocus();
      setState(() => _sentTo = email);
    } on FirebaseAuthException catch (e) {
      if (!mounted) return;
      switch (e.code) {
        case 'user-not-found':
          showToast(emailNotFoundMessage);
        case 'invalid-email':
          showToast(emailInvalidMessage);
        default:
          showToast(userErrorMessage(e, fallback: resetMailFailedMessage));
      }
    } catch (e) {
      // FirebaseAuthException만 잡고 있었다. 그 밖의 예외는 아무 데도 안
      // 잡혀서 토스트조차 안 뜬다. 버튼이 먹통인 것으로 보인다.
      AppLogger.e('[Auth] 비밀번호 재설정 메일 전송 실패', error: e);
      if (!mounted) return;
      showToast(resetMailFailedMessage);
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
          '비밀번호 재설정',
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
                  Text(
                    '비밀번호 재설정',
                    style: context.texts.headlineSmall
                        .copyWith(letterSpacing: -0.5),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    findPasswordGuide,
                    style: context.texts.bodyMedium.copyWith(
                        color: context.tokens.textSecondary,
                        letterSpacing: -0.5),
                  ),
                  const SizedBox(height: 32),
                  Form(
                    key: _formKey,
                    autovalidateMode: _autovalidate,
                    child: AuthEmailField(
                      controller: _emailController,
                      textInputAction: TextInputAction.done,
                      onSubmitted: _onSubmit,
                      validator: emailFieldError,
                    ),
                  ),
                  ListenableBuilder(
                    listenable: _emailController,
                    builder: (context, _) {
                      final email = _emailController.text.trim();
                      if (_sentTo != email || email.isEmpty) {
                        return Padding(
                          padding: const EdgeInsets.only(top: 48),
                          child: _buildSubmitButton(),
                        );
                      }
                      return Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          const SizedBox(height: 24),
                          _buildSentNotice(),
                          const SizedBox(height: 24),
                          _buildBackToSignInButton(email),
                          const SizedBox(height: 8),
                          TextButton(
                            onPressed: _isLoading ? null : _onSubmit,
                            child: const Text('메일 다시 보내기'),
                          ),
                        ],
                      );
                    },
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  /// 보낸 뒤에 남는 안내. 전에는 잠깐 뜨는 알림만 남기고 로그인 화면으로
  /// 돌아가, 안 오면 어떻게 하는지 알 수 없었다(12-26).
  Widget _buildSentNotice() {
    return Semantics(
      liveRegion: true,
      child: Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: context.tokens.primarySoft,
          borderRadius: BorderRadius.circular(AppRadius.md),
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(Icons.mark_email_read_outlined, color: context.tokens.primary),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(resetMailSentMessage, style: context.texts.titleMedium),
                  const SizedBox(height: 4),
                  Text(
                    resetMailMissingHint,
                    style: context.texts.bodySmall
                        .copyWith(color: context.tokens.textSecondary),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildBackToSignInButton(String email) {
    return SizedBox(
      height: 56,
      child: ElevatedButton(
        onPressed: () => context.pop(email),
        style: ElevatedButton.styleFrom(
          backgroundColor: context.tokens.primary,
          foregroundColor: Colors.white,
          elevation: 0,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(32),
          ),
        ),
        child: Text(
          '로그인하러 가기',
          style: context.texts.titleMedium.copyWith(color: Colors.white),
        ),
      ),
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
                '메일 전송',
                // 글 스타일 색이 단추의 흰 글자색을 덮었다(12-20). 흰색을 직접 준다.
                style: context.texts.titleMedium.copyWith(color: Colors.white),
              ),
      ),
    );
  }
}
