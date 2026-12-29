// 화면을 끄거나 앱을 내려도 앵무새가 이어 말한다(손님 눈 목록 47 '푸3', 12-27).
//
// 무대의 앵무새는 화면이 돌아야 말한다. 소리도 폰의 음성 엔진이 내서, 이어폰
// 단추가 이 앱으로 오지 않는다. 그래서 앱을 내리면 문장을 음성 파일로 만들어
// 클립 소리와 같은 길(audio_bg.dart)로 튼다. 재생 카드와 이어폰 단추로 멈추고
// 넘길 수 있고, 돌아오면 무대가 듣던 문장부터 잇는다.

import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter_tts/flutter_tts.dart';
import 'package:just_audio/just_audio.dart';
import 'package:parrokit/core/shared/utils/app_audio_session.dart';
import 'package:parrokit/core/shared/utils/app_logger.dart';
import 'package:parrokit/core/shared/utils/audio_bg.dart';
import 'package:parrokit/core/shared/utils/audio_focus.dart';
import 'package:parrokit/core/shared/widgets/speak_controls.dart'
    show normalSpeechRate, ttsSpokenText, ttsTakeCallbacks;
import 'package:path_provider/path_provider.dart';

/// 말할 문장 하나. [id]는 듣기 횟수를 셀 때 쓴다.
typedef AwayLine = ({String? id, String text, String meaning});

/// 앱을 내릴 때 무대가 넘겨주는 것.
class AwayPlan {
  const AwayPlan({
    required this.lines,
    required this.index,
    required this.history,
    required this.next,
    required this.locale,
    required this.rate,
    required this.readMeaning,
    required this.gap,
    required this.onLine,
    required this.onHeard,
    required this.onRest,
  });

  final List<AwayLine> lines;
  final int index;

  /// 지나온 문장 번호. 무대의 것을 그대로 받아, 돌아온 뒤에도 '이전'이 이어진다.
  final List<int> history;

  /// 재생 순서에 맞는 다음 번호. [skip]이면 하나 반복에서도 넘어간다.
  final int Function(int from, {bool skip}) next;
  final String locale;
  final double rate;
  final bool readMeaning;
  final Duration gap;

  /// 이 문장으로 넘어갔다.
  final void Function(int index) onLine;

  /// 문장을 끝까지 들었다.
  final void Function(AwayLine line) onHeard;

  /// 멈췄거나 껐다.
  final void Function() onRest;
}

class ParrotAway implements PieceFeeder {
  ParrotAway({
    BgAudioHandlerOf? handler,
    Future<Directory> Function()? folder,
  })  : _handlerOf = handler ?? BgAudio.instance.ensureAudioHandler,
        _folderOf = folder ?? _defaultFolder;

  /// 아이폰은 12-29에 열었다. 음성을 파일로 만들어 앱을 내린 채 이어 트는 것은
  /// 시뮬레이터에서 봤고, 잠금 화면의 재생 카드는 진짜 폰에서 아직 못 봤다.
  static bool get supported => !kIsWeb && (_ios || _android);

  static bool get _android => defaultTargetPlatform == TargetPlatform.android;
  static bool get _ios => defaultTargetPlatform == TargetPlatform.iOS;

  static const meaningLocale = 'ko-KR';
  static const meaningPause = Duration(milliseconds: 600);

  /// 들고 있을 파일 수. 지금 문장과 다음 문장, 그리고 방금 지나온 문장들.
  static const _keepFiles = 8;

  /// 이만큼 기다려도 안 만들어지면 못 만든 것으로 친다.
  static const _makeLimit = Duration(seconds: 15);

  static Future<Directory> _defaultFolder() async =>
      Directory('${(await getTemporaryDirectory()).path}/parrot_away');

  // 만드는 순간 음성 신호를 가져가므로 쓸 때 만든다.
  late final FlutterTts _tts = FlutterTts();
  final BgAudioHandlerOf _handlerOf;
  final Future<Directory> Function() _folderOf;

  AwayPlan? _plan;
  PiecesAudioHandler? _handler;
  StreamSubscription<bool>? _playingSub;
  Directory? _folder;
  Future<void> _stopping = Future.value();

