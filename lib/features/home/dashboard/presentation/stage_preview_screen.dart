import 'package:parrokit/core/shared/utils/nickname_rule.dart';
import 'package:parrokit/core/shared/widgets/shell_cover.dart';
import 'package:parrokit/core/shared/utils/action_failed_text.dart';
import 'dart:async';
import 'dart:math' as math;
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart' show RenderAbstractViewport;
import 'package:parrokit/core/shared/widgets/keyboard_focus_ring.dart';
import 'package:flutter_tts/flutter_tts.dart';
import 'package:parrokit/core/shared/utils/app_audio_session.dart';
import 'package:parrokit/core/shared/utils/audio_focus.dart';
import 'package:parrokit/core/shared/utils/show_toast.dart';
import 'package:parrokit/core/shared/widgets/speak_controls.dart'
    show
        normalSpeechRate,
        showNoVoiceToast,
        slowSpeechRate,
        ttsVoiceNotDownloaded,
        ttsVoiceNotDownloadedHint,
        ttsRebindEngine,
        ttsSpokenText,
        ttsTakeCallbacks,
        ttsVoiceAvailable;
import 'package:shared_preferences/shared_preferences.dart';
import 'package:parrokit/core/content/progress_cloud_sync.dart';
import 'package:parrokit/core/content/add_sentence_controller.dart';
import 'package:parrokit/core/content/default_conversation_sentences.dart';
import 'package:parrokit/core/content/my_sentence_store.dart';
import 'package:parrokit/core/content/practice_log.dart';
import 'package:parrokit/core/content/sentence_activity_store.dart';
import 'package:parrokit/core/content/sentence_mastery.dart';
import 'package:parrokit/core/content/sentence_share_text.dart';
import 'package:parrokit/core/shared/widgets/sentence_affinity_bar.dart';
import 'package:parrokit/core/shared/utils/call_state.dart';
import 'package:parrokit/core/shared/utils/earphone_buttons.dart';
import 'package:parrokit/core/shared/utils/keep_screen_on.dart';
import 'package:parrokit/core/speech/phrase_recognizer.dart';
import 'package:parrokit/core/speech/presentation/speech_practice_view.dart';
import 'package:parrokit/features/collection/shell/presentation/widgets/sentence_collection_preview.dart'
    show showSentenceDetails;
import 'add_sentence_screen.dart';
import 'package:parrokit/core/shared/theme/app_tokens.dart';
import 'nest_preview.dart';
import 'parrot_away.dart';
import 'parrot_frames.dart';
import 'package:parrokit/core/shared/theme/components/typography/app_texts_theme.dart';
import 'package:parrokit/core/shared/theme/han_shape.dart';
import 'package:parrokit/core/app/config/app_config.dart';
import 'package:parrokit/core/content/learning_languages.dart';
import 'package:parrokit/core/shared/theme/app_radius.dart';
import 'package:parrokit/core/shared/widgets/app_bottom_sheet.dart';
import 'package:parrokit/core/shared/widgets/currency_icon.dart';
import 'package:parrokit/core/content/speaking_xp.dart';
import 'package:parrokit/core/content/parrot_xp_day.dart';
import 'package:parrokit/features/home/dashboard/presentation/widgets/starter_sentences_sheet.dart';
import 'package:parrokit/features/home/dashboard/presentation/widgets/phrase_settings_dialog.dart';
import 'package:parrokit/features/home/dashboard/presentation/widgets/xp_progress_bar.dart';
import 'package:parrokit/features/home/dashboard/presentation/widgets/level_badge.dart';
import 'package:parrokit/features/home/dashboard/presentation/widgets/level_tier_table.dart';

enum _SpeakingMode { automatic, repeat }

/// 다음 문장을 고르는 방식. 버튼을 누를 때마다 순서대로 → 하나 반복 → 랜덤 순으로 바뀐다.
enum _PlayOrder {
  sequential('순서대로', Icons.repeat_rounded),
  repeatOne('하나 반복', Icons.repeat_one_rounded),
  shuffle('랜덤', Icons.shuffle_rounded);

  const _PlayOrder(this.label, this.icon);
  final String label;
  final IconData icon;

  _PlayOrder get next => values[(index + 1) % values.length];

  /// 기기에 적어 둔 이름에서 되살린다. 모르는 이름이면 순서대로.
  static _PlayOrder fromName(String? name) =>
      values.firstWhere((order) => order.name == name,
          orElse: () => _PlayOrder.sequential);
}

/// 무대가 마지막에 어떤 모습이었는지. 앱을 켠 동안만 들고 있는다.
///
/// 아래 탭을 옮기면 홈이 새로 만들어진다. 전에는 그때마다 첫 문장으로 돌아가고
/// 멈춰 둔 앵무새가 다시 말했다. 문장이 300개인 사람은 늘 앞의 몇 개만 들었다
/// (손님 눈 목록 40 '사3', 12-26). 듣기·따라 말하기 모드는 홈에 돌아오자마자
/// 소리가 나거나 마이크가 켜지므로 일부러 남기지 않는다.
class StageMemory {
  StageMemory._();

  static final _of = <String, StageMemory>{};
  static StageMemory of(String accountId) =>
      _of.putIfAbsent(accountId, StageMemory._);

  bool paused = false;
  bool soundOn = true;

  /// 언어마다 마지막에 보인 문장 id.
  final sentenceIds = <String, String>{};

  @visibleForTesting
  static void forgetAll() => _of.clear();
}

/// 앵무새의 자동 말하기와 따라 말하기 무대.
/// 홈([CharacterDashboardScreen])이 `embedded: true`로 맨 위에 품는다.
/// 기존 경로 호환을 위해 화면 이름은 유지한다.
class StagePreviewScreen extends StatefulWidget {
  const StagePreviewScreen(
      {super.key,
      this.embedded = false,
      this.language = '영어',
      this.nickname = '나',
      this.accountId = 'guest',
      this.recognizer,
      this.away,
      this.followRequests,
      this.onLanguagePicked,
      this.onPracticeCompleted});
  final String nickname;
  final String accountId;
  final bool embedded;
  final String language;
  final Future<void> Function()? onPracticeCompleted;

  /// 값이 바뀌면 따라 말하기 모드를 켠다. 학습하기 화면에서 고르고 돌아온 때다.
  final Listenable? followRequests;

  /// 첫 문장 고르기 창에서 다른 언어를 골라 담았을 때 그 언어를 알린다.
  final ValueChanged<String>? onLanguagePicked;

  /// 따라 말하기 음성 인식. 비우면 기기 음성 인식을 쓴다.
  final PhraseRecognizer? recognizer;

  /// 앱을 내린 뒤의 소리. 테스트에서 바꿔 끼운다.
  final ParrotAway? away;
  @override
  State<StagePreviewScreen> createState() => _StagePreviewScreenState();
}

