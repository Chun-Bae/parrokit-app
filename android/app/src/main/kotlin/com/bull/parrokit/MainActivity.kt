package com.bull.parrokit

import android.content.Intent
import android.net.Uri
import android.os.Build
import android.provider.Settings
import com.ryanheise.audioservice.AudioServiceFragmentActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : AudioServiceFragmentActivity() {
    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        // 휴대폰 설정의 이 앱 알림 화면을 연다(안드로이드 점검 99번, 12-21).
        // 아이폰은 'app-settings:' 주소로 열지만 안드로이드엔 그런 주소가 없어
        // '휴대폰 설정 열기'가 아무것도 못 열었다. 다트 쪽은
        // lib/core/shared/utils/system_settings.dart.
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "parrokit/system_settings")
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "openNotificationSettings" -> result.success(openNotificationSettings())
                    else -> result.notImplemented()
                }
            }
    }

    private fun openNotificationSettings(): Boolean {
        val details = Intent(
            Settings.ACTION_APPLICATION_DETAILS_SETTINGS,
            Uri.fromParts("package", packageName, null),
        )
        val notifications = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            Intent(Settings.ACTION_APP_NOTIFICATION_SETTINGS)
                .putExtra(Settings.EXTRA_APP_PACKAGE, packageName)
        } else {
            details
        }
        for (intent in listOf(notifications, details)) {
            try {
                startActivity(intent)
                return true
            } catch (e: Exception) {
                // 다음 화면으로 넘어간다.
            }
        }
        return false
    }
}
