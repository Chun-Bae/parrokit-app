import 'dart:async';

import 'package:flutter/material.dart';
import 'package:video_player/video_player.dart';

/// 앱에 돌아온 뒤 그림을 다시 그리라고 시키기까지. 안드로이드가 그릴 자리를 다시
/// 내주기 전에 시키면 소용이 없다.
const pausedVideoRedrawDelay = Duration(milliseconds: 300);

/// [VideoPlayer]인데, 멈춰 둔 채 앱을 나갔다 와도 보던 그림이 남아 있다.
///
/// 안드로이드는 화면이 꺼지거나 앱을 나가면 영상을 그릴 자리를 거둬 간다. 틀고
/// 있었으면 다음 그림이 금방 채우지만, 멈춰 두었으면 다시 틀 때까지 검은 채였다
/// (손님 눈 목록 29 '수2', 12-26 에뮬레이터). 돌아오면 보던 자리로 한 번 옮겨 그
/// 그림을 다시 그리게 한다.
class PausedVideo extends StatefulWidget {
  const PausedVideo(this.controller, {super.key});

  final VideoPlayerController controller;

  @override
  State<PausedVideo> createState() => _PausedVideoState();
}

class _PausedVideoState extends State<PausedVideo> {
  late final AppLifecycleListener _lifecycle;
  Timer? _redraw;

  @override
  void initState() {
    super.initState();
    _lifecycle = AppLifecycleListener(onShow: _redrawSoon);
  }

  void _redrawSoon() {
    if (Theme.of(context).platform != TargetPlatform.android) return;
    _redraw?.cancel();
    _redraw = Timer(pausedVideoRedrawDelay, () {
      final value = widget.controller.value;
      if (!value.isInitialized || value.isPlaying) return;
      // 플레이어는 이미 있는 자리로 가라고 하면 아무것도 안 한다. 1ms 비킨다.
      // 맨 앞에서는 0과 1ms를 오간다. 전에는 1ms에서 또 1ms로 보내, 두 번째
      // 나갔다 올 때부터 검었다(손님 눈 목록 36 '히2').
      const step = Duration(milliseconds: 1);
      unawaited(widget.controller
          .seekTo(value.position >= step ? value.position - step : step));
    });
  }

  @override
  void dispose() {
    _redraw?.cancel();
    _lifecycle.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => VideoPlayer(widget.controller);
}