class _StagePreviewScreenState extends State<StagePreviewScreen>
    with TickerProviderStateMixin, WidgetsBindingObserver {
  late final animation = AnimationController(
      vsync: this,
      duration: const Duration(seconds: 3),
      animationBehavior: AnimationBehavior.preserve)
    ..addStatusListener(onSpeechStatus)
    ..addListener(onBubbleTick);
  late final birdAnimation =
      AnimationController(vsync: this, duration: const Duration(seconds: 12));
  ParrotFrames? nestSprite;
  _SpeakingMode mode = _SpeakingMode.automatic;
  late final memory = StageMemory.of(widget.accountId);
  late bool paused = memory.paused;

  /// 이어서 보여 줄 문장을 찾는 중인지. 그동안 보이는 첫 문장은 '보던 문장'이
  /// 아니므로 적지 않는다. 찾거나, 문장을 다 읽거나, 사람이 넘기면 끝난다.
  bool findingPlace = true;
  String? resumeId;
  void _endFinding() {
    findingPlace = false;
    resumeId = null;
  }

  /// 창(문장 목록·설정·추가)이 떠 있는 동안은 앵무새를 쉬게 한다. 전에는
  /// 목록을 열어 둔 채 문장이 넘어가서, 목록의 '지금 문장' 표시가 실제와
  /// 어긋나고 가린 화면 뒤에서 계속 소리가 났다(5차).
  bool sheetOpen = false;
  bool foreground = true;
  bool visible = true;
  bool reduceMotion = false;
  bool awaitingResponse = false;
  bool completingResponse = false;
  late bool soundOn = memory.soundOn;

  /// '문장 설정' 버튼의 주황 점. 예전엔 늘 켜져 있어 아무 뜻이 없었다(5차).
  /// 아직 한 번도 열지 않았을 때만 보여 새 기능이 있다고 알린다.
  bool phraseSettingsSeen = true;
  static const phraseSettingsSeenKey = 'parrokit.home.phrase_settings_seen.v1';

  /// 하단 "반복 듣기" 아이콘이 켜져 있을 때만 앵무새가 소리 내어 말한다.
  bool listenMode = false;
  final FlutterTts tts = FlutterTts();
  late final PhraseRecognizer recognizer =
      widget.recognizer ?? SpeechToTextRecognizer();
  static const _speechLocales = {'영어': 'en_US', '일본어': 'ja_JP', '중국어': 'zh_CN'};
  bool ttsReady = false;
  bool ttsSpeaking = false;

  /// 지금 읽는 문장의 시작 신호를 받았는지. iOS는 멈춘 뒤에도 옛 문장의
  /// '다 읽었다'를 늦게 보낸다(5차 344). '다음 문장'으로 넘긴 뒤 그 신호가 새
  /// 문장의 끝으로 잡히면, 다 듣지 않은 새 문장의 듣기 횟수가 오르고 말풍선이
  /// 끝날 때 목소리를 끊고 넘어갔다(따라 말하기는 바로 내 차례로 넘겼다,
  /// 안드로이드 점검 161). 옛 문장의 신호는 새 문장의 시작보다 먼저 오므로,
  /// 시작 신호를 본 뒤에 온 끝·취소만 받는다.
  bool ttsStartSeen = false;
  bool pendingAdvance = false;

  /// 앵무새가 문장을 다 말한 뒤 다음 문장으로 넘어가기 전에 쉬는 간격. 설정에서 바꾼다.
  /// 자동 모드에서만 쓰고, 따라 말하기 모드는 [_repeatGap]을 쓴다.
  static const _defaultGapSeconds = 1.5;
  double gapSeconds = _defaultGapSeconds;

  /// 따라 말하기 모드에서 앵무새가 말을 마친 뒤 내 차례(말하기 창)가 뜨기까지의 간격. 설정 없이 고정이다.
  static const _repeatGap = Duration(milliseconds: 800);

  /// 끄면 앵무새 음성을 끝까지 들어도 들은 횟수를 올리지 않는다.
  bool countListen = true;

  /// 켜면 내 차례에 마이크를 누르지 않아도 스스로 듣고, 통과하면 스스로 넘어간다(5차).
  bool autoListen = true;
  Duration get _phraseGap => mode == _SpeakingMode.repeat
      ? _repeatGap
      : Duration(milliseconds: (gapSeconds * 1000).round());
  Timer? gapTimer;
  bool gapWaiting = false;

  /// 읽기를 건 뒤 끝·오류 신호가 끝내 오지 않을 때 무대를 넘기는 시계.
  Timer? ttsWatchdog;

  /// 음성 진행(읽은 위치)에 맞춰 말풍선 글자를 보여주는 상태.
  /// 단어 단위로 오는 진행 값을 짧게 보간해 한 글자씩 나오는 것처럼 보이게 한다.
  bool voiceTyping = false;

  /// 지금 음성으로 읽고 있는 문장 id. 끝까지 들으면 청취 횟수를 올린다.
  String? speakingSentenceId;
  double typedFrom = 0;
  double typedTo = 0;
  late final typing = AnimationController(
      vsync: this, duration: const Duration(milliseconds: 260));
  final _ttsLocaleAvailable = <String, bool>{};

  /// 목소리가 없다고 이미 알린 언어. 자동으로 돌 때마다 되풀이하지 않는다(5차 367).
  /// 소리나 듣기를 손으로 다시 켜면 잊는다 - 전에는 처음 한 번을 놓치면 다시 켜도
  /// 말없이 입만 움직였다(손님 눈 목록 43 '터3', 12-27).
  final _noVoiceTold = <String>{};
  static const _ttsLocales = {'영어': 'en-US', '일본어': 'ja-JP', '중국어': 'zh-CN'};

  /// 앵무새가 천천히 말할지. 말하기 설정에서 바꾼다(손님 눈 목록 46 '두3', 12-27).
  bool slowSpeech = false;

  /// 문장을 읽은 뒤 뜻도 우리말로 읽을지. 말하기 설정에서 바꾼다. 걸으면서 듣는
  /// 사람은 말풍선을 안 봐서 무슨 말이었는지 알 수 없었다(손님 눈 목록 47 '푸3',
  /// 12-27). 따라 말하기는 곧바로 내 차례라 안 읽는다.
  bool readMeaning = false;
  static const _meaningLocale = ParrotAway.meaningLocale;
  static const _meaningPause = ParrotAway.meaningPause;

  /// 화면을 끄거나 앱을 내려도 이어 말할지. 말하기 설정에서 바꾼다. 처음에는
  /// 꺼 둔다 - 폰을 잠가 앵무새를 멈추던 사람이 놀라지 않게.
  bool keepAway = false;
  late final away = widget.away ?? ParrotAway();

  /// 지금 뜻을 읽는 중이거나 곧 읽을 문장 id.
  String? meaningOf;
  Timer? meaningTimer;

  /// 무대가 읽는 빠르기. 읽기 직전마다, 그리고 엔진에 새로 붙을 때 넣는다.
  double get _speechRate => slowSpeech ? slowSpeechRate : normalSpeechRate;
  int phraseIndex = 0;
  _PlayOrder playOrder = _PlayOrder.sequential;
  final math.Random _random = math.Random();

  /// 같은 문장을 다시 보여줄 때도 응답 UI가 새로 시작되도록 문장이 넘어갈 때마다 오른다.
  int phraseRound = 0;

  /// 지나온 문장 번호. 이전 문장 버튼이 랜덤 재생에서도 방금 본 문장으로 돌아가게 한다.
  final List<int> phraseHistory = [];

  /// 재생 방식에 맞는 다음 문장 번호. 랜덤은 방금 문장을 피한다.
  /// [skip]이면 하나 반복에서도 다음 문장으로 넘어간다.
  int nextPhraseIndex({bool skip = false}) {
    phraseRound++;
    phraseHistory.add(phraseIndex);
    if (phraseHistory.length > 100) phraseHistory.removeAt(0);
    return _indexAfter(phraseIndex, phrases.length, skip: skip);
  }

  int _indexAfter(int from, int count, {bool skip = false}) =>
      switch (skip && playOrder == _PlayOrder.repeatOne
          ? _PlayOrder.sequential
          : playOrder) {
        _PlayOrder.sequential => (from + 1) % count,
        _PlayOrder.repeatOne => from % count,
        _PlayOrder.shuffle => count <= 1
            ? 0
            : (from % count + 1 + _random.nextInt(count - 1)) % count,
      };

  int totalXp = 0;
  bool xpReady = false;
  List<String> customPhrases = [];
  Set<String>? enabledRoutineIds;
  List<DefaultConversationSentence> mySentences = [];

  /// 내 문장을 한 번이라도 읽어 왔는지. 읽기 전에는 '문장을 추가해 보세요'라고
  /// 하지 않는다. 문장이 300개인 사람도 앱을 켤 때마다 1초쯤 그 말풍선을 봤다
  /// (손님 눈 목록 3 '더', 12-24).
  bool sentencesLoaded = false;
  // 문장 상세도 같은 자리에 쌓는다(5차).
  String get xpKey => speakingXpKey(widget.accountId);
  String get countListenKey =>
      'parrokit.speaking.count_listen.v1.${widget.accountId}';
  String get gapKey => 'parrokit.speaking.gap_seconds.v1.${widget.accountId}';

  String get slowKey => 'parrokit.speaking.slow.v1.${widget.accountId}';
  String get readMeaningKey =>
      'parrokit.speaking.read_meaning.v1.${widget.accountId}';
  String get keepAwayKey =>
      'parrokit.speaking.keep_away.v1.${widget.accountId}';

  /// 재생 순서(순서대로·하나 반복·랜덤)를 적어 두는 자리.
  ///
  /// 전에는 적어 두지 않아, 랜덤으로 듣는 사람은 앱을 켤 때마다 두 번씩 다시
  /// 눌러야 했다(손님 눈 목록 8 '루', 12-24 에뮬레이터). 간격·자동 듣기처럼
  /// 남긴다. 듣기·따라 말하기 모드는 켜자마자 소리가 나거나 마이크가 켜지므로
  /// 일부러 남기지 않는다.
  String get playOrderKey =>
      'parrokit.speaking.play_order.v1.${widget.accountId}';

  void changePlayOrder() {
    setState(() => playOrder = playOrder.next);
    final chosen = playOrder;
    unawaited(SharedPreferences.getInstance()
        .then((prefs) => prefs.setString(playOrderKey, chosen.name))
        .catchError((_) => false));
  }

  /// 마지막에 보인 문장 id를 적어 두는 자리. 앱을 다시 켜도 거기서 잇는다.
  static String _lastPhraseKey(String accountId, String language) =>
      'parrokit.speaking.last_phrase.v1.$accountId.$language';

  /// 지금 무대의 모습을 들고 있는다. 탭을 다녀오면 여기서 잇는다.
  void _remember() {
    memory
      ..paused = paused
      ..soundOn = soundOn;
    if (findingPlace) return;
    final id = sentenceForPhrase(phrase)?.id;
    if (id != null) memory.sentenceIds[widget.language] = id;
  }

  /// 보던 문장을 기기에 적는다. 문장마다 적으면 5초에 한 번씩 저장소를 통째로
  /// 다시 쓰므로, 홈을 떠나거나 앱이 뒤로 갈 때만 적는다.
  void _savePlace() {
    final accountId = widget.accountId;
    final places = Map.of(memory.sentenceIds);
    if (places.isEmpty) return;
    unawaited(SharedPreferences.getInstance().then((prefs) async {
      for (final MapEntry(key: language, value: id) in places.entries) {
        final key = _lastPhraseKey(accountId, language);
        if (prefs.getString(key) != id) await prefs.setString(key, id);
      }
    }).catchError((_) {/* 못 적으면 다음에 첫 문장부터 한다. */}));
  }

  /// 어느 문장부터 이을지 읽는다.
  Future<void> _loadPlace() async {
    final language = widget.language;
    var id = memory.sentenceIds[language];
    if (id == null) {
      final prefs = await SharedPreferences.getInstance();
      id = prefs.getString(_lastPhraseKey(widget.accountId, language));
    }
    if (mounted && language == widget.language) resumeId = id;
  }

  String get autoListenKey =>
      'parrokit.speaking.auto_listen.v1.${widget.accountId}';
  String get phrasesKey =>
      'parrokit.speaking.phrases.v1.${widget.accountId}.${widget.language}';
  int get level => levelForXp(totalXp);

  /// 다른 화면이 XP를 주면 머리의 막대도 따라 읽는다(5차 566).
  void _onXpChanged() {
    if (mounted) unawaited(loadXp());
  }

  Future<void> loadXp() async {
    try {
      // 새 자리(v2)에서 읽는다. 처음이면 옛 값에서 옮겨 적는다(5차 566).
      final loadedXp = await loadParrotXp(widget.accountId);
      final prefs = await SharedPreferences.getInstance();
      if (!mounted) return;
      setState(() {
        totalXp = loadedXp;
        gapSeconds = (prefs.getDouble(gapKey) ?? _defaultGapSeconds).clamp(
            _SpeakingSettingsDialog.minGap, _SpeakingSettingsDialog.maxGap);
        countListen = prefs.getBool(countListenKey) ?? true;
        autoListen = prefs.getBool(autoListenKey) ?? true;
        slowSpeech = prefs.getBool(slowKey) ?? false;
        readMeaning = prefs.getBool(readMeaningKey) ?? false;
        keepAway = prefs.getBool(keepAwayKey) ?? false;
        playOrder = _PlayOrder.fromName(prefs.getString(playOrderKey));
        phraseSettingsSeen = prefs.getBool(phraseSettingsSeenKey) ?? false;
        // 이 폰에 없고 서버 기록도 아직 못 받았으면 모르는 것이다.
        xpReady = loadedXp > 0 ||
            ProgressCloudSync.instance.waiting.value != widget.accountId;
      });
    } catch (_) {
      if (mounted) setState(() => xpReady = true);
    }
  }

  Future<void> showSpeakingSettings() async {
    final next = await whilePaused(() => showDialog<_SpeakingSettings>(
          context: context,
          builder: (context) => _SpeakingSettingsDialog(
              initialGap: gapSeconds,
              initialSlow: slowSpeech,
              initialReadMeaning: readMeaning,
              initialKeepAway: keepAway,
              initialCountListen: countListen,
              initialAutoListen: autoListen),
        ));
    if (!mounted || next == null) return;
    setState(() {
      gapSeconds = next.gap;
      slowSpeech = next.slow;
      readMeaning = next.readMeaning;
      keepAway = next.keepAway;
      countListen = next.countListen;
      autoListen = next.autoListen;
    });
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setDouble(gapKey, next.gap);
      await prefs.setBool(slowKey, next.slow);
      await prefs.setBool(readMeaningKey, next.readMeaning);
      await prefs.setBool(keepAwayKey, next.keepAway);
      await prefs.setBool(countListenKey, next.countListen);
      await prefs.setBool(autoListenKey, next.autoListen);
    } catch (_) {/* 저장하지 못해도 이번 실행에서는 바뀐 설정을 쓴다. */}
  }

  /// 성취 XP를 준다(5차 566).
  ///
  /// 전에는 따라 말하기 한 번마다 0.1~1 XP를 줬다. 레벨 하나에 100번이
  /// 들어 막대가 움직이지 않았고, 같은 행동이 친밀도·크래커·XP를 한꺼번에
  /// 받아 어느 주머니가 무엇을 세는지 알 수 없었다.
  ///
  /// 이제 XP는 한 번만 생기는 일에만 붙는다 - 하루 첫 연습, 하루 목표
  /// 달성, 문장 단계 상승. 반복은 크래커가 맡는다.
  Future<bool> awardXp(int gain, {String? reason}) async {
    if (gain <= 0) return true;
    final next = await addParrotXp(widget.accountId, gain);
    if (next == null) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('XP를 저장하지 못했어요. 다시 시도해 주세요.')));
      }
      return false;
    }
    if (!mounted) return false;
    setState(() {
      totalXp = next;
      xpReady = true;
    });
    final level = levelReached(total: next, gain: gain);
    final messenger = ScaffoldMessenger.of(context);
    // 곧이어 오는 크래커 알림이 이 말을 덮지 않게 잡아 둔다. XP는 하루에 몇 번만
    // 생기므로 알림이 밀려 쌓이지 않는다.
    holdToast(
        messenger,
        messenger.showSnackBar(SnackBar(
          content: Text([
            if (reason != null) reason,
            '+$gain XP',
            if (level != null) parrotLevelUpText(level),
          ].join(' · ')),
          duration: const Duration(seconds: 2),
        )));
    return true;
  }

  /// 앵무새가 말할 수 있는 문장: 내가 저장·추가한 문장만(5차, 기본 문장 없앰).
  List<DefaultConversationSentence> get allSentences =>
      mySentences.where((s) => s.language == widget.language).toList();

  DefaultConversationSentence? sentenceForPhrase(String text) {
    for (final sentence in allSentences) {
      if (sentence.text == text) return sentence;
    }
    return null;
  }

  List<DefaultConversationSentence> get routineDefaults {
    final defaults = allSentences;
    final enabled = enabledRoutineIds;
    return enabled == null
        ? defaults
        : defaults
            .where((sentence) => enabled.contains(sentence.id))
            .toList(growable: false);
  }

  List<String> get phrases => [
        ...routineDefaults.map((sentence) => sentence.text),
        ...customPhrases,
        // 기본으로 주던 예시 문장을 없앤 뒤로는(5차) 처음 켠 사람이 바로 이
        // 상태를 본다. 무엇을 해야 하는지와 누르면 된다는 것을 함께 말한다.
        // 문장은 있는데 다 꺼 둔 것이면 추가가 아니라 켜라고 한다. 전에는
        // 같은 '추가해 보세요'라서 누르면 있는 문장을 또 넣게 됐다(안드로이드
        // 점검 155).
        if (routineDefaults.isEmpty && customPhrases.isEmpty)
          !sentencesLoaded
              ? ''
              : allSentences.isEmpty
                  ? '여기를 눌러 따라 말할 문장을 골라 보세요.'
                  : '여기를 눌러 앵무새가 말할 문장을 켜 보세요.',
      ];
  String get phrase => phrases[phraseIndex % phrases.length];

  Future<void> loadRoutineSettings() async {
    try {
      if (!sentencesLoaded) await _loadPlace();
      final activities = await SentenceActivityStore.loadAll(widget.accountId);
      // 처음에는 이 기기에 받아 둔 문장으로 먼저 채운다. 서버 답을 기다리면
      // 인터넷이 느릴 때 앱을 켜고 12초쯤 앵무새가 아무 말도 못 했다(손님 눈
      // 목록 4 '버'). 받아 둔 것이 없으면 건너뛴다.
      if (!sentencesLoaded) {
        final cached = await MySentenceStore.loadCached(widget.accountId);
        if (!mounted) return;
        if (cached.isNotEmpty) _showSentences(cached, activities);
      }
      await for (final mine in MySentenceStore.loadInSteps(widget.accountId)) {
        if (!mounted) return;
        _showSentences(mine, activities);
      }
    } catch (_) {
      // 설정을 불러오지 못하면 기본 문장 전체를 사용한다.
      if (mounted && !sentencesLoaded) setState(() => sentencesLoaded = true);
    }
    if (!mounted) return;
    _endFinding();
    _remember();
  }

  /// 읽어 온 문장을 무대에 올린다. 보이던 것과 같으면 다시 그리지 않는다.
  void _showSentences(
    List<DefaultConversationSentence> mine,
    Map<String, SentenceActivity> activities,
  ) {
    final enabled = mine
        .where((sentence) => activities[sentence.id]?.routineEnabled ?? true)
        .map((sentence) => sentence.id)
        .toSet();
    final first = !sentencesLoaded;
    final showing = resumeId ?? sentenceForPhrase(phrase)?.id;
    sentencesLoaded = true;
    // 고친 문장은 id가 그대로다. 글도 본다.
    List<String> shown(List<DefaultConversationSentence> all) => [
          for (final s in all) ...[
            s.id,
            s.language,
            s.text,
            s.translation,
            s.pronunciation,
          ]
        ];
    final sameMine = listEquals(shown(mine), shown(mySentences));
    if (sameMine && setEquals(enabledRoutineIds, enabled)) {
      if (first) setState(() {});
      return;
    }
    setState(() {
      mySentences = mine;
      enabledRoutineIds = enabled;
      // 앞의 문장이 늘거나 줄어도 보던 문장을 그대로 둔다.
      final place = routineDefaults.indexWhere((s) => s.id == showing);
      phraseIndex = place >= 0 ? place : phraseIndex % phrases.length;
      if (place >= 0) _endFinding();
    });
    _remember();
  }

  void handleRoutineChanged() => unawaited(loadRoutineSettings());

  /// 문장별 활동 기록. 따라 말하는 문장의 친밀도 게이지에 쓴다.
  Map<String, SentenceActivity> activities = {};

  Future<void> loadActivities() async {
    try {
      final loaded = await SentenceActivityStore.loadAll(widget.accountId);
      if (mounted) setState(() => activities = loaded);
    } catch (_) {/* 게이지만 비어 보이고 연습은 그대로 된다. */}
  }

  Future<void> loadCustomPhrases() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final saved = prefs.getStringList(phrasesKey) ?? const <String>[];
      if (!mounted) return;
      setState(() => customPhrases = saved);
    } catch (_) {/* 기본 문장만 사용한다. */}
  }

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    SentenceActivityStore.revision.addListener(handleRoutineChanged);
    SentenceActivityStore.activityRevision.addListener(loadActivities);
    widget.followRequests?.addListener(_startFollowing);
    parrotXpRevision.addListener(_onXpChanged);
    ProgressCloudSync.instance.waiting.addListener(_onXpChanged);
    CallState.start();
    CallState.busy.addListener(_onCall);
    EarphoneButtons.start();
    EarphoneButtons.unplugged.addListener(_onUnplugged);
    unawaited(loadActivities());
    unawaited(loadSprite());
    unawaited(loadXp());
    unawaited(loadCustomPhrases());
    unawaited(loadRoutineSettings());
    unawaited(setupTts());
  }

  Future<void> setupTts() async {
    try {
      tts.setStartHandler(() => ttsStartSeen = true);
      tts.setContinueHandler(() => ttsStartSeen = true);
      tts.setCompletionHandler(() {
        if (ttsStartSeen) handleTtsDone();
      });
      tts.setCancelHandler(() {
        if (!ttsStartSeen) return;
        ttsStartSeen = false;
        ttsSpeaking = false;
      });
      tts.setProgressHandler(handleTtsProgress);
      tts.setErrorHandler((_) {
        if (ttsSpeaking) unawaited(tellVoiceNotDownloaded());
        speakingSentenceId = null;
        handleTtsDone();
      });
      if (!kIsWeb && defaultTargetPlatform == TargetPlatform.iOS) {
        // 음성 인식이 마이크를 쓸 수 있도록 TTS 오디오 세션이 녹음을 막지 않게 한다.
        // 설정은 앱이 내는 다른 소리와 같은 것을 쓴다(블루투스 통화용 길 없음).
        await tts.setIosAudioCategory(
            AppAudioSession.ttsCategory, AppAudioSession.ttsOptions);
      }
      await tts.setSpeechRate(_speechRate);
      ttsReady = true;
      if (mounted) syncPlayback();
    } catch (_) {/* 음성을 쓸 수 없으면 말풍선만 표시한다. */}
  }

  double get typedFraction =>
      typedFrom +
      (typedTo - typedFrom) * Curves.easeOut.transform(typing.value);

  void handleTtsProgress(String text, int start, int end, String word) {
    if (!mounted || !voiceTyping || text.isEmpty || meaningOf != null) return;
    typedFrom = typedFraction;
    typedTo = (end / text.length).clamp(0.0, 1.0);
    typing.forward(from: 0);
  }

  /// 음성이 끝나면, 말풍선 시간이 이미 지나 대기 중이던 다음 문장으로 넘긴다.
  /// 음성을 아직 못 받은 언어를 인터넷 없이 읽히면 실패만 온다. 전에는 듣기를
  /// 켜도 앵무새가 입만 움직이고 까닭을 말하지 않았다(손님 눈 목록 26 '노2').
  Future<void> tellVoiceNotDownloaded() async {
    final locale =
        meaningOf != null ? _meaningLocale : _ttsLocales[widget.language];
    if (locale == null || _noVoiceTold.contains(locale)) return;
    if (!await ttsVoiceNotDownloaded(tts, locale)) return;
    if (!mounted || !listenMode || !soundOn) return;
    if (_noVoiceTold.add(locale)) showToast(ttsVoiceNotDownloadedHint);
  }

  void _countHeard(String? id) {
    if (id == null || !countListen) return;
    unawaited(SentenceActivityStore.incrementListen(widget.accountId, id)
        .catchError((Object _) {/* 기록 실패는 재생 흐름에 영향 주지 않는다. */}));
  }

  void handleTtsDone() {
    ttsWatchdog?.cancel();
    ttsStartSeen = false;
    ttsSpeaking = false;
    meaningOf = null;
    final listened = speakingSentenceId;
    speakingSentenceId = null;
    _countHeard(listened);
    if (voiceTyping) {
      typedFrom = typedTo = 1;
      typing.value = 1;
    }
    if (!mounted) return;
    if (listened != null && startMeaning(listened)) return;
    // 따라 말하기 모드는 앵무새 음성이 끝나면 말풍선 시간(3초)이 남아 있어도 바로 내 차례로 넘긴다.
    if (mode == _SpeakingMode.repeat && !pendingAdvance && !gapWaiting) {
      if (!animation.isAnimating || awaitingResponse || paused) return;
      animation.stop();
      advanceAfterGap();
      return;
    }
    if (!pendingAdvance) return;
    pendingAdvance = false;
    advanceAfterGap();
  }

  /// 방금 읽은 문장의 뜻을 이어 읽는다. 읽을 것이 없으면 false.
  bool startMeaning(String id) {
    if (!readMeaning || mode != _SpeakingMode.automatic) return false;
    final meaning = [
      for (final s in allSentences)
        if (s.id == id) s.translation.trim(),
    ].firstOrNull;
    if (meaning == null || meaning.isEmpty) return false;
    // 말풍선과 다음 문장이 뜻까지 기다리게 아직 읽는 중으로 둔다.
    ttsSpeaking = true;
    meaningOf = id;
    meaningTimer?.cancel();
    meaningTimer = Timer(_meaningPause, () => unawaited(speakMeaning(meaning)));
    return true;
  }

  Future<void> speakMeaning(String meaning) async {
    final id = meaningOf;
    // 기다리는 사이 멈췄거나 다른 문장으로 넘어갔는지.
    bool gone() => !mounted || id == null || meaningOf != id;
    if (gone()) return;
    try {
      final available = _ttsLocaleAvailable[_meaningLocale] ??=
          await ttsVoiceAvailable(() => tts.isLanguageAvailable(_meaningLocale),
              rebind: () => ttsRebindEngine(tts, speechRate: _speechRate));
      if (gone()) return;
      if (!available) {
        if (_noVoiceTold.add(_meaningLocale)) showNoVoiceToast();
        return handleTtsDone();
      }
      await tts.setLanguage(_meaningLocale);
      if (gone()) return;
      await tts.setSpeechRate(normalSpeechRate);
      if (gone()) return;
      ttsTakeCallbacks(tts);
      startTtsWatchdog(meaning);
      await tts.speak(ttsSpokenText(meaning));
    } catch (_) {
      if (!gone()) handleTtsDone();
    }
  }

  /// 문장이 끝나면 잠깐 쉬고 넘어간다. 자동 모드는 설정한 간격, 따라 말하기 모드는 고정 간격이다.
  void advanceAfterGap() {
    gapTimer?.cancel();
    gapWaiting = true;
    if (mounted) setState(() {});
    gapTimer = Timer(_phraseGap, () {
      gapWaiting = false;
      finishPhrase();
    });
  }

  bool get hasSpeakablePhrase =>
      routineDefaults.isNotEmpty || customPhrases.isNotEmpty;

  /// 읽는 중에 TTS 엔진이 죽으면(안드로이드 엔진 업데이트·메모리 부족·충돌)
  /// 시작·진행·끝·오류 어느 신호도 오지 않는다. 그러면 말풍선 시간이 끝나도
  /// 끝 신호를 기다리며 빈 말풍선으로 멈춰 있었다(안드로이드 점검 126·128).
  /// 글 길이에 넉넉히 맞춘 시간이 지나도 안 끝나면 읽기를 접고 넘긴다. 다 읽기
  /// 전에 자르지 않게 보통 읽는 시간(한 글자 0.1초 안팎)의 두세 배를 준다.
  void startTtsWatchdog(String text) {
    ttsWatchdog?.cancel();
    final perLetter = slowSpeech ? 420 : 250;
    ttsWatchdog =
        Timer(Duration(milliseconds: 4000 + text.length * perLetter), () {
      if (!mounted || !ttsSpeaking) return;
      // 끝까지 들은 것이 아니니 들은 횟수는 올리지 않는다.
      speakingSentenceId = null;
      unawaited(tts.stop());
      handleTtsDone();
      // 엔진 연결이 '없음'으로 정리됐으면 기다려도 다시 붙지 않는다. 다음
      // 문장을 읽기 전에 새로 붙여 둔다(안드로이드 점검 131, 아이폰은 그냥 돌아온다).
      unawaited(ttsRebindEngine(tts, speechRate: _speechRate));
    });
  }

  Future<void> speakPhrase() async {
    if (!ttsReady || !soundOn || !listenMode || !hasSpeakablePhrase) return;
    unawaited(CallState.refresh());
    if (heldByCall) return;
    final locale = _ttsLocales[widget.language];
    if (locale == null) return;
    final text = phrase;
    try {
      final available = _ttsLocaleAvailable[locale] ??= await ttsVoiceAvailable(
          () => tts.isLanguageAvailable(locale),
          rebind: () => ttsRebindEngine(tts, speechRate: _speechRate));
      if (!available) {
        // 전에는 아무 말 없이 돌아와서, 앵무새가 입만 벙긋하고 소리가 안 나는
        // 것처럼 보였다(5차 367). 문장 상세의 읽어 주기와 같은 말로 알린다.
        if (mounted && _noVoiceTold.add(locale)) showNoVoiceToast();
        return;
      }
      if (!mounted) return;
      await tts.stop();
      ttsStartSeen = false;
      await tts.setLanguage(locale);
      // 상세 창에서 '천천히'로 듣고 왔으면 엔진에 그 빠르기가 남아 있다.
      await tts.setSpeechRate(_speechRate);
      ttsSpeaking = true;
      speakingSentenceId = sentenceForPhrase(text)?.id;
      typedFrom = typedTo = 0;
      typing.value = 0;
      voiceTyping = true;
      if (mounted) setState(() {});
      // 이어 듣던 클립이 있으면 멈춘다. 둘이 겹쳐 울리지 않게(5차, 사용자 요청).
      await AudioFocus.instance.claim();
      // 상세 화면의 듣기 단추가 나중에 만들어져 신호를 가져갔을 수 있다.
      ttsTakeCallbacks(tts);
      startTtsWatchdog(text);
      await tts.speak(ttsSpokenText(text));
    } catch (_) {
      ttsSpeaking = false;
      voiceTyping = false;
    }
  }

  void stopTts() {
    speakingSentenceId = null;
    meaningOf = null;
    meaningTimer?.cancel();
    ttsStartSeen = false;
    ttsWatchdog?.cancel();
    gapTimer?.cancel();
    gapWaiting = false;
    ttsSpeaking = false;
    voiceTyping = false;
    // 앱을 내린 동안은 음성 엔진이 다음 문장을 만들고 있다. 끊지 않는다.
    if (ttsReady && !away.active) unawaited(tts.stop());
  }

  void setSound(bool on) {
    setState(() => soundOn = on);
    if (on) _noVoiceTold.clear();
    applyVoiceSetting();
  }

  void setListenMode(bool on) {
    setState(() => listenMode = on);
    if (on) _noVoiceTold.clear();
    applyVoiceSetting();
  }

  /// 소리/듣기 모드가 바뀌면 지금 말풍선에 맞춰 음성을 켜거나 끈다.
  void applyVoiceSetting() {
    _remember();
    _holdScreen();
    if (soundOn && listenMode) {
      if (animation.isAnimating && !awaitingResponse) unawaited(speakPhrase());
      return;
    }
    final waiting = pendingAdvance || gapWaiting;
    stopTts();
    pendingAdvance = false;
    if (waiting) finishPhrase();
  }

  Future<void> loadSprite() async {
    final loaded = await ParrotFrames.load();
    if (loaded == null) return; // 파일이 없으면 앵무새 없이 배경만 그린다.
    if (!mounted) {
      loaded.dispose();
      return;
    }
    setState(() => nestSprite = loaded);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    // 홈 카드의 복습 창처럼 무대 밖에서 연 창도 무대를 가린다(ShellCover).
    visible = TickerMode.of(context) &&
        (ModalRoute.of(context)?.isCurrent ?? true) &&
        !ShellCover.of(context);
    reduceMotion = MediaQuery.disableAnimationsOf(context);
    // 따라 말하는 도중 폰을 눕히거나 세워도 연습 칸이 보이게 한다.
    final turn = MediaQuery.orientationOf(context);
    if (_turn != null && _turn != turn && mode == _SpeakingMode.repeat) {
      _showPractice(settle: true);
    }
    _turn = turn;
    syncPlayback();
  }

  @override
  void didUpdateWidget(covariant StagePreviewScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.language != widget.language) {
      phraseIndex = 0;
      phraseHistory.clear();
      findingPlace = true;
      resumeId = null;
      awaitingResponse = false;
      customPhrases = [];
      pendingAdvance = false;
      stopTts();
      animation.reset();
      unawaited(loadCustomPhrases());
      unawaited(_resumeLanguage());
      syncPlayback();
    }
  }

  /// 언어를 바꿨다. 문장은 이미 다 들고 있으니 그 언어에서 보던 문장으로 간다.
  Future<void> _resumeLanguage() async {
    try {
      await _loadPlace();
    } catch (_) {/* 못 읽으면 첫 문장부터 한다. */}
    if (!mounted) return;
    if (sentencesLoaded && findingPlace) {
      final place = routineDefaults.indexWhere((s) => s.id == resumeId);
      _endFinding();
      if (place > 0) {
        setState(() => phraseIndex = place);
        stopTts();
        pendingAdvance = false;
        animation.reset();
      }
      syncPlayback();
    }
    await loadRoutineSettings();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    foreground = state == AppLifecycleState.resumed;
    if (state == AppLifecycleState.paused) _savePlace();
    // 설정에 가서 음성을 받아 왔을 수 있다. '없음'이라는 답은 잊고 다시 묻는다.
    if (foreground) _ttsLocaleAvailable.removeWhere((_, has) => !has);
    if (foreground) unawaited(CallState.refresh());
    if (foreground) _comeBack();
    syncPlayback();
    if (state == AppLifecycleState.paused) _goAway();
  }

  /// 화면이 꺼졌거나 앱을 내렸다. 듣고 있었으면 소리로 이어 간다.
  void _goAway() {
    if (!keepAway || !ParrotAway.supported || away.active) return;
    if (!ttsReady || !soundOn || !listenMode || !visible) return;
    if (paused || sheetOpen || heldByCall || !hasSpeakablePhrase) return;
    if (mode != _SpeakingMode.automatic) return;
    final locale = _ttsLocales[widget.language];
    if (locale == null) return;
    // 차례와 수가 [phrases]와 같다.
    final lines = <AwayLine>[
      for (final s in routineDefaults)
        (id: s.id, text: s.text, meaning: s.translation.trim()),
      for (final text in customPhrases) (id: null, text: text, meaning: ''),
    ];
    unawaited(away.start(AwayPlan(
      lines: lines,
      index: phraseIndex % lines.length,
      history: phraseHistory,
      next: (from, {skip = false}) =>
          _indexAfter(from, lines.length, skip: skip),
      locale: locale,
      rate: _speechRate,
      readMeaning: readMeaning,
      gap: _phraseGap,
      onLine: (index) {
        // 그 사이 문장이 늘거나 줄었을 수 있어 글로 다시 찾는다.
        final text = lines[index].text;
        final now = phrases;
        final at = index < now.length && now[index] == text
            ? index
            : now.indexOf(text);
        if (at < 0) return;
        phraseIndex = at;
        phraseRound++;
        _remember();
      },
      onHeard: (line) => _countHeard(line.id),
      onRest: _savePlace,
    )));
  }

  /// 돌아왔다. 듣던 문장부터 앵무새가 잇는다. 재생 카드나 이어폰으로 멈췄으면
  /// 멈춘 채로 둔다.
  void _comeBack() {
    final wasAway = away.active;
    final rested = away.comeBack();
    if (!wasAway && !rested) return;
    animation.reset();
    setState(() => paused = paused || (rested && !heldByCall));
  }

  void _onCall() {
    if (!mounted) return;
    setState(() {});
    syncPlayback();
  }

  /// 이어폰이 빠지면 앵무새도 멈춘다. 스피커로 그대로 말하면 옆 사람이 다 듣는다.
  /// 다시 들으려면 재생을 누른다.
  void _onUnplugged() {
    if (!mounted || paused || !soundOn || !listenMode) return;
    if (away.active) return; // 재생 카드의 소리가 스스로 멈춘다.
    setState(() => paused = true);
    syncPlayback();
  }

  /// 전화가 울리거나 통화하는 중이라 소리도 마이크도 쓰지 않고 기다린다.
  /// 말풍선만 나오는 동안은 방해하는 것이 없어 그대로 둔다.
  bool get heldByCall =>
      CallState.busy.value &&
      ((soundOn && listenMode) || mode == _SpeakingMode.repeat);

  /// '듣기'와 '따라 말하기'는 켜 두고 손을 안 댄다. 말풍선만 도는 처음 상태는
  /// 사람이 고른 것이 아니라 켜 두지 않는다.
  void _holdScreen() => KeepScreenOn.set(
      this,
      foreground &&
          visible &&
          !paused &&
          !sheetOpen &&
          !heldByCall &&
          hasSpeakablePhrase &&
          ((soundOn && listenMode) || mode == _SpeakingMode.repeat));

  void syncPlayback() {
    _remember();
    _holdScreen();
    if (!foreground || !visible || paused || sheetOpen || heldByCall) {
      animation.stop();
      birdAnimation.stop();
      // 멈춘 동안은 음성도 끊고, 재개하면 같은 문장을 처음부터 다시 말한다.
      pendingAdvance = false;
      stopTts();
      return;
    }
    if (reduceMotion) {
      birdAnimation.stop();
    } else if (!birdAnimation.isAnimating) {
      birdAnimation.repeat();
    }
    if (awaitingResponse || pendingAdvance || gapWaiting) {
      animation.stop();
    } else if (!animation.isAnimating) {
      animation.forward(from: animation.isCompleted ? 0 : animation.value);
      unawaited(speakPhrase());
    }
  }

  /// 말풍선 글자가 다 나오는 지점(전체의 약 51%). 이후는 문장이 머무르다 사라지는 구간이다.
  static const _bubbleTypedAt = 0.52;

  /// 소리 없이 글자만 보여주는 따라 말하기 모드는 글자가 다 나오면 말풍선이 사라지길
  /// 기다리지 않고 바로 내 차례로 넘긴다.
  void onBubbleTick() {
    if (mode != _SpeakingMode.repeat ||
        (soundOn && listenMode) ||
        awaitingResponse ||
        gapWaiting ||
        pendingAdvance ||
        !animation.isAnimating ||
        animation.value < _bubbleTypedAt) {
      return;
    }
    animation.stop();
    advanceAfterGap();
  }

  void onSpeechStatus(AnimationStatus status) {
    if (status != AnimationStatus.completed || !mounted) return;
    // 말풍선 시간이 끝났어도 음성이 아직 나오고 있으면 끝날 때까지 기다린다.
    if (ttsSpeaking) {
      pendingAdvance = true;
      return;
    }
    advanceAfterGap();
  }

  void finishPhrase() {
    if (!mounted) return;
    gapWaiting = false;
    voiceTyping = false;
    // parrotSpeakCount는 읽는 곳이 없어 적기를 멈춘다(5차 566).
    setState(() {
      if (mode == _SpeakingMode.repeat) {
        awaitingResponse = true;
      } else {
        phraseIndex = nextPhraseIndex();
      }
    });
    syncPlayback();
  }

  /// 앵무새가 아직 말하는 중에 내가 마이크나 체크를 누르면 앵무새를 멈추고 내 차례로 넘긴다.
  void interruptParrot() {
    if (!mounted || awaitingResponse || mode != _SpeakingMode.repeat) return;
    stopTts();
    pendingAdvance = false;
    finishPhrase();
  }

  /// 음악 플레이어처럼 다음/이전 문장으로 바로 넘어간다.
  void skipPhrase({required bool forward}) {
    if (completingResponse || !mounted) return;
    _endFinding();
    final count = phrases.length;
    stopTts();
    pendingAdvance = false;
    setState(() {
      awaitingResponse = false;
      if (forward) {
        phraseIndex = nextPhraseIndex(skip: true);
      } else {
        phraseRound++;
        phraseIndex = phraseHistory.isNotEmpty
            ? phraseHistory.removeLast() % count
            : (phraseIndex % count - 1 + count) % count;
      }
    });
    animation.reset();
    syncPlayback();
  }

  /// 목록에서 고른 문장으로 바로 이동한다.
  /// 창이 떠 있는 동안 앵무새를 멈췄다가, 닫히면 원래대로 돌린다.
  Future<T?> whilePaused<T>(Future<T?> Function() open) async {
    if (mounted) setState(() => sheetOpen = true);
    syncPlayback();
    try {
      return await open();
    } finally {
      if (mounted) {
        setState(() => sheetOpen = false);
        syncPlayback();
      }
    }
  }

  void jumpToPhrase(int index) {
    if (completingResponse || !mounted) return;
    _endFinding();
    stopTts();
    pendingAdvance = false;
    phraseHistory.add(phraseIndex);
    if (phraseHistory.length > 100) phraseHistory.removeAt(0);
    setState(() {
      awaitingResponse = false;
      phraseRound++;
      phraseIndex = index;
    });
    animation.reset();
    syncPlayback();
  }

  /// 지금 나오는 문장들을 목록으로 열고, 고른 문장을 바로 듣거나 따라 말한다.
  Future<void> pickPhrase() async {
    if (!hasSpeakablePhrase) return;
    final list = phrases;
    final current = phraseIndex % list.length;
    final picked = await whilePaused(() => showAppSheet<int>(
          context: context,
          builder: (context) => DraggableScrollableSheet(
            expand: false,
            initialChildSize: 0.6,
            minChildSize: 0.35,
            maxChildSize: 0.9,
            builder: (context, controller) => Column(children: [
              Padding(
                  padding: EdgeInsets.fromLTRB(20, 0, 20, 8),
                  child: Align(
                      alignment: Alignment.centerLeft,
                      child: Text('문장 목록', style: context.texts.titleMedium))),
              Expanded(
                  child: ListView.builder(
                      key: const ValueKey('phrase-list'),
                      controller: controller,
                      itemCount: list.length,
                      itemBuilder: (context, i) {
                        final sentence = sentenceForPhrase(list[i]);
                        // 문장 친밀도. 예전엔 'Lv.2'만 있어 바로 위 내 레벨(Lv.1)과
                        // 헷갈렸다. 문장 탭과 같이 단계 이름을 붙인다(5차).
                        final affinity = sentence == null
                            ? null
                            : affinityOf(activities[sentence.id] ??
                                const SentenceActivity());
                        return ListTile(
                          selected: i == current,
                          leading: i == current
                              ? const Icon(Icons.volume_up_rounded)
                              : Text('${i + 1}'),
                          title: Text(list[i]),
                          subtitle:
                              sentence == null || sentence.translation.isEmpty
                                  ? null
                                  : Text(sentence.translation,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis),
                          trailing: affinity == null
                              ? null
                              : Text('Lv.${affinity.level} ${affinity.name}',
                                  style: context.texts.labelMedium),
                          onTap: () => Navigator.pop(context, i),
                        );
                      })),
            ]),
          ),
        ));
    if (picked != null) jumpToPhrase(picked);
  }

  void _startFollowing() => unawaited(
      withPhrases(() => changeMode(_SpeakingMode.repeat, settle: true)));

  /// 연습 칸(문장·마이크·완료).
  final _practiceArea = GlobalKey();
  Orientation? _turn;

  /// 연습 칸이 아래 탭 줄에 가리지 않게 민다. 눕힌 폰이나 작은 폰은 앵무새만으로
  /// 화면이 차서, 따라 말하기를 켜도 마이크와 완료가 안 보였다(손님 눈 목록 49
  /// '스3', 12-27). 이미 다 보이면 그대로 두고, [settle]이면 앵무새도 보이게 맨
  /// 위까지 되돌린다.
  void _showPractice({required bool settle}) {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final area = _practiceArea.currentContext;
      final box = area?.findRenderObject();
      if (!mounted || area == null || box == null) return;
      final scroll = Scrollable.maybeOf(area)?.position;
      final viewport = RenderAbstractViewport.maybeOf(box);
      if (scroll == null || viewport == null) return;
      final insets = MediaQuery.paddingOf(context);
      // 아래 여백에는 탭 줄 높이가 이미 들어 있다(AppShell의 extendBody).
      // 칸이 화면보다 크면 아래보다 위(문장)를 먼저 보인다.
      final need = math
          .min(
            viewport.getOffsetToReveal(box, 1).offset + insets.bottom + 8,
            viewport.getOffsetToReveal(box, 0).offset - insets.top,
          )
          .clamp(scroll.minScrollExtent, scroll.maxScrollExtent);
      if (!settle && scroll.pixels >= need) return;
      if (reduceMotion) return scroll.jumpTo(need);
      unawaited(scroll.animateTo(need,
          duration: const Duration(milliseconds: 350),
          curve: Curves.easeOutCubic));
    });
  }

  void changeMode(_SpeakingMode next, {bool settle = false}) {
    if (completingResponse) return;
    if (next == _SpeakingMode.repeat) _showPractice(settle: settle);
    setState(() {
      mode = next;
      paused = false;
      awaitingResponse = false;
    });
    pendingAdvance = false;
    stopTts();
    animation.reset();
    syncPlayback();
  }

  /// 가장 최근 시도의 100점 만점 점수. 체크로 직접 완료했으면 null.
  int? lastScore;

  /// 따라 말하기 시도 하나를 학습 기록에 남긴다.
  void recordAttempt(PracticeAttemptResult result) {
    if (result.heard.isNotEmpty) KeepScreenOn.someoneIsHere();
    lastScore = result.score == null ? null : (result.score! * 100).round();
    final sentence = sentenceForPhrase(phrase);
    if (sentence == null) return;
    unawaited(PracticeLogStore.add(
      widget.accountId,
      PracticeAttempt(
        at: DateTime.now(),
        sentenceId: sentence.id,
        score: result.score,
        heard: result.heard,
        success: result.success,
        manual: result.manual,
        durationMs: result.duration.inMilliseconds,
      ),
    ).catchError((Object _) {/* 기록 실패는 연습 흐름에 영향 주지 않는다. */}));
  }

  Future<void> completeRepeat(double? score) async {
    if (!awaitingResponse || completingResponse) return;
    // 말할 문장이 없어 말풍선이 안내 글일 때는 연습이 아니다. 전에는 안내 글을
    // 따라 말하고 '완료'하면 오늘 첫 연습 경험치와 오늘 목표가 올랐다(안드로이드
    // 점검 162).
    if (!hasSpeakablePhrase) return;
    setState(() => completingResponse = true);
    try {
      final practicedSentence = sentenceForPhrase(phrase);
      var gain = 0;
      final notes = <String>[];
      if (practicedSentence != null) {
        final result = await SentenceActivityStore.incrementPractice(
          widget.accountId,
          practicedSentence.id,
          score: score,
        );
        gain += result.xp;
        if (result.leveledTo != null) notes.add('문장 단계가 올랐어요');
        if (result.dayFull) notes.add(sentenceDayFullMessage);
      }
      // 하루 첫 연습에 한 번만 준다.
      if (await markFirstPracticeToday(widget.accountId)) {
        gain += firstPracticeXp;
        notes.add('오늘 첫 연습');
      }
      await awardXp(gain, reason: notes.isEmpty ? null : notes.first);
      await widget.onPracticeCompleted?.call();
      if (!mounted) return;
      setState(() {
        awaitingResponse = false;
        phraseIndex = nextPhraseIndex();
      });
      animation.reset();
    } finally {
      if (mounted) {
        setState(() => completingResponse = false);
        syncPlayback();
      }
    }
  }

  /// 말풍선을 누르면 보관함과 같은 문장 정보 시트를 연다.
  /// 말할 문장이 없으면 안내를 누른 것이므로 채우는 곳을 연다(5차).
  Future<void> openPhraseDetails() async {
    if (!hasSpeakablePhrase) {
      await fillPhrases();
      return;
    }
    final sentence = sentenceForPhrase(phrase);
    if (sentence == null) return;
    // 다른 창처럼 여는 동안 무대를 멈춘다. 전에는 상세 아래에서 앵무새가 계속
    // 말했고, 무대 읽기 시계(128번)가 차면 상세에서 듣던 소리까지 끊었다(같은
    // TTS 하나를 쓴다, 안드로이드 점검 검토).
    await whilePaused(() => showSentenceDetails(
          context,
          sentence: sentence,
          accountId: widget.accountId,
        ));
  }

  /// 앵무새가 말할 것이 없을 때 채우는 곳을 연다. 채웠으면 true.
  ///
  /// 문장은 있는데 다 꺼 둔 것이면 켜는 곳(문장 설정)을 연다(점검 155). 이 언어에
  /// 하나도 없으면 첫 문장을 고르게 한다. 전에는 빈 적기 화면이 열려서, 이제 막
  /// 일본어로 바꾼 사람이 일본어 문장을 스스로 써야 했다(손님 눈 목록 49 '츠3',
  /// 12-27). 직접 적기는 왼쪽 '문장 추가'에 그대로 있다.
  Future<bool> fillPhrases() async {
    if (!sentencesLoaded) return false;
    if (allSentences.isNotEmpty) {
      await showPhraseSettings();
      return mounted && hasSpeakablePhrase;
    }
    final picked = await whilePaused(() => openStarterSentences(context,
        accountId: widget.accountId, language: widget.language));
    if (picked == null || !mounted) return false;
    if (picked != widget.language) widget.onLanguagePicked?.call(picked);
    await loadRoutineSettings();
    return mounted;
  }

  /// 말할 것이 없으면 먼저 채우게 하고 [then]을 한다. 전에는 빈 언어에서 '따라
  /// 말하기'·'듣기'·'목록'을 눌러도 아무 일이 없었다('츠3').
  Future<void> withPhrases(VoidCallback then) async {
    // 아직 읽는 중이면 없는지 모른다. 전처럼 켜 두면 읽힌 뒤에 이어진다.
    if (!sentencesLoaded || hasSpeakablePhrase || await fillPhrases()) then();
  }

  Future<void> addPhrase() async {
    ({AddedSentence sentence, bool added, bool updated})? result;
    try {
      result = await whilePaused(() => addSentenceFlow(
            context,
            accountId: widget.accountId,
            language: widget.language,
          ));
      if (result != null) await loadRoutineSettings();
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text(sentenceSaveFailedMessage)));
      }
      return;
    }
    if (!mounted || result == null) return;
    final elsewhere = result.sentence.language != widget.language;
    // 새로 담은 것이 아니면(저장해 둔 문장을 고쳤으면) 그렇다고 말한다. 앵무새가
    // 그 문장을 말하는 것만으로는 새로 담긴 줄 안다.
    if (elsewhere || !result.added) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
          content: Text(sentenceAddedMessage(
              added: result.added,
              updated: result.updated,
              language: result.sentence.language,
              current: widget.language))));
    }
    // 다른 언어로 추가했으면 지금 보는 문장은 그대로 둔다.
    if (elsewhere) return;
    final index = phrases.indexOf(result.sentence.text);
    _endFinding();
    setState(() {
      if (index >= 0) phraseIndex = index;
      awaitingResponse = false;
    });
    pendingAdvance = false;
    stopTts();
    animation.reset();
    syncPlayback();
  }

  Future<void> showPhraseSettings() async {
    if (!phraseSettingsSeen) {
      setState(() => phraseSettingsSeen = true);
      unawaited(SharedPreferences.getInstance()
          .then((prefs) => prefs.setBool(phraseSettingsSeenKey, true))
          .catchError((_) => false));
    }
    final action = await whilePaused(() => showDialog<String>(
          context: context,
          builder: (context) => PhraseSettingsDialog(
            accountId: widget.accountId,
            initialLanguage: widget.language,
            mySentences: mySentences,
            liked: {
              for (final MapEntry(:key, :value) in activities.entries)
                if (value.liked) key,
            },
            initialEnabled: {
              for (final sentence in mySentences)
                sentence.id: activities[sentence.id]?.routineEnabled ?? true,
            },
          ),
        ));
    // 창의 + 버튼은 창을 닫고 왼쪽 '문장 추가'와 같은 흐름을 연다.
    if (action == PhraseSettingsDialog.addAction && mounted) {
      await addPhrase();
    }
  }

  Future<void> showHelp() => showDialog<void>(
      context: context, builder: (context) => _HomeHelpDialog(level: level));

  @override
  void dispose() {
    _savePlace();
    KeepScreenOn.set(this, false);
    WidgetsBinding.instance.removeObserver(this);
    SentenceActivityStore.revision.removeListener(handleRoutineChanged);
    SentenceActivityStore.activityRevision.removeListener(loadActivities);
    stopTts();
    away.dispose();
    typing.dispose();
    animation.dispose();
    birdAnimation.dispose();
    nestSprite?.dispose();
    CallState.busy.removeListener(_onCall);
    EarphoneButtons.unplugged.removeListener(_onUnplugged);
    widget.followRequests?.removeListener(_startFollowing);
    parrotXpRevision.removeListener(_onXpChanged);
    ProgressCloudSync.instance.waiting.removeListener(_onXpChanged);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final palette = HomeTokens.of(context);
    final accent = palette.primary;
    final content =
        Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      SizedBox(
          height:
              (widget.embedded ? MediaQuery.paddingOf(context).top : 0) + 16),
      Padding(
          padding: const EdgeInsets.fromLTRB(24, 0, 24, 18),
          child:
              Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(children: [
              Expanded(
                  child: Text(shownName(widget.nickname, '나'),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: context.texts.titleLarge
                          .copyWith(color: palette.ink))),
              // 레벨 배지(2026-12-02, level_badge.dart). 무엇인지 궁금해 숫자를
              // 눌러도 아무 일이 없었다. 옆 도움말과 같은 창을 연다(손님 눈 목록 35
              // '치2', 12-26). 화면 읽기에는 바로 옆 단추가 있어 또 두지 않는다.
              GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  excludeFromSemantics: true,
                  onTap: showHelp,
                  child: LevelBadge(
                      level: xpReady ? level : null, color: palette.primary)),
              const SizedBox(width: 6),
              Semantics(
                  label: '도움말',
                  button: true,
                  child: Tooltip(
                      message: '도움말',
                      excludeFromSemantics: true,
                      child: InkResponse(
                          key: const ValueKey('home-help'),
                          radius: 18,
                          onTap: showHelp,
                          child: Icon(Icons.help_outline_rounded,
                              size: 22, color: palette.muted)))),
            ]),
            const SizedBox(height: 10),
            // 막대는 따로 그린다(xp_progress_bar.dart, 2026-12-01).
            // 숫자는 막대를 누르면 작게 뜬다(2026-12-02). 전에는 막대 아래에
            // 늘 적혀 있었다.
            // 최고 레벨이면 막대는 가득 차고 숫자 대신 '최고 레벨'(2026-12-02).
            XpProgressBar(
                value: xpInLevelOf(totalXp) / xpForLevel(level),
                color: palette.primary,
                track: palette.surfaceAlt,
                label: !xpReady
                    ? 'XP 불러오는 중…'
                    : isMaxParrotLevel(level)
                        ? '최고 레벨 · 누적 ${formatXp(totalXp)} XP'
                        : '${xpInLevelOf(totalXp)} / ${xpForLevel(level)} XP'),
          ])),
      Container(
          // 아래 아이콘 줄을 무대 밖 글자 달린 줄로 옮겨서 무대가 낮다(4차).
          height: 270,
          width: double.infinity,
          color: palette.background,
          child: Stack(children: [
            Positioned.fill(
                bottom: 4,
                child: Semantics(
                    label: '앵무새가 이야기해요. $phrase',
                    // 말풍선을 누르면 열리는 문장 정보를 화면 읽기로도 연다.
                    // 손가락은 말풍선 안을 눌러야 하는데, 화면 읽기는 무대
                    // 한가운데를 눌러 아무 일도 없었다(고3, 12-27).
                    button: true,
                    onTap: openPhraseDetails,
                    child: LayoutBuilder(
                        builder: (context, constraints) => AnimatedBuilder(
                            animation: Listenable.merge(
                                [animation, birdAnimation, typing]),
                            builder: (context, _) {
                              final moving = !reduceMotion && !paused;
                              // 음성이 이어지는 동안은 말풍선 시간이 끝나도 사라지지 않게 붙잡는다.
                              final holdBubble =
                                  voiceTyping && (ttsSpeaking || gapWaiting);
                              final phase = awaitingResponse
                                  ? 0.6
                                  : holdBubble
                                      ? math.min(animation.value, 0.6)
                                      : animation.value;
                              return GestureDetector(
                                  key: const ValueKey('phrase-bubble'),
                                  behavior: HitTestBehavior.translucent,
                                  // 화면 읽기에는 위에 적은 이름과 누름만 둔다.
                                  excludeFromSemantics: true,
                                  onTapUp: (details) {
                                    if (_GrowthPainter.bubbleRect(
                                            Size(constraints.maxWidth,
                                                constraints.maxHeight),
                                            phrase)
                                        .inflate(6)
                                        .contains(details.localPosition)) {
                                      openPhraseDetails();
                                    }
                                  },
                                  child: CustomPaint(
                                      painter: _GrowthPainter(
                                          typedFraction: voiceTyping
                                              ? typedFraction
                                              : null,
                                          phase: phase,
                                          birdPhase: birdAnimation.value,
                                          sprite: nestSprite,
                                          phrase: phrase,
                                          animate: moving,
                                          groundOuter: HomeTokens.of(context)
                                              .groundOuter,
                                          groundInner: HomeTokens.of(context)
                                              .groundInner)));
                            })))),
            Positioned(
                left: 8,
                top: 16,
                child: Column(children: [
                  _GameMenuButton(
                      label: soundOn ? '소리 끄기' : '소리 켜기',
                      shortLabel: '소리',
                      icon: soundOn
                          ? Icons.volume_up_rounded
                          : Icons.volume_off_rounded,
                      selected: soundOn,
                      onTap: () => setSound(!soundOn)),
                  const SizedBox(height: 6),
                  _GameMenuButton(
                      key: const ValueKey('add-phrase'),
                      label: '문장 추가',
                      shortLabel: '문장 추가',
                      icon: Icons.add_comment_rounded,
                      onTap: addPhrase),
                  const SizedBox(height: 6),
                  _GameMenuButton(
                      key: const ValueKey('phrase-settings'),
                      label: '문장 설정',
                      shortLabel: '문장 설정',
                      icon: Icons.tune_rounded,
                      badge: !phraseSettingsSeen,
                      onTap: showPhraseSettings),
                  const SizedBox(height: 6),
                  _GameMenuButton(
                      label: '말하기 설정',
                      shortLabel: '말하기 설정',
                      icon: Icons.settings_rounded,
                      onTap: showSpeakingSettings),
                ])),
            // 눌러도 아무 일 없던 준비 중 버튼(캐릭터 정보, 꾸미기, 보관함, 도전
            // 과제, 쇼츠 학습, 공유 영상, 학습 기록)과 글자 없는 아이콘 줄은
            // 4차에서 아래 글자 달린 조작 줄로 바꾸며 지웠다.
          ])),
      Padding(
        padding: const EdgeInsets.fromLTRB(12, 4, 12, 14),
        child: Row(children: [
          _LabeledControl(
              key: const ValueKey('mode-repeat'),
              label: '따라 말하기',
              tooltip: mode == _SpeakingMode.repeat
                  ? '따라 말하기 모드 끄기'
                  : '따라 말하기 모드 켜기',
              icon: Icons.record_voice_over_rounded,
              selected: mode == _SpeakingMode.repeat,
              onTap: () => mode == _SpeakingMode.repeat
                  ? changeMode(_SpeakingMode.automatic)
                  : withPhrases(() => changeMode(_SpeakingMode.repeat))),
          _LabeledControl(
              label: '듣기',
              tooltip: listenMode ? '듣기 모드 끄기' : '듣기 모드 켜기',
              icon: Icons.headphones_rounded,
              selected: listenMode,
              onTap: () => listenMode
                  ? setListenMode(false)
                  : withPhrases(() => setListenMode(true))),
          _LabeledControl(
              key: const ValueKey('previous-phrase'),
              label: '이전',
              tooltip: '이전 문장',
              icon: Icons.skip_previous_rounded,
              onTap: () => skipPhrase(forward: false)),
          _LabeledControl(
              label: paused ? '재생' : '멈춤',
              tooltip: paused ? '말하기 재개' : '말하기 일시 정지',
              icon: paused ? Icons.play_arrow_rounded : Icons.pause_rounded,
              emphasized: true,
              onTap: () {
                setState(() => paused = !paused);
                syncPlayback();
              }),
          _LabeledControl(
              key: const ValueKey('next-phrase'),
              label: '다음',
              tooltip: '다음 문장',
              icon: Icons.skip_next_rounded,
              onTap: () => skipPhrase(forward: true)),
          _LabeledControl(
              key: const ValueKey('play-order'),
              label: playOrder.label,
              tooltip: '재생 순서: ${playOrder.label}',
              icon: playOrder.icon,
              selected: playOrder != _PlayOrder.sequential,
              onTap: changePlayOrder),
          _LabeledControl(
              key: const ValueKey('phrase-list-button'),
              label: '목록',
              tooltip: '문장 목록',
              icon: Icons.queue_music_rounded,
              onTap: () => withPhrases(pickPhrase)),
        ]),
      ),
      // 안내 글(말할 문장 없음)에는 연습 칸을 띄우지 않는다(점검 162).
      if (hasSpeakablePhrase &&
          (awaitingResponse || mode == _SpeakingMode.repeat))
        Padding(
            key: _practiceArea,
            padding: const EdgeInsets.fromLTRB(24, 0, 24, 20),
            child: Column(children: [
              if (sentenceForPhrase(phrase) case final sentence?) ...[
                SentenceAffinityBar(
                    key: const ValueKey('repeat-affinity'),
                    affinity: affinityOf(
                        activities[sentence.id] ?? const SentenceActivity()),
                    activity: activities[sentence.id],
                    compact: true),
                const SizedBox(height: 14),
              ],
              SpeechPracticeView(
                  key: ValueKey('${widget.language}-$phraseIndex-$phraseRound'),
                  phrase: phrase,
                  localeId: _speechLocales[widget.language] ?? 'en_US',
                  recognizer: recognizer,
                  enabled: !completingResponse && !paused,
                  reduceMotion: reduceMotion,
                  onAttempt: recordAttempt,
                  onBeforeStart: interruptParrot,
                  onComplete: completeRepeat,
                  // 앵무새가 말을 마치고 내 차례가 된 뒤에만 스스로 듣는다.
                  autoListen: autoListen && awaitingResponse,
                  here: visible && !sheetOpen && !heldByCall),
            ])),
      const SizedBox(height: 16),
      const SizedBox(height: 16),
    ]);
    // 앱 테마에서 파생시킨다 (character_dashboard_screen과 같은 이유).
    final appTheme = Theme.of(context);
    final theme = appTheme.copyWith(
        colorScheme: appTheme.colorScheme.copyWith(
      primary: accent,
      surface: palette.surface,
      onSurface: palette.ink,
    ));
    return Theme(
        data: theme,
        child: widget.embedded
            ? Container(color: palette.background, child: content)
            : Scaffold(
                backgroundColor: palette.background,
                appBar: AppBar(title: const Text('앵무새와 말하기')),
                body: SingleChildScrollView(
                    padding: EdgeInsets.only(
                        bottom: MediaQuery.paddingOf(context).bottom + 120),
                    child: content)));
  }
}

