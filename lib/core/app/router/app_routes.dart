// ============================================================================
// lib/core/router/app_routes.dart
// ============================================================================
//
// [역할]
// 라우트 이름 및 경로 상수 정의.
// 앱 전체에서 사용하는 라우트 이름과 경로를 중앙 집중 관리.
//
// [레이어]
// Core Layer > Router
// ============================================================================

import 'package:parrokit/data/models/post.dart';

/// 라우트 이름/경로 상수.
abstract class AppRoutes {
  // ─────────────────────────────────────────────────────────────────
  // Route Names
  // ─────────────────────────────────────────────────────────────────

  static const dashboard = 'dashboard';
  static const community = 'community';
  static const explore = 'explore';
  static const collection = 'collection';
  static const more = 'more';
  static const profileEdit = 'profile_edit';
  static const storageCacheManagement = 'storage_cache_management';
  static const clips = 'clips';
  static const recom = 'recom';
  static const recomResult = 'recom_result';
  static const clipsCreate = 'clips_create';
  static const clipsEdit = 'clips_edit';
  static const clipsPlay = 'clips_play';
  static const contentStudioHub = 'content_studio_hub';
  static const contentStudioCaptioning = 'content_studio_captioning';
  static const contentStudioTts = 'content_studio_tts';
  static const contentStudioVideo = 'content_studio_video';
  static const intro = 'intro';
  static const auth = 'auth';
  static const signIn = 'sign_in';
  static const signUp = 'sign_up';
  static const findPw = 'find_pw';
  static const onboarding = 'onboarding';
  static const payment = 'payment';
  static const paymentSuccess = 'payment_success';
  static const paymentFail = 'payment_fail';
  static const communityBoardView = 'community_board_view';
  static const communityBoardWrite = 'community_board_write';
  static const communityQuestionWrite = 'community_question_write';
  static const communityQuestionView = 'community_question_view';
  static const communityVoteWrite = 'community_vote_write';
  static const communityVoteView = 'community_vote_view';
  static const communityMenu = 'community_menu';
  static const communityNotification = 'community_notification';
  static const communityNotificationSettings =
      'community_notification_settings';
  static const communityActivity = 'community_activity';
  static const communityBlockedUsers = 'community_blocked_users';

  // ─────────────────────────────────────────────────────────────────
  // Route Paths
  // ─────────────────────────────────────────────────────────────────

  static const dashboardPath = '/dashboard';
  static const learningHubPath = '/dashboard/learn';
  static const communityPath = '/community';
  static const communityBoardViewPath = '/community/board/:$postIdParam';
  static const communityBoardWritePath = '/community/board/write';
  static const communityQuestionWritePath = '/community/question/write';
  static const communityQuestionViewPath =
      '/community/question/:$questionIdParam';
  static const communityVoteWritePath = '/community/vote/write';
  static const communityVoteViewPath = '/community/vote/:$voteIdParam';
  static const communityMenuPath = '/community/menu';
  static const communityNotificationPath = '/community/notification';
  static const communityActivityPath = '/community/activity';
  static const communityBlockedUsersPath = '/community/blocked-users';
  static const communityNotificationSettingsPath =
      '/community/notification-settings';
  static const explorePath = '/explore';
  static const collectionPath = '/collection';
  static const morePath = '/more';
  static const profileEditPath = 'profile_edit';
  static const storageCacheManagementPath = '/storage-cache-management';
  static const clipsPath = '/clips';
  static const clipsCreatePath = 'create';
  static const clipsEditPath = 'edit';
  static const clipsPlayPath = 'play';

  /// 콘텐츠 제작 화면들의 길 앞부분(`/content-studio/hub` 등). 예전 첫 화면(bridge)의
  /// 길이었는데 그 화면은 지웠다(2026-12-03). 셸이 이 앞부분으로 탭 바를 숨긴다.
  static const contentStudioBridgePath = '/content-studio';
  static const contentStudioHubPath = '/content-studio/hub';
  static const contentStudioCaptioningPath = '/content-studio/captioning';
  static const contentStudioTtsPath = '/content-studio/tts';
  static const contentStudioVideoPath = '/content-studio/video';
  static const introPath = '/intro';
  static const authPath = '/auth'; // Root of auth flows
  static const signInPath = 'sign-in';
  static const signUpPath = 'sign-up';
  static const findPwPath = 'find-pw';

