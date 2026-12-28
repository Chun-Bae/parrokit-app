// 둘러보기 저장소를 만드는 일이 **한 곳**에 있다(정리 잡 반복 112).
//
// 전에는 이 열 줄이 세 위젯에 글자까지 같게 있었다(문장 모음 미리보기, 공개하기
// 시트, 홈의 인기 문장). **한 곳만 `try`를 빼면 Firebase가 늦게 붙는 판에서
// 그 화면만 터진다** — 둘러보기는 없어도 앱의 다른 곳은 돌아야 한다.
//
// 실행: flutter test test/core/content/shared_sentence_repository_or_null_test.dart
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:parrokit/core/content/shared_sentence_repository.dart';

/// 끼워 넣는 가짜. 아무 일도 하지 않는다.
class _FakeRepository implements SharedSentenceRepository {
  @override
  dynamic noSuchMethod(Invocation invocation) =>
      throw UnsupportedError('${invocation.memberName}은 쓰지 않는다');
}

void main() {
  test('끼워 준 것이 있으면 그것을 쓴다', () {
    final fake = _FakeRepository();
    expect(sharedSentenceRepositoryOrNull(fake), same(fake));
    // 부를 때마다 같은 것을 돌려준다(가둬 두는 일은 부르는 쪽 몫이다).
    expect(sharedSentenceRepositoryOrNull(fake), same(fake));
  });

  // 이 테스트는 Firebase를 띄우지 않는다. 그래서 FirebaseFirestore.instance가
  // 터지고, 그 터짐을 함수가 삼켜야 한다.
  test('Firebase가 준비되지 않았으면 null이고 터지지 않는다', () {
    expect(sharedSentenceRepositoryOrNull(null), isNull);
  });

  group('손으로 적어 둔 곳이 없다', () {
    String code(String path) => File(path)
        .readAsLinesSync()
        .where((line) => !line.trimLeft().startsWith('//'))
        .join('\n');

    // 자리를 이름으로 적지 않고 범위로 본다(반복 101).
    test('Firestore 저장소를 만드는 곳이 lib 전체에 한 곳뿐이다', () {
      final owners = Directory('lib')
          .listSync(recursive: true)
          .whereType<File>()
          .where((file) => file.path.endsWith('.dart'))
          .where((file) =>
              code(file.path).contains('FirestoreSharedSentenceRepository()'))
          .map((file) => file.path)
          .toList();
      expect(owners, ['lib/core/content/shared_sentence_repository.dart']);
    });

    test('두 위젯이 공용 함수를 부른다', () {
      for (final path in [
        'lib/features/collection/shell/presentation/widgets/sentence_collection_preview.dart',
        'lib/features/collection/shell/presentation/widgets/share_my_sentence_sheet.dart',
      ]) {
        final source = code(path);
        // `??=`는 전의 코드와 같은 뜻이다 — 한 번 만든 것은 가둬 두고,
        // **못 만들었으면(null) 다음에 다시 해 본다**. Firebase가 늦게 붙는
        // 판에서 이 되풀이가 둘러보기를 되살린다.
        expect(
            source, contains('_repository ??= sharedSentenceRepositoryOrNull('),
            reason: path);
        // 제 몫으로 try를 다시 적어 두면 안 된다.
        expect(source, isNot(contains('FirestoreSharedSentenceRepository(')),
            reason: path);
      }
    });

    // 터짐을 삼키는 것이 이 함수의 일이다. try를 빼면 화면이 터진다.
    test('만들기를 try로 감싼다', () {
      final source = code('lib/core/content/shared_sentence_repository.dart');
      final at = source.indexOf('sharedSentenceRepositoryOrNull(');
      expect(at, greaterThan(0));
      final body = source.substring(at, source.indexOf('\n}', at));
      expect(body, contains('try {'));
      expect(body, contains('catch (_) {'));
      expect(body, contains('return null;'));
    });
  });
}
