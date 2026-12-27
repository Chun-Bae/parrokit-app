import 'package:cloud_firestore/cloud_firestore.dart' show Query, WriteBatch;
import 'package:shared_preferences/shared_preferences.dart';

/// 서버에 적는 일을 이만큼만 기다린다.
const cloudWriteWait = Duration(seconds: 2);

/// 앞서 적은 것이 아직 답을 못 받았을 때 기다리는 만큼. 0이면 안 된다 - 이
/// 기기에 담기기도 전에 목록을 다시 읽어, '저장했어요'라면서 목록에는 없었다.
const cloudWriteQueuedWait = Duration(milliseconds: 300);

/// 여러 개를 한 묶음으로 적을 때 기다리는 만큼(파일·백업 불러오기).
///
/// 묶음은 한 번 오가면 끝나지만 수백 개가 들어 있어 [cloudWriteWait]보다 길게
/// 준다. 서버가 거절한 것을 알아야 이 기기에 남기거나 알릴 수 있다.
const cloudBulkWriteWait = Duration(seconds: 10);

/// 한 묶음에 담는 문서 수. Firestore는 한 묶음에 500개까지 받는다.
const cloudBulkChunk = 400;

/// 적기 전에 '같은 것이 이미 있나'를 서버에 물을 때 기다리는 만큼.
const cloudCheckWait = Duration(seconds: 1);

/// 적기 전에 볼 것을 서버에 묻되, [wait] 안에 답이 없으면 이 기기에 받아 둔
/// 것([device])으로 본다.
///
/// 와이파이는 붙었는데 인터넷이 안 되면, Firestore는 끊긴 줄 알 때까지 답을
/// 기다린다. 앱이 꺼진 채 글을 공유해 바로 추가하면 7초 넘게 아무 말이 없었고,
/// 그 사이 문장은 아직 이 기기에도 안 적힌 채였다(손님 눈 목록 23 '카2', 12-25
/// 에뮬레이터). 늦게 온 답이나 예외는 버린다.
///
/// 앞서 물은 것이 아직 답을 못 받았으면 더 기다리지 않는다. 단어 하나를 저장하며
/// 세 번 묻는다.
Future<T> checkCloudSoon<T>(
  Future<T> server,
  Future<T> Function() device, {
  Duration wait = cloudCheckWait,
}) {
  var answered = false;
  var waiting = false;
  return server.whenComplete(() {
    answered = true;
    if (waiting) _unansweredChecks--;
  }).timeout(_unansweredChecks > 0 ? Duration.zero : wait, onTimeout: () {
    if (!answered) {
      waiting = true;
      _unansweredChecks++;
    }
    return device();
  });
}

int _unansweredChecks = 0;

/// 목록을 읽는다. 서버가 [wait] 안에 답하지 않으면 이 기기에 받아 둔 것을 먼저
/// 내주고, 답이 오면 그것도 내준다.
///
/// 인터넷이 안 되는 줄 앱이 아직 모르면, '저장했어요'라면서 목록에는 10초 가까이
/// 새 단어가 없었다(손님 눈 목록 23 '타2', 12-25 에뮬레이터). 받아 둔 것이 비었으면
/// 내주지 않는다 - 화면이 '아직 없어요'라고 잘못 말하게 된다.
Stream<List<T>> loadCloudInSteps<T>(
  Future<List<T>> server,
  Future<List<T>> Function() device, {
  Duration wait = cloudCheckWait,
}) {
  // 아래는 듣기 시작한 다음에 돈다. 그 전에 실패하면 받는 곳이 없다.
  server.ignore();
  return _loadInSteps(server, device, wait);
}

Stream<List<T>> _loadInSteps<T>(
  Future<List<T>> server,
  Future<List<T>> Function() device,
  Duration wait,
) async* {
  List<T>? answer;
  final first = await checkCloudSoon(
      server.then((list) => answer = list), device,
      wait: wait);
  if (identical(first, answer)) {
    yield first;
    return;
  }
  if (first.isEmpty) {
    yield await server;
    return;
  }
  yield first;
  try {
    yield await server;
  } catch (_) {
    // 먼저 내준 것을 그대로 둔다.
  }
}

