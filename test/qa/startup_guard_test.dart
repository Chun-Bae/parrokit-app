// 앱 시작이 막히지 않게 지키는 것(안드로이드 점검 2026-12-20).
//
// 느린 폰 첫 실행에서 Firebase 준비가 8초를 넘기자, 시간 제한에 걸린 뒤 오류를
// 적던 로거가 아직 없는 Firebase로 Crashlytics를 불러 다시 던졌고, 부트스트랩이
// runApp 전에 죽어 앱이 스플래시에 영영 갇혔다. 릴리스에서만 도는 길이라 실행
// 테스트로는 못 잡아서 소스를 읽어 지킨다.

import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// lib 전체(.dart). 파일을 이름으로 적어 두면 목록 밖을 놓친다 — 범위로 본다
/// (`guard_scope_test.dart`).
Map<String, String> _lib() => {
      for (final f in Directory('lib').listSync(recursive: true))
        if (f is File && f.path.endsWith('.dart')) f.path: f.readAsStringSync(),
    };

/// 주석 줄을 뺀 본문.
String _code(String source) =>
    source.split('\n').where((l) => !l.trimLeft().startsWith('//')).join('\n');

void main() {
  final lib = _lib();

  test('어디서도 Firebase 준비에 시간 제한을 두지 않는다', () {
    var calls = 0;
    for (final MapEntry(key: path, value: source) in lib.entries) {
      final code = _code(source);
      var at = code.indexOf('Firebase.initializeApp(');
      while (at != -1) {
        calls++;
        // initializeApp 호출이 끝나는 곳까지 `.timeout(`이 붙지 않아야 한다.
        final end = code.indexOf(');', at);
        expect(code.substring(at, end + 2), isNot(contains('.timeout(')),
            reason: path);
        at = code.indexOf('Firebase.initializeApp(', end);
      }
    }
    expect(calls, greaterThan(0));
  });

  test('Crashlytics는 Firebase 준비 단계 아니면 Firebase가 있을 때만 부른다', () {
    final users = [
      for (final MapEntry(key: path, value: source) in lib.entries)
        if (_code(source).contains('FirebaseCrashlytics.instance')) path,
    ];
    expect(users, isNotEmpty);
    for (final path in users) {
      final code = _code(lib[path]!);
      expect(
        code.contains('Firebase.initializeApp(') ||
            code.contains('Firebase.apps.isNotEmpty'),
        isTrue,
        reason: '$path: Firebase가 없을 때도 Crashlytics를 부를 수 있다',
      );
    }
  });

  test('오류 로그는 Firebase가 없으면 Crashlytics를 부르지 않고, 던지지 않는다', () {
    final logger = lib.values.firstWhere((s) => s.contains('class AppLogger'));
    final e = logger.indexOf('static void e(');
    final body = logger.substring(e, logger.indexOf('static void t(', e));
    expect(body, contains('Firebase.apps.isNotEmpty'));
    expect(body, contains('try {'));
    expect(body, contains('catch (_)'));
  });

  test('광고 SDK 준비를 첫 화면 앞에서 기다리지 않는다', () {
    for (final MapEntry(key: path, value: source) in lib.entries) {
      expect(_code(source), isNot(contains('await initAds()')), reason: path);
    }
    final boot = lib.values
        .map(_code)
        .firstWhere((s) => s.contains('unawaited(initAds())'));
    // 첫 화면보다 앞에 있어야 의미가 있다.
    expect(boot.indexOf('unawaited(initAds())'),
        lessThan(boot.indexOf('runApp(')));
  });
}