  int _at = 0;
  int? _upcoming;
  bool _heard = false;

  /// 지금 문장의 소리를 넘겼는지. 넘기기 전에 오는 신호는 앞 문장의 것이다.
  bool _given = false;
  int _misses = 0;

  /// 문장을 넘길 때마다 는다. 늦게 끝난 앞 문장의 일을 버린다.
  int _turn = 0;

  /// 사람이 멈췄거나 껐는지.
  bool _rested = false;

  final _files = <String, Future<String?>>{};
  Future<void> _queue = Future.value();

  /// 만들던 음성이 다 끝날 때. 파일을 닫는 일까지 친다.
  @visibleForTesting
  Future<void> get idle => _queue;
  Completer<bool>? _making;
  int _named = 0;

  /// 앱을 내린 채 말하고 있는지(멈춰 둔 것도 친다).
  bool get active => _plan != null;

  Future<void> start(AwayPlan plan) async {
    _end();
    _plan = plan;
    _rested = false;
    _misses = 0;
    try {
      // 카드를 먼저 띄운다. 앱을 내리고 몇 초가 지나면 안드로이드가 못 띄우게 한다.
      final handler = await _handlerOf() as PiecesAudioHandler;
      await _stopping; // 앞의 것이 다 내려가기 전에 띄우면 같이 내려간다.
      if (_plan != plan) return;
      await AudioFocus.instance.claim();
      await AppAudioSession.useAway();
      if (_plan != plan) return;
      final line = plan.lines[plan.index];
      _handler = handler;
      handler.openPieces(this,
          canSkip: plan.lines.length > 1,
          title: line.text,
          subtitle: _subtitle(line));
      _playingSub = handler.playbackState
          .map((state) => state.playing)
          .distinct()
          .listen(_onPlaying);
      _folder = await _emptyFolder();
      if (_plan != plan) return;
      await _say(plan.index);
    } catch (error) {
      if (_plan != plan) return;
      AppLogger.w('[ParrotAway] 앱을 내린 뒤 말을 잇지 못했어요: $error');
      _end();
    }
  }

  /// 앱으로 돌아왔다. 그 사이 사람이 멈췄거나 껐으면 true.
  bool comeBack() {
    _end();
    final rested = _rested;
    _rested = false;
    return rested;
  }

  void dispose() => _end();

  static String? _subtitle(AwayLine line) =>
      line.meaning.isEmpty ? null : line.meaning;

  void _onPlaying(bool playing) {
    final plan = _plan;
    if (plan == null || _rested == !playing) return;
    _rested = !playing;
    if (_rested) plan.onRest();
  }

  Future<void> _say(int index) async {
    final plan = _plan;
    if (plan == null) return;
    final turn = ++_turn;
    bool gone() => _plan != plan || _turn != turn;
    _at = index;
    _heard = _given = false;
    _upcoming = null;
    plan.onLine(index);
    final line = plan.lines[index];
    var said = false;
    final pieces = await _piecesOf(plan, line);
    if (gone()) return;
    if (pieces != null) {
      _given = true;
      try {
        await _handler?.playPieces(pieces,
            title: line.text, subtitle: _subtitle(line));
        said = true;
      } catch (error) {
        AppLogger.w('[ParrotAway] 문장을 틀지 못했어요: $error');
      }
      if (gone()) return;
    }
    _upcoming = plan.next(index);
    if (!said) {
      // 이 문장만 못 읽는 것이면 다음으로 간다. 잇달아 못 읽으면(받아 둔 음성이
      // 없고 인터넷도 없다) 조용히 접고, 돌아왔을 때 무대가 까닭을 말한다.
      if (++_misses >= 3) return _end();
      return _forward(_upcoming!);
    }
    _misses = 0;
    unawaited(_piecesOf(plan, plan.lines[_upcoming!]));
  }

  Future<void> _forward(int to) {
    final history = _plan!.history..add(_at);
    if (history.length > 100) history.removeAt(0);
    return _say(to);
  }

