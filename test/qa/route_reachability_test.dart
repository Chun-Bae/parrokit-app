// 라우터에 달린 화면마다 앱 안에 **보내는 곳**이 있나(정리 잡 반복 378).
//
// 2026-11-17에 보관함 클립 탭을 새 화면으로 고정하면서 예전 화면으로 보내던
// 한 줄(`pushNamed(AppRoutes.clipDiscover)`)이 지워졌다. 길은 라우터에 그대로
// 남아서 analyze도 테스트도 조용했고, 그 화면에서만 갈 수 있던 화면들까지
// 스물일곱 파일이 아무도 못 가는 채로 남았다. 반복 375는 그런 줄 모르고
// 그 화면을 테스트로 묶었다.
//
// 여기서는 '길이 끊긴 화면'을 재서 **지금 아는 것만** 적어 둔다. 새로 끊기면
// 깨지고(보내는 곳을 실수로 지웠거나, 화면을 치울 때가 됐거나), 적힌 것이
// 되살아나거나 지워져도 깨진다(목록에서 뺀다). 지울지는 사용자가 정한다.
//
// 재는 법: `GoRoute`마다 그 길의 이름·주소(`AppRoutes.x`)나 그것으로 만든
// 주소 함수를 쓰는 곳을 찾는다. 견주기만 하는 것(`location == …`)과 라우터가
// 길을 다는 줄은 보내는 곳이 아니다. **끊긴 화면 안에서만 보내는 것도 아니다**
// — 그래서 끊긴 것이 더 안 나올 때까지 되풀이한다.
//
// 실행: flutter test test/qa/route_reachability_test.dart
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

const _routesFile = 'lib/core/app/router/app_routes.dart';
const _routerFile = 'lib/core/app/router/app_router.dart';
const _mainFile = 'lib/main.dart';

class _Route {
  _Route(this.pathConst, this.nameConst, this.screens);

  final String pathConst;
  final String? nameConst;

  /// 이 길이 그리는 화면 클래스.
  final Set<String> screens;

  String get label => nameConst ?? pathConst;
}

class _Reach {
  _Reach(this.deadRoutes, this.deadOnlyFiles);

  /// 앱에서 보내는 곳이 없는 길.
  final Set<String> deadRoutes;

  /// 그 길로만 살아 있는 파일.
  final Set<String> deadOnlyFiles;
}

Map<String, String> _readLib() => {
      for (final entity in Directory('lib').listSync(recursive: true))
        if (entity is File && entity.path.endsWith('.dart'))
          entity.path: entity.readAsStringSync(),
    };

String _withoutComments(String source) => source
    .split('\n')
    .where((line) => !line.trimLeft().startsWith('//'))
    .join('\n');

/// `AppRoutes`의 값·함수와 그 정의.
Map<String, String> _members(String routesCode) => {
      for (final m
          in RegExp(r'static (?:const|String)\s+(\w+)[^;]*;', dotAll: true)
              .allMatches(routesCode))
        m.group(1)!: m.group(0)!,
    };

/// [body] 안에서 [name]을 값으로 쓰나(따옴표 안의 글자는 `$name`일 때만).
bool _mentions(String body, String name) {
  if (RegExp(r'\$\{?' + name + r'\b').hasMatch(body)) return true;
  final outsideQuotes = body.replaceAll(RegExp(r"'[^']*'"), "''");
  return RegExp(r'(?<![\w.])' + name + r'\b').hasMatch(outsideQuotes);
}

