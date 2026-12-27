import 'dart:async';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:parrokit/core/content/typed_tags.dart';
import 'package:parrokit/features/community/shared/presentation/widgets/named_when_filled.dart';
import 'package:parrokit/features/community/notification/presentation/providers/community_notification_provider.dart';
import 'package:parrokit/features/community/shared/presentation/comment_input_text.dart';
import 'package:parrokit/features/community/shared/presentation/write_blocked_reason.dart';
import 'package:parrokit/features/community/shared/presentation/photo_view_screen.dart';
import 'package:parrokit/features/community/shared/presentation/pick_post_photos.dart';
import 'package:parrokit/core/shared/widgets/draft_pop_scope.dart';
import 'package:parrokit/features/community/shared/presentation/write_failed_message.dart';
import 'package:parrokit/features/community/shared/presentation/community_write_gate.dart';
import 'package:parrokit/core/shared/utils/korean_josa.dart';
import 'package:parrokit/core/shared/utils/show_toast.dart';
import 'package:parrokit/core/shared/utils/request_id.dart';
import 'package:parrokit/core/shared/utils/write_draft_keeper.dart';
import 'package:parrokit/core/state/provider/user_provider.dart';
import 'package:parrokit/features/community/shell/presentation/missing_post_view.dart';
import 'package:parrokit/features/community/shell/presentation/providers/community_provider.dart';
import 'package:provider/provider.dart';
import 'dart:io';
import 'package:parrokit/features/community/shell/domain/validators/post_validator.dart';
import 'package:image_picker/image_picker.dart';
import 'package:parrokit/features/community/shell/domain/data/community_filters.dart';

import 'package:parrokit/data/models/post.dart';
import 'package:parrokit/core/shared/theme/app_tokens.dart';
import 'package:parrokit/core/shared/theme/components/typography/app_texts_theme.dart';
import 'package:parrokit/core/shared/theme/app_radius.dart';
import 'package:parrokit/core/shared/widgets/app_bottom_sheet.dart';

class BoardWriteScreen extends StatefulWidget {
  final Post? editPost;

  const BoardWriteScreen({super.key, this.editPost});

  /// 테스트에서 고른 사진을 흉내 낸다.
  @visibleForTesting
  static ImagePicker? picker;

  @override
  State<BoardWriteScreen> createState() => _BoardWriteScreenState();
}

class _BoardWriteScreenState extends State<BoardWriteScreen> {
  final TextEditingController _titleController = TextEditingController();
  final TextEditingController _contentController = TextEditingController();
  final TextEditingController _tagController = TextEditingController();
  final FocusNode _tagFocusNode = FocusNode();
  String? _selectedBoardTopic;

  List<String> _tags = [];
  bool _isTagInputActive = false;
  final bool _isImageUploading = false;
  final ImagePicker _picker = BoardWriteScreen.picker ?? ImagePicker();

  // 수정 모드일 때 유지되는 기존 파이어베이스 이미지 URL들
  List<String> _existingImageUrls = [];
  // 갤러리에서 새로 추가한 로컬 파일들
  final List<XFile> _selectedImages = [];

  /// 새 글만 남긴다. 고치던 글은 원래 글이 그대로 있다.
  WriteDraftKeeper? _keeper;

  /// 이 글의 id. 답을 못 받아 다시 올려도 같은 글이 두 개가 되지 않는다.
  String _postId = newLedgerRequestId('p');

  /// 올려도 되는지 서버에 묻는 중. 처음 올리는 사람은 몇 초 걸릴 수 있다.
  bool _isChecking = false;

  /// 사진을 고르러 나가 있는지. 그 사이 앱이 닫히면 고른 사진을 되찾는다.
  bool _isPicking = false;

  bool get _isEditMode => widget.editPost != null;

  /// 질문·투표도 이 화면에서 고친다. 거기에는 없는 주제·태그·사진 칸은 보이지
  /// 않는다. 전에는 질문에 '#태그'를 달고 투표에 사진을 넣어도 글에 안 나왔다
  /// (손님 눈 목록 32 '브2').
  bool get _isBoard =>
      (widget.editPost?.postType ?? boardPostType) == boardPostType;

  /// 고치는 글을 부르는 이름('글'·'질문'·'투표').
  String get _word =>
      missingPostWord(widget.editPost?.postType ?? boardPostType);

