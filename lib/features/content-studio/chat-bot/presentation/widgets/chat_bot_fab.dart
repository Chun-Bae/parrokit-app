import 'package:flutter/material.dart';
import 'package:parrokit/features/content-studio/shared/studio_colors.dart';
import 'chat_bot_sheet.dart';

class ChatBotFab extends StatefulWidget {
  const ChatBotFab({super.key, this.onTriggerAction});

  final void Function(int tabIndex, Map<String, dynamic>? actionData)?
      onTriggerAction;

  @override
  State<ChatBotFab> createState() => _ChatBotFabState();
}

class _ChatBotFabState extends State<ChatBotFab>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;
  late final Animation<double> _pulseAnimation;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1500),
    );

    _pulseAnimation = Tween<double>(begin: 1.0, end: 1.05).animate(
      CurvedAnimation(parent: _controller, curve: Curves.easeInOut),
    );
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    // 폰에서 움직임을 줄여 둔 사람에게는 숨 쉬는 움직임을 보여 주지 않는다.
    if (MediaQuery.disableAnimationsOf(context)) {
      _controller.value = 0;
    } else if (!_controller.isAnimating) {
      _controller.repeat(reverse: true);
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    // AI스러운 그라데이션 및 효과
    const gradientColors = [
      StudioColors.generalPurple, // Purple
      StudioColors.videoBlue, // Blue
    ];

    // 이름표는 움직이는 그림 **밖에** 둔다. 안에 있으면 단추 자리가 화면마다
    // 바뀐 것으로 알려져, 제작 화면에 있는 내내 화면 읽기에 새 소식이 쉬지 않고
    // 갔다(12-26, 안드로이드 화면 검사 도구가 끝내 못 읽었다).
    return Semantics(
      container: true,
      button: true,
      label: '챗봇 열기',
      child: AnimatedBuilder(
        animation: _pulseAnimation,
        builder: (context, child) => Transform.scale(
          scale: _pulseAnimation.value,
          child: Container(
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(30),
              boxShadow: [
                BoxShadow(
                  color: gradientColors[0]
                      .withValues(alpha: 0.3 * _controller.value),
                  blurRadius: 16,
                  spreadRadius: 4 * _controller.value,
                  offset: const Offset(0, 4),
                ),
              ],
            ),
            child: child,
          ),
        ),
        child: Material(
          color: Colors.transparent,
          child: InkWell(
            borderRadius: BorderRadius.circular(30),
            onTap: () => showChatBotSheet(
              context,
              onTriggerAction: widget.onTriggerAction,
            ),
            child: Ink(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                gradient: const LinearGradient(
                  colors: gradientColors,
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                ),
                border: Border.all(
                  color: Colors.white.withValues(alpha: 0.2),
                  width: 1,
                ),
              ),
              child: const Icon(
                Icons.smart_toy_rounded,
                color: Colors.white,
                size: 24,
              ),
            ),
          ),
        ),
      ),
    );
  }
}
