// 글에 붙이는 사진 올리기는 한 곳이다(정리 잡 반복 334).
//
// 글 쓰기·글 고치기·질문 쓰기 셋이 같은 열여섯 줄을 따로 적고 있었고, 셋 다
// 그 줄이 테스트에서 돌지 않았다(있던 테스트는 사진 없이만 불렀다). 깨지면
// 조용하다 - 못 올린 사진이 빈 주소로 글에 들어가거나, 진행 표시가 "0번째
// 사진"부터 세거나, 글 저장이 엎어졌는데 올려 둔 사진이 저장소에 남는다.
//
// 실행: flutter test test/features/community/shell/domain/usecases/post_image_upload_test.dart
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:mockito/mockito.dart';
import 'package:parrokit/data/models/post.dart';
import 'package:parrokit/features/community/shell/data/services/community_image_service.dart';
import 'package:parrokit/features/community/shell/domain/usecases/post/add_post_usecase.dart';
import 'package:parrokit/features/community/shell/domain/usecases/post/edit_post_usecase.dart';
import 'package:parrokit/features/community/shell/domain/usecases/post/upload_post_images.dart';
import 'package:parrokit/features/community/shell/domain/usecases/question/add_question_usecase.dart';

import 'mocks.mocks.dart';

/// 저장소를 부르지 않고 받은 것만 적는 가짜.
class _Images extends CommunityImageService {
  /// '파일 사용자 글' 꼴로 적는다.
  final uploads = <String>[];

  /// 올리다 실패하는 파일.
  final failing = <String>{};
  final deleted = <List<String>>[];

  @override
  Future<String?> uploadImageToStorage(
    File imageFile, {
    required String userId,
    required String postId,
    void Function(double progress)? onProgress,
  }) async {
    uploads.add('${imageFile.path} $userId $postId');
    onProgress?.call(0.5);
    onProgress?.call(1.0);
    if (failing.contains(imageFile.path)) return null;
    return 'https://img/${imageFile.path}';
  }

  @override
  Future<void> deleteImagesQuietly(Iterable<String> imageUrls) async =>
      deleted.add(imageUrls.toList());
}