/// 말하기 설정에서 고른 값.
typedef _SpeakingSettings = ({
  double gap,
  bool slow,
  bool readMeaning,
  bool keepAway,
  bool countListen,
  bool autoListen
});

class _SpeakingSettingsDialog extends StatefulWidget {
  const _SpeakingSettingsDialog(
      {required this.initialGap,
      required this.initialSlow,
      required this.initialReadMeaning,
      required this.initialKeepAway,
      required this.initialCountListen,
      required this.initialAutoListen});
  final double initialGap;
  final bool initialSlow;
  final bool initialReadMeaning;
  final bool initialKeepAway;
  final bool initialCountListen;
  final bool initialAutoListen;

  static const minGap = 0.5;
  static const maxGap = 10.0;

  @override
  State<_SpeakingSettingsDialog> createState() =>
      _SpeakingSettingsDialogState();
}

class _SpeakingSettingsDialogState extends State<_SpeakingSettingsDialog> {
  late double gap = widget.initialGap;
  late bool slow = widget.initialSlow;
  late bool readMeaning = widget.initialReadMeaning;
  late bool keepAway = widget.initialKeepAway;
  late bool countListen = widget.initialCountListen;
  late bool autoListen = widget.initialAutoListen;

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      // 버튼 툴팁·도움말의 '말하기 설정'과 같게(5차). 예전 '설정'.
      title: const Text('말하기 설정'),
      // 작은 폰에 글씨를 키우면 창보다 길어진다.
      scrollable: true,
      content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            SwitchListTile(
                key: const ValueKey('slow-speech-switch'),
                contentPadding: EdgeInsets.zero,
                title: const Text('천천히 말하기',
                    style: TextStyle(fontWeight: FontWeight.w700)),
                value: slow,
                onChanged: (value) => setState(() => slow = value)),
            // 스위치마다 '따라 말하기 모드에서는 안 돼요', '듣기 모드에서만 돼요'라고
            // 적어 처음 여는 사람이 읽을 것이 많았다. 홈 아래 버튼과 같은 이름과
            // 그림으로 묶고 그 말은 뺐다(손님 눈 목록 48 '느3', 12-27).
            const _SettingsGroup(Icons.headphones_rounded, '듣기'),
            const SizedBox(height: 8),
            Row(children: [
              const Expanded(
                  child: Text('문장 사이 쉬는 시간',
                      style: TextStyle(fontWeight: FontWeight.w700))),
              Text('${gap.toStringAsFixed(1)}초',
                  style: const TextStyle(fontWeight: FontWeight.w800)),
            ]),
            Slider(
                key: const ValueKey('gap-slider'),
                value: gap,
                min: _SpeakingSettingsDialog.minGap,
                max: _SpeakingSettingsDialog.maxGap,
                divisions: 19,
                label: '${gap.toStringAsFixed(1)}초',
                semanticFormatterCallback: (value) =>
                    '문장 사이 쉬는 시간 ${value.toStringAsFixed(1)}초',
                onChanged: (value) => setState(() => gap = value)),
            SwitchListTile(
                key: const ValueKey('read-meaning-switch'),
                contentPadding: EdgeInsets.zero,
                title: const Text('뜻도 읽기',
                    style: TextStyle(fontWeight: FontWeight.w700)),
                value: readMeaning,
                onChanged: (value) => setState(() => readMeaning = value)),
            if (ParrotAway.supported)
              SwitchListTile(
                  key: const ValueKey('keep-away-switch'),
                  contentPadding: EdgeInsets.zero,
                  title: const Text('화면 꺼도 듣기',
                      style: TextStyle(fontWeight: FontWeight.w700)),
                  subtitle:
                      Text('다른 앱을 볼 때도 이어져요.', style: context.texts.bodySmall),
                  value: keepAway,
                  onChanged: (value) => setState(() => keepAway = value)),
            const _SettingsGroup(Icons.record_voice_over_rounded, '따라 말하기'),
            SwitchListTile(
                key: const ValueKey('auto-listen-switch'),
                contentPadding: EdgeInsets.zero,
                // 예전 '자동으로 듣기'. '듣기 모드'의 듣기와 헷갈렸다.
                title: const Text('마이크 자동으로 켜기',
                    style: TextStyle(fontWeight: FontWeight.w700)),
                subtitle: Text('잘 따라 하면 다음 문장으로 넘어가요.',
                    style: context.texts.bodySmall),
                value: autoListen,
                onChanged: (value) => setState(() => autoListen = value)),
            const Divider(height: 24),
            SwitchListTile(
                key: const ValueKey('count-listen-switch'),
                contentPadding: EdgeInsets.zero,
                title: const Text('듣기 횟수 기록',
                    style: TextStyle(fontWeight: FontWeight.w700)),
                subtitle: Text(countListenHint, style: context.texts.bodySmall),
                value: countListen,
                onChanged: (value) => setState(() => countListen = value)),
          ]),
      actions: [
        TextButton(
            onPressed: () => Navigator.pop(context), child: const Text('취소')),
        FilledButton(
            onPressed: () => Navigator.pop<_SpeakingSettings>(context, (
                  gap: gap,
                  slow: slow,
                  readMeaning: readMeaning,
                  keepAway: keepAway,
                  countListen: countListen,
                  autoListen: autoListen
                )),
            child: const Text('저장')),
      ],
    );
  }
}

