import 'package:parrokit/core/shared/utils/action_failed_text.dart';
import 'package:parrokit/core/shared/utils/network_error.dart';
import 'package:parrokit/features/community/shell/domain/usecases/post/upload_post_images.dart';

/// 커뮤니티에서 실패했을 때 사람에게 보여줄 말(5차 310).
///
/// 전에는 Provider가 `e.toString()`을 그대로 담아서, 글쓰기 실패 창에
/// `[cloud_firestore/permission-denied] ...` 같은 글이 떴다. 무엇이 안 됐는지도,
/// 무엇을 하면 되는지도 알 수 없었다. 예외는 로그에만 남긴다.
enum CommunityJob {
  /// 목록·상세 불러오기
  load,

  /// 글·댓글 올리기
  write,

  /// 글 고치기
  edit,

  /// 글·댓글 지우기
  delete,

  /// 공감 누르기
  like,

  /// 투표하기
  vote,

  /// 답변 채택하기
  accept,
}

/// 사진을 못 올려 글도 올리지 않았을 때.
const String photoUploadFailedMessage =
    '사진을 올리지 못했어요. 인터넷을 확인하거나 사진을 빼고 다시 해 주세요.';

String communityErrorText(CommunityJob job, Object error) {
  if (error is PhotoUploadFailed) return photoUploadFailedMessage;
  if (looksOffline(error)) {
    return offlineMessage;
  }
  if (looksPermissionDenied(error)) {
    return permissionDeniedMessage;
  }
  return switch (job) {
    CommunityJob.load => '불러오지 못했어요. 잠시 뒤 다시 해 주세요.',
    CommunityJob.write => '올리지 못했어요. 잠시 뒤 다시 해 주세요.',
    CommunityJob.edit => '고치지 못했어요. 잠시 뒤 다시 해 주세요.',
    CommunityJob.delete => deleteFailedShortMessage,
    CommunityJob.like => '공감을 남기지 못했어요. 잠시 뒤 다시 해 주세요.',
    CommunityJob.vote => '투표하지 못했어요. 잠시 뒤 다시 해 주세요.',
    CommunityJob.accept => '답변을 채택하지 못했어요. 잠시 뒤 다시 해 주세요.',
  };
}

/// 로그인해야 할 수 있는 일을 눌렀을 때 쓰는 말(5차 312).
///
/// 전에는 화면마다 '로그인이 필요해요.'와 '로그인하고 다시 해 주세요.'가 섞여
/// 있었다. 필요하다는 말만으로는 무엇을 하라는 것인지 알기 어려워, 할 일을
/// 적은 쪽으로 맞췄다.
const String communityLoginRequiredText = '로그인하고 다시 해 주세요.';