_Reach _measure(Map<String, String> sources) {
  final code = {
    for (final e in sources.entries) e.key: _withoutComments(e.value)
  };
  final members = _members(code[_routesFile]!);

  // 주소 함수는 제가 쓰는 값의 길로 보내는 것이다.
  final direct = <String, Set<String>>{
    for (final e in members.entries)
      e.key: {
        for (final other in members.keys)
          if (other != e.key &&
              _mentions(e.value.substring(e.value.indexOf('=') + 1), other))
            other,
      },
  };
  Set<String> reaches(String name, [Set<String>? seen]) {
    seen ??= {};
    if (!seen.add(name)) return seen;
    for (final next in direct[name] ?? const <String>{}) {
      reaches(next, seen);
    }
    return seen;
  }

  final routes = <_Route>[];
  for (final block in code[_routerFile]!.split('GoRoute(').skip(1)) {
    final path = RegExp(r'path:\s*AppRoutes\.(\w+)').firstMatch(block);
    if (path == null) continue;
    routes.add(_Route(
      path.group(1)!,
      RegExp(r'name:\s*AppRoutes\.(\w+)').firstMatch(block)?.group(1),
      {
        for (final m
            in RegExp(r'\b([A-Z]\w*(?:Screen|Page))\(').allMatches(block))
          m.group(1)!,
      },
    ));
  }

  final classFile = <String, String>{};
  for (final e in code.entries) {
    for (final m
        in RegExp(r'^class (\w+)', multiLine: true).allMatches(e.value)) {
      classFile.putIfAbsent(m.group(1)!, () => e.key);
    }
  }
  Set<String> screenFiles(_Route route) => {
        for (final screen in route.screens)
          if (classFile[screen] case final file?) file,
      };

  final imports = <String, Set<String>>{};
  for (final e in sources.entries) {
    final out = <String>{};
    for (final m
        in RegExp(r"^\s*(?:import|export|part)\s+'([^']+)'", multiLine: true)
            .allMatches(e.value)) {
      final uri = m.group(1)!;
      final String target;
      if (uri.startsWith('package:parrokit/')) {
        target = 'lib/${uri.substring('package:parrokit/'.length)}';
      } else if (uri.contains(':')) {
        continue;
      } else {
        target = Uri.parse(e.key).resolve(uri).path;
      }
      if (sources.containsKey(target)) out.add(target);
    }
    imports[e.key] = out;
  }

  /// 그 파일이 보내는 길(값 이름).
  Set<String> sends(String file) {
    final out = <String>{};
    for (final line in code[file]!.split('\n')) {
      // 라우터가 길을 다는 줄.
      if (file == _routerFile &&
          RegExp(r'^\s*(path|name):\s*AppRoutes\.\w+,?\s*$').hasMatch(line)) {
        continue;
      }
      for (final m in RegExp(r'AppRoutes\.(\w+)').allMatches(line)) {
        final before = line.substring(0, m.start);
        final after = line.substring(m.end);
        // 견주기만 하는 것은 보내는 것이 아니다.
        if (RegExp(r'(==|!=)\s*$').hasMatch(before) ||
            RegExp(r'^\s*(==|!=)').hasMatch(after) ||
            RegExp(r'startsWith\([^)]*$').hasMatch(before)) {
          continue;
        }
        out.addAll(reaches(m.group(1)!));
      }
    }
    return out;
  }

  final sendsOf = {
    for (final file in sources.keys)
      if (file != _routesFile) file: sends(file),
  };

  Set<String> reachable(bool Function(String from, String to) follows) {
    final seen = <String>{};
    final stack = [_mainFile];
    while (stack.isNotEmpty) {
      final file = stack.removeLast();
      if (!seen.add(file)) continue;
      for (final next in imports[file] ?? const <String>{}) {
        if (follows(file, next)) stack.add(next);
      }
    }
    return seen;
  }

  final allScreenFiles = {for (final r in routes) ...screenFiles(r)};
  var live = routes.toSet();
  late Set<String> liveFiles;
  while (true) {
    final liveScreenFiles = {for (final r in live) ...screenFiles(r)};
    // 라우터가 화면 파일을 끌어오는 것은 그 길이 살아 있을 때만 친다.
    liveFiles = reachable((from, to) =>
        from != _routerFile ||
        !allScreenFiles.contains(to) ||
        liveScreenFiles.contains(to));
    final sent = {
      for (final file in liveFiles) ...?sendsOf[file],
    };
    final next = {
      for (final r in live)
        if (sent.contains(r.pathConst) || sent.contains(r.nameConst)) r,
    };
    if (next.length == live.length) break;
    live = next;
  }

  return _Reach(
    {
      for (final r in routes)
        if (!live.contains(r)) r.label,
    },
    reachable((_, __) => true).difference(liveFiles),
  );
}

/// 지금 아는 '길이 끊긴 화면'. 지울지는 사용자가 정한다(반복 377·378).
const _knownDeadRoutes = {
  // 제작 화면의 탭을 바로 여는 주소. 보내는 곳이 없다(탭은 ?tab= 으로 연다).
  // 예전 보관함·최근 본 클립·제작 첫 화면 길 넷은 화면과 함께 지웠다(2026-12-03).
  'contentStudioCaptioning',
  'contentStudioTts',
  'contentStudioVideo',
};

/// 예전 보관함 27개 파일은 2026-12-03에 지웠다(사용자 승인). 지금은 없다.
const _knownDeadOnlyFiles = <String>{};

