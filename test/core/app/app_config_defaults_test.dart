// 처음 설치한 사람의 설정 기본값(정리 잡 반복 790, 참·거짓 뒤집기).
// 저장한 값이 없으면 읽는 값(`?? 기본`)과 앱을 켠 처음 값(static)이 같아야 한다.
// 둘이 갈리면 설정 화면을 한 번 열기 전과 후가 다르게 돈다. 기본값을 지키는
// 테스트가 없어서 무엇을 뒤집어도 다 통과했다.
//
// 이 파일 안에서는 다른 테스트가 값을 바꾸기 전에 처음 값을 본다(테스트 파일은
// 저마다 따로 돈다).
import 'package:flutter_test/flutter_test.dart';
import 'package:parrokit/core/app/config/app_config.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// 정한 기본값: 구간으로 열기, 구간 반복 안 함, 자막 보임, 한 줄마다 안 멈춤,
/// 쇼츠는 자동 넘기기·자막 보임, 보관함 문장은 둘러보기·단어는 내 단어.
Map<String, bool> _now() => {
      'playWholeClip': AppConfig.playWholeClip,
      'loopSegment': AppConfig.loopSegment,
      'showSubtitles': AppConfig.showSubtitles,
      'pauseEachLine': AppConfig.pauseEachLine,
      'showPronunciation': AppConfig.showPronunciation.value,
      'autoNext': AppConfig.autoNext,
      'shortsShowSubtitles': AppConfig.shortsShowSubtitles,
      'sentenceExplore': AppConfig.sentenceExplore,
      'wordExplore': AppConfig.wordExplore,
    };

const _defaults = {
  'playWholeClip': false,
  'loopSegment': false,
  'showSubtitles': true,
  'pauseEachLine': false,
  'showPronunciation': true,
  'autoNext': true,
  'shortsShowSubtitles': true,
  'sentenceExplore': true,
  'wordExplore': false,
};

void main() {
  test('앱을 켠 처음 값이 정한 기본값이다', () {
    expect(_now(), _defaults);
    expect(AppConfig.libraryTab, 0); // 보관함 상단 탭: 문장
  });

  test('저장한 것이 없으면 정한 기본값으로 읽는다', () async {
    // 다른 값으로 흩어 놓고 읽는다.
    AppConfig.playWholeClip = true;
    AppConfig.loopSegment = true;
    AppConfig.showSubtitles = false;
    AppConfig.pauseEachLine = true;
    AppConfig.showPronunciation.value = false;
    AppConfig.autoNext = false;
    AppConfig.shortsShowSubtitles = false;
    AppConfig.sentenceExplore = false;
    AppConfig.wordExplore = true;
    SharedPreferences.setMockInitialValues({});

    await AppConfig.loadFromPrefs();
    expect(_now(), _defaults);
  });

  // 보관함 상단 탭(정리 잡 반복 844). 위 두 테스트는 참·거짓 칸만 봐서, 빈
  // 칸의 `?? 0`을 `?? 1`로 바꿔도 통과했다 - 그러면 처음 설치한 사람이 보관함을
  // 열 때 문장 대신 클립 탭이 먼저 뜬다. 범위 밖 값은 0~2로 자른다.
  test('보관함 상단 탭은 저장한 것이 없으면 문장(0)이고, 저장한 값은 0~2로 자른다', () async {
    AppConfig.libraryTab = 2;
    SharedPreferences.setMockInitialValues({});
    await AppConfig.loadFromPrefs();
    expect(AppConfig.libraryTab, 0);

    SharedPreferences.setMockInitialValues({'libraryTab': 1});
    await AppConfig.loadFromPrefs();
    expect(AppConfig.libraryTab, 1);

    SharedPreferences.setMockInitialValues({'libraryTab': 7});
    await AppConfig.loadFromPrefs();
    expect(AppConfig.libraryTab, 2);

    SharedPreferences.setMockInitialValues({'libraryTab': -3});
    await AppConfig.loadFromPrefs();
    expect(AppConfig.libraryTab, 0);
  });

  // 다른 설정을 바꿀 때 같이 적히면, 고른 적 없는 사람이 '문장 탭을 골랐다'가 된다
  // (손님 눈 목록 29 '누2').
  test('보관함 탭은 고른 적이 있을 때만 적는다', () async {
    SharedPreferences.setMockInitialValues({});
    await AppConfig.loadFromPrefs();
    expect(AppConfig.libraryTabChosen, isFalse);
    await AppConfig.saveToPrefs();
    final prefs = await SharedPreferences.getInstance();
    expect(prefs.containsKey('libraryTab'), isFalse);

    AppConfig.libraryTab = 1;
    AppConfig.libraryTabChosen = true;
    await AppConfig.saveToPrefs();
    expect(prefs.getInt('libraryTab'), 1);
    await AppConfig.loadFromPrefs();
    expect(AppConfig.libraryTabChosen, isTrue);
    AppConfig.libraryTab = 0;
    AppConfig.libraryTabChosen = false;
  });

  test('저장한 값은 예전 키 이름으로도 그대로 읽는다', () async {
    SharedPreferences.setMockInitialValues({
      'segmentLoop': true,
      'repeatAll': true,
      'autoNext': false,
    });
    await AppConfig.loadFromPrefs();
    expect(AppConfig.playWholeClip, isTrue);
    expect(AppConfig.loopSegment, isTrue);
    expect(AppConfig.autoNext, isFalse);
  });
  // 홈 학습 언어는 화면 상태라 탭을 옮겼다 오면 늘 '영어'였다(안드로이드 점검 12-20).
  test('홈 학습 언어는 저장한 것을 다시 읽고, 없으면 영어다', () async {
    SharedPreferences.setMockInitialValues({});
    await AppConfig.loadFromPrefs();
    expect(AppConfig.homeLanguage, '영어');

    AppConfig.homeLanguage = '일본어';
    await AppConfig.saveToPrefs();
    AppConfig.homeLanguage = '영어';
    await AppConfig.loadFromPrefs();
    expect(AppConfig.homeLanguage, '일본어');
  });
}