/// 말하기 설정 안의 묶음 이름. 홈 아래 버튼과 같은 그림과 이름을 쓴다.
class _SettingsGroup extends StatelessWidget {
  const _SettingsGroup(this.icon, this.name);
  final IconData icon;
  final String name;

  @override
  Widget build(BuildContext context) {
    final color = Theme.of(context).colorScheme.primary;
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      const Divider(height: 24),
      Semantics(
          header: true,
          child: Row(children: [
            Icon(icon, size: 18, color: color),
            const SizedBox(width: 6),
            Expanded(
                child: Text(name,
                    style: context.texts.bodySmall
                        .copyWith(color: color, fontWeight: FontWeight.w700))),
          ])),
    ]);
  }
}

class _HomeHelpDialog extends StatelessWidget {
  const _HomeHelpDialog({required this.level});

  /// 지금 레벨. 레벨 표에서 그 구간에 '지금'을 붙인다.
  final int level;

  // 4차에서 무대 버튼을 정리한 뒤의 모양에 맞춘다. 예전에는 지운 준비 중
  // 버튼(캐릭터 정보, 꾸미기, 쇼츠 학습 등)까지 설명하고 있었다.
  // 도움말 버튼이 레벨 옆에 있는데 레벨·XP 설명이 없었다(5차). 맨 위에 둔다.
  //
  // XP 설명은 옛 규칙을 그대로 적고 있었다(5차) - '점수만큼 XP', '10 XP마다
  // 레벨'. 둘 다 566에서 바뀐 값이다. 지금 XP는 한 번만 생기는 일에만 붙고
  // (parrot_xp_day.dart), 한 단계에 드는 XP는 15에서 10씩 늘어난다
  // (speaking_xp.dart). 머리의 막대가 '6 / 25 XP'인데 도움말은 10이라고
  // 했다. 숫자는 바뀌면 또 어긋나므로 적지 않고 규칙만 적는다.
  //
  // '막대 옆 숫자'라고 했는데 그 숫자는 12-02부터 막대를 눌러야 뜬다. 크래커는
  // 홈에서 가장 많이 받는데 무엇인지 적은 곳이 없었다(손님 눈 목록 35 '치2').
  static const _levelItem = 'XP와 레벨';

