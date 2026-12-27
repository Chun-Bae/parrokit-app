// 계정이 바뀔 때 앞 계정의 것을 비운다(손님 눈 목록 29 '두2', 12-26).
//
// 더보기의 '로그아웃'만 비워서, 회원탈퇴나 저절로 로그아웃된 뒤 가족이 자기
// 계정으로 들어오면 앞사람의 공감·스크랩·투표가 자기 것처럼 켜져 있었다. 듣던
// 클립은 로그인 화면에서까지 소리가 이어졌다.
//
// 실행: flutter test test/core/app/forget_account_test.dart
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:parrokit/core/app/forget_account.dart';
import 'package:parrokit/core/state/provider/background_playback_provider.dart';
import 'package:parrokit/core/state/provider/clip_playback_holder.dart';
import 'package:parrokit/core/state/provider/clip_provider.dart';
import 'package:parrokit/features/community/shell/presentation/providers/community_provider.dart';

final _calls = <String>[];

class _Community extends ChangeNotifier implements CommunityProvider {
  @override
  void clear() => _calls.add('community');
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _Clips extends ChangeNotifier implements ClipProvider {
  @override
  void resetTransientUiState() => _calls.add('clips');
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _Playback extends ChangeNotifier implements ClipPlaybackHolder {
  _Playback(this.clipId);
  @override
  final int? clipId;
  @override
  Future<void> stop() async => _calls.add('playback');
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _Background extends ChangeNotifier implements BackgroundPlaybackProvider {
  _Background(this.current);
  @override
  final BackgroundPlayback? current;
  @override
  Future<void> stop() async => _calls.add('background');
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  setUp(_calls.clear);

  test('앞 계정의 커뮤니티 표시를 비우고, 듣던 클립을 멈춘다', () {
    forgetAccount(
      community: _Community(),
      clips: _Clips(),
      playback: _Playback(3),
      background: _Background(null),
    );
    expect(_calls, ['community', 'clips', 'playback']);
  });

  test('듣던 것이 없으면 소리 쪽은 건드리지 않는다', () {
    forgetAccount(
      community: _Community(),
      clips: _Clips(),
      playback: _Playback(null),
      background: _Background(null),
    );
    expect(_calls, ['community', 'clips']);
  });

  test('로그아웃·탈퇴·저절로 로그아웃 모두 앱이 계정을 보고 부른다', () {
    final app = File('lib/core/app/app.dart').readAsStringSync();
    expect(app, contains('_syncAccount(uid ?? guestAccountId)'));
    expect(app, contains('forgetAccount('));
    expect(app, contains('.refreshRecents()'));
  });
}
