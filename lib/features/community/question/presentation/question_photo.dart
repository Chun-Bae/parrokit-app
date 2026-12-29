import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';

/// 질문에 붙은 사진. 목록과 글이 같이 쓴다. 받은 것은 게시판 글처럼 폰에 둔다 -
/// 전에는 앱을 켤 때마다, 목록을 오래 내렸다 올 때마다 다시 받았다(12-29).
class QuestionPhoto extends StatelessWidget {
  const QuestionPhoto({super.key, required this.url});

  final String url;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Container(
      width: double.infinity,
      height: 250,
      color: cs.surfaceContainerHigh,
      margin: const EdgeInsets.only(bottom: 12),
      child: CachedNetworkImage(
        imageUrl: url,
        fit: BoxFit.cover,
        memCacheWidth: 1080,
        errorWidget: (_, __, ___) =>
            Icon(Icons.image_not_supported, color: cs.onSurfaceVariant),
      ),
    );
  }
}
