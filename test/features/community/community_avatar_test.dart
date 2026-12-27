// 글·댓글 쓴 사람의 사진을 못 받으면 빈 원이 아니라 사람 그림이 보인다
// (손님 눈 목록 40 '차3').
//
// 실행: flutter test test/features/community/community_avatar_test.dart
import 'dart:io';

import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:parrokit/features/community/shared/presentation/widgets/community_avatar.dart';

void main() {
  Future<CircleAvatar> pump(WidgetTester tester, String? url,
      {IconData icon = Icons.person}) async {
    await tester.pumpWidget(MaterialApp(
        home: Scaffold(body: CommunityAvatar(photoUrl: url, icon: icon))));
    return tester.widget<CircleAvatar>(find.byType(CircleAvatar));
  }

  testWidgets('주소가 없거나 비면 그림만', (tester) async {
    for (final url in [null, '']) {
      final avatar = await pump(tester, url);
      expect(avatar.foregroundImage, isNull);
      expect(find.byIcon(Icons.person), findsOneWidget);
    }
    await pump(tester, null, icon: Icons.block_rounded);
    expect(find.byIcon(Icons.block_rounded), findsOneWidget);
  });

  testWidgets('사진을 못 받아도 그림이 남고 오류가 새지 않는다', (tester) async {
    final avatar = await pump(tester, 'https://x/gone.png');
    expect((avatar.foregroundImage as CachedNetworkImageProvider).url,
        'https://x/gone.png');
    // 파일이 지워져 404가 온 꼴.
    avatar.onForegroundImageError!(StateError('404'), null);
    await tester.pump();
    expect(find.byIcon(Icons.person), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  // 배경 사진만 넣고 주소가 있으면 그림을 빼는 꼴이 다시 생기면 잡는다.
  test('커뮤니티 화면이 못 받는 사진 자리를 빈 원으로 두지 않는다', () {
    final offenders = [
      for (final file in Directory('lib/features/community')
          .listSync(recursive: true)
          .whereType<File>()
          .where((f) => f.path.endsWith('.dart')))
        if (file.readAsStringSync().contains('backgroundImage:')) file.path,
    ];
    expect(offenders, isEmpty);
  });
}
