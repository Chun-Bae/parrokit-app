import 'dart:async';
import 'dart:io';

import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mockito/mockito.dart';
import 'package:parrokit/core/infrastructure/services/firebase/firebase_user_service.dart';
import 'package:parrokit/core/shared/widgets/load_failed_state.dart';
import 'package:parrokit/core/state/provider/user_provider.dart';
import 'package:parrokit/data/models/user.dart';
import 'package:parrokit/features/community/block/data/repositories/block_repository_impl.dart';
import 'package:parrokit/features/community/block/domain/entities/blocked_user.dart';
import 'package:parrokit/features/community/block/presentation/blocked_users_screen.dart';
import 'package:parrokit/features/community/block/presentation/providers/block_provider.dart';
import 'package:provider/provider.dart';

class _MockUserProvider extends Mock implements UserProvider {}

/// 처음에는 [error]를 던지고, 지우면 차단한 사람을 돌려준다.
class _Repository extends BlockRepositoryImpl {
  _Repository(this.error)
      : super(FirebaseUserService(firestore: FakeFirebaseFirestore()));
  Object? error;

  @override
  Future<List<BlockedUser>> loadBlockedUsers(List<String> ids) async {
    if (error != null) throw error!;
    return [for (final id in ids) BlockedUser(id: id, displayName: '참새')];
  }
}

void main() {
  testWidgets('차단 버튼은 닉네임을 넣어야 켜진다', (tester) async {
    final user = _MockUserProvider();
    when(user.currentUser).thenReturn(const AppUser(id: 'u1'));
    final block = BlockProvider(
      BlockRepositoryImpl(
          FirebaseUserService(firestore: FakeFirebaseFirestore())),
      user,
    );
    await tester.pumpWidget(ChangeNotifierProvider<BlockProvider>.value(
      value: block,
      child: const MaterialApp(home: BlockedUsersScreen()),
    ));
    await tester.pump();

    FilledButton button() =>
        tester.widget(find.byKey(const ValueKey('block-submit')));
    expect(button().onPressed, isNull);

    await tester.enterText(find.byType(TextField), '  ');
    await tester.pump();
    expect(button().onPressed, isNull, reason: '공백만은 빈 칸으로 본다');

    await tester.enterText(find.byType(TextField), '앵무');
    await tester.pump();
    expect(button().onPressed, isNotNull);
  });

  // 인터넷이 끊긴 채 열면 '아직 차단한 사용자가 없어요'라고 해서, 차단한
  // 사람이 모두 풀린 것처럼 보였다(손님 눈 목록 35 '지2', 12-26).
  testWidgets('목록을 못 불러왔으면 없다고 하지 않고, 다시 부르면 보인다', (tester) async {
    final user = _MockUserProvider();
    when(user.currentUser)
        .thenReturn(const AppUser(id: 'u1', blockedUserIds: ['u2']));
    final repository = _Repository(StateError('down'));
    await tester.pumpWidget(ChangeNotifierProvider<BlockProvider>(
      create: (_) => BlockProvider(repository, user),
      child: const MaterialApp(home: BlockedUsersScreen()),
    ));
    await tester.pumpAndSettle();
    expect(find.textContaining('아직 차단한'), findsNothing);
    final failed = tester.widget<LoadFailedState>(find.byType(LoadFailedState));
    expect(failed.offline, isFalse);

    repository.error = null;
    failed.onRetry();
    await tester.pumpAndSettle();
    expect(find.byType(LoadFailedState), findsNothing);
    expect(find.text('참새'), findsOneWidget);
  });

  test('인터넷이 끊겨서 못 불러왔으면 그렇게 안다. 다시 되면 지운다', () async {
    final user = _MockUserProvider();
    when(user.currentUser)
        .thenReturn(const AppUser(id: 'u1', blockedUserIds: ['u2']));
    final repository = _Repository(null);
    final block = BlockProvider(repository, user);
    for (final error in [
      const SocketException('no internet'),
      TimeoutException('loadPublicProfile timeout'),
    ]) {
      repository.error = error;
      await block.loadBlockedUsers();
      expect([block.loadFailed, block.loadFailedOffline], [true, true],
          reason: '$error');
    }

    repository.error = null;
    await block.loadBlockedUsers();
    expect([block.loadFailed, block.loadFailedOffline], [false, false]);
  });
}
