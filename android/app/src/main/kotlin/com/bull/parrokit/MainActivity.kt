package com.bull.parrokit

import android.icu.text.BreakIterator
import android.content.Intent
import android.net.Uri
import android.os.Build
import android.os.Bundle
import android.provider.Settings
import android.speech.tts.TextToSpeech
import android.view.View
import android.view.ViewGroup
import android.view.WindowManager
import com.ryanheise.audioservice.AudioServiceFragmentActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.embedding.engine.FlutterEngineCache
import io.flutter.plugin.common.MethodChannel
import java.lang.ref.WeakReference
import java.nio.charset.Charset
import java.util.Locale

class MainActivity : AudioServiceFragmentActivity() {
    companion object {
        private const val BLANK_ENGINE_ID = "parrokit_blank"
        private var current: WeakReference<MainActivity>? = null
    }

    /** 이미 떠 있는 앱 화면 위에 하나 더 생긴 것인지. */
    private var duplicate = false

    /** 공유로 받은 글이 있다고 다트에 알리는 길. */
    private var sharedText: MethodChannel? = null

    // 앱 위에 다른 화면(전면 광고, 사진 고르기 등)이 떠 있을 때 연습 알림을 누르면
    // 시스템이 앱 화면을 그 위에 하나 더 만든다. 그러면 새 화면이 다트 엔진을 가져가
    // 원래 화면은 죽고, 뒤로 가면 검은 화면에서 움직이지 않았다(안드로이드 점검 217번).
    //
    // 하나 더 생기면 엔진을 건드리지 않고 바로 닫은 뒤, 원래 화면을 앞으로 불러 알림을
    // 넘긴다. launchMode를 singleTask로 바꾸면 간단하지만, 결제 확인을 하러 다른 앱에
    // 다녀올 때 구매가 취소될 수 있어 쓰지 않는다.
    //
    // 앱을 알림이나 스토어의 '열기'로 켰으면 앱 아이콘을 눌러 돌아올 때도 하나 더
    // 생긴다. 이때는 닫기만 한다. 위에 떠 있던 것(결제 창, 사진 고르기, 로그인)이
    // 그대로 다시 보인다(218번).
    override fun onCreate(savedInstanceState: Bundle?) {
        val first = current?.get()?.takeIf {
            it !== this && it.taskId == taskId && !it.isFinishing && !it.isDestroyed
        }
        duplicate = first != null
        if (duplicate) {
            FlutterEngineCache.getInstance()
                .put(BLANK_ENGINE_ID, FlutterEngine(applicationContext, null, false))
        } else {
            current = WeakReference(this)
        }
        super.onCreate(savedInstanceState)
        if (first != null) {
            finish()
            if (intent.action == Intent.ACTION_MAIN) return
            first.startActivity(
                Intent(intent).setFlags(
                    Intent.FLAG_ACTIVITY_CLEAR_TOP or Intent.FLAG_ACTIVITY_SINGLE_TOP,
                ),
            )
        }
    }

