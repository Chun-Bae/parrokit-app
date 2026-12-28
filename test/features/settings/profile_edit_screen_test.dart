// 프로필 편집: 닉네임 확인과 저장(정리 잡 반복 347).
//
// `profile_edit_screen.dart`는 172줄 중 7줄만 돌았다(글과 날수만 보는
// 테스트뿐이었다). 닉네임은 30일에 한 번만 바꿀 수 있어서 잘못 저장되면 한 달을
// 못 고친다. 깨지면 조용하다 - 확인하지 않은 이름이 저장되거나, 이미 있는
// 이름이 통과하거나, 쿨타임 중인데 바뀐다.
//
// 사진 올리기는 저장소(`UserFileStorage.instance`)를 가짜로 바꿔 끼워 본다
// (반복 481 - 전에는 싱글턴이 얽혀 있다며 닉네임 길만 봤다).
//
// 실행: flutter test test/features/settings/profile_edit_screen_test.dart
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:parrokit/core/infrastructure/services/cloud/user_file_storage.dart';
import 'package:parrokit/core/shared/theme/app_theme.dart';
import 'package:parrokit/core/shared/utils/action_failed_text.dart';
import 'package:parrokit/core/shared/utils/nickname_rule.dart';
import 'package:parrokit/core/shared/utils/show_toast.dart';
import 'package:parrokit/core/state/provider/user_provider.dart';
import 'package:parrokit/data/models/user.dart';
import 'package:parrokit/features/settings/more/presentation/profile_edit_screen.dart';
import 'package:parrokit/features/settings/more/presentation/widgets/editable_avatar.dart';
import 'package:provider/provider.dart';

class _User extends ChangeNotifier implements UserProvider {
  _User(this.user);

  AppUser? user;
  final calls = <String>[];
  bool available = true;
  bool checkFails = false;

  /// 저장할 때 던질 것. null이면 저장된다.
  Object? saveError;

  @override
  AppUser? get currentUser => user;

  @override
  Future<bool> isNicknameAvailable(String nickname) async {
    calls.add('check $nickname');
    if (checkFails) throw StateError('서버 실패');
    return available;
  }

  @override
  Future<void> updateDisplayName(String? displayName) async {
    calls.add('name $displayName');
    if (saveError != null) throw saveError!;
  }

  @override
  Future<void> updatePhotoUrl(String? photoUrl) async {
    calls.add('photo $photoUrl');
    if (photoError != null) throw photoError!;
  }

  Object? photoError;

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

/// 올리고 지운 것을 [log]에 같은 줄로 적는 저장소.
class _Storage implements UserFileStorage {
  _Storage(this.log);
  final List<String> log;
  Object? uploadError;

  @override
  Future<UploadedFile> uploadFile(File file,
      {required String path,
      String? contentType,
      void Function(int sent, int total)? onProgress}) async {
    log.add('upload ${file.path} -> $path ($contentType)');
    if (uploadError != null) throw uploadError!;
    return UploadedFile(path: path, url: 'https://r2/new.jpg', size: 1);
  }

  @override
  Future<bool> deleteQuietly({String? path, String? url}) async {
    log.add('delete $url');
    return true;
  }

  @override
  Future<UploadedFile> uploadBytes(Uint8List bytes,
          {required String path,
          String? contentType,
          void Function(int sent, int total)? onProgress}) =>
      throw UnimplementedError();

