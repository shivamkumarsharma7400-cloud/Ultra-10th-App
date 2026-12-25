package com.ultra10th.app

import android.app.PendingIntent
import android.appwidget.AppWidgetManager
import android.appwidget.AppWidgetProvider
import android.content.ComponentName
import android.content.Context
import android.content.Intent
import android.graphics.Bitmap
import android.graphics.BitmapFactory
import android.graphics.Canvas
import android.graphics.Color
import android.graphics.Paint
import android.graphics.PorterDuff
import android.graphics.PorterDuffXfermode
import android.graphics.Rect
import android.graphics.RectF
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

        fun hasInstalledWidget(context: Context): Boolean {
            val manager = AppWidgetManager.getInstance(context)
            val ids = manager.getAppWidgetIds(
                ComponentName(context, Ultra10thWidgetProvider::class.java)
            )
            return ids.isNotEmpty()
        }

        fun updateAllWidgets(context: Context) {
            val manager = AppWidgetManager.getInstance(context)
            val ids = manager.getAppWidgetIds(
                ComponentName(context, Ultra10thWidgetProvider::class.java)
            )
            for (id in ids) {
                updateAppWidget(context, manager, id)
            }
        }

        private fun getCircularLogo(context: Context): Bitmap? {
            return try {
                val src = BitmapFactory.decodeResource(context.resources, R.drawable.ultra_10th_logo)
                    ?: return null
                val size = minOf(src.width, src.height)
                val target = 96
                val output = Bitmap.createBitmap(target, target, Bitmap.Config.ARGB_8888)
                val canvas = Canvas(output)
                val paint = Paint(Paint.ANTI_ALIAS_FLAG)
                val radius = target / 2f
                canvas.drawCircle(radius, radius, radius, paint)
                paint.xfermode = PorterDuffXfermode(PorterDuff.Mode.SRC_IN)
                val left = (src.width - size) / 2
                val top = (src.height - size) / 2
                val srcRect = Rect(left, top, left + size, top + size)
                val dstRect = Rect(0, 0, target, target)
                canvas.drawBitmap(src, srcRect, dstRect, paint)
                output
            } catch (_: Exception) {
                null
            }
        }

        /**
         * Renders the exact semi-circular rounded progress arc gauge matching the reference image.
         */
        private fun createArcGaugeBitmap(daysRemaining: Int?): Bitmap {
            val width = 324
            val height = 282
            val bitmap = Bitmap.createBitmap(width, height, Bitmap.Config.ARGB_8888)
            val canvas = Canvas(bitmap)

            val strokeWidth = 30f
            val pad = strokeWidth / 2f + 16f
            val diameter = minOf(width, height) - pad * 2f + 12f
            val cx = width / 2f
            val cy = height / 2f + 22f
            val radius = diameter / 2f
            val oval = RectF(cx - radius, cy - radius, cx + radius, cy + radius)

            val startAngle = 148f
            val totalSweep = 244f

            val trackPaint = Paint(Paint.ANTI_ALIAS_FLAG).apply {
                color = Color.parseColor("#ECECEE")
                style = Paint.Style.STROKE
                this.strokeWidth = strokeWidth
                strokeCap = Paint.Cap.ROUND
            }
            canvas.drawArc(oval, startAngle, totalSweep, false, trackPaint)

            val progress = when {
                daysRemaining == null -> 0.25f
                daysRemaining <= 0 -> 1.0f
                else -> {
                    val elapsedFraction = 1f - (daysRemaining.coerceIn(0, 365) / 365f)
                    elapsedFraction.coerceIn(0.18f, 0.96f)
                }
            }

            val progressPaint = Paint(Paint.ANTI_ALIAS_FLAG).apply {
                color = Color.parseColor("#1E1E24")
                style = Paint.Style.STROKE
                this.strokeWidth = strokeWidth
                strokeCap = Paint.Cap.ROUND
            }
            canvas.drawArc(oval, startAngle, totalSweep * progress, false, progressPaint)

            return bitmap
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

            // Circular Ultra 10th logo
            val logo = getCircularLogo(context)
            if (logo != null) {
                views.setImageViewBitmap(R.id.widget_logo, logo)
            }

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

            // Semi-circular countdown arc gauge
            val days = calculateDaysRemaining(examDate)
            views.setImageViewBitmap(R.id.widget_arc_gauge, createArcGaugeBitmap(days))

            when {
                days == null -> {
                    views.setTextViewText(R.id.widget_days_count, "--")
                    views.setTextViewText(R.id.widget_days_label, "Days Left")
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
                        if (days == 1) "Day Left" else "Days Left"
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
