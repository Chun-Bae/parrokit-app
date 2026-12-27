import 'package:flutter/material.dart';

class CircleIconButton extends StatelessWidget {
  const CircleIconButton({
    super.key,
    required this.icon,
    required this.onTap,
    this.tooltip,
    this.emphasized = false,
    this.bg,
    this.fg,
    this.size = 44,
    this.isLight = true,
  });

  final IconData icon;
  final VoidCallback onTap;
  final String? tooltip;
  final bool emphasized;
  final Color? bg;
  final Color? fg;
  final double size;
  final bool isLight;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final background = bg ??
        (emphasized
            ? Colors.white
            : (isLight ? cs.surface.withValues(alpha: 0.9) : Colors.white12));
    final foreground = fg ??
        (emphasized ? cs.primary : (isLight ? cs.onSurface : Colors.white));

    final btn = InkWell(
      customBorder: const CircleBorder(),
      onTap: onTap,
      child: Container(
        width: size,
        height: size,
        decoration: BoxDecoration(
          color: background,
          shape: BoxShape.circle,
        ),
        child: Icon(icon, color: foreground, size: emphasized ? 26 : 22),
      ),
    );

    // '재생' 같은 이름만 읽히고 단추라는 말이 빠졌다(손님 눈 목록 42 '러3',
    // 12-27 아이폰 시뮬레이터).
    return Semantics(
      button: true,
      child: tooltip == null ? btn : Tooltip(message: tooltip!, child: btn),
    );
  }
}
