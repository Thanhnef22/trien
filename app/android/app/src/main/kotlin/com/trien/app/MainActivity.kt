package com.trien.app

import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine

/** Back ở màn hình chính chỉ ẩn app. Nếu activity bị đóng, việc ghi buổi tập dừng theo. */
class MainActivity : FlutterActivity() {
    private var voice: Voice? = null
    private var video: VideoWriter? = null

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        val messenger = flutterEngine.dartExecutor.binaryMessenger
        voice = Voice(applicationContext, messenger)
        video = VideoWriter(messenger)
    }

    override fun cleanUpFlutterEngine(flutterEngine: FlutterEngine) {
        voice?.close()
        video?.close()
        super.cleanUpFlutterEngine(flutterEngine)
    }

    override fun popSystemNavigator(): Boolean = moveTaskToBack(true)

    // Từ Android 13, nếu nhường Back cho hệ thống thì hệ thống tự đóng activity.
    override fun setFrameworkHandlesBack(frameworkHandlesBack: Boolean) =
        super.setFrameworkHandlesBack(true)
}