  // 그림이 null이면 크래커다. 다른 화면과 같은 크래커 그림을 쓴다.
  static final _sections = <(String, List<(IconData?, String, String)>)>[
    (
      '레벨',
      [
        (
          Icons.trending_up_rounded,
          _levelItem,
          'XP는 오늘 첫 연습, 하루 목표 달성, 하루 첫 단어 복습, 문장 단계가 '
              '오를 때 쌓여요. 홈 맨 위 막대를 누르면 지금 얼마인지 보여요. '
              '레벨이 오르면 하루에 받을 수 있는 크래커가 늘어요.'
        ),
        (null, '크래커', '따라 말하거나 단어를 복습하면 받아요. 모은 크래커와 쓰는 곳은 더보기에 있어요.'),
      ]
    ),
    (
      '왼쪽 버튼',
      [
        (
          Icons.volume_up_rounded,
          '소리',
          '앵무새 목소리를 켜고 꺼요. 듣기와 함께 켜져 있어야 문장을 읽어 줘요.'
        ),
        (Icons.add_comment_rounded, '문장 추가', '내가 연습할 문장을 직접 넣어요.'),
        (Icons.tune_rounded, '문장 설정', '앵무새가 말할 문장을 골라요. 체크하면 바로 반영돼요.'),
        // 창에 있는 것을 다 말한다. '마이크 자동으로 켜기'가 빠져 있었다(안드로이드 점검 146).
        (
          Icons.settings_rounded,
          '말하기 설정',
          '천천히 말하기, 문장 사이 쉬는 시간, 뜻도 읽기, '
              '${ParrotAway.supported ? '화면 꺼도 듣기, ' : ''}'
              '마이크 자동으로 켜기, 듣기 횟수 기록을 정해요.'
        ),
      ]
    ),
    (
      '아래 줄',
      [
        (
          Icons.record_voice_over_rounded,
          '따라 말하기',
          '앵무새가 말한 문장을 마이크로 따라 말하고 점수를 받아요.'
        ),
        (Icons.headphones_rounded, '듣기', '켜면 앵무새가 문장을 소리 내어 읽어 줘요.'),
        (Icons.skip_next_rounded, '이전 · 다음', '앞뒤 문장으로 넘어가요.'),
        (Icons.pause_rounded, '멈춤 · 재생', '앵무새 말하기를 잠시 멈추거나 다시 시작해요.'),
        // 버튼에 적히는 말 그대로 적는다(5차). 190에서 '아무 순서'로 바꿨다가
        // 화면 라벨('랜덤')과 어긋나 되돌렸다.
        (Icons.repeat_rounded, '재생 순서', '순서대로, 하나 반복, 랜덤으로 바꿔요.'),
        (Icons.queue_music_rounded, '목록', '문장 목록에서 바로 골라요.'),
      ]
    ),
  ];

