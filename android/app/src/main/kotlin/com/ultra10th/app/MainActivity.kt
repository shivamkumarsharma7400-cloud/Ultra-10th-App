package com.ultra10th.app

import android.appwidget.AppWidgetManager
import android.content.ComponentName
import android.content.Context
import android.os.Build
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
    private val channelName = "com.ultra10th.app/widget"

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, channelName)
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "updateWidget" -> {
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
                    }

                    "hasWidget" -> {
                        result.success(Ultra10thWidgetProvider.hasInstalledWidget(applicationContext))
                    }

                    "requestPinWidget" -> {
                        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
                            val manager = AppWidgetManager.getInstance(applicationContext)
                            if (manager.isRequestPinAppWidgetSupported) {
                                val provider = ComponentName(
                                    applicationContext,
                                    Ultra10thWidgetProvider::class.java
                                )
                                val pinned = manager.requestPinAppWidget(provider, null, null)
                                result.success(pinned)
                            } else {
                                result.success(false)
                            }
                        } else {
                            result.success(false)
                        }
                    }

                    else -> result.notImplemented()
                }
            }
    }
}
