package com.ultra10th.app

import android.content.Context
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
    private val channelName = "com.ultra10th.app/widget"

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, channelName)
            .setMethodCallHandler { call, result ->
                if (call.method == "updateWidget") {
                    val examDate = call.argument<String>("examDate")
                    val noticeTitle = call.argument<String>("noticeTitle")
                    val noticeBody = call.argument<String>("noticeBody")

                    val prefs = getSharedPreferences(
                        Ultra10thWidgetProvider.PREFS_NAME,
                        Context.MODE_PRIVATE
                    )
                    prefs.edit().apply {
                        if (examDate != null) {
                            putString(Ultra10thWidgetProvider.KEY_EXAM_DATE, examDate)
                        }
                        if (noticeTitle != null) {
                            putString(Ultra10thWidgetProvider.KEY_NOTICE_TITLE, noticeTitle)
                        }
                        if (noticeBody != null) {
                            putString(Ultra10thWidgetProvider.KEY_NOTICE_BODY, noticeBody)
                        }
                        apply()
                    }
                    Ultra10thWidgetProvider.updateAllWidgets(applicationContext)
                    result.success(true)
                } else {
                    result.notImplemented()
                }
            }
    }
}
