// 앱이 쓰는 Firestore 컬렉션마다 규칙(`firestore.rules`)에 자리가 있는가
// (정리 잡 반복 182).
//
// 규칙에 `match /이름/`이 없으면 그 컬렉션은 **모두 막힌다**(규칙은 기본이 거절).
// 앱 쪽은 `permission-denied`를 대개 로그로만 남긴다 - 2026-12-02 진도 동기화가
// 규칙 배포 전에 바로 그 꼴로 조용히 실패했다. 컬렉션 이름은 `lib/`에 손으로
// 일흔여덟 자리(`'users'` 마흔둘, `'posts'` 스물하나 …)다. 한 자리만 틀려도
// 그 화면만 빈다. 이름을 규칙과 맞추는 테스트는 컬렉션마다 몇 개뿐이었다.
//
// 이름 단위로 맞춘다(어느 문서 아래인지까지는 안 본다 - 그건 컬렉션별 테스트 몫).
//
// 실행: flutter test test/qa/collection_rules_parity_test.dart
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:parrokit/core/content/progress_cloud_sync.dart';
import 'package:parrokit/core/content/sentence_cloud_store.dart';
import 'package:parrokit/core/content/word_cloud_store.dart';
import 'package:parrokit/data/models/user.dart';
import 'package:parrokit/features/community/shell/data/community_collections.dart';

/// 상수로 넘기는 컬렉션(이름 → 값). 새 상수를 쓰면 여기에 더해야 아래가 지나간다.
const _constants = {
  'likesCollection': likesCollection,
  'scrapsCollection': scrapsCollection,
  'commentLikesCollection': commentLikesCollection,
  'commentsCollection': commentsCollection,
  'votedPostsCollection': votedPostsCollection,
  'notificationsCollection': notificationsCollection,
  'SentenceCloudStore.collection': SentenceCloudStore.collection,
  // 문장·단어·진도 저장소 안에서는 제 상수를 `collection`으로 부른다.
  'FirestoreWordCloud.collection': FirestoreWordCloud.collection,
  'ProgressCloudSync.collection': ProgressCloudSync.collection,
  // 남에게 보이는 공개 프로필(2026-12-15). users/{uid}는 주인만 읽는다.
  'publicProfilesCollection': publicProfilesCollection,
};

/// 값을 받아 넘기는 자리: 그 파일 안의 `collection`(저장소 제 상수)과 라이브러리
/// 하위 컬렉션의 `kind`(`libraryCollectionRef(uid, '…')`, `_kind… = '…'`).
const _variableArgs = {'collection', 'kind'};

const _libraryKindFiles = [
  'lib/core/domain/collection_clip/data/datasources/clip_firestore_metadata_datasource.dart',
  'lib/core/domain/collection_clip/data/datasources/library_entity_sync_coordinator.dart',
];

String _code(String path) => File(path)
    .readAsLinesSync()
    .where((line) => !line.trimLeft().startsWith('//'))
    .join('\n');

List<String> _dartFiles() => [
      for (final entity in Directory('lib').listSync(recursive: true))
        if (entity is File && entity.path.endsWith('.dart')) entity.path,
    ];

final _collectionCall = RegExp(r'\.collection\(\s*([^),]+?)\s*,?\s*\)');
final _literal = RegExp(r"^'([A-Za-z_]+)'$");

/// 앱이 쓰는 컬렉션 이름(글자로 적은 것 + 상수 값 + 라이브러리 종류).
Set<String> _appCollections() {
  final names = <String>{};
  for (final path in _dartFiles()) {
    for (final m in _collectionCall.allMatches(_code(path))) {
      final arg = m.group(1)!;
      final literal = _literal.firstMatch(arg);
      if (literal != null) {
        names.add(literal.group(1)!);
      } else if (_constants.containsKey(arg)) {
        names.add(_constants[arg]!);
      }
    }
  }
  names.addAll(_constants.values);
  for (final path in _libraryKindFiles) {
    final code = _code(path);
    names.addAll(RegExp(r"libraryCollectionRef\(\s*\w+,\s*'([A-Za-z_]+)'\)")
        .allMatches(code)
        .map((m) => m.group(1)!));
    names.addAll(RegExp(r"_kind\w* = '([A-Za-z_]+)'")
        .allMatches(code)
        .map((m) => m.group(1)!));
  }
  return names;
}

Set<String> _ruleCollections() => {
      for (final m in RegExp(r'match /([A-Za-z_]+)/')
          .allMatches(File('firestore.rules').readAsStringSync()))
        m.group(1)!
    };

void main() {
  test('앱이 쓰는 컬렉션마다 규칙에 자리가 있다', () {
    expect(_appCollections().difference(_ruleCollections()), isEmpty,
        reason: '규칙에 없는 컬렉션은 모두 막힌다. 이름이 틀렸거나 규칙을 안 썼다');
  });

  test('컬렉션 이름을 값으로 넘기는 곳은 아는 꼴뿐이다', () {
    // 모르는 변수로 넘기면 위 검사가 그 이름을 못 본다.
    final unknown = <String>[
      for (final path in _dartFiles())
        for (final m in _collectionCall.allMatches(_code(path)))
          if (_literal.firstMatch(m.group(1)!) == null &&
              !_constants.containsKey(m.group(1)) &&
              !_variableArgs.contains(m.group(1)))
            '$path: ${m.group(1)}',
    ];
    expect(unknown, isEmpty);
  });

  // 이 검사의 꼴이 살아 있는지(반복 154·155의 교훈).
  test('위 검사가 컬렉션을 실제로 모은다', () {
    final app = _appCollections();
    // 글자, 상수, 라이브러리 종류(글자·상수 꼴) 모두.
    expect(
        app,
        containsAll([
          'users',
          'posts',
          'voters',
          'likes',
          'progress',
          'clips',
          'groups',
          'collections'
        ]));
    expect(_ruleCollections(), containsAll(['users', 'posts', 'progress']));
    expect(_collectionCall.firstMatch(".collection('posts')")!.group(1),
        "'posts'");
    expect(
        _collectionCall
            .firstMatch(
                ".collection(\n          commentsCollection,\n        )")!
            .group(1),
        'commentsCollection');
  });
}
