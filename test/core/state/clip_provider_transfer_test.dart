// 보관함의 옮기기·지우기·드라이브 연결 덮개(정리 잡 반복 225).
//
// 반복 224에서 `ClipProvider`가 계정·드라이브 서비스를 받게 되어, 진짜 저장소를 붙인 채로
// 옮기기·지우기 길을 돌릴 수 있다. 원격으로 가는 길은 로그인·드라이브가 없으면 저장소가
// 던지므로, 그 실패가 덮개에 어떻게 적히는지와 기기 쪽 성공 길을 묶는다.
//
// 묶는 약속:
// - 한 개 옮기기: 성공이면 true·완료 글·0.7초 뒤 닫힘 / 실패면 false·그 길의 실패 글이 닫을 때까지 남음 /
//   덮개가 떠 있으면 아무것도 안 하고 false
// - 여러 개 옮기기: 옮긴 수를 돌려준다, 중간에 멈추면 그때까지 수와 'n/전체개까지' 글, 끝나면 메뉴를 닫는다
// - 한 개 지우기: 성공·실패 글 / 여러 개 지우기: 진행·완료
//   **지금 동작(결함 후보): 여러 개 지우기는 저장소가 false를 돌려줘도 지운 것으로 센다**
// - 드라이브 연결·해제: 진행 중 표시, 실패 글, 겹쳐 부르면 false
//
// 실행: flutter test test/core/state/clip_provider_transfer_test.dart
import 'package:drift/drift.dart' hide isNull, isNotNull;
import 'package:drift/native.dart';
import 'package:fake_async/fake_async.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_sign_in/google_sign_in.dart';
import 'package:parrokit/core/domain/collection_clip/data/constants/clip_storage_constants.dart';
import 'package:parrokit/core/infrastructure/services/cloud/google_drive_storage_service.dart';
import 'package:parrokit/core/shared/utils/action_failed_text.dart';
import 'package:parrokit/core/state/provider/clip_provider.dart';
import 'package:parrokit/data/local/app_database.dart';
import 'package:parrokit/features/collection/shared/drive_disconnect.dart';

const _local = ClipStorageConstants.storageModeLocal;
const _server = ClipStorageConstants.storageModeServer;