  @override
  Widget build(BuildContext context) {
    final palette = HomeTokens.of(context);
    return AlertDialog(
      title: const Text('도움말'),
      content: SizedBox(
          width: double.maxFinite,
          child: SingleChildScrollView(
              child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                for (final (title, items) in _sections) ...[
                  Padding(
                      padding: const EdgeInsets.only(top: 8, bottom: 6),
                      child: Text(title,
                          style: context.texts.labelMedium
                              .copyWith(color: palette.primary))),
                  for (final (icon, name, desc) in items) ...[
                    Padding(
                        padding: const EdgeInsets.symmetric(vertical: 5),
                        child: Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              icon == null
                                  ? const ExcludeSemantics(
                                      child: CurrencyIcon(Currency.cracker,
                                          size: 22))
                                  : Icon(icon, size: 22, color: palette.muted),
                              const SizedBox(width: 10),
                              Expanded(
                                  child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                    Text(name,
                                        style: const TextStyle(
                                            fontWeight: FontWeight.w700)),
                                    Text(desc,
                                        style: context.texts.bodySmall
                                            .copyWith(color: palette.muted)),
                                  ])),
                            ])),
                    // 레벨 표는 레벨 설명 바로 아래(2026-12-02, level_tier_table.dart).
                    if (name == _levelItem)
                      Padding(
                          padding: const EdgeInsets.only(top: 4, bottom: 6),
                          child: LevelTierTable(level: level)),
                  ],
                ],
              ]))),
      actions: [
        TextButton(
            onPressed: () => Navigator.pop(context), child: const Text('닫기')),
      ],
    );
  }
}

