import 'dart:async';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:parrokit/core/shared/theme/app_tokens.dart';

/// 소리로 만든 클립의 표지.
///
/// 음성 만들기나 mp3로 만든 클립은 앱이 까만 영상으로 바꿔 담는다. 그래서 보관함에
/// 까만 네모만 줄지어 서 있었고, 표지를 못 불러온 것처럼 보였다(아이폰, 12-28).
/// 저장된 표지는 그대로 두고 그릴 때만 바꾼다. 전에 만든 클립에도 바로 듣는다.
class SoundCover extends StatelessWidget {
  const SoundCover({super.key, this.iconSize = 28});

  final double iconSize;

  @override
  Widget build(BuildContext context) => ColoredBox(
        color: context.tokens.primary.withValues(alpha: 0.12),
        child: Center(
          child: Icon(Icons.graphic_eq_rounded,
              size: iconSize, color: context.tokens.primary),
        ),
      );
}

/// [bytes]가 온통 까만 그림인지 보고 알맞은 표지를 그리게 한다.
///
/// 다 보기 전에는 까맣지 않은 것으로 친다. 한 번 본 그림은 기억한다.
class CoverBuilder extends StatefulWidget {
  const CoverBuilder({super.key, required this.bytes, required this.builder});

  final Uint8List? bytes;
  final Widget Function(BuildContext context, bool soundOnly) builder;

  @override
  State<CoverBuilder> createState() => _CoverBuilderState();
}

class _CoverBuilderState extends State<CoverBuilder> {
  @override
  void initState() {
    super.initState();
    _look();
  }

  @override
  void didUpdateWidget(CoverBuilder oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!identical(oldWidget.bytes, widget.bytes)) _look();
  }

  void _look() {
    final bytes = widget.bytes;
    if (bytes == null || _black[bytes] != null) return;
    unawaited(isBlackCover(bytes).then((black) {
      if (black && mounted) setState(() {});
    }));
  }

  @override
  Widget build(BuildContext context) {
    final bytes = widget.bytes;
    return widget.builder(context, bytes != null && (_black[bytes] ?? false));
  }
}

final _black = Expando<bool>();

/// 표지가 온통 까만지. 아주 작게 풀어서 본다.
@visibleForTesting
Future<bool> isBlackCover(Uint8List bytes) async {
  final known = _black[bytes];
  if (known != null) return known;
  var black = false;
  try {
    final codec = await ui.instantiateImageCodec(bytes, targetWidth: 16);
    final image = (await codec.getNextFrame()).image;
    final data = await image.toByteData();
    image.dispose();
    codec.dispose();
    if (data != null) {
      black = true;
      for (var i = 0; black && i + 3 < data.lengthInBytes; i += 4) {
        black = data.getUint8(i + 3) == 255 &&
            data.getUint8(i) <= _dark &&
            data.getUint8(i + 1) <= _dark &&
            data.getUint8(i + 2) <= _dark;
      }
    }
  } catch (_) {/* 못 푸는 그림은 그대로 둔다. */}
  _black[bytes] = black;
  return black;
}

/// 이보다 밝은 점이 하나라도 있으면 영상으로 본다. 어두운 장면은 이보다 밝다.
const _dark = 6;
