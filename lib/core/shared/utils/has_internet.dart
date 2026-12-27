import 'dart:io';

import 'package:flutter/foundation.dart';

/// 인터넷이 되는지.
Future<bool> hasInternet() => internetLookup();

/// [hasInternet]이 묻는 길. 테스트에서 바꿔 끼운다.
@visibleForTesting
Future<bool> Function() internetLookup = _lookup;

Future<bool> _lookup() async {
  try {
    final result = await InternetAddress.lookup('google.com')
        .timeout(const Duration(seconds: 3));
    return result.isNotEmpty && result[0].rawAddress.isNotEmpty;
  } catch (_) {
    return false;
  }
}
