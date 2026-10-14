package com.dokilabs.android.push

import com.dokilabs.android.data.LocaleStore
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
    /** 마지막으로 끝난 회차. 잠금 화면 수신 화면(MorningCallRingActivity)이 보고 같이 닫힌다. */
    val finished = MutableStateFlow<Long?>(null)
    private val handled = LinkedHashSet<Long>()
    /** 잠금 화면에서 이미 '수신'을 누른 회차. 앱에서 한 번 더 누르게 하지 않고 바로 수락한다. */
    private var answered: Long? = null
    @Synchronized fun open(payload: MorningCallPayload, answer: Boolean = false) {
        // 잠금 화면에서 '받기'로 이미 수락한 회차는 잠금을 푸는 사이 만료 시각이 지나도 연다.
        // 서버는 수락한 회차의 accept 를 같은 통화로 돌려준다.
        if ((payload.isValid() || answer) && payload.occurrenceId !in handled) {
            pending.value = payload
            if (answer) answered = payload.occurrenceId
        }
    }
    /** [open] 에서 answer=true 로 연 회차면 한 번만 true. */
    @Synchronized fun takeAnswer(id: Long): Boolean = (answered == id).also { if (it) answered = null }
    @Synchronized fun finish(id: Long) {
        handled.add(id)
        if (handled.size > 128) handled.remove(handled.first())
        if (pending.value?.occurrenceId == id) pending.value = null
        if (answered == id) answered = null
        finished.value = id
    }
    @Synchronized fun clear() { pending.value = null; handled.clear(); answered = null }
}

object MorningCallNotifications {
    /**
     * 채널의 진동 패턴은 한 번 만들면 앱이 바꿀 수 없다. 반복 진동 패턴을 넣으면서 새 id 로
     * 옮겼다. 예전 채널(`morning_calls`)은 지운다 — 남아 있으면 설정 화면에 두 개가 보인다.
     */
    const val CHANNEL = "morning_calls_ringing"
    /** 부재중 알림. 울리지 않으므로 울리는 채널과 나눈다 — 사용자가 따로 끌 수 있다. */
    const val MISSED_CHANNEL = "morning_calls_missed"
    private const val LEGACY_CHANNEL = "morning_calls"
    private const val TAG = "morning-call"
    private const val MISSED_TAG = "morning-call-missed"
    fun createChannel(context: Context) {
        val manager = context.getSystemService(NotificationManager::class.java)
        manager.deleteNotificationChannel(LEGACY_CHANNEL)
        manager.createNotificationChannel(
            NotificationChannel(CHANNEL, LocaleStore.text("모닝콜", "Morning call"), NotificationManager.IMPORTANCE_HIGH).apply {
                description = LocaleStore.text("예약한 모닝콜 알림. 받을 때까지 계속 진동해요.", "Alerts for booked wake-up calls. Keeps vibrating until you answer.")
                enableVibration(true)
                vibrationPattern = MorningCallRinging.PATTERN
            }
        )
        manager.createNotificationChannel(
            NotificationChannel(MISSED_CHANNEL, LocaleStore.text("부재중 모닝콜", "Missed wake-up calls"), NotificationManager.IMPORTANCE_DEFAULT).apply {
                description = LocaleStore.text("받지 못한 모닝콜을 알려요.", "Tells you about wake-up calls you missed.")
                setSound(null, null)
                enableVibration(false)
            }
        )
    }
    /**
     * 받지 못하고 만료된 회차. 울리던 알림과 수신 화면(잠금 화면·앱 안)을 걷고 부재중 알림을 남긴다.
     * 같은 회차 id 로 띄워 울리던 알림 자리를 대신한다.
     */
    fun showMissed(context: Context, missed: MorningCallMissed) {
        cancel(context, missed.occurrenceId)
        MorningCallInbox.finish(missed.occurrenceId)
        if (!context.getSharedPreferences("dokilabs_session", Context.MODE_PRIVATE).getBoolean("signedIn", false)) return
        if (Build.VERSION.SDK_INT >= 33 && ContextCompat.checkSelfPermission(context, Manifest.permission.POST_NOTIFICATIONS) != PackageManager.PERMISSION_GRANTED) return
        // 누르면 앱만 연다. 회차는 이미 끝났으니 수신 화면을 열 payload 를 싣지 않는다.
        val open = PendingIntent.getActivity(
            context, missed.occurrenceId.hashCode(),
            Intent(context, MainActivity::class.java).apply {
                flags = Intent.FLAG_ACTIVITY_CLEAR_TOP or Intent.FLAG_ACTIVITY_SINGLE_TOP
                data = Uri.parse("dokilabs://morning-call-missed/${missed.occurrenceId}")
            },
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
        )
        context.getSystemService(NotificationManager::class.java).notify(MISSED_TAG, missed.occurrenceId.hashCode(),
            NotificationCompat.Builder(context, MISSED_CHANNEL)
                .setSmallIcon(R.drawable.ic_notification)
                .setColor(ContextCompat.getColor(context, R.color.notification_accent))
                .setContentTitle(missed.title)
                .setContentText(missed.body)
                .setContentIntent(open).setAutoCancel(true)
                .setCategory(NotificationCompat.CATEGORY_MISSED_CALL)
                .setVisibility(NotificationCompat.VISIBILITY_PRIVATE)
                .setSilent(true)
                .build())
    }
    fun show(context: Context, payload: MorningCallPayload) {
        if (!payload.isValid()) return
        // 로그아웃한 기기는 이전 소유자의 알림을 표시하지 않는다.
        if (!context.getSharedPreferences("dokilabs_session", Context.MODE_PRIVATE).getBoolean("signedIn", false)) return
        if (Build.VERSION.SDK_INT >= 33 && ContextCompat.checkSelfPermission(context, Manifest.permission.POST_NOTIFICATIONS) != PackageManager.PERMISSION_GRANTED) return
        val open = PendingIntent.getActivity(context, 0, mainIntent(context, payload), PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE)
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
        // 잠금 화면이면 수신 화면을 바로 띄운다(전화처럼). Android 14+ 에서 사용자가 이 권한을
        // 끈 경우엔 걸지 않는다 — 그때는 지금처럼 계속 울리는 알림만 남는다.
        val ring = if (canUseFullScreenIntent(context)) PendingIntent.getActivity(
            context, id, MorningCallRingActivity.intent(context, payload),
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
        ) else null
        manager.notify(TAG, id, NotificationCompat.Builder(context, CHANNEL)
            .setSmallIcon(R.drawable.ic_notification)
            .setLargeIcon(BitmapFactory.decodeResource(context.resources, R.drawable.ping_launcher_artwork,
                BitmapFactory.Options().apply { inSampleSize = 8 }))
            .setColor(ContextCompat.getColor(context, R.color.notification_accent))
            .setContentTitle(LocaleStore.text("모닝콜이 도착했어요", "Your wake-up call is here"))
            .setContentText(LocaleStore.text("열어서 전화를 받아 주세요.", "Open to answer the call."))
            .setContentIntent(open).setAutoCancel(false).setOngoing(true).setOnlyAlertOnce(true)
            .setPriority(NotificationCompat.PRIORITY_HIGH)
            .setCategory(NotificationCompat.CATEGORY_CALL)
            .setVisibility(NotificationCompat.VISIBILITY_PRIVATE)
            .setVibrate(MorningCallRinging.PATTERN)
            .apply { ring?.let { setFullScreenIntent(it, true) } }
            .setTimeoutAfter(Duration.between(java.time.Instant.now(), payload.expiresAt).toMillis().coerceAtLeast(1))
            .addAction(0, LocaleStore.text("열기", "Open"), open).build()
            // 받을 때까지 소리·진동을 되풀이한다(전화 벨처럼). 사용자가 열거나(openIntent 가 cancel)
            // 만료(setTimeoutAfter)되면 알림과 함께 멈춘다.
            .apply { flags = flags or Notification.FLAG_INSISTENT })
    }
    /** Android 14 부터 full-screen intent 는 사용자가 끌 수 있는 특별 권한이다. 13 이하는 매니페스트 선언만으로 된다. */
    fun canUseFullScreenIntent(context: Context): Boolean =
        Build.VERSION.SDK_INT < 34 || context.getSystemService(NotificationManager::class.java).canUseFullScreenIntent()

