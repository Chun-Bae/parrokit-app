package com.bull.parrokit

import android.Manifest
import android.app.Activity
import android.content.pm.PackageManager
import android.media.MediaRecorder
import android.os.Build
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodChannel
import java.io.File
import kotlin.math.log10
import kotlin.math.max

/**
 * 내 목소리를 이 폰의 파일 하나에 담는다(lib/core/speech/my_voice.dart).
 *
 * 마이크 권한은 녹음을 누를 때 묻는다. 답은 [MainActivity.onRequestPermissionsResult]가
 * [onPermission]으로 넘긴다.
 */
object MyVoice {
    private const val REQUEST = 4107

    private var recorder: MediaRecorder? = null
    private var waiting: Pair<String, MethodChannel.Result>? = null

    fun attach(activity: Activity, messenger: BinaryMessenger) {
        MethodChannel(messenger, "parrokit/my_voice").setMethodCallHandler { call, result ->
            when (call.method) {
                "start" -> start(activity, call.arguments as String, result)
                "stop" -> result.success(stop())
                "level" -> result.success(level())
                else -> result.notImplemented()
            }
        }
    }

    private fun start(activity: Activity, path: String, result: MethodChannel.Result) {
        val granted = activity.checkSelfPermission(Manifest.permission.RECORD_AUDIO) ==
            PackageManager.PERMISSION_GRANTED
        if (granted) {
            result.success(record(activity, path))
            return
        }
        waiting?.second?.success("failed")
        waiting = path to result
        activity.requestPermissions(arrayOf(Manifest.permission.RECORD_AUDIO), REQUEST)
    }

    fun onPermission(activity: Activity, requestCode: Int, grants: IntArray) {
        if (requestCode != REQUEST) return
        val (path, result) = waiting ?: return
        waiting = null
        val granted = grants.firstOrNull() == PackageManager.PERMISSION_GRANTED
        result.success(if (granted) record(activity, path) else "denied")
    }

    private fun record(activity: Activity, path: String): String {
        stop()
        @Suppress("DEPRECATION")
        val next = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
            MediaRecorder(activity)
        } else {
            MediaRecorder()
        }
        return try {
            next.setAudioSource(MediaRecorder.AudioSource.MIC)
            next.setOutputFormat(MediaRecorder.OutputFormat.MPEG_4)
            next.setAudioEncoder(MediaRecorder.AudioEncoder.AAC)
            next.setAudioSamplingRate(44100)
            next.setAudioEncodingBitRate(96000)
            next.setOutputFile(File(path).absolutePath)
            next.prepare()
            next.start()
            recorder = next
            "ok"
        } catch (e: Exception) {
            next.release()
            "failed"
        }
    }

    /** 담긴 것이 있으면 true. 켜자마자 끄면 담긴 것이 없어 stop()이 예외를 던진다. */
    private fun stop(): Boolean {
        val now = recorder ?: return false
        recorder = null
        return try {
            now.stop()
            true
        } catch (e: RuntimeException) {
            false
        } finally {
            now.release()
        }
    }

    /** 앞서 물은 뒤로 가장 컸던 소리(dBFS). */
    private fun level(): Double {
        val top = try {
            recorder?.maxAmplitude ?: 0
        } catch (e: IllegalStateException) {
            0
        }
        return 20 * log10(max(top, 1) / 32767.0)
    }
}