void main() {
  late _Images images;
  late MockCommunityRepository repository;
  final photos = [File('a.jpg'), File('b.jpg'), File('c.jpg')];

  setUp(() {
    images = _Images();
    repository = MockCommunityRepository();
  });

  group('사진 올리기', () {
    test('받은 차례대로 올리고 주소도 그 차례로 돌려준다', () async {
      final urls =
          await uploadPostImages(images, photos, userId: 'u1', postId: 'p1');
      expect(images.uploads, ['a.jpg u1 p1', 'b.jpg u1 p1', 'c.jpg u1 p1']);
      expect(urls,
          ['https://img/a.jpg', 'https://img/b.jpg', 'https://img/c.jpg']);
    });

    // 전에는 못 올린 사진을 말없이 빼고 글을 올렸다. 쓴 사람은 사진이 빠진 줄
    // 몰랐다(손님 눈 목록 30 '푸2').
    test('하나라도 못 올리면 올린 것을 치우고 알린다', () async {
      images.failing.add('b.jpg');
      await expectLater(
          uploadPostImages(images, photos, userId: 'u1', postId: 'p1'),
          throwsA(isA<PhotoUploadFailed>()));
      expect(images.uploads, hasLength(2), reason: '더 올리지 않는다');
      expect(images.deleted, [
        ['https://img/a.jpg']
      ]);
    });

    test('진행 표시는 1부터 세는 몇 번째·전체 장수·그 사진의 비율이다', () async {
      final seen = <String>[];
      await uploadPostImages(images, photos.take(2).toList(),
          userId: 'u1',
          postId: 'p1',
          onProgress: (current, total, progress) =>
              seen.add('$current/$total $progress'));
      expect(seen, ['1/2 0.5', '1/2 1.0', '2/2 0.5', '2/2 1.0']);
    });

    test('진행을 받는 쪽이 없어도 올린다', () async {
      final urls = await uploadPostImages(images, [photos.first],
          userId: 'u1', postId: 'p1');
      expect(urls, ['https://img/a.jpg']);
    });

    test('사진이 없으면 아무것도 올리지 않는다', () async {
      final urls =
          await uploadPostImages(images, const [], userId: 'u1', postId: 'p1');
      expect(urls, isEmpty);
      expect(images.uploads, isEmpty);
    });
  });

  group('글 쓰기', () {
    Future<void> write(AddPostUseCase useCase) => useCase.execute(
          title: '제목',
          content: '내용',
          category: '자유',
          authorId: 'u1',
          authorNickname: '앵무',
          imageFiles: photos.take(2).toList(),
        );

    test('새 글 id로 올리고, 올라간 주소를 글에 담는다', () async {
      when(repository.generatePostId()).thenReturn('p-new');
      when(repository.addPost(any)).thenAnswer(
          (invocation) async => invocation.positionalArguments.single as Post);

      await write(AddPostUseCase(repository, images));

      expect(images.uploads, ['a.jpg u1 p-new', 'b.jpg u1 p-new']);
      final saved =
          verify(repository.addPost(captureAny)).captured.single as Post;
      expect(saved.imageUrls, ['https://img/a.jpg', 'https://img/b.jpg']);
      expect(saved.hasImage, isTrue);
      expect(images.deleted, isEmpty);
    });

    test('사진을 못 올렸으면 글도 올리지 않는다', () async {
      images.failing.addAll(['a.jpg', 'b.jpg']);
      when(repository.generatePostId()).thenReturn('p-new');

      await expectLater(write(AddPostUseCase(repository, images)),
          throwsA(isA<PhotoUploadFailed>()));

      verifyNever(repository.addPost(any));
    });

    // 글 저장이 엎어지면 방금 올린 사진은 아무도 가리키지 않는다.
    test('글 저장이 실패하면 올려 둔 사진을 치우고 실패를 그대로 올린다', () async {
      when(repository.generatePostId()).thenReturn('p-new');
      when(repository.addPost(any)).thenThrow(StateError('저장 실패'));

      await expectLater(
          write(AddPostUseCase(repository, images)), throwsStateError);

      expect(images.deleted, [
        ['https://img/a.jpg', 'https://img/b.jpg']
      ]);
    });
  });

  group('글 고치기', () {
    final existing = Post(
      id: 'p-old',
      postType: 'board',
      category: '자유',
      title: '제목',
      content: '내용',
      authorId: 'u1',
      authorNickname: '앵무',
      hasImage: true,
      imageUrls: const ['old-1', 'old-2'],
      snippet: '내용',
    );

    Future<void> edit(EditPostUseCase useCase) => useCase.execute(
          existingPost: existing,
          title: '새 제목',
          content: '새 내용',
          category: '자유',
          tags: const [],
          existingImageUrls: const ['old-1'], // old-2는 뺐다
          newImageFiles: [photos.first],
          authorId: 'u1',
        );

    test('그 글의 id로 올리고, 남긴 사진 뒤에 새 사진을 잇는다', () async {
      when(repository.updatePost(any, any)).thenAnswer((_) async {});

      await edit(EditPostUseCase(repository, images));

      expect(images.uploads, ['a.jpg u1 p-old']);
      final data = verify(repository.updatePost('p-old', captureAny))
          .captured
          .single as Map<String, dynamic>;
      expect(data['imageUrls'], ['old-1', 'https://img/a.jpg']);
      expect(data['hasImage'], isTrue);
      // 뺀 사진은 저장이 끝난 뒤에 지운다.
      expect(images.deleted, [
        ['old-2']
      ]);
    });

    test('저장이 실패하면 새로 올린 사진만 치우고 뺀 사진은 그대로 둔다', () async {
      when(repository.updatePost(any, any)).thenThrow(StateError('저장 실패'));

      await expectLater(
          edit(EditPostUseCase(repository, images)), throwsStateError);

      expect(images.deleted, [
        ['https://img/a.jpg']
      ]);
    });
  });

  group('질문 쓰기', () {
    Future<void> ask(AddQuestionUseCase useCase, {String? postId}) =>
        useCase.execute(
          title: '질문',
          content: '내용',
          category: '질문',
          authorId: 'u1',
          authorNickname: '앵무',
          rewardCrackers: 100,
          expireAt: DateTime(2027),
          imageFiles: [photos.first],
          postId: postId,
        );

    // 글 id는 부르는 쪽이 만들어 넘긴다(다시 눌러도 같은 id). 사진도 그
    // id 밑에 올라가야 다시 눌렀을 때 같은 자리에 쌓인다.
    test('받은 글 id로 올리고, 올라간 주소를 질문에 담는다', () async {
      when(repository.addQuestion(any, any, any)).thenAnswer(
          (invocation) async => invocation.positionalArguments.first as Post);

      await ask(AddQuestionUseCase(repository, images), postId: 'q-fixed');

      expect(images.uploads, ['a.jpg u1 q-fixed']);
      final saved = verify(repository.addQuestion(captureAny, 'u1', 100))
          .captured
          .single as Post;
      expect(saved.id, 'q-fixed');
      expect(saved.imageUrls, ['https://img/a.jpg']);
      expect(saved.hasImage, isTrue);
      verifyNever(repository.generatePostId());
    });

    // 크래커가 모자라면 저장이 거절된다. 드문 일이 아니다.
    test('질문 저장이 실패하면 올려 둔 사진을 치운다', () async {
      when(repository.generatePostId()).thenReturn('q-new');
      when(repository.addQuestion(any, any, any))
          .thenThrow(StateError('크래커 부족'));

      await expectLater(
          ask(AddQuestionUseCase(repository, images)), throwsStateError);

      expect(images.uploads, ['a.jpg u1 q-new']);
      expect(images.deleted, [
        ['https://img/a.jpg']
      ]);
    });
  });

  // 화면의 "사진 올리는 중 1/2"가 이 값으로 그려진다. 한 길만 안 넘기면
  // 그 화면만 멈춘 것처럼 보인다.
  group('진행 표시를 화면까지 넘긴다', () {
    late List<String> seen;
    void onImageProgress(int current, int total, double progress) =>
        seen.add('$current/$total $progress');
    setUp(() => seen = []);

    test('글 쓰기', () async {
      when(repository.generatePostId()).thenReturn('p-new');
      when(repository.addPost(any)).thenAnswer(
          (invocation) async => invocation.positionalArguments.single as Post);
      await AddPostUseCase(repository, images).execute(
        title: '제목',
        content: '내용',
        category: '자유',
        authorId: 'u1',
        authorNickname: '앵무',
        imageFiles: [photos.first],
        onImageProgress: onImageProgress,
      );
      expect(seen, ['1/1 0.5', '1/1 1.0']);
    });

    test('글 고치기', () async {
      when(repository.updatePost(any, any)).thenAnswer((_) async {});
      await EditPostUseCase(repository, images).execute(
        existingPost: Post(
          id: 'p-old',
          postType: 'board',
          category: '자유',
          title: '제목',
          content: '내용',
          authorId: 'u1',
          authorNickname: '앵무',
          snippet: '내용',
        ),
        title: '새 제목',
        content: '새 내용',
        category: '자유',
        tags: const [],
        existingImageUrls: const [],
        newImageFiles: [photos.first],
        authorId: 'u1',
        onImageProgress: onImageProgress,
      );
      expect(seen, ['1/1 0.5', '1/1 1.0']);
    });

    test('질문 쓰기', () async {
      when(repository.addQuestion(any, any, any)).thenAnswer(
          (invocation) async => invocation.positionalArguments.first as Post);
      await AddQuestionUseCase(repository, images).execute(
        title: '질문',
        content: '내용',
        category: '질문',
        authorId: 'u1',
        authorNickname: '앵무',
        rewardCrackers: 100,
        expireAt: DateTime(2027),
        imageFiles: [photos.first],
        postId: 'q-fixed',
        onImageProgress: onImageProgress,
      );
      expect(seen, ['1/1 0.5', '1/1 1.0']);
    });
  });

  test('세 길 모두 공용 함수로 올리고, 손으로 올리는 곳은 없다', () {
    const dir = 'lib/features/community/shell/domain/usecases';
    for (final path in [
      '$dir/post/add_post_usecase.dart',
      '$dir/post/edit_post_usecase.dart',
      '$dir/question/add_question_usecase.dart',
    ]) {
      final code = File(path).readAsStringSync();
      expect('await uploadPostImages('.allMatches(code).length, 1,
          reason: path);
      expect(code, isNot(contains('uploadImageToStorage(')), reason: path);
    }
    // 사진을 하나씩 올리는 길을 부르는 곳은 공용 함수 하나뿐이다.
    final callers = Directory('lib')
        .listSync(recursive: true)
        .whereType<File>()
        .where((file) => file.path.endsWith('.dart'))
        .where((file) => file
            .readAsLinesSync()
            .where((line) => !line.trimLeft().startsWith('//'))
            .any((line) => line.contains('.uploadImageToStorage(')))
        .map((file) => file.path)
        .toList();
    expect(callers, ['$dir/post/upload_post_images.dart']);
  });
}
