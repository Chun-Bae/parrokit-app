// 로그인·가입·비밀번호 찾기의 이메일 칸과 비밀번호 칸(12-26).
//
// 세 화면이 같은 모양을 따로 적고 있었고, 비밀번호를 잊지 않게 돕는 것들이
// 어디에도 없었다: 폰의 비밀번호 저장(자동 완성), 친 비밀번호 보기, 이메일을
// 잘못 친 것 알려 주기.

import 'package:flutter/material.dart';
import 'package:parrokit/core/shared/theme/app_tokens.dart';
import 'package:parrokit/features/auth/email_typo.dart';

/// 세 화면의 입력 칸 모양.
InputDecoration authFieldDecoration(
  BuildContext context, {
  required String label,
  required IconData icon,
  Widget? suffixIcon,
}) =>
    InputDecoration(
      labelText: label,
      labelStyle: TextStyle(
          color: context.tokens.textTertiary, fontWeight: FontWeight.w500),
      floatingLabelStyle:
          TextStyle(color: context.tokens.primary, fontWeight: FontWeight.bold),
      prefixIconColor: WidgetStateColor.resolveWith((states) =>
          states.contains(WidgetState.focused)
              ? context.tokens.primary
              : context.tokens.textTertiary),
      prefixIcon: Icon(icon),
      suffixIcon: suffixIcon,
      suffixIconColor: context.tokens.textTertiary,
      enabledBorder: UnderlineInputBorder(
        borderSide: BorderSide(color: context.tokens.borderStrong),
      ),
      focusedBorder: UnderlineInputBorder(
        borderSide: BorderSide(color: context.tokens.primary, width: 2),
      ),
    );

/// 이메일 칸. 뒷자리를 잘못 친 것 같으면 아래에 고치는 단추가 뜬다.
class AuthEmailField extends StatefulWidget {
  const AuthEmailField({
    super.key,
    required this.controller,
    required this.validator,
    this.autofillHints = const [AutofillHints.username, AutofillHints.email],
    this.textInputAction = TextInputAction.next,
    this.onSubmitted,
  });

  final TextEditingController controller;
  final FormFieldValidator<String> validator;
  final Iterable<String> autofillHints;
  final TextInputAction textInputAction;
  final VoidCallback? onSubmitted;

  @override
  State<AuthEmailField> createState() => _AuthEmailFieldState();
}

class _AuthEmailFieldState extends State<AuthEmailField> {
  final _focus = FocusNode();

  @override
  void dispose() {
    _focus.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        TextFormField(
          controller: widget.controller,
          focusNode: _focus,
          keyboardType: TextInputType.emailAddress,
          autocorrect: false,
          autofillHints: widget.autofillHints,
          textInputAction: widget.textInputAction,
          onFieldSubmitted:
              widget.onSubmitted == null ? null : (_) => widget.onSubmitted!(),
          decoration:
              authFieldDecoration(context, label: '이메일', icon: Icons.person),
          validator: widget.validator,
        ),
        ListenableBuilder(
          listenable: Listenable.merge([widget.controller, _focus]),
          builder: (context, _) {
            final email = widget.controller.text;
            final domain = emailDomainFix(email, typing: _focus.hasFocus);
            if (domain == null) return const SizedBox.shrink();
            return Padding(
              padding: const EdgeInsets.only(top: 8),
              child: OutlinedButton(
                onPressed: () {
                  final fixed = withEmailDomain(email, domain);
                  widget.controller.value = TextEditingValue(
                    text: fixed,
                    selection: TextSelection.collapsed(offset: fixed.length),
                  );
                },
                child: Text('$domain으로 바꾸기'),
              ),
            );
          },
        ),
      ],
    );
  }
}

/// 비밀번호 칸. 눈 단추로 친 것을 볼 수 있다.
class AuthPasswordField extends StatefulWidget {
  const AuthPasswordField({
    super.key,
    required this.controller,
    required this.validator,
    required this.autofillHints,
    this.label = '비밀번호',
    this.textInputAction = TextInputAction.next,
    this.onSubmitted,
  });

  final TextEditingController controller;
  final FormFieldValidator<String> validator;
  final Iterable<String> autofillHints;
  final String label;
  final TextInputAction textInputAction;
  final VoidCallback? onSubmitted;

  @override
  State<AuthPasswordField> createState() => _AuthPasswordFieldState();
}

class _AuthPasswordFieldState extends State<AuthPasswordField> {
  bool _shown = false;

  @override
  Widget build(BuildContext context) {
    return TextFormField(
      controller: widget.controller,
      obscureText: !_shown,
      autocorrect: false,
      enableSuggestions: false,
      autofillHints: widget.autofillHints,
      textInputAction: widget.textInputAction,
      onFieldSubmitted:
          widget.onSubmitted == null ? null : (_) => widget.onSubmitted!(),
      decoration: authFieldDecoration(
        context,
        label: widget.label,
        icon: Icons.lock,
        suffixIcon: IconButton(
          tooltip: '${widget.label} ${_shown ? '숨기기' : '보기'}',
          icon: Icon(_shown
              ? Icons.visibility_off_outlined
              : Icons.visibility_outlined),
          onPressed: () => setState(() => _shown = !_shown),
        ),
      ),
      validator: widget.validator,
    );
  }
}