  bool get _hasTitle => _titleController.text.trim().isNotEmpty;
  bool get _hasContent => _contentController.text.trim().isNotEmpty;

  /// 새 글은 무엇이든 적었으면, 고치는 글은 원래와 달라졌으면 나갈 때 묻는다.
  bool get _hasDraft {
    final edit = widget.editPost;
    if (edit == null) {
      return _hasTitle ||
          _hasContent ||
          _tags.isNotEmpty ||
          _tagController.text.trim().isNotEmpty ||
          _selectedImages.isNotEmpty;
    }
    return _titleController.text != edit.title ||
        _contentController.text != edit.content ||
        _selectedBoardTopic != edit.category ||
        _selectedImages.isNotEmpty ||
        !listEquals(_existingImageUrls, edit.imageUrls) ||
        _tagController.text.trim().isNotEmpty ||
        _tags.join('\n') != edit.tags.join('\n');
  }

  bool get _canComplete => _blockedReason == null;

  /// 올릴 수 없는 까닭. 질문·투표와 같은 말을 쓴다(5차).
  String? get _blockedReason => writeBlockedReason(
        hasTitle: _hasTitle,
        hasContent: _hasContent,
        hasTopic: _selectedBoardTopic != null,
      );

  @override
  void initState() {
    super.initState();
    if (_isEditMode) {
      final post = widget.editPost!;
      _titleController.text = post.title;
      _contentController.text = post.content;
      _selectedBoardTopic = post.category;
      _tags = List.from(post.tags);
      _existingImageUrls = List.from(post.imageUrls);
    } else {
      _keeper = WriteDraftKeeper(
        kind: boardPostType,
        accountId: context.read<UserProvider?>()?.currentUser?.id ?? '',
        read: _readDraft,
        restore: _restoreDraft,
      );
    }
  }

  Map<String, Object?>? _readDraft() => _hasDraft || _isPicking
      ? {
          'title': _titleController.text,
          'content': _contentController.text,
          'topic': _selectedBoardTopic,
          'tags': _tags,
          'tagText': _tagController.text,
          'postId': _postId,
          'images': [for (final image in _selectedImages) image.path],
          'picking': _isPicking,
        }
      : null;

  Future<void> _restoreDraft(Map<String, dynamic> draft) async {
    final images = [
      for (final path in draft['images'] as List)
        if (File(path as String).existsSync()) XFile(path),
    ];
    // 사진을 고르는 사이 앱이 닫혔으면 고른 사진은 여기로 온다(안드로이드만).
    if (draft['picking'] == true && Platform.isAndroid) {
      images.addAll((await _picker.retrieveLostData()).files ?? const []);
    }
    if (!mounted) return;
    setState(() {
      _titleController.text = draft['title'] as String;
      _contentController.text = draft['content'] as String;
      _selectedBoardTopic = draft['topic'] as String?;
      _tags = List<String>.from(draft['tags'] as List);
      _tagController.text = draft['tagText'] as String? ?? '';
      _isTagInputActive = _tagController.text.isNotEmpty;
      _postId = draft['postId'] as String? ?? _postId;
      _selectedImages.addAll(images.take(PostValidator.maxBoardImages));
    });
  }

  Future<void> _pickPhotos() async {
    const max = PostValidator.maxBoardImages;
    final room = max - _existingImageUrls.length - _selectedImages.length;
    if (room <= 0) {
      showToast('사진은 $max장까지 넣을 수 있어요.');
      return;
    }
    _isPicking = true;
    try {
      final (:photos, :dropped) = await pickPostPhotos(_picker, room: room);
      if (!mounted) return;
      setState(() => _selectedImages.addAll(photos));
      if (dropped) showToast('사진은 $max장까지 넣을 수 있어요.');
    } catch (_) {
      if (mounted) showToast('열 수 없는 사진이에요. 다른 사진을 골라 주세요.');
    } finally {
      _isPicking = false;
    }
  }

