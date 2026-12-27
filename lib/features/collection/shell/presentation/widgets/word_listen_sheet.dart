// 모은 단어를 뜻과 함께 귀로 이어 듣는 창(손님 눈 목록 49 '으3', 12-27).
//
// 문장은 홈의 앵무새가 이어 들려주는데, 단어는 상세를 하나씩 열어 듣기를 눌러야
// 했고 뜻은 소리로 들을 길이 없었다. 보고 있는 목록을 차례로 읽는다. 단어, 뜻,
// 잠깐 쉬고 다음 단어다.
//
// 안드로이드는 화면을 끄거나 앱을 내려도 앵무새와 같은 길([ParrotAway])로 이어
// 간다. 재생 카드와 이어폰 단추로 멈추고 넘긴다. 창을 닫으면 끝난다.

import 'dart:async';
import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter_tts/flutter_tts.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:parrokit/core/content/my_word_store.dart';
import 'package:parrokit/core/shared/theme/components/typography/app_texts_theme.dart';
import 'package:parrokit/core/shared/utils/audio_focus.dart';
import 'package:parrokit/core/shared/utils/call_state.dart';
import 'package:parrokit/core/shared/utils/earphone_buttons.dart';
import 'package:parrokit/core/shared/utils/keep_screen_on.dart';
import 'package:parrokit/core/shared/utils/short_screen.dart';
import 'package:parrokit/core/shared/widgets/app_bottom_sheet.dart';
import 'package:parrokit/core/shared/widgets/pronunciation_line.dart';
import 'package:parrokit/core/shared/widgets/speak_controls.dart';
import 'package:parrokit/features/home/dashboard/presentation/parrot_away.dart';

/// 단어 탭의 단추와 창의 이름.
const String wordListenTitle = '단어 듣기';

/// 뜻까지 읽은 뒤 다음 단어로 넘어가기까지.
const Duration wordListenGap = Duration(milliseconds: 1200);

/// 소리로 읽을 뜻. 뜻을 나눈 '/'와 '~을'의 물결은 '슬래시', '물결표'로 읽혀서 쉼표와
/// 빈칸으로 바꾼다.
String spokenMeaning(String meaning) => meaning
    .replaceAll(RegExp(r'[~〜～]'), ' ')
    .replaceAll(RegExp(r'\s*[/;·\n]+\s*'), ', ')
    .replaceAll(RegExp(r' {2,}'), ' ')
    .trim();

/// [words]를 보이는 차례대로 이어 들려준다. [rememberPlace]면 다음에 열 때 듣던
/// 단어부터 한다.
Future<void> openWordListen(
  BuildContext context, {
  required String accountId,
  required String language,
  required List<MyWord> words,
  bool rememberPlace = false,
}) =>
    showAppSheet<void>(
      context: context,
      scrolls: true,
      builder: (_) => WordListenSheet(
        accountId: accountId,
        language: language,
        words: words,
        rememberPlace: rememberPlace,
      ),
    );

class WordListenSheet extends StatefulWidget {
  const WordListenSheet({
    super.key,
    required this.accountId,
    required this.language,
    required this.words,
    this.rememberPlace = false,
    this.away,
    this.random,
  });

  final String accountId;
  final String language;
  final List<MyWord> words;
  final bool rememberPlace;

  /// 화면을 껐을 때 이어 말하는 길. 테스트에서 바꿔 끼운다.
  final ParrotAway? away;
  final Random? random;

  @override
  State<WordListenSheet> createState() => _WordListenSheetState();
}