    // 자판을 연결해 Tab을 누르면 안드로이드가 '초점 있는 뷰'에 테두리를 그린다.
    // 플러터 화면은 뷰 하나라서 앱 전체 둘레에 연두색 띠가 생겼다(손님 눈 목록 10
    // '그', 12-24 에뮬레이터 API 36). 어디에 초점이 있는지는 플러터가 안에서 따로
    // 보여 주므로 이 테두리는 끈다.
    override fun onResume() {
        super.onResume()
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            turnOffDefaultFocusHighlight(window.decorView)
        }
        // 공유로 받은 글이 있으면 알린다. 막 켜진 것이면 다트가 준비된 뒤 스스로
        // 가져간다(lib/core/shared/utils/shared_text.dart).
        if (!duplicate && SharedText.waiting) sharedText?.invokeMethod("arrived", null)
    }

    private fun turnOffDefaultFocusHighlight(view: View) {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.O) return
        view.defaultFocusHighlightEnabled = false
        if (view is ViewGroup) {
            for (i in 0 until view.childCount) turnOffDefaultFocusHighlight(view.getChildAt(i))
        }
    }

    override fun getCachedEngineId(): String? =
        if (duplicate) BLANK_ENGINE_ID else super.getCachedEngineId()

    override fun shouldAttachEngineToActivity(): Boolean =
        !duplicate && super.shouldAttachEngineToActivity()

    override fun shouldDestroyEngineWithHost(): Boolean =
        duplicate || super.shouldDestroyEngineWithHost()

    override fun onRequestPermissionsResult(
        requestCode: Int,
        permissions: Array<out String>,
        grantResults: IntArray,
    ) {
        super.onRequestPermissionsResult(requestCode, permissions, grantResults)
        MyVoice.onPermission(this, requestCode, grantResults)
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        if (duplicate) return
        super.configureFlutterEngine(flutterEngine)
        CallState.attach(this, flutterEngine.dartExecutor.binaryMessenger)
        EarphoneUnplug.attach(this, flutterEngine.dartExecutor.binaryMessenger)
        MyVoice.attach(this, flutterEngine.dartExecutor.binaryMessenger)
        sharedText = MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "parrokit/shared_text")
            .also {
                it.setMethodCallHandler { call, result ->
                    when (call.method) {
                        "take" -> result.success(SharedText.take())
                        else -> result.notImplemented()
                    }
                }
            }
        // 영상을 트는 동안 화면을 켜 둔다(lib/core/shared/utils/keep_screen_on.dart).
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "parrokit/screen_on")
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "set" -> {
                        val flag = WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON
                        if (call.arguments == true) window.addFlags(flag)
                        else window.clearFlags(flag)
                        result.success(null)
                    }
                    else -> result.notImplemented()
                }
            }
        // 띄어쓰기 없는 일본어·중국어를 낱말로 나눈다(lib/core/content/word_split.dart).
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "parrokit/word_split")
            .setMethodCallHandler { call, result ->
                val text = call.argument<String>("text")
                if (call.method != "split" || text == null) {
                    result.notImplemented()
                } else {
                    result.success(splitWords(text, call.argument<String>("language")))
                }
            }
        // 옛 한국어 글자표(CP949)로 적힌 자막 파일을 읽는다
        // (lib/features/content-studio/captioning/data/services/subtitle_file_reader.dart).
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "parrokit/korean_text")
            .setMethodCallHandler { call, result ->
                val bytes = call.arguments as? ByteArray
                if (call.method != "decode" || bytes == null) {
                    result.notImplemented()
                } else {
                    result.success(String(bytes, Charset.forName("windows-949")))
                }
            }
        // 휴대폰 설정의 이 앱 알림 화면을 연다(안드로이드 점검 99번, 12-21).
        // 아이폰은 'app-settings:' 주소로 열지만 안드로이드엔 그런 주소가 없어
        // '휴대폰 설정 열기'가 아무것도 못 열었다. 다트 쪽은
        // lib/core/shared/utils/system_settings.dart.
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "parrokit/system_settings")
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "openNotificationSettings" -> result.success(openNotificationSettings())
                    // 마이크 권한을 거절한 사람이 따라 말하기에서 바로 켤 수 있게
                    // 이 앱의 설정 화면(권한)을 연다(손님 눈 목록 7 '소', 12-24).
                    "openAppSettings" -> result.success(openAppSettings())
                    // 배우는 언어의 음성이 없는 폰에서 그 음성을 받는 화면을 연다
                    // (손님 눈 목록 43 '터3', 12-27).
                    "openVoiceDownload" -> result.success(openVoiceDownload())
                    else -> result.notImplemented()
                }
            }
    }

    private fun splitWords(text: String, language: String?): List<String> {
        val locale = if (language == "ja") Locale.JAPANESE else Locale.CHINESE
        val breaks = BreakIterator.getWordInstance(locale)
        breaks.setText(text)
        val words = mutableListOf<String>()
        var start = breaks.first()
        var end = breaks.next()
        while (end != BreakIterator.DONE) {
            words.add(text.substring(start, end))
            start = end
            end = breaks.next()
        }
        return words
    }

    private fun openAppSettings(): Boolean = openFirst(appDetails())

    private fun appDetails() = Intent(
        Settings.ACTION_APPLICATION_DETAILS_SETTINGS,
        Uri.fromParts("package", packageName, null),
    )

    /** 읽어 주는 엔진(삼성·구글 등)이 음성을 받는 화면. 없으면 음성 설정 화면. */
    private fun openVoiceDownload(): Boolean {
        val engine = Settings.Secure.getString(contentResolver, Settings.Secure.TTS_DEFAULT_SYNTH)
        val download = Intent(TextToSpeech.Engine.ACTION_INSTALL_TTS_DATA)
        if (!engine.isNullOrEmpty()) download.setPackage(engine)
        return openFirst(download, Intent("com.android.settings.TTS_SETTINGS"))
    }

    private fun openNotificationSettings(): Boolean {
        val details = appDetails()
        val notifications = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            Intent(Settings.ACTION_APP_NOTIFICATION_SETTINGS)
                .putExtra(Settings.EXTRA_APP_PACKAGE, packageName)
        } else {
            details
        }
        return openFirst(notifications, details)
    }

    /** 앞에서부터 열리는 화면 하나를 연다. 하나도 못 열면 false. */
    private fun openFirst(vararg screens: Intent): Boolean {
        for (screen in screens) {
            try {
                startActivity(screen)
                return true
            } catch (e: Exception) {
                // 다음 화면으로 넘어간다.
            }
        }
        return false
    }
}
