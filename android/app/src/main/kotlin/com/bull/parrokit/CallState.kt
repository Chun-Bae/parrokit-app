package com.bull.parrokit

import android.content.Context
import android.media.AudioManager
import android.os.Build
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodChannel

/**
 * 전화가 울리거나 통화하는 중인지 다트에 알린다. 권한이 필요 없다.
 *
 * 전화를 팝업으로 받으면 앱이 앞에 그대로 있어서, 홈의 앵무새가 벨소리와 통화 위로
 * 계속 말했다(손님 눈 목록 24 '머2', 12-25). 다트 쪽은
 * lib/core/shared/utils/call_state.dart.
 */
object CallState {
    private var channel: MethodChannel? = null

    /** 안드로이드 12부터 있는 형이라 이름을 적지 않는다. */
    private var listener: Any? = null

    fun attach(context: Context, messenger: BinaryMessenger) {
        val app = context.applicationContext
        val audio = app.getSystemService(Context.AUDIO_SERVICE) as AudioManager
        channel = MethodChannel(messenger, "parrokit/call_state").also {
            it.setMethodCallHandler { call, result ->
                when (call.method) {
                    "mode" -> result.success(audio.mode)
                    "tells" -> result.success(listener != null)
                    else -> result.notImplemented()
                }
            }
        }
        // 안드로이드 11까지는 바뀌는 순간을 알 길이 없어 다트가 문장마다 묻는다.
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S && listener == null) {
            val changed = AudioManager.OnModeChangedListener { mode ->
                channel?.invokeMethod("mode", mode)
            }
            audio.addOnModeChangedListener(app.mainExecutor, changed)
            listener = changed
        }
    }
}