  /// 끌어다 놓은 사진의 자리를 바꾼다. 글을 고칠 때 새 사진은 이미 올라가 있는
  /// 사진 뒤에만 놓인다(올릴 때 그 차례로 붙는다).
  void _movePhoto(int from, int to) {
    if (to > from) to--;
    final old = _existingImageUrls.length;
    setState(() {
      if (from < old) {
        _existingImageUrls.insert(
            to.clamp(0, old - 1), _existingImageUrls.removeAt(from));
      } else {
        final photo = _selectedImages.removeAt(from - old);
        _selectedImages.insert(
            (to - old).clamp(0, _selectedImages.length), photo);
      }
    });
  }

  void _removePhoto(int index) => setState(() {
        final old = _existingImageUrls.length;
        index < old
            ? _existingImageUrls.removeAt(index)
            : _selectedImages.removeAt(index - old);
      });

  /// 태그 칸에 적힌 것을 태그로 붙인다. 붙일 수 없으면 까닭을 알리고 false.
  bool _addTypedTag() {
    for (final text in typedTags(_tagController.text)) {
      if (hasTag(_tags, text)) continue;
      if (text.length > PostValidator.maxTagLength) {
        showToast('태그는 ${PostValidator.maxTagLength}글자까지 쓸 수 있어요.');
        return false;
      }
      if (_tags.length >= PostValidator.maxTags) {
        showToast(writeTooManyTagsMessage(PostValidator.maxTags));
        return false;
      }
      setState(() => _tags.add(text));
    }
    _tagController.clear();
    return true;
  }

