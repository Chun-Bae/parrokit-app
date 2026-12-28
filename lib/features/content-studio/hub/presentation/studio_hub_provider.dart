import 'package:flutter/material.dart';

import 'content_studio_hub_screen.dart';

class StudioHubProvider extends ChangeNotifier {
  String? _pendingCaptionFilePath;
  String? get pendingCaptionFilePath => _pendingCaptionFilePath;

  int? _requestedTabIndex;
  int? get requestedTabIndex => _requestedTabIndex;

  void sendAudioToCaptioning(String filePath) {
    _pendingCaptionFilePath = filePath;
    // 탭 자리는 허브 한 곳에서 꺼낸다(정리 잡 반복 286). 여기만 `0`으로
    // 적혀 있어서, 탭 차례가 바뀌면 자막으로 보낸 소리가 다른 탭을 열게 된다.
    _requestedTabIndex = ContentStudioHubScreen.clipTab;
    notifyListeners();
  }

  void consumePendingCaptionFile(Function(String) onConsume) {
    if (_pendingCaptionFilePath != null) {
      onConsume(_pendingCaptionFilePath!);
      _pendingCaptionFilePath = null;
    }
  }

  /// 탭마다 '잃을 작업이 있는지' 묻는 함수. 예전엔 아무것도 안 했어도 나갈 때
  /// 확인 창을 띄웠다(5차). 나갈 때 한 번 물어서 하나라도 있으면 확인한다.
  final Map<String, bool Function()> _workChecks = {};

  /// 탭마다 '만들던 것을 남기지 말라'고 알리는 함수.
  final Map<String, void Function()> _discards = {};

  void setWorkCheck(
    String tab,
    bool Function() hasWork, {
    void Function()? onDiscard,
  }) {
    _workChecks[tab] = hasWork;
    if (onDiscard != null) _discards[tab] = onDiscard;
  }

  /// '나가기'를 골랐다. 다음에 열 때 채우지 않게 한다.
  void discardWork() {
    for (final discard in _discards.values) {
      discard();
    }
  }

  bool get hasUnsavedWork => _workChecks.values.any((check) {
        try {
          return check();
        } catch (_) {
          return true; // 확인하지 못하면 묻는 쪽이 안전하다.
        }
      });

  /// 뒤로를 탭이 먼저 받아야 할 때(자막을 만드는 중처럼) 부를 것. 받았으면
  /// true를 돌려준다.
  ///
  /// 탭 화면이 뒤로를 따로 받으면 허브와 함께 두 번 나갔다. 뒤로는 허브만 받고,
  /// 탭이 할 일은 여기에 맡긴다(12-28).
  final Map<String, Future<bool> Function()> _backHandlers = {};

  void setBackHandler(String tab, Future<bool> Function() handler) {
    _backHandlers[tab] = handler;
  }

  /// 뒤로를 탭이 받았으면 true. 허브는 그러면 나가지 않는다.
  Future<bool> handleBack() async {
    for (final handler in _backHandlers.values.toList()) {
      try {
        if (await handler()) return true;
      } catch (_) {
        // 탭이 못 받으면 허브가 하던 대로 한다.
      }
    }
    return false;
  }

  void clearRequestedTabIndex() {
    if (_requestedTabIndex != null) {
      _requestedTabIndex = null;
    }
  }
}
