import 'package:flutter/material.dart';
import 'package:parrokit/core/shared/theme/app_radius.dart';
import 'package:parrokit/core/shared/widgets/assist_icon.dart';

/// AI가 채워 주는 단추(뜻·발음·원문 생성, 예문 생성).
///
/// 2026-12-09 사용자 요청: 전에는 화면 폭을 다 쓰는 파란 단추라 바닥의
/// '저장'과 똑같아 보여 헷갈렸다. 그림 색과 같은 계열의 그라데이션을 깔고,
/// 키를 낮추고(40), 글 길이만큼만 차지하게 했다. 자리는 부르는 쪽이 가운데로
/// 둔다.
///
/// 단추 자체는 [FilledButton]이다. [key]는 그 단추에 붙는다 - 테스트와
/// 화면 읽기가 단추를 키로 찾아 `onPressed`를 본다.
Widget assistFillButton(
  BuildContext context, {
  Key? key,
  required AssistKind kind,
  required String label,
  required VoidCallback? onPressed,
  bool busy = false,
}) =>
    _gradientButton(
      context,
      key: key,
      colors: _assistGradient(kind),
      label: label,
      onPressed: onPressed,
      badge: busy
          ? SizedBox.square(
              dimension: 12,
              child: CircularProgressIndicator(
                strokeWidth: 2,
                color: _assistGradient(kind).last,
              ),
            )
          : AssistIcon(kind, size: 14),
    );

/// '예문 더 넣기'. 옆의 '예문 생성'과 같은 모양·색으로 둔다(2026-12-09,
/// 사용자 요청 - 둘이 달라 보여 왜 다르냐고 했다). 그림만 '+'다.
Widget assistAddButton(
  BuildContext context, {
  Key? key,
  required AssistKind kind,
  required String label,
  required VoidCallback? onPressed,
}) =>
    _gradientButton(
      context,
      key: key,
      colors: _assistGradient(kind),
      label: label,
      onPressed: onPressed,
      badge:
          Icon(Icons.add_rounded, size: 16, color: _assistGradient(kind).last),
    );

/// AI 단추의 키.
const double assistButtonHeight = 40;

Widget _gradientButton(
  BuildContext context, {
  Key? key,
  required List<Color> colors,
  required String label,
  required VoidCallback? onPressed,
  required Widget badge,
}) {
  final cs = Theme.of(context).colorScheme;
  final enabled = onPressed != null;
  // 동그란 알약이 아니라 둥근 모서리(사용자 요청). 입력칸과 같은 굴림이다.
  final shape = RoundedRectangleBorder(
    borderRadius: BorderRadius.circular(AppRadius.md),
  );
  return DecoratedBox(
    decoration: ShapeDecoration(
      shape: shape,
      gradient: enabled
          ? LinearGradient(
              colors: colors,
              begin: Alignment.centerLeft,
              end: Alignment.centerRight,
            )
          : null,
      color: enabled ? null : cs.surfaceContainerHighest,
      shadows: enabled
          ? [
              BoxShadow(
                color: colors.last.withValues(alpha: 0.25),
                blurRadius: 8,
                offset: const Offset(0, 2),
              ),
            ]
          : null,
    ),
    child: FilledButton(
      key: key,
      onPressed: onPressed,
      // 글꼴은 손대지 않는다. textStyle을 새로 주면 테마의 글꼴이 빠져
      // 다른 단추와 글자 모양이 달라진다.
      style: FilledButton.styleFrom(
        backgroundColor: Colors.transparent,
        disabledBackgroundColor: Colors.transparent,
        foregroundColor: Colors.white,
        disabledForegroundColor: cs.onSurface.withValues(alpha: 0.38),
        shadowColor: Colors.transparent,
        elevation: 0,
        shape: shape,
        minimumSize: const Size(0, assistButtonHeight),
        padding: const EdgeInsets.symmetric(horizontal: 16),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          // 그림이 파랑·보라라 같은 색 바탕에 묻힌다. 흰 동그라미에 올린다.
          // 그림에도 이름이 있어 화면 읽기가 '뜻·발음·원문'을 두 번 읽었다.
          ExcludeSemantics(
            child: Opacity(
              opacity: enabled ? 1 : 0.5,
              child: Container(
                width: 22,
                height: 22,
                alignment: Alignment.center,
                decoration: const BoxDecoration(
                  color: Colors.white,
                  shape: BoxShape.circle,
                ),
                child: badge,
              ),
            ),
          ),
          const SizedBox(width: 8),
          Text(label),
        ],
      ),
    ),
  );
}

/// 그림([AssistIcon])과 같은 계열. 뜻·발음은 파랑, 예문은 보라.
List<Color> _assistGradient(AssistKind kind) => switch (kind) {
      AssistKind.meaning => const [Color(0xFF5AA2FF), Color(0xFF0064FF)],
      AssistKind.example => const [Color(0xFFA78BFA), Color(0xFF7C3AED)],
    };
