import 'dart:async';
import 'dart:convert';

import 'package:flutter/widgets.dart';
import 'package:parrokit/core/shared/utils/app_logger.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// 쓰던 글을 기기에 남겨 두었다가, 같은 화면을 다시 열면 채워 준다.
///
/// 안드로이드는 메모리가 모자라면 뒤에 있는 앱을 닫는다. 글을 쓰다 사진을 고르러
/// 가거나 다른 앱에서 문장을 복사해 오는 사이 그렇게 되면 쓰던 글이 통째로
/// 사라졌다(안드로이드 점검 219번). 글을 쓰다 알림을 눌러 화면이 닫힐 때도 같다.
///
/// - 앱이 앞에서 물러날 때와 화면이 닫힐 때 [read]를 적어 둔다
/// - 올렸거나 사용자가 버렸으면 [finish]를 부른다. 그러면 남기지 않는다
/// - 화면을 열었을 때 남은 것이 있고 아직 아무것도 안 적었으면 [restore]로 채운다
///
/// 화면마다 하나만 남기고, 다른 계정이 쓰던 것은 채우지 않고 지운다.
///
/// [otherKind]는 다른 길로 연 같은 창이 남긴 글이다. 공유로 연 창은 앱이 꺼지면 다시
/// 열 길이 없어, 여기서 이어받지 않으면 남겨 둔 글을 볼 수 없다(손님 눈 목록 22
/// '사2', 12-25).
class WriteDraftKeeper {
  WriteDraftKeeper({
    required String kind,
    String? otherKind,
    required this.accountId,
    required this.read,
    required this.restore,
    this.canRestore,
  })  : _key = 'write_draft.$kind',
        _otherKey = otherKind == null ? null : 'write_draft.$otherKind' {
    _lifecycle = AppLifecycleListener(onInactive: _save);
    unawaited(_load());
  }

  final String _key;
  final String? _otherKey;
  final String accountId;

  /// 지금 적힌 것. 남길 것이 없으면 null.
  final Map<String, Object?>? Function() read;

  final FutureOr<void> Function(Map<String, dynamic> draft) restore;

  /// 남은 글로 채워도 되는지. 안 주면 아직 아무것도 안 적었을 때만 채운다.
  final bool Function(Map<String, dynamic> draft)? canRestore;

  late final AppLifecycleListener _lifecycle;
  bool _loaded = false;
  bool _finished = false;
  bool _disposed = false;

  Future<void> _load() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final own = _saved(prefs, _key);
      final other = own == null ? _saved(prefs, _otherKey) : null;
      _loaded = true;
      final draft = own ?? other;
      if (draft == null || _disposed) return;
      if (!(canRestore?.call(draft) ?? read() == null)) return;
      if (other != null) {
        // 이어받은 글은 이 창의 것이 된다. 두 곳에 두면 버린 뒤에도 다시 나온다.
        await _write(other);
        await prefs.remove(_otherKey!);
        if (_disposed || _finished) return;
      }
      await restore(draft);
    } catch (e) {
      _loaded = true;
      AppLogger.e('[WriteDraft] 쓰던 글을 못 읽음', error: e);
    }
  }

  Map<String, dynamic>? _saved(SharedPreferences prefs, String? key) {
    final raw = key == null ? null : prefs.getString(key);
    if (raw == null) return null;
    final saved = jsonDecode(raw) as Map<String, dynamic>;
    if (saved['accountId'] == accountId) {
      return saved['draft'] as Map<String, dynamic>;
    }
    unawaited(prefs.remove(key!));
    return null;
  }

  /// 남길 것이 있어 적었으면 true.
  bool _save() {
    // 남은 것을 읽기 전에 적으면 빈 칸으로 지워 버린다.
    if (!_loaded || _finished) return false;
    final draft = read();
    unawaited(_write(draft));
    return draft != null;
  }

  Future<void> _write(Map<String, Object?>? draft) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      if (draft == null) {
        await prefs.remove(_key);
      } else {
        await prefs.setString(
            _key, jsonEncode({'accountId': accountId, 'draft': draft}));
      }
    } catch (e) {
      AppLogger.e('[WriteDraft] 쓰던 글을 못 남김', error: e);
    }
  }

  /// 올렸거나 버렸다. 남긴 것을 지우고 더 남기지 않는다.
  void finish() {
    if (_finished) return;
    _finished = true;
    unawaited(_write(null));
  }

  /// 화면의 입력 칸을 치우기 **전에** 부른다. 끝나지 않은 글이면 남기고 true.
  bool dispose() {
    final kept = _save();
    _disposed = true;
    _lifecycle.dispose();
    return kept;
  }
}