  /// 로그인 화면의 전체 길(`/auth/sign-in`).
  ///
  /// 라우터의 되돌리기 셋(로그인 안 함, 맨 `/auth`, auth 길 자체)과 로그아웃이
  /// 이 길을 따로 지어 붙이고 있었다(정리 잡 반복 321). 한 곳만 바뀌면 그
  /// 길로 나간 사람만 없는 화면에 떨어진다.
  static const signInFullPath = '$authPath/$signInPath';
  static const onboardingPath = '/onboarding';
  static const paymentPath = '/payment';
  static const paymentSuccessPath = '/payment/success';
  static const paymentFailPath = '/payment/fail';

  /// 네이티브 플레이어 시험 화면. 개발 빌드에서만 등록된다(5차 1단계).
  static const devNativePlayerPath = '/dev/native-player';

  /// 글 화면 셋의 길 변수 이름.
  ///
  /// 길 패턴(`:postId`), 길 짓기(`/community/board/p1`), 라우터 읽기
  /// (`pathParameters['postId']`) 세 곳이 따로 적고 있었다(정리 잡 반복 320).
  /// 한 곳만 바뀌면 알림·목록에서 연 글이 빈 id로 열려 '없는 글'이 된다.
  /// 짓기는 패턴의 변수 자리를 바꿔 만든다.
  static const postIdParam = 'postId';
  static const questionIdParam = 'questionId';
  static const voteIdParam = 'voteId';

  static String communityBoardViewPathOf(String postId) =>
      communityBoardViewPath.replaceFirst(':$postIdParam', postId);

  static String communityQuestionViewPathOf(String questionId) =>
      communityQuestionViewPath.replaceFirst(':$questionIdParam', questionId);

  static String communityVoteViewPathOf(String voteId) =>
      communityVoteViewPath.replaceFirst(':$voteIdParam', voteId);

  /// 게시판 종류에 맞는 글 화면 길(5차 380).
  ///
  /// 알림을 누르면 이 길로 간다. 서버도 푸시에 같은 길을 담아 보내므로
  /// (functions/src/communityNotifications.ts의 buildRoutePath) 규칙이
  /// 어긋나면 알림마다 다른 화면이 열린다. 앱 쪽은 여기 한 곳만 쓴다.
  static String communityViewPathOf(String boardType, String postId) =>
      switch (boardType) {
        questionPostType => communityQuestionViewPathOf(postId),
        votePostType => communityVoteViewPathOf(postId),
        _ => communityBoardViewPathOf(postId),
      };

  /// 클립 재생·고치기 화면이 받는 질의 키(`?clipId=7`).
  ///
  /// 라우터가 읽는 키와 화면들이 붙이는 키가 따로 적혀 있었다(정리 잡 반복
  /// 315). 한쪽만 바뀌면 그 길로 연 플레이어가 '잘못된 주소' 화면이 된다.
  static const clipIdQuery = 'clipId';

  /// 클립 재생 화면 주소. `/clips/play?clipId=7`.
  /// [segment]는 여기부터 열 자막 줄(0부터). 없으면 보던 자리에서 잇는다.
  static String clipsPlayPathOf(int clipId, {int? segment}) =>
      '$clipsPath/$clipsPlayPath?$clipIdQuery=$clipId'
      '${segment != null ? '&$segmentQuery=$segment' : ''}';

  /// 만들기·고치기 화면이 처음 고를 콜렉션 이름의 질의 키.
  static const collectionNameQuery = 'collectionName';

  /// 고치기 화면이 처음 보여 줄 구간의 질의 키(0부터).
  static const segmentQuery = 'segment';

  /// 클립 고치기 화면 주소. [collectionName]을 주면 인코딩해 붙인다
  /// (`/clips/edit?clipId=7&collectionName=…`). [segment]는 처음 보여 줄 구간.
  static String clipsEditPathOf(int clipId,
          {String? collectionName, int? segment}) =>
      '$clipsPath/$clipsEditPath?$clipIdQuery=$clipId'
      '${segment != null && segment > 0 ? '&$segmentQuery=$segment' : ''}'
      '${collectionName != null ? '&$collectionNameQuery=${Uri.encodeComponent(collectionName)}' : ''}';

  /// 내 활동 목록이 받는 질의 키(게시판 종류·활동 종류).
  ///
  /// 주소를 짓는 아래 함수와 라우터가 키와 길을 따로 손으로 적고 있었다(정리
  /// 잡 반복 319). 한쪽만 바뀌면 메뉴에서 연 활동 목록이 'unknown'으로 빈다.
  static const boardTypeQuery = 'boardType';
  static const activityTypeQuery = 'activityType';

  static String communityActivityPathOf(
          {required String boardType, required String activityType}) =>
      '$communityActivityPath?$boardTypeQuery=$boardType'
      '&$activityTypeQuery=$activityType';
}
