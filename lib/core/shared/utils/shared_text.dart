import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

/// 안드로이드 `MainActivity`와 주고받는 채널. 받는 쪽은 `ShareReceiverActivity`다.
const sharedTextChannel = MethodChannel('parrokit/shared_text');

/// 공유로 받은 글을 적는 창이 떠 있는지. 뒤에 있는 클립 화면과 만들기
/// 화면의 미리 보기가 이것을 보고 멈춘다.
final ValueNotifier<bool> sharedTextWindowOpen = ValueNotifier<bool>(false);

/// 다른 앱에서 '공유'로 받은 글을 들고 있는 곳(사용자 요청 2026-12-25).
///
/// 로그인 전에 받으면 로그인해서 앱 화면이 뜰 때까지 들고 있는다. 아이폰에는 아직
/// 보내는 쪽이 없어 늘 비어 있다.
class SharedTextInbox extends ChangeNotifier {
  SharedTextInbox({this.channel = sharedTextChannel});

  static final SharedTextInbox instance = SharedTextInbox();

  final MethodChannel channel;
  String? _pending;

  /// 받기를 시작한다. 앱이 켜지기 전에 와 있던 글도 가져온다.
  Future<void> start() {
    channel.setMethodCallHandler((call) async {
      if (call.method == 'arrived') await _pull();
    });
    return _pull();
  }

  Future<void> _pull() async {
    try {
      final text = await channel.invokeMethod<String>('take');
      if (text == null || text.trim().isEmpty) return;
      _pending = text;
      notifyListeners();
    } on MissingPluginException {
      // 받는 쪽이 없는 기기(아이폰).
    } on PlatformException {
      // 못 받았으면 다음 공유를 기다린다.
    }
  }

  /// 받은 글을 꺼낸다. 한 번 꺼내면 비워진다.
  String? take() {
    final text = _pending;
    _pending = null;
    return text;
  }
}