/// 목록이 비었을 때, 정말 하나도 없다고 **서버가** 답할 때까지 기다린다. 서버에
/// 있으면 false.
///
/// 서버에 못 닿으면 Firestore는 오류 대신 빈 목록을 준다. 새 폰에서 로그인한
/// 순간 인터넷이 느리면 쓰던 사람이 '아직 연습한 문장이 없어요'를 봤고, 인터넷이
/// 돌아와도 앱을 다시 켤 때까지 그대로였다(손님 눈 목록 38 '테2', 12-26
/// 에뮬레이터). 지켜보고 있으면 이어지는 대로 답이 온다.
///
/// 한 번 답을 들은 폰은 다시 묻지 않는다. 정말 하나도 없는 사람이 인터넷 없이 켤
/// 때마다 기다리게 하면 안 된다. [name]은 컬렉션과 계정이다.
Future<bool> serverHasNone(
  Query<Map<String, dynamic>> query, {
  required String name,
}) async {
  final prefs = await SharedPreferences.getInstance();
  final key = '$_confirmedEmptyPrefix$name';
  if (prefs.getBool(key) ?? false) return true;
  // 화면마다 따로 묻지 않는다.
  final answer = _emptyChecks[name] ??= query
      .limit(1)
      .snapshots(includeMetadataChanges: true)
      .firstWhere((s) => !s.metadata.isFromCache)
      .then((s) => s.docs.isEmpty)
      // remove가 돌려주는 것은 이 답 자신이라, 넘기면 스스로를 기다린다.
      .whenComplete(() {
    _emptyChecks.remove(name);
  });
  final none = await answer;
  if (none) await prefs.setBool(key, true);
  return none;
}

const _confirmedEmptyPrefix = 'parrokit.cloud.confirmed_empty.v1.';
final _emptyChecks = <String, Future<bool>>{};

int _unanswered = 0;

/// Firestore에 적는 일을 끝까지 기다리지 않는다.
///
/// Firestore는 적는 순간 이 기기에 먼저 담고, 돌려주는 Future는 **서버가 답해야**
/// 끝난다. 인터넷이 끊기면 다시 이어질 때까지 안 끝난다. 그래서 문장은 추가해도
/// 목록에 안 보이고 아무 말이 없었고, 단어 추가 창은 저장 단추가 꺼진 채
/// 멈췄다. 담긴 것은 앱을 껐다 켜도 남아 다시 이어지면 올라간다.
///
/// 서버가 그 안에 거절하면(규칙 등) 예외는 그대로 올라간다. 앞서 적은 것이 아직
/// 답을 못 받았으면 뒤엣것은 [cloudWriteQueuedWait]만 기다린다 - 차례대로
/// 올라가니 먼저 답을 받을 수 없고, 백업을 불러올 때 문장마다 2초씩 걸린다.
Future<void> settleCloudWrite(
  Future<void> write, {
  Duration wait = cloudWriteWait,
}) async {
  var answered = false;
  var waiting = false;
  void done() {
    answered = true;
    if (waiting) _unanswered--;
  }

  final tracked = write.then((_) => done(), onError: (Object e, StackTrace s) {
    done();
    Error.throwWithStackTrace(e, s);
  });
  // 늦게 온 예외는 timeout이 삼킨다. 기다리는 사람이 이미 없다.
  await tracked.timeout(_unanswered > 0 ? cloudWriteQueuedWait : wait,
      onTimeout: () {
    if (answered) return;
    waiting = true;
    _unanswered++;
  });
}

/// [items]를 [cloudBulkChunk]개씩 묶어 보내고, 받아들여진 것을 돌려준다. 묶음은
/// 하나라도 거절되면 통째로 안 들어간다.
Future<Set<T>> commitCloudChunks<T>(
  Iterable<T> items,
  WriteBatch Function() newBatch,
  void Function(WriteBatch batch, T item) write,
) async {
  final all = items.toList();
  final done = <T>{};
  for (var start = 0; start < all.length; start += cloudBulkChunk) {
    final chunk = all.skip(start).take(cloudBulkChunk).toList();
    final batch = newBatch();
    for (final item in chunk) {
      write(batch, item);
    }
    try {
      await settleCloudWrite(batch.commit(), wait: cloudBulkWriteWait);
      done.addAll(chunk);
    } catch (_) {/* 이 묶음만 빼고 계속한다 */}
  }
  return done;
}