    /** 사용자가 '잠금 화면에 수신 화면 띄우기'를 켜는 시스템 설정 화면. Android 14+ 전용. */
    fun fullScreenSettingsIntent(context: Context): Intent? =
        if (Build.VERSION.SDK_INT >= 34) Intent(android.provider.Settings.ACTION_MANAGE_APP_USE_FULL_SCREEN_INTENT)
            .setData(Uri.parse("package:${context.packageName}")) else null

    /** 알림·잠금 화면에서 MainActivity 를 여는 intent. answer=true 면 열자마자 수락한다. */
    fun mainIntent(context: Context, payload: MorningCallPayload, answer: Boolean = false): Intent =
        Intent(context, MainActivity::class.java).apply {
            flags = Intent.FLAG_ACTIVITY_CLEAR_TOP or Intent.FLAG_ACTIVITY_SINGLE_TOP
            if (answer) flags = flags or Intent.FLAG_ACTIVITY_NEW_TASK
            data = Uri.parse("dokilabs://morning-call/${payload.occurrenceId}")
            putExtra("type", "morning_call")
            putExtra("occurrence_id", payload.occurrenceId.toString())
            putExtra("character_id", payload.characterId)
            putExtra("expires_at", payload.expiresAt.toString())
            if (answer) putExtra(EXTRA_ANSWER, true)
        }

    private const val EXTRA_ANSWER = "morning_call_answer"

    fun cancel(context: Context, id: Long) { context.getSystemService(NotificationManager::class.java).cancel(TAG, id.hashCode()) }
    fun cancelAll(context: Context) {
        val manager = context.getSystemService(NotificationManager::class.java)
        manager.activeNotifications.filter { it.tag == TAG }.forEach { manager.cancel(it.tag, it.id) }
    }
    fun openIntent(context: Context, intent: Intent?) {
        val extras = intent?.extras ?: return
        val data = listOf("type", "occurrence_id", "character_id", "expires_at").associateWith { extras.getString(it).orEmpty() }
        val payload = MorningCallPayload.parse(data) ?: return
        val answer = extras.getBoolean(EXTRA_ANSWER, false)
        cancel(context, payload.occurrenceId)
        MorningCallInbox.open(payload, answer)
        (data.keys + EXTRA_ANSWER).forEach(intent::removeExtra)
    }
}

class MorningCallMessagingService : FirebaseMessagingService() {
    override fun onNewToken(token: String) { PushRegistration.newToken(token) }
    override fun onMessageReceived(message: RemoteMessage) {
        MorningCallPayload.parse(message.data)?.let { MorningCallNotifications.show(this, it) }
        MorningCallMissed.parse(message.data)?.let { MorningCallNotifications.showMissed(this, it) }
    }
}