/// 어디서도 안 쓰는 `AppRoutes` 값(길도 안 달렸다). 지울 후보.
const _knownUnusedRouteValues = {
  'recom',
  'recomResult',
  'intro',
  'payment',
  'paymentSuccess',
  'paymentFail',
  'paymentPath',
  'paymentSuccessPath',
  'paymentFailPath',
};

/// ClipProvider(와 그 믹스인)의 공개 멤버 가운데 **다른 lib 파일이 안 쓰는** 것.
/// 반복 396에서 '끊긴 예전 보관함만 쓰는' 것으로 잰 14개가 그 화면을 지운
/// 뒤(2026-12-03) 여기에 들어왔다. 나머지는 ClipProvider 안에서만 부르는 것
/// (`startStorageTransfer` 등)이라 공개일 까닭이 없을 뿐 쓰이기는 한다.
/// ClipProvider의 로직이고 테스트가 있어 함께 지우지 않았다. 다른 곳이 쓰게
/// 되면 목록에서 뺀다.
const _knownUnusedClipProviderMembers = {
  'activeStorageMode',
  'backToGroups',
  'connectGoogleDrive',
  'countClipsInCollection',
  'createGroup',
  'deleteCollectionById',
  'distinctTags',
  'endStorageTransfer',
  'googleDriveLinkError',
  'googleDriveLinkMessage',
  'isNameExists',
  'loadGroups',
  'moveClipToGoogleDrive',
  'moveClipsToStorage',
  'refreshServerStorageUsage',
  'renameCollection',
  'renameGroup',
  'selectGroup',
  'shouldShowGoogleDriveLinkBanner',
  'startStorageTransfer',
  'stopWatchingDistinctTags',
  'updateCollectionsForGroup',
  'updateGroupsForCollection',
  'updateStorageTransfer',
  // 반복 446에서 재는 법이 `Future<List<...>>`·`int?`를 읽게 되며 나왔다.
  // 앞의 셋은 lib 어디서도 안 부른다(테스트만 있다). 지우지 않는다(승인 필요).
  'fetchAllCollections',
  'getCollectionIdsForGroup',
  'getGroupIdsForCollection',
  // 이것은 ClipProvider·믹스인 안에서만 쓴다.
  'selectedGroupId',
};

const _clipActivityFile = 'lib/core/state/provider/clip_activity_provider.dart';
const _tagFilterFile =
    'lib/features/collection/library/presentation/providers/tag_filter_provider.dart';

/// ClipActivityProvider의 공개 멤버 가운데 다른 lib 파일이 안 쓰는 것(반복 405).
/// 지운 둘러보기 화면만 부르던 `refreshRandom*` 둘은 사용자 승인으로 지웠다
/// (2026-12-04). 남은 둘은 그 전부터 이 파일 안에서만 쓴다.
const _knownUnusedClipActivityMembers = {
  'markHeaderIntroShown',
  'invalidateThumb',
  // 반복 446에서 재는 법이 겹친 꺾쇠를 읽게 되며 나왔다. lib 어디서도 안
  // 부른다(테스트만 있다). 지우지 않는다(승인 필요).
  'fetchRecentClips',
};

/// TagFilterProvider의 공개 멤버 가운데 다른 lib 파일이 안 쓰는 것(반복 405).
/// 지운 `library_screen`만 부르던 `activeTagNames`·`setTags`·`clearTags`는
/// 사용자 승인으로 지웠다(2026-12-04). 남은 것은 그 전부터 이 파일 안에서만 쓴다.
const _knownUnusedTagFilterMembers = {
  'toggleTag',
  'showAll',
  'applyNow',
  'imageProviderFor',
  // 반복 446에서 재는 법이 겹친 꺾쇠를 읽게 되며 나왔다. 셋 다 이 파일
  // 안에서 쓴다.
  'applyOrByTagNames',
  'applyOrByTagIds',
  'fetchItemsForCurrentFilter',
};

const _clipProviderFiles = [
  'lib/core/state/provider/clip_provider.dart',
  'lib/core/state/provider/mixins/',
];

bool _isClipProviderFile(String path) =>
    _clipProviderFiles.any((owner) => path.startsWith(owner));

/// [owns] 파일(기본은 ClipProvider)의 공개 멤버 가운데 lib의 다른 파일이
/// `.이름`으로 쓰지 않는 것.
/// 꺾쇠 안의 타입 인자. 두 겹까지 겹쳐도 읽는다(`Future<List<Collection>>`).
///
/// 전에는 `Future<[^>]*>`이라 첫 `>`에서 끝났다. 그래서 `Future<List<...>>`를
/// 돌려주는 멤버는 **아예 재지 않았고**, 아무도 안 부르는
/// `fetchAllCollections`가 목록에 없었다(정리 잡 반복 446).
const _typeArgs = r'<(?:[^<>]|<(?:[^<>]|<[^<>]*>)*>)*>';

