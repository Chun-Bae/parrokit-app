// 앱 글은 한국어로만 쓴다. Material·Cupertino가 그리는 말(글 칸을 길게 눌러
// 뜨는 '붙여넣기' 메뉴, 시간 고르기의 '오전/오후', 뒤로 단추 이름)도 한국어로
// 맞춘다 — 번역을 안 실어 기기 언어와 상관없이 영어로 떴다(안드로이드 점검
// 26번, 12-20). 테스트가 같은 설정을 쓰게 여기 모아 둔다(80번).

import 'package:flutter/widgets.dart';
import 'package:flutter_localizations/flutter_localizations.dart';

const Locale appLocale = Locale('ko');

const List<Locale> appSupportedLocales = [appLocale];

const List<LocalizationsDelegate<dynamic>> appLocalizationsDelegates =
    GlobalMaterialLocalizations.delegates;