class _Account implements GoogleSignInAccount {
  @override
  String get email => 'me@x.com';
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _Drive extends GoogleDriveStorageService {
  bool connected = false;
  Object? connectError;
  Object? quotaError;
  final calls = <String>[];

  @override
  Future<GoogleSignInAccount?> connect() async {
    calls.add('connect');
    if (connectError != null) throw connectError!;
    connected = true;
    return _Account();
  }

  @override
  Future<String?> currentAccountKey() async => null;
  @override
  Future<bool> hasConnectedAccount() async => connected;
  @override
  Future<GoogleDriveStorageQuota?> fetchStorageQuota() async {
    if (quotaError != null) throw quotaError!;
    return connected
        ? GoogleDriveStorageQuota(usedBytes: 7, limitBytes: 70)
        : null;
  }
  @override
  Future<void> disconnect() async {
    calls.add('disconnect');
    connected = false;
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late AppDatabase db;
  late _Drive drive;
  late ClipProvider p;

  setUp(() {
    db = AppDatabase.withExecutor(NativeDatabase.memory());
    drive = _Drive();
    p = ClipProvider(db, currentUid: () => null, googleDriveStorageService: drive);
  });

  tearDown(() async {
    await pumpEventQueue();
    p.dispose();
    await db.close();
  });

  Future<int> addClip(String title,
          {String mode = _local, int bytes = 0, int? inCollection}) =>
      db.into(db.clips).insert(ClipsCompanion.insert(
            title: title,
            filePath: '/nowhere/$title.mp4',
            durationMs: 1000,
            storageMode: Value(mode),
            storageBytes: Value(bytes),
            collectionId: Value(inCollection),
            ownerScope: Value(mode == _local ? 'device' : 'app_account'),
            ownerKey: Value(mode == _local ? null : 'u1'),
          ));

  Future<int> clipCount() async => (await db.select(db.clips).get()).length;

  group('한 개 옮기기', () {
    test('이미 기기 것을 기기로: 성공 글을 띄우고 0.7초 뒤 닫는다', () {
      fakeAsync((async) {
        late int id;
        addClip('a').then((v) => id = v);
        async.flushMicrotasks();
        bool? ok;
        p.moveClipToLocal(id).then((v) => ok = v);
        async.flushMicrotasks();
        expect(ok, isTrue);
        expect(p.storageTransferSucceeded, isTrue);
        expect(p.storageTransferTitle, '내 기기로 옮기는 중');
        expect(p.storageTransferMessage, '내 기기로 옮겼어요');
        async.elapse(const Duration(milliseconds: 700));
        expect(p.shouldShowStorageTransferOverlay, isFalse);
      });
    });

    test('로그인 없이 서버로: false, 서버 저장 실패 글이 닫을 때까지 남는다', () async {
      final id = await addClip('a');
      expect(await p.moveClipToServer(id), isFalse);
      expect(p.isStorageTransferRunning, isFalse);
      expect(p.storageTransferError, serverSaveFailedMessage);
      expect(p.shouldShowStorageTransferOverlay, isTrue);
      p.dismissStorageTransferError();
      expect(p.shouldShowStorageTransferOverlay, isFalse);
    });

    test('로그인 없이 서버 클립을 기기로: 기기로 옮기기 실패 글', () async {
      final id = await addClip('s', mode: _server);
      expect(await p.moveClipToLocal(id), isFalse);
      expect(p.storageTransferError, deviceMoveFailedMessage);
    });

    test('덮개가 떠 있으면 아무것도 안 하고 false', () async {
      final id = await addClip('a');
      p.startStorageTransfer(1, '다른 일');
      expect(await p.moveClipToLocal(id), isFalse);
      expect(p.storageTransferMessage, '다른 일');
    });
  });

  group('여러 개 옮기기', () {
    test('모두 옮기면 그 수를 돌려주고, 완료 글', () async {
      final a = await addClip('a');
      final b = await addClip('b');
      expect(await p.moveClipsToStorage([a, b], _local), 2);
      expect(p.storageTransferProgress, 2);
      expect(p.storageTransferMessage, '2개 클립을 모두 옮겼어요');
    });

    test('중간에 멈추면 그때까지 수와 몇 개까지 갔는지 적는다', () async {
      final a = await addClip('a');
      final s = await addClip('s', mode: _server);
      final c = await addClip('c');
      expect(await p.moveClipsToStorage([a, s, c], _local), 1);
      expect(p.storageTransferError, '1/3개까지 옮겼어요. $moveInterruptedMessage');
    });

    test('첫 개에서 멈추면 까닭만 적는다', () async {
      final a = await addClip('a');
      expect(await p.moveClipsToStorage([a], _server), 0);
      expect(p.storageTransferError, moveInterruptedMessage);
    });

    test('빈 목록이나 덮개가 떠 있으면 0', () async {
      expect(await p.moveClipsToStorage(const [], _local), 0);
      final a = await addClip('a');
      p.startStorageTransfer(1, '다른 일');
      expect(await p.moveClipsToStorage([a], _local), 0);
    });
  });

  group('지우기', () {
    test('한 개: 지우면 성공 글, 없는 클립이면 짧은 실패 글', () async {
      final a = await addClip('a');
      expect(await p.deleteClipById(a), isTrue);
      expect(await clipCount(), 0);
      expect(p.storageTransferMessage, '지웠어요');

      p.resetTransientUiState();
      expect(await p.deleteClipById(999), isFalse);
      expect(p.storageTransferError, deleteFailedShortMessage);
    });

    test('여러 개: 차례로 지우고 보던 콜렉션을 다시 읽는다', () async {
      final col = await db.into(db.collections).insert(
          CollectionsCompanion.insert(name: 'c', storageMode: const Value(_local)));
      final a = await addClip('a', inCollection: col);
      final b = await addClip('b', inCollection: col);
      await addClip('남음', inCollection: col);
      await p.selectCollection(col);
      expect(p.clipItems, hasLength(3));
      await p.deleteClipsById([a, b]);
      expect([for (final i in p.clipItems) i.clip.title], ['남음']);
      expect(p.storageTransferProgress, 2);
      expect(p.storageTransferMessage, '2개 클립을 모두 지웠어요');
    });

    // 전에는 못 지운 것도 세어 '2개 클립을 모두 지웠어요'라고 했다(12-29).
    test('못 지운 것이 있으면 몇 개인지 말한다', () async {
      final a = await addClip('a');
      await p.deleteClipsById([a, 999]);
      expect(await clipCount(), 0);
      expect(p.storageTransferError, '1개를 지웠고, 1개는 지우지 못했어요.');
      expect(p.storageTransferSucceeded, isFalse);

      p.resetTransientUiState();
      await p.deleteClipsById([998, 999]);
      expect(p.storageTransferError, deleteFailedShortMessage);
    });

    test('빈 목록이면 아무것도 안 한다', () async {
      await p.deleteClipsById(const []);
      expect(p.shouldShowStorageTransferOverlay, isFalse);
    });
  });

  group('드라이브 연결·해제', () {
    test('연결하면 진행 표시 뒤 완료, 연결 여부·용량을 다시 센다', () async {
      final states = <bool>[];
      p.addListener(() => states.add(p.isGoogleDriveLinking));
      expect(await p.connectGoogleDrive(), isTrue);
      expect(states.first, isTrue);
      expect(p.isGoogleDriveLinking, isFalse);
      expect(p.googleDriveLinkError, isNull);
      expect(p.hasGoogleDriveLinked, isTrue);
      expect(p.googleDriveUsedBytes, 7);
      expect(p.cloudStorageQuotaBytes, 70);
    });

    test('연결이 막히면 false, 띠에 까닭을 남긴다', () async {
      drive.connectError = StateError('이 계정은 쓸 수 없어요');
      expect(await p.connectGoogleDrive(), isFalse);
      expect(p.googleDriveLinkMessage, driveConnectFailedMessage);
      expect(p.googleDriveLinkError, '이 계정은 쓸 수 없어요');
      expect(p.shouldShowGoogleDriveLinkBanner, isTrue);
    });

    test('해제는 드라이브 클립이 없으면 바로 끊고 완료 글', () async {
      await p.connectGoogleDrive();
      final messages = <String>[];
      p.addListener(() => messages.add(p.googleDriveLinkMessage));
      expect(await p.disconnectGoogleDrive(), isTrue);
      expect(drive.calls.last, 'disconnect');
      expect(messages.first, driveMovingToDeviceMessage);
      expect(p.googleDriveLinkMessage, driveDisconnectedMessage);
      expect(p.hasGoogleDriveLinked, isFalse);
    });

    test('연결 중이면 다시 불러도 false', () async {
      final first = p.connectGoogleDrive();
      expect(await p.connectGoogleDrive(), isFalse);
      expect(await p.disconnectGoogleDrive(), isFalse);
      expect(await first, isTrue);
      expect(drive.calls.where((c) => c == 'connect'), hasLength(1));
    });
  });

  group('저장 용량', () {
    test('기기 클립 용량을 더하고, 로그아웃이면 서버 용량은 0', () async {
      await addClip('a', bytes: 100);
      await addClip('b', bytes: 23);
      await addClip('s', mode: _server, bytes: 999);
      await p.refreshStorageUsage();
      expect(p.localStorageUsedBytes, 123);
      expect(p.serverStorageUsedBytes, 0);
      expect(p.hasGoogleDriveLinked, isFalse);
      expect(p.googleDriveUsedBytes, 0);
      expect(p.cloudStorageQuotaBytes, isNull);
    });

    // 드라이브 용량은 네트워크로 읽어 잘 넘어진다. 넘어지면 지난 값을 남기지
    // 않고 비우되, 나머지 숫자는 그대로 새로 세고 화면도 깨운다(정리 잡 반복 448).
    test('드라이브 용량 읽기가 넘어지면 0·모름으로 비우고 나머지는 센다', () async {
      drive.connected = true;
      await p.refreshStorageUsage();
      expect(p.googleDriveUsedBytes, 7);
      expect(p.cloudStorageQuotaBytes, 70);

      await addClip('a', bytes: 5);
      drive.quotaError = StateError('네트워크가 끊겼다');
      var notified = 0;
      p.addListener(() => notified++);
      await p.refreshStorageUsage();
      expect(p.googleDriveUsedBytes, 0);
      expect(p.cloudStorageQuotaBytes, isNull);
      expect(p.hasGoogleDriveLinked, isTrue);
      expect(p.localStorageUsedBytes, 5);
      expect(notified, 1);
    });
  });
}