Set<String> _unusedMembers(Map<String, String> sources,
    {bool Function(String path) owns = _isClipProviderFile}) {
  final code = {
    for (final e in sources.entries) e.key: _withoutComments(e.value)
  };
  final members = <String>{};
  final declaration = RegExp(
      r'^\s{2}(?:@override\s*)?(?:void|bool|int|double|String|[A-Z]\w*)(?:' +
          _typeArgs +
          r')?\??\s+(?:get\s+)?([a-z]\w+)\s*(?:\(|=>|\{|;)',
      multiLine: true);
  for (final e in code.entries) {
    if (!owns(e.key)) continue;
    for (final m in declaration.allMatches(e.value)) {
      members.add(m.group(1)!);
    }
  }
  return {
    for (final member in members)
      if (!code.entries.any((e) =>
          !owns(e.key) && RegExp(r'\.' + member + r'\b').hasMatch(e.value)))
        member,
  };
}

void main() {
  final sources = _readLib();

  group('지금 lib', () {
    final reach = _measure(sources);

    test('길이 끊긴 화면은 알고 있는 것뿐이다', () {
      expect(reach.deadRoutes, _knownDeadRoutes,
          reason: '새로 나왔으면 그 화면으로 보내는 곳이 사라진 것이다 — 되살리거나, '
              '치울 화면이면 여기 적고 사용자에게 알린다. 적힌 것이 빠졌으면 목록에서 뺀다.');
    });

    test('끊긴 길로만 살아 있는 파일도 알고 있는 것뿐이다', () {
      expect(reach.deadOnlyFiles, _knownDeadOnlyFiles,
          reason: '이 파일들은 앱에서 아무도 못 간다. 여기를 테스트로 묶는 것은 헛일이다.');
    });

    test('안 쓰는 AppRoutes 값은 알고 있는 것뿐이다', () {
      final routesCode = _withoutComments(sources[_routesFile]!);
      final members = _members(routesCode);
      final elsewhere = [
        for (final e in sources.entries)
          if (e.key != _routesFile) e.value,
        for (final entity in Directory('test').listSync(recursive: true))
          if (entity is File && entity.path.endsWith('.dart'))
            entity.readAsStringSync(),
      ].join('\n');
      final unused = {
        for (final name in members.keys)
          if (!RegExp('AppRoutes\\.$name\\b').hasMatch(elsewhere) &&
              !members.entries.any((other) =>
                  other.key != name &&
                  _mentions(other.value.substring(other.value.indexOf('=') + 1),
                      name)))
            name,
      };
      expect(unused, _knownUnusedRouteValues);
    });
  });

  // 예전 보관함을 지운 뒤 ClipProvider에 남은 것(반복 396 → 2026-12-03).
  group('아무도 안 쓰는 ClipProvider 멤버', () {
    test('알고 있는 것뿐이다', () {
      expect(_unusedMembers(sources), _knownUnusedClipProviderMembers);
    });

    test('재는 법: 다른 파일이 쓰기 시작하면 목록에서 빠진다', () {
      const live =
          'lib/features/collection/library/presentation/clip_library_home.dart';
      final changed = {
        ...sources,
        live: '${sources[live]!}\nvoid _probe(c) => c.renameGroup(1, "x");\n',
      };
      final members = _unusedMembers(changed);
      expect(members, isNot(contains('renameGroup')));
      expect(members, contains('createGroup'));
    });

    // 반복 446 전에는 꺾쇠가 겹친 반환형과 `int?`를 못 읽어 그런 멤버를 아예
    // 재지 않았다. 두 겹까지 읽는지 메모리에서 하나 더해 본다.
    test('재는 법: 꺾쇠가 겹친 반환형과 물음표 붙은 타입도 읽는다', () {
      const owner = 'lib/core/state/provider/clip_provider.dart';
      final source = sources[owner]!;
      final at = source.lastIndexOf('}');
      final changed = {
        ...sources,
        owner: '${source.substring(0, at)}'
            '  Future<Map<String, List<int>>> probeNested() async => {};\n'
            '  int? probeNullable;\n'
            '${source.substring(at)}',
      };
      expect(_unusedMembers(changed),
          containsAll(['probeNested', 'probeNullable']));
    });
  });

  // 예전 보관함·둘러보기를 지운 뒤(2026-12-03) 다른 Provider에도 남은 것(반복 405).
  // ClipProvider와 같은 셈이다. 지우지 않는다(승인 필요).
  group('아무도 안 쓰는 다른 Provider 멤버', () {
    test('ClipActivityProvider: 알고 있는 것뿐이다', () {
      expect(_unusedMembers(sources, owns: (p) => p == _clipActivityFile),
          _knownUnusedClipActivityMembers);
    });

    test('TagFilterProvider: 알고 있는 것뿐이다', () {
      expect(_unusedMembers(sources, owns: (p) => p == _tagFilterFile),
          _knownUnusedTagFilterMembers);
    });
  });

  // 재는 법이 맞는지: lib를 메모리에서만 바꿔 다시 잰다.
  group('재는 법', () {
    Map<String, String> changed(
            String file, String Function(String source) edit) =>
        {...sources, file: edit(sources[file]!)};

    test('보내는 곳을 지우면 그 길이 끊긴 것으로 나온다', () {
      const file =
          'lib/features/settings/more/presentation/sections/account_section.dart';
      expect(sources[file], contains('AppRoutes.profileEdit'));

      final reach = _measure(
          changed(file, (s) => s.replaceAll('AppRoutes.profileEdit', "'어딘가'")));

      expect(reach.deadRoutes, contains('profileEdit'));
      expect(
          reach.deadOnlyFiles.where((f) => f.contains('profile')), isNotEmpty,
          reason: '그 화면 파일도 못 가는 파일로 나온다');
    });

    // 음성 탭을 바로 여는 길(contentStudioTts)은 보내는 곳이 없다. 끊긴 화면
    // 안에서 보내거나, 셸이 견주기만 해서는 살아나지 않는다.
    const account =
        'lib/features/settings/more/presentation/sections/account_section.dart';
    const profile =
        'lib/features/settings/more/presentation/profile_edit_screen.dart';
    const shell = 'lib/core/app/router/app_shell.dart';
    const sendsToTts =
        '\nvoid _probe(c) => c.push(AppRoutes.contentStudioTtsPath);\n';

    test('끊긴 화면 안에서만 보내는 것은 보내는 곳으로 치지 않는다', () {
      final edited = {
        ...sources,
        // 프로필 고치기로 가는 길을 끊고, 그 화면 안에서만 음성 탭으로 보낸다.
        account: sources[account]!.replaceAll('AppRoutes.profileEdit', "'어딘가'"),
        profile: '${sources[profile]!}$sendsToTts',
      };
      final reach = _measure(edited);

      expect(reach.deadRoutes, contains('profileEdit'));
      expect(reach.deadRoutes, contains('contentStudioTts'));
    });

    test('견주기만 하는 것은 보내는 곳이 아니다', () {
      final reach = _measure(changed(
          shell,
          (s) =>
              '$s\nbool _probe(String location) => location == AppRoutes.contentStudioTtsPath;\n'));

      expect(reach.deadRoutes, contains('contentStudioTts'));
    });

    test('갈 수 있는 화면에 보내는 곳이 생기면 살아난다', () {
      final reach = _measure(changed(profile, (s) => '$s$sendsToTts'));

      expect(reach.deadRoutes, isNot(contains('contentStudioTts')));
      expect(reach.deadRoutes, contains('contentStudioVideo'));
    });

    test('주소 함수로 보내는 것도 보내는 곳이다', () {
      // 질문 글 화면은 값이 아니라 `communityQuestionViewPathOf(id)`와
      // 그것을 부르는 `communityViewPathOf(종류, id)`로만 보낸다.
      final direct = RegExp(r'AppRoutes\.communityQuestionView(Path)?\b');
      expect([
        for (final e in sources.entries)
          if (e.key != _routesFile && direct.hasMatch(e.value)) e.key,
      ], [
        _routerFile
      ], reason: '값을 직접 쓰는 곳은 라우터뿐이다');
      expect(_measure(sources).deadRoutes,
          isNot(contains('communityQuestionView')));

      // 그 함수 둘을 부르는 곳을 없애면 끊긴다.
      final calls = RegExp(
          r'AppRoutes\.(communityQuestionViewPathOf|communityViewPathOf)\(');
      final without = {
        for (final e in sources.entries)
          e.key: e.key == _routesFile
              ? e.value
              : e.value.replaceAll(calls, 'somewhere('),
      };
      expect(_measure(without).deadRoutes, contains('communityQuestionView'));
    });
  });
}