  @override
  void onPiece(int index) {
    // 문장 다음 조각(쉬는 시간)이 나기 시작했으면 문장은 끝까지 들은 것이다.
    if (index > 0 && _given) _markHeard();
  }

  void _markHeard() {
    final plan = _plan;
    if (plan == null || _heard) return;
    _heard = true;
    plan.onHeard(plan.lines[_at]);
  }

  @override
  void onPiecesEnd() {
    final plan = _plan;
    if (plan == null) return;
    _markHeard();
    unawaited(_forward(_upcoming ?? plan.next(_at)));
  }

  @override
  void onPieceSkip(int step) {
    final plan = _plan;
    if (plan == null) return;
    if (step > 0) {
      unawaited(_forward(plan.next(_at, skip: true)));
      return;
    }
    final count = plan.lines.length;
    unawaited(_say(plan.history.isNotEmpty
        ? plan.history.removeLast() % count
        : (_at - 1 + count) % count));
  }

  @override
  void onPiecesClosed() {
    final plan = _plan;
    if (plan == null) return;
    _handler = null; // 이미 닫혔다.
    _rested = true;
    _end();
    plan.onRest();
  }

  void _end() {
    if (_plan == null) return;
    _plan = null;
    _turn++;
    unawaited(_playingSub?.cancel());
    _playingSub = null;
    final handler = _handler;
    _handler = null;
    if (handler != null) {
      _stopping = handler.stop().catchError((Object _) {});
    }
    final making = _making;
    if (making != null && !making.isCompleted) making.complete(false);
    _files.clear();
    final folder = _folder;
    _folder = null;
    if (folder != null) {
      unawaited(folder
          .delete(recursive: true)
          .then<void>((_) {})
          .catchError((Object _) {/* 다음에 시작할 때 다시 비운다. */}));
    }
  }

  /// 앱이 죽어 남은 파일까지 비우고 새 폴더를 만든다.
  Future<Directory> _emptyFolder() async {
    final root = await _folderOf();
    try {
      if (await root.exists()) await root.delete(recursive: true);
    } on FileSystemException {
      // 방금 끝난 것도 제 폴더를 지우는 중이라 도중에 없어질 수 있다.
    }
    // 앞 것을 지우는 일이 늦게 끝나도 새 파일이 안 지워지게 이름을 달리한다.
    return Directory('${root.path}/${DateTime.now().microsecondsSinceEpoch}')
        .create(recursive: true);
  }

  /// 문장 하나를 말할 조각들. 문장을 못 만들었으면 null.
  Future<List<AudioSource>?> _piecesOf(AwayPlan plan, AwayLine line) async {
    final folder = _folder;
    final sentence = await _fileOf(line.text, plan.locale, plan.rate);
    if (sentence == null || folder == null) return null;
    final meaning = plan.readMeaning && line.meaning.isNotEmpty
        ? await _fileOf(line.meaning, meaningLocale, normalSpeechRate)
        : null;
    return [
      AudioSource.file(sentence),
      if (meaning != null) ...[
        await _quiet(folder, meaningPause),
        AudioSource.file(meaning),
      ],
      await _quiet(folder, plan.gap),
    ];
  }

  /// 쉬는 시간. 아이폰 플레이어는 [SilenceAudioSource]를 몰라서 소리 없는 파일을
  /// 만들어 튼다.
  Future<AudioSource> _quiet(Directory folder, Duration length) async {
    if (!_ios) return SilenceAudioSource(duration: length);
    final file = File('${folder.path}/quiet_${length.inMilliseconds}.wav');
    if (!await file.exists()) await file.writeAsBytes(quietWav(length));
    return AudioSource.file(file.path);
  }

  /// 그 글을 읽은 파일. 만들어 둔 것이 있으면 그것을 준다.
  Future<String?> _fileOf(String text, String locale, double rate) {
    final key = '$locale $rate $text';
    final had = _files.remove(key);
    if (had != null) return _files[key] = had; // 맨 뒤로 옮긴다.
    final folder = _folder;
    // 음성 엔진은 하나라 한 번에 하나씩 만든다.
    final made = _queue.then((_) => _make(folder, text, locale, rate));
    _queue = made.then((_) {});
    _files[key] = made;
    unawaited(made.then((path) {
      if (path == null && identical(_files[key], made)) _files.remove(key);
    }));
    while (_files.length > _keepFiles) {
      final old = _files.remove(_files.keys.first);
      unawaited(old?.then((path) async {
        if (path != null) await File(path).delete();
      }).catchError((Object _) {}));
    }
    return made;
  }