class _WordListenSheetState extends State<WordListenSheet>
    with WidgetsBindingObserver
    implements EarphoneTarget {
  final _tts = FlutterTts();
  late final _away = widget.away ?? ParrotAway();

  late List<MyWord> _list = List.of(widget.words);
  int _at = 0;

  /// 듣고 싶은지. 전화나 앱 내림으로 잠깐 조용할 때도 그대로다.
  bool _playing = true;
  bool _slow = false;
  bool _shuffled = false;
  bool _front = true;

  /// 소리를 못 낼 때 알릴 말.
  String? _notice;

  /// 넘기거나 멈출 때마다 는다. 늦게 끝난 앞 단어의 일을 버린다.
  int _turn = 0;
  int _misses = 0;
  Completer<bool>? _saying;
  Timer? _rest;
  Completer<void>? _resting;

  MyWord get _word => _list[_at];
  String get _locale => ttsLocales[widget.language] ?? 'en-US';
  double get _rate => _slow ? slowSpeechRate : normalSpeechRate;
  String get _placeKey =>
      'parrokit.word_listen.last.v1.${widget.accountId}.${widget.language}';

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    AudioFocus.instance.registerBackground(_onOtherSound);
    CallState.busy.addListener(_sync);
    EarphoneButtons.add(this);
    unawaited(_open());
  }

  Future<void> _open() async {
    if (widget.rememberPlace) {
      try {
        final prefs = await SharedPreferences.getInstance();
        final last = prefs.getString(_placeKey);
        final at = _list.indexWhere((w) => w.id == last);
        if (!mounted) return;
        if (at > 0) setState(() => _at = at);
      } catch (_) {/* 처음부터 듣는다. */}
    }
    await CallState.refresh();
    if (mounted) _sync();
  }

  void _savePlace() {
    if (!widget.rememberPlace) return;
    final id = _word.id;
    unawaited(SharedPreferences.getInstance()
        .then((prefs) => prefs.setString(_placeKey, id))
        .then<void>((_) {})
        .catchError((Object _) {/* 다음에 처음부터 듣는다. */}));
  }

  @override
  void dispose() {
    _halt();
    _savePlace();
    _away.dispose();
    WidgetsBinding.instance.removeObserver(this);
    AudioFocus.instance.unregisterBackground(_onOtherSound);
    CallState.busy.removeListener(_sync);
    EarphoneButtons.remove(this);
    KeepScreenOn.set(this, false);
    super.dispose();
  }

  // ── 켜고 끄기 ─────────────────────────────────────────────

  /// 지금 상태에 맞춰 소리를 내거나 멈춘다.
  void _sync() {
    if (!mounted || _away.active) return;
    final sound = _playing && _front && !CallState.busy.value;
    // 안드로이드는 화면이 꺼져도 이어지므로 켜 두지 않는다.
    KeepScreenOn.set(this, sound && !ParrotAway.supported);
    _halt();
    if (sound) unawaited(_run());
  }

  void _halt() {
    _turn++;
    _rest?.cancel();
    if (_resting case final resting? when !resting.isCompleted) {
      resting.complete();
    }
    if (_saying case final saying? when !saying.isCompleted) {
      saying.complete(false);
      unawaited(_tts.stop().then<void>((_) {}).catchError((Object _) {}));
    }
  }

  void _setPlaying(bool playing) {
    setState(() {
      _playing = playing;
      if (playing) _notice = null;
    });
    if (!playing) _savePlace();
    _misses = 0;
    _sync();
  }

  /// 다른 소리가 난다.
  Future<void> _onOtherSound() async {
    if (_away.active || !_playing || !mounted) return;
    _setPlaying(false);
  }

  /// [step]만큼 넘긴다. 멈춰 있어도 자리는 옮긴다.
  void _skip(int step) {
    setState(() => _at = (_at + step) % _list.length);
    _sync();
  }

  void _setSlow(bool slow) {
    setState(() => _slow = slow);
    _sync();
  }

  /// 듣던 단어는 두고 나머지 차례만 섞거나 되돌린다.
  void _setShuffled(bool shuffled) {
    final now = _word;
    setState(() {
      _shuffled = shuffled;
      _list = List.of(widget.words);
      if (shuffled) {
        _list
          ..remove(now)
          ..shuffle(widget.random)
          ..insert(0, now);
      }
      _at = _list.indexOf(now);
    });
  }

  @override
  bool get earphonePlaying => _playing && !_away.active;

  @override
  void earphoneToggle() => _setPlaying(!_playing);

  @override
  void earphoneSkip(int step) => _skip(step);

  // ── 앱이 앞에 있을 때 ─────────────────────────────────────

  Future<void> _run() async {
    final turn = _turn;
    bool gone() => !mounted || _turn != turn;
    try {
      await AudioFocus.instance.claim(except: _onOtherSound);
      if (gone()) return;
      if (!await ttsVoiceAvailable(() => _tts.isLanguageAvailable(_locale),
          rebind: () => ttsRebindEngine(_tts, speechRate: _rate))) {
        if (!gone()) _giveUp(ttsNoVoiceHint);
        return;
      }
    } catch (_) {
      if (!gone()) _giveUp(ttsNotReadyHint);
      return;
    }
    while (!gone()) {
      final word = _word;
      if (await _say(word.word, _locale, _rate, gone)) {
        _misses = 0;
        final meaning = spokenMeaning(word.meaning);
        if (gone()) return;
        if (meaning.isNotEmpty) {
          await _wait(ParrotAway.meaningPause);
          if (gone()) return;
          await _say(meaning, ParrotAway.meaningLocale, normalSpeechRate, gone);
        }
      } else {
        if (gone()) return;
        if (await ttsVoiceNotDownloaded(_tts, _locale)) {
          if (!gone()) _giveUp(ttsVoiceNotDownloadedHint);
          return;
        }
        if (gone()) return;
        if (++_misses >= 3) return _giveUp(ttsFailedHint);
      }
      if (gone()) return;
      await _wait(wordListenGap);
      if (gone()) return;
      setState(() => _at = (_at + 1) % _list.length);
    }
  }

  void _giveUp(String notice) {
    _setPlaying(false);
    setState(() => _notice = notice);
  }

  Future<void> _wait(Duration time) {
    final resting = _resting = Completer<void>();
    _rest = Timer(time, () {
      if (!resting.isCompleted) resting.complete();
    });
    return resting.future;
  }

  /// 끝까지 읽었으면 true. 멈췄거나 엔진이 못 읽었으면 false.
  Future<bool> _say(
      String text, String locale, double rate, bool Function() gone) async {
    final saying = _saying = Completer<bool>();
    // 멈춘 앞의 말이 '끝'이나 '취소'를 늦게 보낼 수 있다. 시작한 뒤의 것만 받는다.
    var started = false;
    void done(bool ok) {
      if (!saying.isCompleted) saying.complete(ok);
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
      await _tts.setLanguage(locale);
      if (gone()) return false;
      await _tts.setSpeechRate(rate);
      if (gone()) return false;
      ttsTakeCallbacks(_tts);
      await _tts.speak(ttsSpokenText(text));
      // 엔진이 죽으면 아무 신호도 오지 않는다. 읽는 시간의 두세 배만 기다린다.
      return await saying.future.timeout(
          Duration(milliseconds: 4000 + text.length * 420), onTimeout: () {
        unawaited(ttsRebindEngine(_tts, speechRate: rate));
        return false;
      });
    } catch (_) {
      return false;
    } finally {
      done(false);
    }
  }

  // ── 화면을 껐거나 앱을 내렸을 때 ───────────────────────────

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.paused) {
      _front = false;
      _savePlace();
      _sync();
      _goAway();
    } else if (state == AppLifecycleState.resumed && !_front) {
      _front = true;
      _comeBack();
    }
  }

  void _goAway() {
    if (!ParrotAway.supported || !_playing || CallState.busy.value) return;
    final list = _list;
    unawaited(_away.start(AwayPlan(
      lines: [
        for (final w in list)
          (id: w.id, text: w.word, meaning: spokenMeaning(w.meaning)),
      ],
      index: _at,
      history: [],
      next: (from, {skip = false}) => (from + 1) % list.length,
      locale: _locale,
      rate: _rate,
      readMeaning: true,
      gap: wordListenGap,
      onLine: (index) => _at = index,
      onHeard: (_) {},
      onRest: _savePlace,
    )));
  }

  void _comeBack() {
    final rested = _away.comeBack();
    setState(() => _playing = _playing && !rested);
    _sync();
  }

  // ── 화면 ─────────────────────────────────────────────────

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final word = _word;
    final many = _list.length > 1;
    final place = '${_at + 1} / ${_list.length}';
    final muted =
        context.texts.bodyMedium.copyWith(color: colors.onSurfaceVariant);
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 8, 20, 16),
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          Row(children: [
            Expanded(
                child: Text(wordListenTitle, style: context.texts.titleMedium)),
            Text(place, key: const ValueKey('word-listen-place'), style: muted),
          ]),
          // 뜻이 길거나 없어도 단추가 오르내리지 않게 자리를 잡아 둔다.
          ConstrainedBox(
            constraints: BoxConstraints(
                minHeight: isShortScreen(context)
                    ? 0
                    : MediaQuery.textScalerOf(context).scale(148),
                minWidth: double.infinity),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                const SizedBox(height: 12),
                Text(word.word,
                    key: const ValueKey('word-listen-word'),
                    textAlign: TextAlign.center,
                    style: context.texts.headlineMedium),
                if (word.pronunciation.trim().isNotEmpty)
                  PronunciationLine(
                      child: Text(word.pronunciation,
                          textAlign: TextAlign.center, style: muted)),
                if (word.meaning.trim().isNotEmpty) ...[
                  const SizedBox(height: 8),
                  Text(word.meaning,
                      textAlign: TextAlign.center,
                      style: context.texts.bodyLarge),
                ],
                const SizedBox(height: 12),
              ],
            ),
          ),
          if (many)
            Slider(
              key: const ValueKey('word-listen-slider'),
              value: _at.toDouble(),
              max: (_list.length - 1).toDouble(),
              divisions: _list.length - 1,
              semanticFormatterCallback: (value) =>
                  '${_list.length}개 가운데 ${value.round() + 1}번째',
              onChangeStart: (_) => _halt(),
              onChanged: (value) => setState(() => _at = value.round()),
              onChangeEnd: (_) => _sync(),
            ),
          Row(mainAxisAlignment: MainAxisAlignment.center, children: [
            if (many)
              IconButton(
                key: const ValueKey('word-listen-prev'),
                tooltip: '이전 단어',
                iconSize: 32,
                onPressed: () => _skip(-1),
                icon: const Icon(Icons.skip_previous_rounded),
              ),
            const SizedBox(width: 16),
            IconButton.filled(
              key: const ValueKey('word-listen-play'),
              tooltip: _playing ? '멈추기' : '이어 듣기',
              // 앱 테마는 채운 단추의 그림도 검게 칠한다.
              style: IconButton.styleFrom(
                  backgroundColor: colors.primary,
                  foregroundColor: colors.onPrimary),
              iconSize: 36,
              onPressed: () => _setPlaying(!_playing),
              icon: Icon(
                  _playing ? Icons.pause_rounded : Icons.play_arrow_rounded),
            ),
            const SizedBox(width: 16),
            if (many)
              IconButton(
                key: const ValueKey('word-listen-next'),
                tooltip: '다음 단어',
                iconSize: 32,
                onPressed: () => _skip(1),
                icon: const Icon(Icons.skip_next_rounded),
              ),
          ]),
          const SizedBox(height: 8),
          Wrap(spacing: 8, alignment: WrapAlignment.center, children: [
            FilterChip(
              key: const ValueKey('word-listen-slow'),
              label: const Text('천천히'),
              selected: _slow,
              onSelected: _setSlow,
            ),
            if (_list.length > 2)
              FilterChip(
                key: const ValueKey('word-listen-shuffle'),
                label: const Text('섞기'),
                selected: _shuffled,
                onSelected: _setShuffled,
              ),
          ]),
          if (_notice case final notice?)
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Column(children: [
                Text(notice,
                    key: const ValueKey('word-listen-notice'),
                    textAlign: TextAlign.center,
                    style:
                        context.texts.bodyMedium.copyWith(color: colors.error)),
                VoiceDownloadButton(notice: notice),
              ]),
            ),
        ]),
      ),
    );
  }
}
