package com.trien.app

import android.content.Context
import android.media.AudioAttributes
import android.media.AudioFocusRequest
import android.media.AudioManager
import android.os.Build
import android.os.Handler
import android.os.Looper
import android.speech.tts.TextToSpeech
import android.speech.tts.UtteranceProgressListener
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import java.util.Locale

/** Đọc tiếng Việt bằng giọng có sẵn của máy. Nhạc đang phát chỉ nhỏ đi. */
class Voice(private val context: Context, messenger: BinaryMessenger) : MethodChannel.MethodCallHandler {
    private val channel = MethodChannel(messenger, "trien/voice")
    private val audio = context.getSystemService(Context.AUDIO_SERVICE) as AudioManager
    private val attributes = AudioAttributes.Builder()
        .setUsage(AudioAttributes.USAGE_ASSISTANCE_NAVIGATION_GUIDANCE)
        .setContentType(AudioAttributes.CONTENT_TYPE_SPEECH)
        .build()

    private var tts: TextToSpeech? = null
    private var ready: Boolean? = null
    private val waiting = mutableListOf<(Boolean) -> Unit>()

    init {
        channel.setMethodCallHandler(this)
    }

    override fun onMethodCall(call: MethodCall, result: MethodChannel.Result) {
        when (call.method) {
            "available" -> whenReady { result.success(it) }
            "speak" -> {
                val text = call.arguments as String
                whenReady { if (it) speak(text) }
                result.success(null)
            }
            else -> result.notImplemented()
        }
    }

    /** Bộ đọc khởi động mất một lúc, nên chỉ mở khi cần lần đầu. */
    private fun whenReady(action: (Boolean) -> Unit) {
        ready?.let { return action(it) }
        waiting += action
        if (tts != null) return
        // Android có thể báo lỗi ngay trong hàm dựng, lúc `tts` chưa được gán.
        tts = TextToSpeech(context) { status -> Handler(Looper.getMainLooper()).post { opened(status) } }
    }

    private fun opened(status: Int) {
        val engine = tts
        val spoken = status == TextToSpeech.SUCCESS && engine != null &&
            engine.setLanguage(Locale.forLanguageTag("vi-VN")) >= TextToSpeech.LANG_AVAILABLE
        if (spoken) {
            engine!!.setAudioAttributes(attributes)
            engine.setOnUtteranceProgressListener(object : UtteranceProgressListener() {
                override fun onStart(id: String?) = Unit
                override fun onDone(id: String?) = quiet()
                @Deprecated("Android cũ gọi hàm này") override fun onError(id: String?) = quiet()
            })
            ready = true
        } else {
            // Không giữ kết quả: người dùng có thể cài giọng rồi quay lại.
            engine?.shutdown()
            tts = null
        }
        val actions = waiting.toList()
        waiting.clear()
        actions.forEach { it(spoken) }
    }

    private fun speak(text: String) {
        focus(true)
        tts?.speak(text, TextToSpeech.QUEUE_ADD, null, text)
    }

    private fun quiet() {
        if (tts?.isSpeaking != true) focus(false)
    }

    private val request by lazy {
        AudioFocusRequest.Builder(AudioManager.AUDIOFOCUS_GAIN_TRANSIENT_MAY_DUCK)
            .setAudioAttributes(attributes)
            .build()
    }

    @Suppress("DEPRECATION")
    private fun focus(take: Boolean) {
        val modern = Build.VERSION.SDK_INT >= Build.VERSION_CODES.O
        when {
            take && modern -> audio.requestAudioFocus(request)
            take -> audio.requestAudioFocus(null, AudioManager.STREAM_MUSIC, AudioManager.AUDIOFOCUS_GAIN_TRANSIENT_MAY_DUCK)
            modern -> audio.abandonAudioFocusRequest(request)
            else -> audio.abandonAudioFocus(null)
        }
    }

    fun close() {
        channel.setMethodCallHandler(null)
        tts?.shutdown()
        focus(false)
    }
}