  Future<String?> _make(
      Directory? folder, String text, String locale, double rate) async {
    bool gone() => folder == null || !identical(_folder, folder);
    if (gone()) return null;
    final making = _making = Completer<bool>();
    // 무대가 방금 멈춘 말의 '취소'가 늦게 올 수 있다. 시작한 뒤의 것만 받는다.
    var started = false;
    void done(bool ok) {
      if (!making.isCompleted) making.complete(ok);
    }

    try {
      _tts.setStartHandler(() => started = true);
      _tts.setCompletionHandler(() {
        if (started) done(true);
      });
      _tts.setCancelHandler(() {
        if (started) done(false);
      });
      _tts.setErrorHandler((_) => done(false));
      final path = '${folder!.path}/${_named++}.wav';
      await _tts.setLanguage(locale);
      if (gone()) return null;
      await _tts.setSpeechRate(rate);
      if (gone()) return null;
      ttsTakeCallbacks(_tts);
      await _tts.synthesizeToFile(ttsSpokenText(text), path, true);
      final ok =
          await making.future.timeout(_makeLimit, onTimeout: () => false);
      if (!ok || gone()) return null;
      await closeWav(File(path));
      // 머리(44바이트)뿐이면 소리가 없다.
      return await File(path).length() > 44 ? path : null;
    } catch (_) {
      return null;
    }
  }
}

/// 소리 없는 파일. 1초에 8000번, 한 번에 2바이트다.
@visibleForTesting
Uint8List quietWav(Duration length) {
  const rate = 8000;
  final sound = length.inMilliseconds * rate ~/ 1000 * 2;
  final bytes = ByteData(44 + sound);
  void name(int at, String text) {
    for (var i = 0; i < 4; i++) {
      bytes.setUint8(at + i, text.codeUnitAt(i));
    }
  }

  name(0, 'RIFF');
  bytes.setUint32(4, 36 + sound, Endian.little);
  name(8, 'WAVE');
  name(12, 'fmt ');
  bytes.setUint32(16, 16, Endian.little);
  bytes.setUint16(20, 1, Endian.little);
  bytes.setUint16(22, 1, Endian.little);
  bytes.setUint32(24, rate, Endian.little);
  bytes.setUint32(28, rate * 2, Endian.little);
  bytes.setUint16(32, 2, Endian.little);
  bytes.setUint16(34, 16, Endian.little);
  name(36, 'data');
  bytes.setUint32(40, sound, Endian.little);
  return bytes.buffer.asUint8List();
}

/// 음성 파일 머리에 소리의 길이가 0으로 적혀 있으면 진짜 길이를 적는다.
///
/// 아이폰의 음성 엔진은 다 만들었다고 알린 뒤에도 파일을 닫지 않아서 길이가 0으로
/// 남는다. 그대로 틀면 소리 없이 지나간다.
@visibleForTesting
Future<void> closeWav(File file) async {
  final end = await file.length();
  final open = await file.open(mode: FileMode.append);
  try {
    // 묶음마다 이름 4바이트, 길이 4바이트, 그다음이 속이다.
    for (var at = 12; at + 8 <= end;) {
      await open.setPosition(at);
      final head = await open.read(8);
      final size = ByteData.sublistView(head).getUint32(4, Endian.little);
      if (String.fromCharCodes(head, 0, 4) != 'data') {
        at += 8 + size + size % 2;
        continue;
      }
      if (size != 0) return;
      Uint8List number(int value) =>
          Uint8List(4)..buffer.asByteData().setUint32(0, value, Endian.little);
      await open.setPosition(at + 4);
      await open.writeFrom(number(end - at - 8));
      await open.setPosition(4);
      await open.writeFrom(number(end - 8));
      return;
    }
  } finally {
    await open.close();
  }
}
