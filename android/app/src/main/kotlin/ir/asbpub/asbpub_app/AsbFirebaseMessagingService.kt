package ir.asbpub.asbpub_app

import android.Manifest
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
import android.os.Build
import androidx.core.app.NotificationCompat
import androidx.core.app.NotificationManagerCompat
import androidx.core.content.ContextCompat
import com.google.firebase.messaging.FirebaseMessagingService
import com.google.firebase.messaging.RemoteMessage

class AsbFirebaseMessagingService : FirebaseMessagingService() {
    companion object {
        const val CHANNEL_ID = "asb_notifications"
        const val EXTRA_PUSH_LINK = "asb_push_link"
        private const val PREFS_NAME = "asb_push_badge_prefs"
        private const val KEY_UNREAD_COUNT = "unread_count"

        fun ensureChannel(context: Context) {
            if (Build.VERSION.SDK_INT < Build.VERSION_CODES.O) return
            val manager = context.getSystemService(NotificationManager::class.java) ?: return
            if (manager.getNotificationChannel(CHANNEL_ID) != null) return
            val channel = NotificationChannel(
                CHANNEL_ID,
                "اعلان‌های نشر اسب",
                NotificationManager.IMPORTANCE_HIGH,
            ).apply {
                description = "اطلاع‌رسانی آثار تازه، پاسخ دیدگاه‌ها و خبرهای نشر اسب"
                setShowBadge(true)
            }
            manager.createNotificationChannel(channel)
        }

        fun incrementUnreadCount(context: Context): Int {
            val prefs = context.getSharedPreferences(PREFS_NAME, Context.MODE_PRIVATE)
            val next = (prefs.getInt(KEY_UNREAD_COUNT, 0) + 1).coerceAtMost(99)
            prefs.edit().putInt(KEY_UNREAD_COUNT, next).apply()
            return next
        }

        fun setUnreadCount(context: Context, count: Int) {
            val prefs = context.getSharedPreferences(PREFS_NAME, Context.MODE_PRIVATE)
            prefs.edit().putInt(KEY_UNREAD_COUNT, count.coerceIn(0, 99)).apply()
        }
    }

    override fun onNewToken(token: String) {
        super.onNewToken(token)
        MainActivity.onFcmTokenRefresh(token)
    }

    override fun onMessageReceived(message: RemoteMessage) {
        super.onMessageReceived(message)
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU &&
            ContextCompat.checkSelfPermission(this, Manifest.permission.POST_NOTIFICATIONS) !=
            PackageManager.PERMISSION_GRANTED
        ) {
            return
        }

        val title = message.notification?.title?.takeIf { it.isNotBlank() }
            ?: message.data["title"]?.takeIf { it.isNotBlank() }
            ?: "نشر اسب"
        val body = message.notification?.body?.takeIf { it.isNotBlank() }
            ?: message.data["body"]
            ?: ""
        val link = (message.data["link"] ?: message.data["url"] ?: "").trim()

        ensureChannel(this)

        val tapIntent = Intent(this, MainActivity::class.java).apply {
            flags = Intent.FLAG_ACTIVITY_SINGLE_TOP or Intent.FLAG_ACTIVITY_CLEAR_TOP
            if (link.isNotEmpty()) {
                putExtra(EXTRA_PUSH_LINK, link)
            }
        }
        val reqCode = (message.messageId ?: "${System.currentTimeMillis()}").hashCode()
        val pendingFlags = PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
        val pendingIntent = PendingIntent.getActivity(this, reqCode, tapIntent, pendingFlags)

        val unread = incrementUnreadCount(this)
        val builder = NotificationCompat.Builder(this, CHANNEL_ID)
            .setSmallIcon(R.drawable.ic_stat_asb)
            .setColor(ContextCompat.getColor(this, R.color.notification_accent))
            .setContentTitle(title)
            .setContentText(body)
            .setNumber(unread)
            .setAutoCancel(true)
            .setPriority(NotificationCompat.PRIORITY_HIGH)
            .setContentIntent(pendingIntent)

        if (body.isNotEmpty()) {
            builder.setStyle(NotificationCompat.BigTextStyle().bigText(body))
        }

        NotificationManagerCompat.from(this).notify(reqCode, builder.build())
    }
}
