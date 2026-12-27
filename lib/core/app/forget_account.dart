import 'dart:async';

import 'package:parrokit/core/state/provider/background_playback_provider.dart';
import 'package:parrokit/core/state/provider/clip_playback_holder.dart';
import 'package:parrokit/core/state/provider/clip_provider.dart';
import 'package:parrokit/features/community/shell/presentation/providers/community_provider.dart';

/// 떠난 계정의 것 중 앱이 켜진 동안 들고 있던 것을 비운다.
///
/// 전에는 더보기의 '로그아웃'만 이 일을 했다. 회원탈퇴나 저절로 로그아웃된
/// 뒤에 가족이 자기 계정으로 들어오면, 앞사람이 누른 공감·스크랩·투표가 자기
/// 것처럼 켜져 있었다. 듣던 클립은 '로그아웃'으로 나가도 로그인 화면에서까지
/// 소리가 이어졌다(손님 눈 목록 29 '두2', 12-26).
void forgetAccount({
  required CommunityProvider community,
  required ClipProvider clips,
  required ClipPlaybackHolder playback,
  required BackgroundPlaybackProvider background,
}) {
  community.clear();
  clips.resetTransientUiState();
  if (playback.clipId != null) unawaited(playback.stop());
  if (background.current != null) unawaited(background.stop());
}