class _GameMenuButton extends StatelessWidget {
  const _GameMenuButton(
      {super.key,
      required this.label,
      this.shortLabel,
      required this.icon,
      this.selected = false,
      this.badge = false,
      required this.onTap});
  final String label;

  /// 아이콘 아래에 적을 짧은 이름. 아래 조작 줄처럼 글자를 함께 보여 준다(5차).
  /// 전에는 아이콘만 있어서 눌러 보기 전에는 무엇인지 알 수 없었다.
  final String? shortLabel;
  final IconData icon;
  final bool selected;
  final bool badge;
  // 아래 아이콘 줄(40pt)이 사라져 크기는 44pt 하나만 남았다. 이름을 아래
  // 붙이면서 네 칸이 조작 줄에 가려, 40pt로 줄였다(5차).
  static const double dimension = 40;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final palette = HomeTokens.of(context);
    final button = _buildButton(context, palette);
    final name = shortLabel;
    if (name == null) return button;
    return SizedBox(
      width: 62,
      child: Column(mainAxisSize: MainAxisSize.min, children: [
        button,
        const SizedBox(height: 2),
        // 큰 글자(안드로이드 글꼴 1.3배)에서 두 줄로 넘어가며 '말하기 설 / 정'처럼
        // 낱말 가운데가 끊겼다(안드로이드 점검 12-20). 아래 조작 줄처럼 칸에 맞게 줄인다.
        // 단추에 이미 이름이 있다. 이 글까지 읽히면 화면 맨 위 마디가 '…소리,
        // 문장 추가, 문장 설정, 말하기 설정…'을 한꺼번에 읽었다(손님 눈 목록 3
        // '머').
        ExcludeSemantics(
          child: FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(
              name,
              textAlign: TextAlign.center,
              maxLines: 1,
              style: context.texts.labelSmall.copyWith(
                fontSize: 10,
                color: selected ? palette.primary : palette.muted,
                height: 1.1,
              ),
            ),
          ),
        ),
      ]),
    );
  }

  Widget _buildButton(BuildContext context, HomeTokens palette) {
    return SizedBox.square(
      dimension: dimension,
      child: Semantics(
        label: label,
        selected: selected,
        button: true,
        child: Tooltip(
          message: label,
          excludeFromSemantics: true,
          child: Material(
            color: selected ? palette.primary : palette.surface,
            shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(AppRadius.md),
                side: BorderSide(
                    color: selected ? palette.primary : palette.border)),
            clipBehavior: Clip.antiAlias,
            child: InkWell(
                onTap: onTap,
                child: Stack(alignment: Alignment.center, children: [
                  Icon(icon,
                      size: 23, color: selected ? Colors.white : palette.muted),
                  if (badge)
                    Positioned(
                        key: const ValueKey('menu-badge'),
                        top: 5,
                        right: 5,
                        child: Container(
                            width: 7,
                            height: 7,
                            decoration: const BoxDecoration(
                                color: Color(0xFFFF8E72),
                                shape: BoxShape.circle))),
                  if (selected)
                    Positioned(
                        bottom: 5,
                        child: Container(
                            width: 12,
                            height: 2,
                            decoration: BoxDecoration(
                                color: Colors.white.withValues(alpha: 0.75),
                                borderRadius:
                                    BorderRadius.circular(AppRadius.track)))),
                ])),
          ),
        ),
      ),
    );
  }
}

