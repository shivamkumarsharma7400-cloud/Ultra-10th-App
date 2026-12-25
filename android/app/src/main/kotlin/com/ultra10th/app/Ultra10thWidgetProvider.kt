package com.ultra10th.app

import android.app.PendingIntent
import android.appwidget.AppWidgetManager
import android.appwidget.AppWidgetProvider
import android.content.ComponentName
import android.content.Context
import android.content.Intent
import android.view.View
import android.widget.RemoteViews
import java.util.Calendar
import java.util.concurrent.TimeUnit

class Ultra10thWidgetProvider : AppWidgetProvider() {

    override fun onUpdate(
        context: Context,
        appWidgetManager: AppWidgetManager,
        appWidgetIds: IntArray
    ) {
        for (appWidgetId in appWidgetIds) {
            updateAppWidget(context, appWidgetManager, appWidgetId)
        }
    }

    companion object {
        const val PREFS_NAME = "ultra10th_widget_prefs"
        const val KEY_EXAM_DATE = "exam_date"
        const val KEY_NOTICE_TITLE = "notice_title"
        const val KEY_NOTICE_BODY = "notice_body"

        fun updateAllWidgets(context: Context) {
            val manager = AppWidgetManager.getInstance(context)
            val ids = manager.getAppWidgetIds(
                ComponentName(context, Ultra10thWidgetProvider::class.java)
            )
            for (id in ids) {
                updateAppWidget(context, manager, id)
            }
        }

        private fun calculateDaysRemaining(examDate: String?): Int? {
            if (examDate.isNullOrBlank()) return null
            val parts = examDate.trim().split("-")
            if (parts.size != 3) return null
            val year = parts[0].toIntOrNull() ?: return null
            val month = parts[1].toIntOrNull() ?: return null
            val day = parts[2].toIntOrNull() ?: return null

            val today = Calendar.getInstance().apply {
                set(Calendar.HOUR_OF_DAY, 0)
                set(Calendar.MINUTE, 0)
                set(Calendar.SECOND, 0)
                set(Calendar.MILLISECOND, 0)
            }
            val target = Calendar.getInstance().apply {
                set(Calendar.YEAR, year)
                set(Calendar.MONTH, month - 1)
                set(Calendar.DAY_OF_MONTH, day)
                set(Calendar.HOUR_OF_DAY, 0)
                set(Calendar.MINUTE, 0)
                set(Calendar.SECOND, 0)
                set(Calendar.MILLISECOND, 0)
            }
            val diffMs = target.timeInMillis - today.timeInMillis
            return TimeUnit.MILLISECONDS.toDays(diffMs).toInt()
        }

        fun updateAppWidget(
            context: Context,
            appWidgetManager: AppWidgetManager,
            appWidgetId: Int
        ) {
            val prefs = context.getSharedPreferences(PREFS_NAME, Context.MODE_PRIVATE)
            val examDate = prefs.getString(KEY_EXAM_DATE, null)
            val noticeTitle = prefs.getString(KEY_NOTICE_TITLE, null)?.trim()
            val noticeBody = prefs.getString(KEY_NOTICE_BODY, null)?.trim()

            val views = RemoteViews(context.packageName, R.layout.ultra10th_widget)

            // Notice Board text
            views.setTextViewText(
                R.id.widget_notice_title,
                if (!noticeTitle.isNullOrEmpty()) noticeTitle else "No new notices yet."
            )
            if (!noticeBody.isNullOrEmpty()) {
                views.setTextViewText(R.id.widget_notice_body, noticeBody)
                views.setViewVisibility(R.id.widget_notice_body, View.VISIBLE)
            } else {
                views.setTextViewText(R.id.widget_notice_body, "Tap to open Ultra 10th")
                views.setViewVisibility(R.id.widget_notice_body, View.VISIBLE)
            }

            // Countdown circle
            val days = calculateDaysRemaining(examDate)
            when {
                days == null -> {
                    views.setTextViewText(R.id.widget_days_count, "--")
                    views.setTextViewText(R.id.widget_days_label, "Remaining Day")
                }
                days <= 0 -> {
                    views.setTextViewText(R.id.widget_days_count, "0")
                    views.setTextViewText(
                        R.id.widget_days_label,
                        if (days == 0) "Exam Today!" else "Started"
                    )
                }
                else -> {
                    views.setTextViewText(R.id.widget_days_count, days.toString())
                    views.setTextViewText(
                        R.id.widget_days_label,
                        if (days == 1) "Remaining Day" else "Remaining Days"
                    )
                }
            }

            // Tap widget to launch Ultra 10th app
            val intent = Intent(context, MainActivity::class.java).apply {
                flags = Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_CLEAR_TOP
            }
            val pendingIntent = PendingIntent.getActivity(
                context,
                0,
                intent,
                PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
            )
            views.setOnClickPendingIntent(R.id.widget_root, pendingIntent)

            appWidgetManager.updateAppWidget(appWidgetId, views)
        }
    }
}
