import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';

/// 글·댓글 쓴 사람의 동그란 사진.
///
/// 사진 주소가 있어도 파일이 지워졌거나 못 받으면 [icon]이 보인다. 전에는 사진을
/// `backgroundImage`로만 넣고 아이콘은 주소가 없을 때만 그려서, 사진을 바꾼 사람의
/// 옛 글 자리가 빈 원이었다(손님 눈 목록 40 '차3').
class CommunityAvatar extends StatelessWidget {
  const CommunityAvatar({
    super.key,
    required this.photoUrl,
    this.radius,
    this.backgroundColor,
    this.icon = Icons.person,
    this.iconSize,
    this.iconColor,
  });

  /// null이거나 비면 [icon]만 그린다.
  final String? photoUrl;
  final double? radius;
  final Color? backgroundColor;
  final IconData icon;
  final double? iconSize;
  final Color? iconColor;

  @override
  Widget build(BuildContext context) {
    final url = photoUrl;
    final hasPhoto = url != null && url.isNotEmpty;
    return CircleAvatar(
      radius: radius,
      backgroundColor: backgroundColor,
      foregroundImage: hasPhoto ? CachedNetworkImageProvider(url) : null,
      onForegroundImageError: hasPhoto ? (_, __) {} : null,
      child: Icon(icon, size: iconSize, color: iconColor),
    );
  }
}
