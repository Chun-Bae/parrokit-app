package com.bull.parrokit

import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.content.IntentFilter
import android.media.AudioManager
import androidx.core.content.ContextCompat
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodChannel

/**
 * 이어폰이 빠지거나 블루투스가 끊겨 소리가 스피커로 나가려는 순간을 다트에 알린다.
 *
 * 영상과 홈 앵무새는 이때 스스로 멈추지 않아, 지하철에서 이어폰이 빠지면 소리가
 * 스피커로 그대로 이어졌다(손님 눈 목록 27 '조2', 12-26). 알림에 띄운 소리는
 * just_audio가 알아서 멈춘다. 다트 쪽은 lib/core/shared/utils/earphone_buttons.dart.
 */
object EarphoneUnplug {
    private var channel: MethodChannel? = null
    private var receiver: BroadcastReceiver? = null

    fun attach(context: Context, messenger: BinaryMessenger) {
        channel = MethodChannel(messenger, "parrokit/earphone")
        if (receiver != null) return
        val made = object : BroadcastReceiver() {
            override fun onReceive(context: Context, intent: Intent) {
                channel?.invokeMethod("unplugged", null)
            }
        }
        // 시스템만 보낼 수 있는 방송이라 밖에 열지 않아도 받는다.
        ContextCompat.registerReceiver(
            context.applicationContext,
            made,
            IntentFilter(AudioManager.ACTION_AUDIO_BECOMING_NOISY),
            ContextCompat.RECEIVER_NOT_EXPORTED,
        )
        receiver = made
    }
}
