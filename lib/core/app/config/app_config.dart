import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:parrokit/core/content/word_search_url.dart';

class AppConfig {
  static const int _defaultLocalKeepSpaceBytes = 1024 * 1024 * 1024;

  /// 플레이어
  /// 플레이어를 '전체' 범위로 열지(참) '구간'으로 열지(거짓).
  /// 저장 키는 예전 이름('segmentLoop') 그대로다. 예전에 저장한 값을 그대로
  /// 읽으려고 키는 두고 이름만 뜻에 맞췄다(5차 353). 이름과 뜻이 뒤집혀 있어
  /// 쓰는 쪽이 헷갈렸다.
  static bool playWholeClip = false;

  /// 구간을 끝에서 다시 돌릴지. 저장 키는 예전 이름('repeatAll') 그대로다.
  static bool loopSegment = false;
  static bool showSubtitles = true; // 자막 표시(플레이어)
  static double defaultPlaybackRate = 1.0; // 기본 재생 속도
  static bool pauseEachLine = false; // 전체 재생에서 자막 한 줄마다 멈춤

  /// 문장·단어·자막에서 발음 줄을 보일지(손님 눈 목록 45 '초3', 12-27). 떠 있는
  /// 화면이 바로 따라오게 알림이 있는 값으로 둔다.
  static final ValueNotifier<bool> showPronunciation = ValueNotifier(true);

  /// 단어를 웹에서 찾을 때 어디서 찾을지(5차, 사용자 요청).
  static WordSearchSite wordSearchSite = WordSearchSite.naver;

  /// 쇼츠
  static bool autoNext = true; // 자동 넘기기
  static bool shortsShowSubtitles = true; // 자막 표시(쇼츠)

  /// 보관함: 마지막으로 본 탭(true면 둘러보기, false면 내 문장/내 단어)
  static bool sentenceExplore = true;
  static bool wordExplore = false;

  /// 보관함: 마지막으로 본 상단 탭(0 문장, 1 단어, 2 클립)
  static int libraryTab = 0;

  /// 보관함에서 탭을 한 번이라도 골랐는지. 클립만 있던 옛 앱(1.0.5)에서 올라온
  /// 사람은 아직 고른 적이 없어, 보관함이 클립 탭으로 열린다.
  static bool libraryTabChosen = false;

  /// 홈: 마지막으로 고른 학습 언어. 전엔 홈 화면 상태라 탭을 옮겼다 오면 늘
  /// '영어'로 돌아가, 일본어를 하는 사람이 홈에 올 때마다 다시 골랐다(12-20).
  /// 보관함의 문장·단어 탭도 같은 값을 쓴다(12-23). 거기도 열 때마다 '영어'라,
  /// 일본어를 하는 사람은 넣어 둔 문장이 안 보였다. 함께 떠 있는 두 탭이 서로
  /// 따라오도록 알림이 있는 값으로 둔다.
  static final ValueNotifier<String> learningLanguage = ValueNotifier('영어');
  static String get homeLanguage => learningLanguage.value;
  static set homeLanguage(String value) {
    learningLanguage.value = value;
    homeLanguageChosen = true;
  }

  /// 이 폰에서 학습 언어를 고른 적이 있는지. 없으면 홈이 담아 둔 문장·단어가
  /// 많은 언어로 연다. 새 폰은 늘 '영어'로 열려서, 일본어를 하는 사람은 담아 둔
  /// 것이 다 사라진 줄 알았다(손님 눈 목록 38 '테2', 12-26).
  static bool homeLanguageChosen = false;

  // '새 클립 화면' 스위치는 없앴다(사용자 결정 2026-11-17). 클립 탭은
  // 새 화면만 쓴다. 예전에 저장해 둔 newClipLibrary 값은 읽지 않는다.

  /// 저장 공간
  static int localKeepSpaceBytes = _defaultLocalKeepSpaceBytes;

  /// 앱 테마는 프로바이더 관리
  static Future<void> loadFromPrefs() async {
    final p = await SharedPreferences.getInstance();

    playWholeClip = p.getBool('segmentLoop') ?? false;
    loopSegment = p.getBool('repeatAll') ?? false;
    showSubtitles = p.getBool('showSubtitles') ?? true;
    defaultPlaybackRate = p.getDouble('defaultPlaybackRate') ?? 1.0;
    pauseEachLine = p.getBool('pauseEachLine') ?? false;
    showPronunciation.value = p.getBool('showPronunciation') ?? true;

    wordSearchSite = WordSearchSite.fromStorage(p.getString('wordSearchSite'));

    autoNext = p.getBool('autoNext') ?? true;
    shortsShowSubtitles = p.getBool('shortsShowSubtitles') ?? true;
    sentenceExplore = p.getBool('sentenceExplore') ?? true;
    wordExplore = p.getBool('wordExplore') ?? false;
    libraryTab = (p.getInt('libraryTab') ?? 0).clamp(0, 2);
    libraryTabChosen = p.containsKey('libraryTab');
    homeLanguage = p.getString('homeLanguage') ?? '영어';
    homeLanguageChosen = p.containsKey('homeLanguage');
    localKeepSpaceBytes =
        p.getInt('localKeepSpaceBytes') ?? _defaultLocalKeepSpaceBytes;
  }

  static Future<void> saveToPrefs() async {
    final p = await SharedPreferences.getInstance();

    await p.setBool('segmentLoop', playWholeClip);
    await p.setBool('repeatAll', loopSegment);
    await p.setBool('showSubtitles', showSubtitles);
    await p.setDouble('defaultPlaybackRate', defaultPlaybackRate);
    await p.setBool('pauseEachLine', pauseEachLine);
    await p.setBool('showPronunciation', showPronunciation.value);

    await p.setString('wordSearchSite', wordSearchSite.storageKey);

    await p.setBool('autoNext', autoNext);
    await p.setBool('shortsShowSubtitles', shortsShowSubtitles);
    await p.setBool('sentenceExplore', sentenceExplore);
    await p.setBool('wordExplore', wordExplore);
    if (libraryTabChosen) await p.setInt('libraryTab', libraryTab);
    if (homeLanguageChosen) await p.setString('homeLanguage', homeLanguage);
    await p.setInt('localKeepSpaceBytes', localKeepSpaceBytes);
  }
}