  void _showBoardTopicSheet() {
    final blue600 = AppTokens.of(context).primary;

    showAppSheet<void>(
      context: context,
      builder: (context) {
        final colorScheme = Theme.of(context).colorScheme;
        return SafeArea(
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Padding(
                  padding: const EdgeInsets.only(bottom: 12),
                  child: Text(
                    '게시판 주제 고르기',
                    textAlign: TextAlign.center,
                    style: context.texts.titleMedium
                        .copyWith(color: colorScheme.onSurface),
                  ),
                ),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: CommunityFilters.board
                      .where((t) => t != '전체')
                      .map((topic) {
                    final selected = topic == _selectedBoardTopic;
                    return ChoiceChip(
                      label: Text(topic),
                      selected: selected,
                      showCheckmark: false,
                      onSelected: (_) {
                        setState(() => _selectedBoardTopic = topic);
                        Navigator.pop(context);
                      },
                      selectedColor: blue600,
                      backgroundColor: colorScheme.surfaceContainerHigh,
                      labelStyle: context.texts.titleMedium.copyWith(
                          color: selected
                              ? colorScheme.onPrimary
                              : colorScheme.onSurfaceVariant),
                      side: BorderSide(
                        width: 1,
                        color: selected ? blue600 : colorScheme.surface,
                      ),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(50),
                      ),
                    );
                  }).toList(),
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  Future<void> _submitPost() async {
    // 올리는 중에 또 누르면 같은 글이 두 개 올라간다(6차 반복 87).
    //
    // 질문 화면은 `if (!_isValid || _isSubmitting) return;`로, 투표 화면은
    // `onPressed: isLoading ? null : …`로 막고 있었다. **게시판만 둘 다
    // 없었다.** 단추가 빙글빙글 돌면서도 눌렸고, 사진이 붙은 글은 올리는
    // 동안이 몇 초라 창이 넓다.
    if (_isChecking || context.read<CommunityProvider>().isLoading) return;

    // 엔터를 누르지 않은 태그도 붙인다. 전에는 말없이 버렸다(손님 눈 목록 30 '푸2').
    if (!_addTypedTag()) return;

    final currentUser = writerOrExplain(context);
    if (currentUser == null) return;

    // 거를 말과 커뮤니티 약속 동의(애플 1.2). 고치기도 지난다.
    setState(() => _isChecking = true);
    final allowed = await passCommunityWriteGate(
      context,
      uid: currentUser.id,
      texts: [_titleController.text, _contentController.text, ..._tags],
      onBlocked: (message) => showWriteFailedMessage(context, message),
    );
    if (!mounted) return;
    setState(() => _isChecking = false);
    if (!allowed) return;

    // 다이얼로그 텍스트와 퍼센티지를 업데이트하기 위한 변수 및 함수
    String statusText = _selectedImages.isEmpty
        ? (_isEditMode ? '${eulReul(_word)} 고치는 중이에요…' : '글을 올리는 중이에요…')
        : '사진 업로드 준비 중...';
    double? currentProgress;
    StateSetter? dialogSetState;

    // 사진 업로드 대기 시간 동안 화면 멈춤(렉) 현상 방지를 위해 강제 로딩 다이얼로그 띄우기
    showDialog(
      context: context,
      barrierDismissible: false, // 바깥 영역 터치해도 안 닫히게 막기
      builder: (context) => StatefulBuilder(
        builder: (context, setState) {
          dialogSetState = setState;
          return PopScope(
            canPop: false, // 안드로이드 뒤로가기 버튼으로도 안 닫히게 막기
            child: AlertDialog(
              content: Row(
                children: [
                  if (currentProgress == null)
                    const CircularProgressIndicator()
                  else
                    CircularProgressIndicator(value: currentProgress),
                  const SizedBox(width: 24),
                  Expanded(child: Text(statusText)),
                ],
              ),
            ),
          );
        },
      ),
    );

    final provider = context.read<CommunityProvider>();
    bool success;

    if (_isEditMode) {
      success = await provider.editPost(
        widget.editPost!.id,
        title: _titleController.text.trim(),
        content: _contentController.text.trim(),
        category: _selectedBoardTopic!,
        authorId: currentUser.id,
        tags: _tags,
        existingImageUrls: _existingImageUrls,
        newImageFiles: _selectedImages.map((x) => File(x.path)).toList(),
        onImageProgress: (current, total, progress) {
          if (dialogSetState != null) {
            dialogSetState!(() {
              statusText =
                  '새 사진 업로드 중... ($current/$total)\n${(progress * 100).toInt()}% 완료';
              currentProgress = progress;
            });
          }
        },
      );
    } else {
      success = await provider.addPost(
        _titleController.text.trim(),
        _contentController.text.trim(),
        _selectedBoardTopic!,
        authorId: currentUser.id,
        authorNickname: currentUser.displayName ?? commentUnknownNickname,
        authorAvatarUrl: currentUser.photoUrl,
        tags: _tags,
        postId: _postId,
        imageFiles: _selectedImages.map((x) => File(x.path)).toList(),
        onImageProgress: (current, total, progress) {
          if (dialogSetState != null) {
            dialogSetState!(() {
              statusText =
                  '사진 업로드 중... ($current/$total)\n${(progress * 100).toInt()}% 완료';
              currentProgress = progress;
            });
          }
        },
      );
    }

    // 올리는 사이 화면이 닫혔어도, 올라간 글은 다시 채우지 않는다.
    if (success) _keeper?.finish();

    // 1. 등록 처리가 끝났으므로 로딩 다이얼로그 먼저 닫기
    if (mounted) {
      Navigator.pop(context);
    }

    // 2. 결과 처리
    if (success && mounted) {
      if (!_isEditMode) {
        unawaited(
            context.read<CommunityNotificationProvider?>()?.askAfterWrite());
      }
      // 저장했으니 쓰던 내용 확인(DraftPopScope)을 거치지 않고 바로 닫는다.
      Navigator.pop(context);
    } else if (mounted && provider.errorMessage != null) {
      showWriteFailedMessage(context, provider.errorMessage!);
    }
  }

  @override
  void dispose() {
    _keeper?.dispose();
    _titleController.dispose();
    _contentController.dispose();
    _tagController.dispose();
    _tagFocusNode.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final busy = _isChecking || context.watch<CommunityProvider>().isLoading;
    final colorScheme = Theme.of(context).colorScheme;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final tokens = AppTokens.of(context);
    final lineColor = tokens.disabled;
    final mutedText = tokens.textDisabled;
    final tipBlue = tokens.primary;
    final panelBg = tokens.surfaceContainer;
    const contentBaseHeight = 230.0;
    const tipAreaHeight = 190.0;
    final contentFieldHeight =
        _hasContent ? contentBaseHeight + tipAreaHeight : contentBaseHeight;

    return DraftPopScope(
      hasDraft: _hasDraft,
      onDiscard: _keeper?.finish,
      child: Stack(
        children: [
          Scaffold(
            backgroundColor: colorScheme.surface,
            resizeToAvoidBottomInset: true,
            body: SafeArea(
              child: Column(
                children: [
                  Padding(
                    padding: const EdgeInsets.fromLTRB(14, 18, 18, 10),
                    child: Row(
                      children: [
                        IconButton(
                          tooltip: '닫기',
                          onPressed: () => Navigator.maybePop(context),
                          icon: Icon(Icons.close,
                              size: 34, color: colorScheme.onSurface),
                        ),
                        Expanded(
                          child: Center(
                            child: Text(
                              // 들어온 버튼·시트와 같은 말로(5차). 예전 '게시글 작성'.
                              _isEditMode ? '$_word 고치기' : '글쓰기',
                              style: context.texts.titleLarge
                                  .copyWith(color: colorScheme.onSurface),
                            ),
                          ),
                        ),
                        TextButton(
                          // 올리는 중에는 아예 안 눌리게 둔다. 돌림표만
                          // 보여 주고 눌리게 두면 두 번 올라간다(반복 87).
                          onPressed: busy
                              ? null
                              : _canComplete
                                  ? _submitPost
                                  : () => showToast(_blockedReason ?? ''),
                          child: busy
                              ? const SizedBox(
                                  width: 20,
                                  height: 20,
                                  child:
                                      CircularProgressIndicator(strokeWidth: 2),
                                )
                              : Text(
                                  _isEditMode ? '수정' : '완료',
                                  style: context.texts.titleLarge.copyWith(
                                      color: _canComplete
                                          ? tokens.primary
                                          : tokens.disabled),
                                ),
                        ),
                      ],
                    ),
                  ),
                  Divider(height: 1, thickness: 1, color: lineColor),
                  Expanded(
                    child: SingleChildScrollView(
                      padding: const EdgeInsets.fromLTRB(0, 0, 0, 16),
                      keyboardDismissBehavior:
                          ScrollViewKeyboardDismissBehavior.onDrag,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          if (_isBoard) ...[
                            Semantics(
                                container: true,
                                button: true,
                                label: '게시판 주제',
                                child: InkWell(
                                  onTap: _showBoardTopicSheet,
                                  child: Padding(
                                    padding:
                                        EdgeInsets.fromLTRB(16, 16, 16, 16),
                                    child: Row(
                                      children: [
                                        Text(
                                          _selectedBoardTopic ?? '주제를 골라 주세요',
                                          style: context.texts.titleLarge
                                              .copyWith(
                                                  color: colorScheme.onSurface),
                                        ),
                                        const SizedBox(width: 8),
                                        Icon(Icons.keyboard_arrow_down_rounded,
                                            size: 32,
                                            color: colorScheme.onSurface),
                                      ],
                                    ),
                                  ),
                                )),
                            Padding(
                              padding:
                                  const EdgeInsets.symmetric(horizontal: 8),
                              child: Divider(
                                  height: 1, thickness: 1, color: lineColor),
                            ),
                          ],
                          Padding(
                            padding: const EdgeInsets.fromLTRB(16, 20, 32, 0),
                            child: namedWhenFilled(
                                '제목',
                                _titleController,
                                TextField(
                                  controller: _titleController,
                                  maxLines: null,
                                  keyboardType: TextInputType.text,
                                  textInputAction: TextInputAction.done,
                                  inputFormatters: wrappedLineFormatters,
                                  onChanged: (_) => setState(() {}),
                                  decoration: InputDecoration(
                                    hintText: writeTitleHint,
                                    hintStyle: context.texts.headlineSmall
                                        .copyWith(color: mutedText),
                                    border: InputBorder.none,
                                    enabledBorder: InputBorder.none,
                                    focusedBorder: InputBorder.none,
                                    errorBorder: InputBorder.none,
                                    disabledBorder: InputBorder.none,
                                    contentPadding: EdgeInsets.zero,
                                  ),
                                  style: context.texts.headlineSmall
                                      .copyWith(color: tokens.textPrimary),
                                )),
                          ),
                          Padding(
                            padding: const EdgeInsets.fromLTRB(16, 18, 32, 0),
                            child: SizedBox(
                              height: contentFieldHeight,
                              child: namedWhenFilled(
                                  '내용',
                                  _contentController,
                                  TextField(
                                    controller: _contentController,
                                    onChanged: (_) => setState(() {}),
                                    minLines: null,
                                    maxLines: null,
                                    expands: true,
                                    textAlignVertical: TextAlignVertical.top,
                                    decoration: InputDecoration(
                                      hintText: !_isBoard
                                          ? writeNeedsContentMessage
                                          :
                                          // 본문 '#자막 #쉐도잉…' 예시는 뺐다(5차). 본문의 #은
                                          // 태그로 읽지 않아서, 쓰면 태그가 붙는 줄 알았다.
                                          // 태그 예시는 아래 태그 칸으로 옮겼다.
                                          '쉐도잉에 도움이 된 표현, 자막 활용 팁, 학습 루틴을 자유롭게 나눠 보세요.',
                                      hintStyle: context.texts.titleMedium
                                          .copyWith(
                                              height: 1.6,
                                              color: tokens.textDisabled),
                                      border: InputBorder.none,
                                      enabledBorder: InputBorder.none,
                                      focusedBorder: InputBorder.none,
                                      errorBorder: InputBorder.none,
                                      disabledBorder: InputBorder.none,
                                      contentPadding: EdgeInsets.zero,
                                    ),
                                    style: context.texts.titleLarge.copyWith(
                                        height: 1.6, color: tokens.textPrimary),
                                  )),
                            ),
                          ),
                          if (_isBoard && !_hasContent) ...[
                            const SizedBox(height: 20),
                            Padding(
                              padding:
                                  const EdgeInsets.symmetric(horizontal: 16),
                              child: Row(
                                children: [
                                  _TipBadge(),
                                  const SizedBox(width: 10),
                                  Expanded(
                                    child: Text(
                                      '쉐도잉 학습과 영상 자막 활용 경험을 나눠 보세요',
                                      style: context.texts.bodyMedium.copyWith(
                                          color:
                                              isDark ? Colors.white : tipBlue),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            const SizedBox(height: 14),
                            Container(
                              margin:
                                  const EdgeInsets.symmetric(horizontal: 16),
                              padding:
                                  const EdgeInsets.fromLTRB(18, 20, 18, 20),
                              decoration: BoxDecoration(
                                color: panelBg,
                                borderRadius:
                                    BorderRadius.circular(AppRadius.md),
                              ),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  _TipBullet(
                                    text: '자동 자막 만들기, 쉐도잉 팁, 학습 루틴을 자유롭게 공유해요.',
                                    forceWhite: isDark,
                                  ),
                                  const SizedBox(height: 14),
                                  _TipBullet(
                                    text:
                                        '외국어 표현, 추천 콘텐츠, 발음 연습 경험처럼 학습에 도움이 되는 이야기를 나눠요.',
                                    forceWhite: isDark,
                                  ),
                                  const SizedBox(height: 14),
                                  _TipBullet(
                                    text:
                                        '저작권을 침해하거나 학습 커뮤니티 성격에 맞지 않는 글은 제한될 수 있어요.',
                                    forceWhite: isDark,
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ],
                      ),
                    ),
                  ),
                  // 등록된 태그 칩들을 보여주는 횡스크롤 영역
                  if (_isBoard && _tags.isNotEmpty)
                    Container(
                      width: double.infinity,
                      padding: const EdgeInsets.symmetric(
                          horizontal: 20, vertical: 8),
                      child: SingleChildScrollView(
                        scrollDirection: Axis.horizontal,
                        child: Row(
                          children: _tags
                              .map((tag) => Padding(
                                    padding: const EdgeInsets.only(right: 8),
                                    child: Chip(
                                      label: Text(tagLabel(tag)),
                                      deleteButtonTooltipMessage: '$tag 태그 빼기',
                                      deleteIcon:
                                          const Icon(Icons.clear, size: 18),
                                      onDeleted: () {
                                        setState(() {
                                          _tags.remove(tag);
                                        });
                                      },
                                      backgroundColor: tokens.primarySoft,
                                      deleteIconColor: tokens.primary,
                                      labelStyle: TextStyle(
                                        color: tokens.primary,
                                        fontWeight: FontWeight.w600,
                                      ),
                                      shape: RoundedRectangleBorder(
                                        borderRadius: BorderRadius.circular(6),
                                        side: const BorderSide(
                                            color: Colors.transparent),
                                      ),
                                    ),
                                  ))
                              .toList(),
                        ),
                      ),
                    ),

                  // 태그 입력창 (활성화 시에만 보임)
                  if (_isTagInputActive)
                    Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 20, vertical: 8),
                      decoration: BoxDecoration(
                        color: panelBg,
                        border: Border(top: BorderSide(color: lineColor)),
                      ),
                      child: TextField(
                        controller: _tagController,
                        focusNode: _tagFocusNode,
                        decoration: InputDecoration(
                          hintText: '예: 쉐도잉, 미드추천 (엔터로 추가)',
                          hintStyle: context.texts.bodyLarge
                              .copyWith(color: tokens.textDisabled),
                          border: InputBorder.none,
                          isDense: true,
                          suffixText:
                              '${_tags.length}/${PostValidator.maxTags}',
                          suffixStyle: context.texts.labelMedium
                              .copyWith(color: tokens.textDisabled),
                        ),
                        textInputAction: TextInputAction.done,
                        onSubmitted: (val) {
                          if (val.trim().isEmpty || !_addTypedTag()) return;
                          _tagFocusNode.requestFocus(); // 계속 입력할 수 있도록 포커스 유지
                        },
                        // 나갈 때 묻는지는 이 칸도 본다.
                        onChanged: (_) => setState(() {}),
                      ),
                    ),
                  if (_existingImageUrls.isNotEmpty ||
                      _selectedImages.isNotEmpty)
                    _PhotoStrip(
                      photos: [
                        for (final url in _existingImageUrls)
                          (key: ValueKey(url), image: NetworkImage(url)),
                        for (final photo in _selectedImages)
                          (
                            key: ObjectKey(photo),
                            image: FileImage(File(photo.path))
                          ),
                      ],
                      onRemove: _removePhoto,
                      onMove: _movePhoto,
                    ),

                  if (_isBoard || _blockedReason != null)
                    Container(
                      decoration: BoxDecoration(
                        border: Border(top: BorderSide(color: lineColor)),
                      ),
                      padding: const EdgeInsets.fromLTRB(28, 6, 28, 8),
                      // 글자를 키우면 까닭이 단추 옆 좁은 자리에서 세 줄로 접혔다. 다
                      // 안 들어가면 아래 줄로 내린다(손님 눈 목록 28 '구2').
                      child: SizedBox(
                        width: double.infinity,
                        child: Wrap(
                          alignment: WrapAlignment.spaceBetween,
                          crossAxisAlignment: WrapCrossAlignment.center,
                          spacing: 12,
                          children: [
                            if (_isBoard)
                              Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Semantics(
                                      container: true,
                                      button: true,
                                      child: GestureDetector(
                                        behavior: HitTestBehavior.opaque,
                                        onTap: _pickPhotos,
                                        child: _BottomTool(
                                            icon: Icons.image_outlined,
                                            label:
                                                '사진 (${_existingImageUrls.length + _selectedImages.length}/${PostValidator.maxBoardImages})'),
                                      )),
                                  const SizedBox(width: 28),
                                  Semantics(
                                      container: true,
                                      button: true,
                                      expanded: _isTagInputActive,
                                      child: GestureDetector(
                                        behavior: HitTestBehavior.opaque,
                                        onTap: () {
                                          setState(() {
                                            _isTagInputActive =
                                                !_isTagInputActive;
                                            if (_isTagInputActive) {
                                              _tagFocusNode.requestFocus();
                                            }
                                          });
                                        },
                                        child: _BottomTool(
                                          icon: Icons.tag_rounded,
                                          label: '태그',
                                          isActive: _isTagInputActive,
                                        ),
                                      )),
                                ],
                              ),
                            // 아직 못 올리면 무엇이 빠졌는지 여기 적는다. 꺼진
                            // '완료'만 보고는 알 수 없고, 눌렀을 때 뜨는 토스트는
                            // 2.5초면 사라진다(5차).
                            if (_blockedReason case final reason?)
                              Padding(
                                padding:
                                    const EdgeInsets.symmetric(vertical: 6),
                                child: Text(
                                  reason,
                                  key: const ValueKey('board-blocked-reason'),
                                  style: context.texts.labelMedium.copyWith(
                                      color: colorScheme.onSurfaceVariant),
                                ),
                              ),
                          ],
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ),
          if (_isImageUploading)
            Container(
              color: colorScheme.scrim.withValues(alpha: 0.5),
              child: const Center(
                child: CircularProgressIndicator(),
              ),
            ),
        ],
      ),
    );
  }
}

/// 붙인 사진들. 길게 눌러 끌면 차례가 바뀌고, 누르면 크게 보인다.
class _PhotoStrip extends StatelessWidget {
  const _PhotoStrip({
    required this.photos,
    required this.onRemove,
    required this.onMove,
  });

  final List<({Key key, ImageProvider image})> photos;
  final ValueChanged<int> onRemove;
  final ReorderCallback onMove;

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    return Container(
      height: 100,
      margin: const EdgeInsets.symmetric(vertical: 16),
      child: ReorderableListView.builder(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: 24),
        clipBehavior: Clip.none,
        // 끄는 동안 흰 판이 깔리지 않게 사진만 띄운다.
        proxyDecorator: (child, index, animation) =>
            Material(type: MaterialType.transparency, child: child),
        itemCount: photos.length,
        onReorder: onMove,
        itemBuilder: (context, index) => Padding(
          key: photos[index].key,
          padding: const EdgeInsets.only(right: 6),
          child: Stack(
            children: [
              Padding(
                padding: const EdgeInsets.only(top: 10, right: 10),
                child: Semantics(
                  button: true,
                  label: '넣은 사진 ${index + 1}',
                  child: GestureDetector(
                    onTap: () => openPhotos(
                        context, [for (final photo in photos) photo.image],
                        index: index),
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(AppRadius.sm),
                      child: Image(
                        // 1억 화소 사진도 작은 칸 크기로만 펼친다.
                        image: ResizeImage(photos[index].image, width: 400),
                        excludeFromSemantics: true,
                        width: 80,
                        height: 80,
                        fit: BoxFit.cover,
                        errorBuilder: (context, error, stackTrace) => Container(
                          width: 80,
                          height: 80,
                          color: colorScheme.surfaceContainerHigh,
                          child: Icon(Icons.broken_image,
                              color: colorScheme.onSurfaceVariant),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
              // 누를 자리는 사진 모서리 44칸이다. 전에는 X가 사진 밖으로
              // 삐져나와 겹친 16칸만 눌렸다.
              Positioned(
                top: 0,
                right: 0,
                child: Semantics(
                  container: true,
                  button: true,
                  label: '사진 ${index + 1} 빼기',
                  child: GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onTap: () => onRemove(index),
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(18, 2, 2, 18),
                      child: Container(
                        padding: const EdgeInsets.all(4),
                        decoration: BoxDecoration(
                          color: colorScheme.scrim.withValues(alpha: 0.55),
                          shape: BoxShape.circle,
                        ),
                        child: Icon(
                          Icons.close,
                          size: 16,
                          color: colorScheme.onPrimary,
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _TipBadge extends StatelessWidget {
  const _TipBadge();

  @override
  Widget build(BuildContext context) {
    final tokens = AppTokens.of(context);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: tokens.primarySoft,
        borderRadius: BorderRadius.circular(AppRadius.xs),
      ),
      child: Text(
        'TIP',
        style: context.texts.bodyMedium.copyWith(color: tokens.primary),
      ),
    );
  }
}

class _TipBullet extends StatelessWidget {
  final String text;
  final bool forceWhite;

  const _TipBullet({required this.text, this.forceWhite = false});

  @override
  Widget build(BuildContext context) {
    final bodyColor =
        forceWhite ? Colors.white : AppTokens.of(context).textPrimary;
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: EdgeInsets.only(top: 6),
          child: Icon(Icons.circle, size: 8, color: bodyColor),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Text(
            text,
            style: context.texts.bodyMedium
                .copyWith(height: 1.45, color: bodyColor),
          ),
        ),
      ],
    );
  }
}

class _BottomTool extends StatelessWidget {
  final IconData icon;
  final String label;
  final bool isActive;

  const _BottomTool({
    required this.icon,
    required this.label,
    this.isActive = false,
  });

  @override
  Widget build(BuildContext context) {
    final tokens = AppTokens.of(context);
    final color = isActive ? tokens.primary : tokens.textDisabled;
    return Padding(
      // 손가락으로 누를 자리. 그림 높이(28)만으로는 빗나가기 쉽다.
      padding: const EdgeInsets.symmetric(vertical: 10),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 28, color: color),
          const SizedBox(width: 8),
          Text(
            label,
            style: context.texts.titleMedium.copyWith(color: color),
          ),
        ],
      ),
    );
  }
}
