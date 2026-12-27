import 'dart:io';
import 'package:parrokit/data/models/post.dart';
import 'package:parrokit/data/models/vote_option.dart';
import 'package:parrokit/features/community/shell/data/repositories/community_repository.dart';
import 'package:parrokit/features/community/shell/data/services/community_image_service.dart';
import 'package:parrokit/features/community/shell/domain/usecases/post/upload_post_images.dart';
import 'package:parrokit/features/community/shell/domain/validators/post_validator.dart';

class AddPostUseCase {
  final CommunityRepository _repository;
  final CommunityImageService _imageService;

  AddPostUseCase(this._repository, this._imageService);

  Future<void> execute({
    required String title,
    required String content,
    required String category,
    String postType = boardPostType,
    required String authorId,
    required String authorNickname,
    String? authorAvatarUrl,
    List<String> tags = const [],
    List<File> imageFiles = const [],
    List<VoteOption>? voteOptions,
    DateTime? voteEndTime,
    void Function(int current, int total, double progress)? onImageProgress,

    /// 글 id. 답을 못 받아 다시 올릴 때 같은 값을 주면 같은 글이 된다. 비우면
    /// 새로 만든다.
    String? postId,
  }) async {
    PostValidator.validateForCreate(
      title: title,
      content: content,
      category: category,
      tags: tags,
    );

    final String newPostId = postId ?? _repository.generatePostId();

    final uploadedUrls = await uploadPostImages(
      _imageService,
      imageFiles,
      userId: authorId,
      postId: newPostId,
      onProgress: onImageProgress,
    );

    final newPost = Post(
      id: newPostId,
      postType: postType,
      category: category,
      title: title,
      content: content,
      tags: tags,
      hasImage: uploadedUrls.isNotEmpty,
      imageUrls: uploadedUrls,
      authorId: authorId,
      authorNickname: authorNickname,
      authorAvatarUrl: authorAvatarUrl,
      voteOptions: voteOptions,
      voteEndTime: voteEndTime,
      snippet: PostValidator.postSnippet(content),
    );

    // 글 저장이 엎어지면 방금 올린 이미지는 아무도 가리키지 않는다.
    // Storage에 남아 용량만 먹으므로 치우고 던진다.
    try {
      await _repository.addPost(newPost);
    } catch (_) {
      await _imageService.deleteImagesQuietly(uploadedUrls);
      rethrow;
    }
  }
}
