package com.bull.parrokit

import android.app.Activity
import android.content.Intent
import android.os.Bundle

/** 다른 앱이 '공유'로 보낸 글. 다트가 가져갈 때까지 들고 있는다. */
object SharedText {
    // 책 한 권을 보내도 들고 있지 않게 자른다. 문장은 200자까지라 넉넉하다.
    private const val MAX_LENGTH = 5000

    @Volatile
    private var pending: String? = null

    val waiting: Boolean get() = pending != null

    fun put(text: String) {
        pending = text.take(MAX_LENGTH)
    }

    fun take(): String? = pending.also { pending = null }
}

/**
 * 다른 앱의 공유 목록에서 '패로킷'을 고르면 받는 창(사용자 요청 2026-12-25).
 *
 * 화면은 없다. 글만 받아 두고 원래 앱 화면을 앞으로 부른다. MainActivity가 직접
 * 받으면 공유한 앱(크롬 등)의 묶음 안에 앱 화면이 하나 더 생겨, 원래 화면의 다트
 * 엔진을 빼앗는다(MainActivity의 217번 설명과 같은 일).
 */
class ShareReceiverActivity : Activity() {
    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        try {
            if (intent?.action == Intent.ACTION_SEND) {
                val text = intent.getCharSequenceExtra(Intent.EXTRA_TEXT)?.toString()
                if (!text.isNullOrBlank()) SharedText.put(text)
            }
        } catch (e: RuntimeException) {
            // 남의 앱이 풀 수 없는 것을 담아 보내면 글 없이 앱만 연다.
        }
        // 앱 아이콘을 누른 것과 같은 길. 떠 있으면 그대로 앞으로 오고, 없으면 켜진다.
        packageManager.getLaunchIntentForPackage(packageName)?.let(::startActivity)
        finish()
    }
}