  @override
  dynamic noSuchMethod(Invocation i) => super.noSuchMethod(i);
}

void main() {
  late _User user;

  Future<void> open(WidgetTester tester,
      {DateTime? lastChangedAt,
      String? photoUrl,
      String? displayName = '앵무'}) async {
    user = _User(AppUser(
      id: 'me',
      displayName: displayName,
      lastNicknameChangedAt: lastChangedAt,
      photoUrl: photoUrl,
    ));
    tester.view.physicalSize = const Size(800, 1600);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final router = GoRouter(
      initialLocation: '/',
      routes: [
        GoRoute(
          path: '/',
          builder: (context, _) => Scaffold(
            body: TextButton(
              onPressed: () => context.push('/profile'),
              child: const Text('더보기 화면'),
            ),
          ),
        ),
        GoRoute(
          path: '/profile',
          builder: (_, __) => const ProfileEditScreen(),
        ),
      ],
    );
    addTearDown(router.dispose);
    await tester.pumpWidget(ChangeNotifierProvider<UserProvider>.value(
      value: user,
      child: MaterialApp.router(
        theme: AppTheme.light,
        scaffoldMessengerKey: scaffoldMessengerKey,
        routerConfig: router,
      ),
    ));
    await tester.tap(find.text('더보기 화면'));
    if (photoUrl == null) {
      await tester.pumpAndSettle();
    } else {
      // 사진 주소가 있으면 그 사진을 읽는 동안 빙글이가 돌아 pumpAndSettle이
      // 끝나지 않는다. 화면이 넘어올 만큼만 흘린다.
      await tester.pump();
      await tester.pump(const Duration(seconds: 1));
    }
  }

  Future<void> type(WidgetTester tester, String name) async {
    await tester.enterText(find.byType(TextField), name);
    await tester.pump();
  }

  Future<void> tapDone(WidgetTester tester) async {
    await tester.tap(find.text('완료'));
    await tester.pumpAndSettle();
  }

  bool onProfile() => find.text('프로필 편집').evaluate().isNotEmpty;

  testWidgets('지금 이름을 채워서 열고, 안 바꾸고 완료를 누르면 까닭을 말한다', (tester) async {
    await open(tester);
    expect(find.widgetWithText(TextField, '앵무'), findsOneWidget);
    // 옆에 '중복 확인'(지금 이름이면 '확인됨') 단추가 있었다. '완료'가 확인까지
    // 해서 뺐다(군더더기 덜기, 12-28).
    expect(find.text('확인됨'), findsNothing);
    expect(find.text('중복 확인'), findsNothing);

    await tapDone(tester);
    expect(find.text(noChangesMessage), findsOneWidget);
    expect(user.calls, isEmpty);
    expect(onProfile(), isTrue);
  });

  // 닉네임이 아직 없는 사람(정리 잡 반복 856). 다른 테스트는 늘 '앵무'로 열어서,
  // 이름이 없을 때 쓰는 `?? ''`을 `?? 'x'`로 바꿔도 통과했다 - 그러면 빈 이름
  // 칸에 'x'가 차 있고, 손대지 않아도 이름을 바꾼 것으로 쳐서 확인을 요구한다.
  testWidgets('닉네임이 없으면 빈 칸으로 열고, 손대지 않으면 바뀐 것이 없다', (tester) async {
    await open(tester, displayName: null);
    expect(
        tester.widget<TextField>(find.byType(TextField)).controller!.text, '');

    await tapDone(tester);
    expect(find.text(noChangesMessage), findsOneWidget);
    expect(user.calls, isEmpty);
  });

  // 닉네임을 바꿨으면 '완료'가 쓸 수 있는 이름인지부터 묻는다. 전에는 옆의
  // '중복 확인'을 먼저 눌러야 했다(군더더기 덜기, 12-28).
  group('완료가 닉네임을 확인한다', () {
    testWidgets('쓸 수 있으면 한 번 묻고 저장하고 화면을 닫는다', (tester) async {
      await open(tester);
      await type(tester, '새이름');
      await tapDone(tester);

      // 사진은 안 바꿨으니 건드리지 않는다.
      expect(user.calls, ['check 새이름', 'name 새이름']);
      expect(find.byType(SnackBar), findsNothing);
      expect(onProfile(), isFalse);
      expect(find.text('더보기 화면'), findsOneWidget);
    });

    // 알림은 몇 초 뒤 사라진다. 이름을 고치는 동안 까닭이 칸 아래에 남는다.
    testWidgets('이미 누가 쓰면 칸 아래에 적고 저장하지 않는다', (tester) async {
      await open(tester);
      user.available = false;
      await type(tester, '새이름');
      await tapDone(tester);

      expect(user.calls, ['check 새이름'], reason: '저장하지 않는다');
      expect(find.byType(SnackBar), findsNothing);
      expect(
          find.descendant(
              of: find.byType(TextField),
              matching: find.text(nicknameTakenMessage)),
          findsOneWidget);
      expect(onProfile(), isTrue);

      await type(tester, '새이름2');
      expect(find.text(nicknameTakenMessage), findsNothing);
    });

    testWidgets('앞뒤 빈칸은 떼고 묻고, 뗀 이름을 저장한다', (tester) async {
      await open(tester);
      await type(tester, '  새이름  ');
      await tapDone(tester);
      expect(user.calls, ['check 새이름', 'name 새이름']);
    });

    testWidgets('이름이 비면 서버에 묻지 않고 적으라고 한다', (tester) async {
      await open(tester);
      await type(tester, '   ');
      await tapDone(tester);
      expect(user.calls, isEmpty);
      expect(find.text(nicknameNeededMessage), findsOneWidget);
      expect(onProfile(), isTrue);
    });

    testWidgets('지금 쓰는 이름으로 되돌리면 묻지 않고 바뀐 것이 없다고 한다', (tester) async {
      await open(tester);
      await type(tester, '다른이름');
      await type(tester, '앵무');
      await tapDone(tester);
      expect(user.calls, isEmpty);
      expect(find.text(noChangesMessage), findsOneWidget);
    });

    testWidgets('쓸 수 없는 글자가 든 이름은 서버에 묻지 않고 까닭을 말한다', (tester) async {
      await open(tester);
      await type(tester, '새/이름');
      await tapDone(tester);
      expect(user.calls, isEmpty);
      expect(find.text(nicknameSlashMessage), findsOneWidget);
      expect(onProfile(), isTrue);
    });

    testWidgets('확인하지 못하면 저장하지 않고 다시 하라고 한다', (tester) async {
      await open(tester);
      user.checkFails = true;
      await type(tester, '새이름');
      await tapDone(tester);

      expect(user.calls, ['check 새이름']);
      expect(find.text(nicknameCheckFailedMessage), findsOneWidget);
      expect(onProfile(), isTrue);
    });

    // 막힌 이름의 결과로 고친 이름이 넘어가면 안 된다.
    testWidgets('막힌 뒤 글자를 바꾸면 바꾼 이름을 다시 묻는다', (tester) async {
      await open(tester);
      user.available = false;
      await type(tester, '새이름');
      await tapDone(tester);
      expect(user.calls, ['check 새이름']);

      user.available = true;
      await type(tester, '새이름2');
      await tapDone(tester);
      expect(user.calls, ['check 새이름', 'check 새이름2', 'name 새이름2']);
      expect(onProfile(), isFalse);
    });

    // 자판의 완료는 자판만 닫는다. 닉네임은 30일에 한 번만 바꿀 수 있어, 저장은
    // 위의 '완료'를 눌러야 한다.
    testWidgets('자판의 완료로는 묻지도 저장하지도 않는다', (tester) async {
      await open(tester);
      await type(tester, '새이름');
      await tester.testTextInput.receiveAction(TextInputAction.done);
      await tester.pumpAndSettle();
      expect(user.calls, isEmpty);
      expect(onProfile(), isTrue);
    });
  });

  // 전에는 사진을 고르거나 이름을 적고 뒤로 가면 말없이 버려졌다.
  group('완료를 안 누르고 나가면', () {
    Future<void> back(WidgetTester tester) async {
      await tester.tap(find.byType(BackButton));
      await tester.pumpAndSettle();
    }

    testWidgets('바꾼 것이 있으면 묻고, 계속 쓰기면 그대로 있다', (tester) async {
      await open(tester);
      await type(tester, '새이름');
      await back(tester);
      expect(find.byKey(const ValueKey('draft-discard')), findsOneWidget);

      await tester.tap(find.byKey(const ValueKey('draft-keep')));
      await tester.pumpAndSettle();
      expect(onProfile(), isTrue);
      expect(find.widgetWithText(TextField, '새이름'), findsOneWidget);
    });

    testWidgets('버리기면 저장하지 않고 나간다', (tester) async {
      await open(tester);
      await type(tester, '새이름');
      await back(tester);
      await tester.tap(find.byKey(const ValueKey('draft-discard')));
      await tester.pumpAndSettle();
      expect(onProfile(), isFalse);
      expect(user.calls, isEmpty);
    });

    testWidgets('바꾼 것이 없으면 묻지 않는다', (tester) async {
      await open(tester);
      await back(tester);
      expect(onProfile(), isFalse);
    });
  });

  group('저장', () {
    testWidgets('저장하지 못하면 바꿨다고 하지 않고 화면에 그대로 둔다', (tester) async {
      await open(tester);
      // 서버가 준 영어 원문은 그대로 보여 주지 않는다.
      user.saveError = Exception('PERMISSION_DENIED: write failed');
      await type(tester, '새이름');
      await tapDone(tester);

      expect(find.text('프로필을 저장하지 못했어요. 다시 시도해 주세요.'), findsOneWidget);
      expect(find.textContaining('PERMISSION_DENIED'), findsNothing);
      expect(onProfile(), isTrue);
    });

    // 앱이 한국어로 적은 까닭(예: 그사이 다른 기기에서 바꿨다)은 그대로 알린다.
    testWidgets('앱이 적은 까닭이 있으면 그 말로 알린다', (tester) async {
      await open(tester);
      user.saveError = StateError('닉네임을 바꾼 지 30일이 지나지 않았어요.');
      await type(tester, '새이름');
      await tapDone(tester);

      expect(find.text('닉네임을 바꾼 지 30일이 지나지 않았어요.'), findsOneWidget);
      expect(onProfile(), isTrue);
    });
  });

  group('30일에 한 번', () {
    testWidgets('바꾼 지 30일이 안 됐으면 못 바꾸고, 며칠 남았는지 적는다', (tester) async {
      await open(tester,
          lastChangedAt: DateTime.now().subtract(const Duration(days: 5)));

      expect(tester.widget<TextField>(find.byType(TextField)).enabled, isFalse);
      expect(find.text(nicknameCooldownNote(25)), findsOneWidget);
    });

    testWidgets('30일이 지났으면 바꿀 수 있다', (tester) async {
      await open(tester,
          lastChangedAt: DateTime.now().subtract(const Duration(days: 31)));

      expect(tester.widget<TextField>(find.byType(TextField)).enabled, isTrue);
    });
  });

  // 사진 바꾸기(정리 잡 반복 481). 새 사진을 **먼저 올리고 저장한 뒤에** 예전
  // 사진을 지운다 - 거꾸로 하면 올리기가 실패할 때 사진을 통째로 잃는다(5차).
  group('사진', () {
    late _Storage storage;
    late Directory dir;
    late String picked;
    late bool picking;

    setUp(() {
      picking = false;
      storage = _Storage([]);
      UserFileStorage.instance = storage;
      dir = Directory.systemTemp.createTempSync('profile_photo');
      // 아바타가 고른 기기 사진을 그리므로 진짜 파일이 있어야 한다.
      picked = '${dir.path}/picked.jpg';
      File(picked).writeAsBytesSync(base64Decode(
          'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mNk+M9QDwADhgGAWjR9awAAAABJRU5ErkJggg=='));
    });
    tearDown(() => dir.deleteSync(recursive: true));

    Future<void> pickPhoto(WidgetTester tester, String url) async {
      picking = url == picked;
      tester
          .widget<EditableAvatar>(find.byType(EditableAvatar))
          .onSelected!(url);
      await tester.pump();
    }

    List<String> steps() => [...storage.log, ...user.calls];

    /// 완료를 누르고 저장이 끝날 만큼 흘린다(사진 빙글이 때문에 pumpAndSettle은 안 된다).
    Future<void> done(WidgetTester tester) async {
      await tester.tap(find.text('완료'));
      // 찍은 곳을 빼려고 사진 파일을 진짜로 읽는다(손님 눈 목록 43 '커3').
      // 읽기·열기·쓰기·닫기·지우기가 차례로 이어져 여러 번 흘려야 끝난다. 걸리는
      // 시간은 컴퓨터마다 달라, 올리고 사본을 치운 것을 본 뒤에 넘어간다.
      Future<void> step() async {
        await tester.pump();
        await tester.runAsync(
            () => Future<void>.delayed(const Duration(milliseconds: 5)));
      }

      bool uploading() =>
          picking &&
          (!storage.log.any((l) => l.startsWith('upload')) ||
              File('$picked.clean').existsSync());
      for (var i = 0; i < 1000 && uploading(); i++) {
        await step();
      }
      for (var i = 0; i < 10; i++) {
        await step();
      }
      for (var i = 0; i < 4; i++) {
        await tester.pump(const Duration(milliseconds: 400));
      }
    }

    // 사진 칸에는 지금 사진을 보이고, 지운 사진('')만 빈 얼굴로 보인다(정리 잡
    // 반복 818, `==`·`!=` 바꾸기). 사진 칸에 무엇을 넘기는지 아무도 안 봐서
    // `_selectedPhotoUrl == ''`를 `!=`로 바꿔도 통과했다 - 그러면 사진이 있어도
    // 빈 얼굴로 보이고, 지운 사진은 빈 주소('')를 넘긴다.
    testWidgets('사진 칸은 지금 사진을 보이고, 지우면 빈 얼굴이다', (tester) async {
      String? shown() =>
          tester.widget<EditableAvatar>(find.byType(EditableAvatar)).photoUrl;
      await open(tester, photoUrl: 'https://r2/old.jpg');
      expect(shown(), 'https://r2/old.jpg');

      await pickPhoto(tester, '');
      expect(shown(), isNull);
    });

    testWidgets('기기 사진을 고르면 올리고, 그 주소로 저장하고, 예전 사진을 지운다', (tester) async {
      await open(tester, photoUrl: 'https://r2/old.jpg');
      // 저장 차례를 한 줄로 본다: 사람 쪽 부름도 저장소 log에 섞는다.
      user.calls.clear();
      await pickPhoto(tester, picked);
      await done(tester);

      expect(
          storage.log.first,
          // 찍은 곳을 뺀 사본을 올린다.
          startsWith('upload $picked.clean -> users/me/profile_'));
      expect(storage.log.first, endsWith('.jpg (image/jpeg)'));
      expect(user.calls, ['photo https://r2/new.jpg'],
          reason: '이름은 안 바뀌어 저장하지 않는다');
      await tester.runAsync(() => Future<void>.delayed(Duration.zero));
      expect(storage.log.last, 'delete https://r2/old.jpg');
      expect(find.byType(SnackBar), findsNothing);
      expect(onProfile(), isFalse);
    });

    // 닉네임을 바꾼 지 얼마 안 돼(대기 중) 이름은 못 바꾸는 사람도 사진은
    // 바꿀 수 있다. '이름이 안 바뀌었으면 통과' 갈래가 뒤집히면 사진만 바꿔도
    // 막힌다 - 대기 중이 아니면 우연히 통과해 위 테스트로는 잡히지 않았다
    // (정리 잡 반복 772, 부정 빼기).
    testWidgets('닉네임 대기 중에도 사진만 바꾸면 저장한다', (tester) async {
      await open(tester,
          photoUrl: 'https://r2/old.jpg',
          lastChangedAt: DateTime.now().subtract(const Duration(days: 3)));
      user.calls.clear();
      await pickPhoto(tester, picked);
      await done(tester);

      expect(user.calls, ['photo https://r2/new.jpg']);
      expect(onProfile(), isFalse);
    });

    testWidgets('기본 사진으로 되돌리면 올리지 않고 비운 뒤 예전 사진을 지운다', (tester) async {
      await open(tester, photoUrl: 'https://r2/old.jpg');
      await pickPhoto(tester, '');
      await done(tester);
      expect(storage.log.where((l) => l.startsWith('upload')), isEmpty);
      expect(user.calls, contains('photo null'));
      expect(storage.log, ['delete https://r2/old.jpg']);
    });

    // 반복 734: '기본 사진'은 빈 글('')로 오고, 바뀌었는지 볼 때 null로 친다
    // (`_selectedPhotoUrl == ''`면 null). `!=`로 바꿔도 통과했다. 그러면 사진이
    // 원래 없던 사람이 '기본 사진'을 눌러도 바뀐 것으로 보고 빈 주소를 저장한다.
    testWidgets('사진이 없던 사람이 기본 사진을 골라도 바뀐 것이 없다', (tester) async {
      await open(tester);
      user.calls.clear();
      await pickPhoto(tester, '');
      await tester.tap(find.text('완료'));
      await tester.pumpAndSettle();

      expect(find.text(noChangesMessage), findsOneWidget);
      expect(user.calls, isEmpty);
      expect(onProfile(), isTrue);
    });

    testWidgets('예전 사진이 없으면 지우지 않는다', (tester) async {
      await open(tester);
      await pickPhoto(tester, picked);
      await done(tester);
      expect(steps().where((l) => l.startsWith('delete')), isEmpty);
      expect(user.calls, contains('photo https://r2/new.jpg'));
    });

    testWidgets('올리기가 실패하면 저장도 지우기도 안 하고 화면에 남는다', (tester) async {
      storage.uploadError = StateError('boom');
      await open(tester, photoUrl: 'https://r2/old.jpg');
      await pickPhoto(tester, picked);
      await done(tester);
      expect(user.calls.where((c) => c.startsWith('photo')), isEmpty);
      expect(storage.log.where((l) => l.startsWith('delete')), isEmpty,
          reason: '예전 사진은 그대로 둔다');
      expect(find.text('프로필을 저장하지 못했어요. 다시 시도해 주세요.'), findsOneWidget);
      expect(onProfile(), isTrue);
    });

    testWidgets('주소 저장이 실패해도 예전 사진은 지우지 않는다', (tester) async {
      await open(tester, photoUrl: 'https://r2/old.jpg');
      user.photoError = StateError('서버');
      await pickPhoto(tester, picked);
      await done(tester);
      expect(storage.log.where((l) => l.startsWith('delete')), isEmpty);
      expect(onProfile(), isTrue);
    });
  });
}