/// 말풍선이 그려지는 영역(테스트에서도 쓴다, 5차 324).
///
/// 긴 문장은 [_GrowthPainter.speechMaxLines] 줄에서 멈추므로, 200자든
/// 600자든 말풍선 높이가 더 늘지 않는다.
Rect stageBubbleRect(Size size, String phrase) {
  final speech = _GrowthPainter._speechPainter(size, phrase);
  final bubbleWidth = speech.width + 24;
  final left = ((size.width - bubbleWidth) / 2)
      .clamp(4.0, math.max(4.0, size.width - bubbleWidth - 4));
  final rect =
      Rect.fromLTWH(left.toDouble(), 16, bubbleWidth, speech.height + 16);
  speech.dispose();
  return rect;
}

class _GrowthPainter extends CustomPainter {
  _GrowthPainter(
      {this.birdPhase = 0,
      this.sprite,
      required this.phase,
      required this.phrase,
      required this.animate,
      required this.groundOuter,
      required this.groundInner,
      this.typedFraction});
  final double birdPhase;
  final ParrotFrames? sprite;
  final double phase;
  final String phrase;
  final bool animate;

  /// 둥지 바닥 그림자 색. CustomPainter에는 context가 없어 받아서 쓴다.
  final Color groundOuter;
  final Color groundInner;

  /// null이면 애니메이션 시간으로, 값이 있으면 음성 진행 비율로 글자를 보여준다.
  final double? typedFraction;

  // CustomPainter에는 BuildContext가 없어서 스케일 상수를 직접 쓴다.
  static TextStyle get _speechStyle => AppTextScale.labelMedium
      .copyWith(color: const Color(0xFF1F2A44), height: 1.35)
      .merge(hanShapeStyle(learningLanguageFor(AppConfig.homeLanguage).code));

  /// 말풍선에 보여 줄 수 있는 줄 수. 문장을 200자까지 쓸 수 있게 하면서
  /// 긴 문장이 무대를 다 덮었다(5차 324). 넘치면 '…'로 줄이고, 말풍선을
  /// 누르면 상세에서 다 볼 수 있다.
  static const speechMaxLines = 4;

  static TextPainter _speechPainter(Size size, String phrase) => TextPainter(
      text: TextSpan(text: phrase, style: _speechStyle),
      textDirection: TextDirection.ltr,
      maxLines: speechMaxLines,
      ellipsis: '…')
    ..layout(maxWidth: size.width * 0.58);

  /// 말풍선이 그려지는 영역. 터치 판정에도 같이 쓴다.
  static Rect bubbleRect(Size size, String phrase) =>
      stageBubbleRect(size, phrase);

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()..isAntiAlias = true;
    canvas.save();
    canvas.translate(0, 30);
    NestScenePainter(
            phase: birdPhase,
            joy: 0,
            meals: 0,
            sprite: sprite,
            groundOuter: groundOuter,
            groundInner: groundInner)
        .paint(canvas, Size(size.width, size.height - 30));
    canvas.restore();
    // 등장 → 한 글자씩 표시 → 잠깐 유지 → 사라짐. 위치와 크기는 고정한다.
    if (phrase.isNotEmpty && (!animate || (phase >= 0.08 && phase < 0.88))) {
      final speechStyle = _speechStyle;
      final fullSpeech = _speechPainter(size, phrase);
      final letters = phrase.characters.toList();
      final typed = typedFraction != null
          ? (typedFraction!.clamp(0.0, 1.0) * letters.length).ceil()
          : animate
              ? (((phase - 0.08) / 0.43).clamp(0.0, 1.0) * letters.length)
                  .ceil()
              : letters.length;
      final speech = TextPainter(
          text: TextSpan(text: letters.take(typed).join(), style: speechStyle),
          textDirection: TextDirection.ltr,
          maxLines: speechMaxLines,
          ellipsis: '…')
        ..layout(minWidth: fullSpeech.width, maxWidth: fullSpeech.width);
      final bubble = bubbleRect(size, phrase);
      final opacity = !animate
          ? 1.0
          : math.min(((phase - 0.08) / 0.05).clamp(0.0, 1.0),
              ((0.88 - phase) / 0.06).clamp(0.0, 1.0));
      // 말풍선(사용자 요청 2026-12-01: "이쁘게"). 흰 바탕에 둥근 모서리,
      // 앵무새 쪽으로 휘어 내려오는 꼬리를 **한 몸**으로 그려서 그림자와
      // 테두리가 이어진다. 전에는 옅은 노란 네모에 삼각형을 따로 붙였다.
      canvas.saveLayer(bubble.inflate(20),
          Paint()..color = Colors.white.withValues(alpha: opacity));
      final tailX = bubble.center.dx;
      final shape = Path.combine(
        PathOperation.union,
        Path()
          ..addRRect(
              RRect.fromRectAndRadius(bubble, const Radius.circular(16))),
        Path()
          ..moveTo(tailX - 10, bubble.bottom - 2)
          ..quadraticBezierTo(
              tailX - 3, bubble.bottom + 2, tailX - 1, bubble.bottom + 11)
          ..quadraticBezierTo(
              tailX + 4, bubble.bottom + 3, tailX + 12, bubble.bottom - 2)
          ..close(),
      );
      canvas.drawShadow(shape, const Color(0x55223355), 6, false);
      paint.color = Colors.white;
      canvas.drawPath(shape, paint);
      canvas.drawPath(
          shape,
          Paint()
            ..isAntiAlias = true
            ..style = PaintingStyle.stroke
            ..strokeWidth = 1
            ..color = const Color(0xFFE2E8F3));
      speech.paint(canvas, Offset(bubble.left + 12, bubble.top + 8));
      canvas.restore();
      fullSpeech.dispose();
      speech.dispose();
    }
  }

  @override
  bool shouldRepaint(covariant _GrowthPainter oldDelegate) => true;
}

/// 새 디자인 무대 아래 줄의 버튼. 아이콘 아래에 글자를 붙인다. 전에는 글자
/// 없는 아이콘 9개가 가로로 흘러서 무엇을 하는지 눌러 봐야 알았다.
class _LabeledControl extends StatelessWidget {
  const _LabeledControl({
    super.key,
    required this.label,
    required this.icon,
    required this.onTap,
    this.selected = false,
    this.emphasized = false,
    this.tooltip,
  });

  final String label;
  final IconData icon;
  final VoidCallback onTap;
  final bool selected;

  /// 길게 누르면 보이는 설명. 없으면 [label]. 글자가 짧은 조작(이전·목록)도
  /// 무엇을 하는지 끝까지 말해 준다.
  final String? tooltip;

  /// 재생·멈춤처럼 가장 자주 누르는 버튼. 채운 원으로 그린다.
  final bool emphasized;

  @override
  Widget build(BuildContext context) {
    final palette = HomeTokens.of(context);
    final active = selected || emphasized;
    final iconColor = emphasized
        ? palette.onAccent
        : selected
            ? palette.primary
            : palette.inkSoft;
    return Expanded(
      child: Tooltip(
        message: tooltip ?? label,
        // 같은 말이 아래 이름에 있다. 그대로 두면 아이폰 화면 읽기가 '이전 문장
        // 이전 문장'처럼 두 번 읽었다(손님 눈 목록 3 '머').
        excludeFromSemantics: true,
        child: Semantics(
          button: true,
          selected: selected,
          label: tooltip ?? label,
          // 아래 것을 다 가리면 누르기까지 사라진다(손님 눈 목록 3 '머').
          onTap: onTap,
          excludeSemantics: true,
          child: KeyboardFocusRing(
              child: InkResponse(
            onTap: onTap,
            radius: 32,
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 4),
              child: Column(mainAxisSize: MainAxisSize.min, children: [
                Container(
                  width: 44,
                  height: 44,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: emphasized
                        ? palette.primary
                        : selected
                            ? palette.primary.withValues(alpha: 0.12)
                            : palette.surface,
                    border: active ? null : Border.all(color: palette.border),
                  ),
                  child: Icon(icon, size: 22, color: iconColor),
                ),
                const SizedBox(height: 4),
                // 큰 글자 설정에서 '따라 …', '순서…'로 잘렸다(5차). 잘라 내는 대신
                // 칸에 맞게 줄여 낱말 전체를 보인다.
                FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(label,
                      maxLines: 1,
                      style: context.texts.labelSmall.copyWith(
                          color: selected ? palette.primary : palette.muted,
                          fontWeight:
                              selected ? FontWeight.w700 : FontWeight.w500)),
                ),
              ]),
            ),
          )),
        ),
      ),
    );
  }
}
