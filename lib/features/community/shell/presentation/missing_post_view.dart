// 지워졌거나 못 여는 글을 열었을 때의 화면(5차).
//
// 게시판은 제목이 '게시글을 찾을 수 없습니다.'인 가짜 글을 만들어 보통 글처럼
// 그렸고(공감·스크랩·댓글칸까지 살아 있었다), 질문·투표는 글자 한 줄만
// 보여 줬다. 투표는 그 화면에 위 바가 없어 뒤로 갈 길도 없었다.
import 'package:flutter/material.dart';
import 'package:parrokit/core/shared/theme/components/typography/app_texts_theme.dart';
import 'package:parrokit/core/shared/utils/korean_josa.dart';
import 'package:parrokit/core/shared/widgets/app_empty_state.dart';
import 'package:parrokit/core/shared/widgets/load_failed_state.dart';
import 'package:parrokit/data/models/post.dart';

/// 글 종류에 맞는 이름. 알림·목록에서 쓰는 말과 같게.
String missingPostWord(String boardType) {
  switch (boardType) {
    case questionPostType:
      return '질문';
    case votePostType:
      return '투표';
    default:
      return '글';
  }
}

// '투표을'이 되지 않게 받침에 맞춰 조사를 고른다.
String missingPostTitle(String boardType) =>
    '${eulReul(missingPostWord(boardType))} 볼 수 없어요';

const String missingPostDescription = '지워졌거나 비공개로 바뀌었어요.';

/// 스크랩해 둔 글이나 옛 알림을 눌렀는데 차단한 사람이 쓴 글일 때.
const String blockedPostDescription = '차단한 사람이 쓴 글이에요.';
const String missingPostBackLabel = '뒤로 가기';

/// 게시판·질문·투표 상세가 글을 못 찾았을 때 그리는 화면.
class MissingPostView extends StatelessWidget {
  const MissingPostView({
    super.key,
    required this.boardType,
    required this.appBarTitle,
    this.onRetry,
    this.blocked = false,
  });

  /// 'board' | 'question' | 'vote'
  final String boardType;

  /// 위 바에 쓰는 화면 이름('게시판'·'질문'·'투표').
  final String appBarTitle;

  /// 인터넷이 끊겨 못 읽은 것이면 준다. 그때는 '지워졌다'고 하지 않는다. 전에는
  /// 지하철 터널에서 알림을 누른 사람에게 글이 지워졌다고 했다(손님 눈 목록 28 '포2').
  final VoidCallback? onRetry;

  /// 차단한 사람이 쓴 글이라 안 보여 주는 것인지. 지워진 글이 아니다.
  final bool blocked;

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    return Scaffold(
      backgroundColor: colorScheme.surface,
      appBar: AppBar(
        backgroundColor: colorScheme.surface,
        elevation: 0,
        scrolledUnderElevation: 0,
        leading: IconButton(
          tooltip: '뒤로',
          onPressed: () => Navigator.maybePop(context),
          icon: const Icon(Icons.arrow_back_ios_new_rounded, size: 24),
        ),
        title: Text(
          appBarTitle,
          style:
              context.texts.titleMedium.copyWith(color: colorScheme.onSurface),
        ),
      ),
      body: onRetry != null
          ? LoadFailedState(offline: true, onRetry: onRetry!)
          : AppEmptyState(
              key: const ValueKey('missing-post'),
              icon: blocked ? Icons.block_rounded : Icons.search_off_rounded,
              title: missingPostTitle(boardType),
              description:
                  blocked ? blockedPostDescription : missingPostDescription,
              actionLabel: missingPostBackLabel,
              onAction: () => Navigator.maybePop(context),
            ),
    );
  }
}
