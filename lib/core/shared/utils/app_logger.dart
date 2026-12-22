import 'dart:async';

import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_crashlytics/firebase_crashlytics.dart';
import 'package:flutter/foundation.dart' show kReleaseMode;
import 'package:logger/logger.dart';

/// 앱 전역에서 사용하는 정적 로거 유틸
class AppLogger {
  // static logger instance
  static final Logger _logger = Logger(
    printer: _OneLinePrinter(),
  );

  // 스택 트레이스 없는 단순 로거 (라우팅 등)
  static final Logger _simpleLogger = Logger(
    printer: _OneLinePrinter(),
  );

  static void d(dynamic message, {dynamic error, StackTrace? stackTrace}) =>
      _logger.d(message, error: error, stackTrace: stackTrace);

  static void i(dynamic message, {dynamic error, StackTrace? stackTrace}) =>
      _logger.i(message, error: error, stackTrace: stackTrace);

  static void w(dynamic message, {dynamic error, StackTrace? stackTrace}) =>
      _logger.w(message, error: error, stackTrace: stackTrace);

  static void e(dynamic message, {dynamic error, StackTrace? stackTrace}) {
    _logger.e(message, error: error, stackTrace: stackTrace);
    // 로그가 던지면 안 된다. Firebase가 아직 없을 때 Crashlytics를 부르면 `[core/no-app]`이
    // 나서, 부트스트랩의 catch 안에서 다시 던져 앱이 스플래시에 갇혔다(안드로이드 점검 12-20).
    if (kReleaseMode && Firebase.apps.isNotEmpty) {
      try {
        unawaited(FirebaseCrashlytics.instance
            .recordError(
              error ?? message,
              stackTrace,
              reason: error != null ? message?.toString() : null,
            )
            .catchError((Object _) {}));
      } catch (_) {}
    }
  }

  static void t(dynamic message, {dynamic error, StackTrace? stackTrace}) =>
      _logger.t(message, error: error, stackTrace: stackTrace);

  static void f(dynamic message, {dynamic error, StackTrace? stackTrace}) =>
      _logger.f(message, error: error, stackTrace: stackTrace);

  /// 라우팅 로그용 (스택 없음)
  static void r(dynamic message) => _simpleLogger.i(message);
}

class _OneLinePrinter extends LogPrinter {
  @override
  List<String> log(LogEvent event) {
    final level = event.level.name.toUpperCase();
    final message = event.message;
    final error = event.error;
    final line = error == null
        ? '[$level] $message'
        : '[$level] $message | error=$error';
    return [line];
  }
}
