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

  // 느린 망에서 첫 화면이 9~12초 늦었다(점검 216번). 망을 타는 준비는 앱이 뜨기
  // 전에 기다리지 않거나, 기다려도 끝이 있어야 한다.
  test('첫 화면 앞에서 망을 끝없이 기다리지 않는다', () {
    final boot = lib.values
        .map(_code)
        .firstWhere((s) => s.contains('Future<void> bootstrap() async'));
    final before = boot.substring(0, boot.indexOf('MultiProvider('));
    expect(before, contains('unawaited(showOfflineUntilApp('));
    expect(before, isNot(contains('await hasInternet()')));
    expect(before, isNot(contains('await iapProvider.init()')));
    final purchases = before.indexOf('await initRevenueCat(');
    expect(purchases, isNot(-1));
    expect(before.substring(purchases, before.indexOf(';', purchases)),
        contains('.timeout('));
  });

  test('망 조회가 앱보다 늦게 끝나면 이미 뜬 앱을 덮지 않는다', () {
    final step = lib.values
        .map(_code)
        .firstWhere((s) => s.contains('Future<void> showOfflineUntilApp('));
    expect(step, contains('if (await hasInternet() || appShown()) return;'));
    final boot = lib.values
        .map(_code)
        .firstWhere((s) => s.contains('Future<void> bootstrap() async'));
    expect(boot, matches(RegExp(r'appShown = true;\s*runApp\(')));
  });

  test('앱을 켤 때 광고 SDK를 켜지 않는다', () {
    // SDK가 화면 줄기에서 WebView를 띄워 켠 직후 멈칫했다(점검 215번). 켜는 곳은
    // 첫 광고를 부르는 AdService 하나뿐이다.
    final starters = [
      for (final MapEntry(key: path, value: source) in lib.entries)
        if (_code(source).contains('MobileAds.instance')) path,
    ];
    expect(starters, hasLength(1));
    expect(lib[starters.single], contains('class AdService'));

    final starting = lib.entries.where(
        (e) => e.key.contains('/bootstrap/') || e.value.contains('runApp('));
    expect(starting, isNotEmpty);
    for (final MapEntry(key: path, value: source) in starting) {
      expect(_code(source), isNot(contains('AdService')), reason: path);
    }
  });
}
