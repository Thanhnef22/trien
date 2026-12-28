package com.trien.app

import io.flutter.embedding.android.FlutterActivity

/** Back ở màn hình chính chỉ ẩn app. Nếu activity bị đóng, việc ghi buổi tập dừng theo. */
class MainActivity : FlutterActivity() {
    override fun popSystemNavigator(): Boolean = moveTaskToBack(true)

    // Từ Android 13, nếu nhường Back cho hệ thống thì hệ thống tự đóng activity.
    override fun setFrameworkHandlesBack(frameworkHandlesBack: Boolean) =
        super.setFrameworkHandlesBack(true)
}
