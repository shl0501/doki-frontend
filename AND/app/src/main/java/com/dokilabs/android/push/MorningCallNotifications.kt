package com.dokilabs.android.push

import android.Manifest
import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
import android.graphics.BitmapFactory
import android.net.Uri
import android.os.Build
import androidx.core.app.NotificationCompat
import androidx.core.content.ContextCompat
import com.dokilabs.android.MainActivity
import com.dokilabs.android.R
import com.dokilabs.android.data.MorningCallRinging
import com.google.firebase.messaging.FirebaseMessagingService
import com.google.firebase.messaging.RemoteMessage
import kotlinx.coroutines.flow.MutableStateFlow
import java.time.Duration

object MorningCallInbox {
    val pending = MutableStateFlow<MorningCallPayload?>(null)
    private val handled = LinkedHashSet<Long>()
    @Synchronized fun open(payload: MorningCallPayload) {
        if (payload.isValid() && payload.occurrenceId !in handled) pending.value = payload
    }
    @Synchronized fun finish(id: Long) {
        handled.add(id)
        if (handled.size > 128) handled.remove(handled.first())
        if (pending.value?.occurrenceId == id) pending.value = null
    }
    @Synchronized fun clear() { pending.value = null; handled.clear() }
}

object MorningCallNotifications {
    /**
     * 채널의 진동 패턴은 한 번 만들면 앱이 바꿀 수 없다. 반복 진동 패턴을 넣으면서 새 id 로
     * 옮겼다. 예전 채널(`morning_calls`)은 지운다 — 남아 있으면 설정 화면에 두 개가 보인다.
     */
    const val CHANNEL = "morning_calls_ringing"
    private const val LEGACY_CHANNEL = "morning_calls"
    private const val TAG = "morning-call"
    fun createChannel(context: Context) {
        val manager = context.getSystemService(NotificationManager::class.java)
        manager.deleteNotificationChannel(LEGACY_CHANNEL)
        manager.createNotificationChannel(
            NotificationChannel(CHANNEL, "모닝콜", NotificationManager.IMPORTANCE_HIGH).apply {
                description = "예약한 모닝콜 알림. 받을 때까지 계속 진동해요."
                enableVibration(true)
                vibrationPattern = MorningCallRinging.PATTERN
            }
        )
    }
    fun show(context: Context, payload: MorningCallPayload) {
        if (!payload.isValid()) return
        // 로그아웃한 기기는 이전 소유자의 알림을 표시하지 않는다.
        if (!context.getSharedPreferences("dokilabs_session", Context.MODE_PRIVATE).getBoolean("signedIn", false)) return
        if (Build.VERSION.SDK_INT >= 33 && ContextCompat.checkSelfPermission(context, Manifest.permission.POST_NOTIFICATIONS) != PackageManager.PERMISSION_GRANTED) return
        val intent = Intent(context, MainActivity::class.java).apply {
            flags = Intent.FLAG_ACTIVITY_CLEAR_TOP or Intent.FLAG_ACTIVITY_SINGLE_TOP
            data = Uri.parse("dokilabs://morning-call/${payload.occurrenceId}")
            putExtra("type", "morning_call")
            putExtra("occurrence_id", payload.occurrenceId.toString())
            putExtra("character_id", payload.characterId)
            putExtra("expires_at", payload.expiresAt.toString())
        }
        val open = PendingIntent.getActivity(context, 0, intent, PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE)
        val manager = context.getSystemService(NotificationManager::class.java)
        val seen = context.getSharedPreferences("morning_call_seen", Context.MODE_PRIVATE)
        val now = System.currentTimeMillis()
        val identity = payload.occurrenceId.toString()
        if (seen.getLong(identity, 0) > now) return
        val cleanup = seen.edit()
        seen.all.filterValues { (it as? Long ?: 0) <= now }.keys.forEach(cleanup::remove)
        cleanup.putLong(identity, payload.expiresAt.toEpochMilli()).apply()
        val id = payload.occurrenceId.hashCode()
        if (manager.activeNotifications.any { it.tag == TAG && it.id == id }) return
        manager.notify(TAG, id, NotificationCompat.Builder(context, CHANNEL)
            .setSmallIcon(R.drawable.ic_notification)
            .setLargeIcon(BitmapFactory.decodeResource(context.resources, R.drawable.ping_launcher_artwork,
                BitmapFactory.Options().apply { inSampleSize = 8 }))
            .setColor(ContextCompat.getColor(context, R.color.notification_accent))
            .setContentTitle("모닝콜이 도착했어요")
            .setContentText("열어서 전화를 받아 주세요.")
            .setContentIntent(open).setAutoCancel(false).setOngoing(true).setOnlyAlertOnce(true)
            .setPriority(NotificationCompat.PRIORITY_HIGH)
            .setCategory(NotificationCompat.CATEGORY_CALL)
            .setVisibility(NotificationCompat.VISIBILITY_PRIVATE)
            .setVibrate(MorningCallRinging.PATTERN)
            .setTimeoutAfter(Duration.between(java.time.Instant.now(), payload.expiresAt).toMillis().coerceAtLeast(1))
            .addAction(0, "열기", open).build()
            // 받을 때까지 소리·진동을 되풀이한다(전화 벨처럼). 사용자가 열거나(openIntent 가 cancel)
            // 만료(setTimeoutAfter)되면 알림과 함께 멈춘다.
            .apply { flags = flags or Notification.FLAG_INSISTENT })
    }
    fun cancel(context: Context, id: Long) { context.getSystemService(NotificationManager::class.java).cancel(TAG, id.hashCode()) }
    fun cancelAll(context: Context) {
        val manager = context.getSystemService(NotificationManager::class.java)
        manager.activeNotifications.filter { it.tag == TAG }.forEach { manager.cancel(it.tag, it.id) }
    }
    fun openIntent(context: Context, intent: Intent?) {
        val extras = intent?.extras ?: return
        val data = listOf("type", "occurrence_id", "character_id", "expires_at").associateWith { extras.getString(it).orEmpty() }
        val payload = MorningCallPayload.parse(data) ?: return
        cancel(context, payload.occurrenceId)
        MorningCallInbox.open(payload)
        data.keys.forEach(intent::removeExtra)
    }
}

class MorningCallMessagingService : FirebaseMessagingService() {
    override fun onNewToken(token: String) { PushRegistration.newToken(token) }
    override fun onMessageReceived(message: RemoteMessage) {
        MorningCallPayload.parse(message.data)?.let { MorningCallNotifications.show(this, it) }
    }
}
