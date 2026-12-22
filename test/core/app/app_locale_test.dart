// 앱이 Material·Cupertino 글까지 한국어로 쓰는지(안드로이드 점검 26번·80번).
//
// 번역을 안 실어 기기 언어와 상관없이 글 칸 메뉴가 'Paste', 시간 고르기가
// 'AM/PM'으로 떴다. 앱과 같은 설정(`app_locale.dart`)으로 띄워 본다.
//
// 실행: flutter test test/core/app/app_locale_test.dart
import 'dart:io';

import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:parrokit/core/app/app_locale.dart';

void main() {
  testWidgets('글 칸 메뉴·시간·뒤로 이름이 한국어다', (tester) async {
    late BuildContext ctx;
    await tester.pumpWidget(MaterialApp(
      locale: appLocale,
      supportedLocales: appSupportedLocales,
      localizationsDelegates: appLocalizationsDelegates,
      home: Builder(builder: (context) {
        ctx = context;
        return const SizedBox();
      }),
    ));
    await tester.pumpAndSettle();

    final material = MaterialLocalizations.of(ctx);
    expect(material.pasteButtonLabel, '붙여넣기');
    expect(material.copyButtonLabel, '복사');
    expect(
      material.formatTimeOfDay(const TimeOfDay(hour: 13, minute: 5)),
      contains('오후'),
    );
    expect(CupertinoLocalizations.of(ctx).pasteButtonLabel, '붙여넣기');
  });

  test('앱이 그 설정을 쓴다', () {
    final app = File('lib/core/app/app.dart').readAsStringSync();
    expect(app, contains('locale: appLocale'));
    expect(app, contains('localizationsDelegates: appLocalizationsDelegates'));
  });
}
