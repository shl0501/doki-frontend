package com.dokilabs.android.push

import android.app.KeyguardManager
import android.content.Context
import android.content.Intent
import android.net.Uri
import android.os.Build
import android.os.Bundle
import android.view.WindowManager
import androidx.activity.ComponentActivity
import androidx.activity.compose.setContent
import androidx.lifecycle.lifecycleScope
import com.dokilabs.android.MainActivity
import com.dokilabs.android.network.DokiSession
import com.dokilabs.android.ui.DokiTheme
import kotlinx.coroutines.launch

/**
 * 잠금 화면 위에 뜨는 모닝콜 수신 화면. 알림의 full-screen intent 가 연다.
 *
 * '받기'를 누르면 **그 자리에서 서버에 수락을 기록**하고, 잠금을 풀게 한 뒤 MainActivity 로
 * 넘겨 통화를 연결한다 — 통화(음성 세션·화면 전환)는 MainActivity 만 갖고 있다.
 *
 * 수락을 먼저 하는 이유: 잠금을 푸는 사이 받을 수 있는 시간(30초)이 지나면 회차가 만료돼
 * 앱이 그 모닝콜을 버리고, 서버는 부재중을 보냈다. 수락한 회차는 만료되지 않고, 앱에서 다시
 * 수락하면 같은 통화가 돌아온다.
 *
 * 소리·진동은 알림(FLAG_INSISTENT)이 계속 내고 있으므로 이 화면은 진동하지 않는다.
 */
class MorningCallRingActivity : ComponentActivity() {
    /** '받기'로 수락까지 마쳤다. 이후 만료로 닫혀도 회차를 끝내지 않는다(MainActivity 가 이어받는다). */
    private var answered = false

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        showOverLockScreen()
        val payload = payloadFrom(intent)
        val bearer = DokiSession.accessToken.takeIf { DokiSession.isMember }
        if (payload == null || bearer == null) { finish(); return }
        // 앱 쪽(MainActivity)에서 이 회차를 끝냈으면 이 화면도 닫는다.
        lifecycleScope.launch {
            MorningCallInbox.finished.collect { if (it == payload.occurrenceId) finish() }
        }
        setContent {
            DokiTheme {
                MorningCallIncomingDialog(
                    payload = payload,
                    bearer = bearer,
                    onAccepted = { _, _ ->
                        answered = true
                        // 수락했으니 벨을 멈춘다.
                        MorningCallNotifications.cancel(this, payload.occurrenceId)
                        answer(payload)
                    },
                    onClose = {
                        // 수락한 뒤에는 잠금 해제를 기다린다. 여기서 닫으면 잠금 해제 요청도 같이 취소된다.
                        if (!answered) {
                            MorningCallNotifications.cancel(this, payload.occurrenceId)
                            MorningCallInbox.finish(payload.occurrenceId)
                            finish()
                        }
                    },
                    vibrate = false,
                )
            }
        }
    }

    private fun showOverLockScreen() {
        if (Build.VERSION.SDK_INT >= 27) {
            setShowWhenLocked(true)
            setTurnScreenOn(true)
        } else {
            @Suppress("DEPRECATION")
            window.addFlags(WindowManager.LayoutParams.FLAG_SHOW_WHEN_LOCKED or WindowManager.LayoutParams.FLAG_TURN_SCREEN_ON)
        }
        window.addFlags(WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON)
    }

    /** 잠금을 풀고 MainActivity 에서 바로 수락하게 넘긴다. 잠금 해제를 취소하면 계속 울린다. */
    private fun answer(payload: MorningCallPayload) {
        val keyguard = getSystemService(KeyguardManager::class.java)
        if (keyguard?.isKeyguardLocked == true) {
            keyguard.requestDismissKeyguard(this, object : KeyguardManager.KeyguardDismissCallback() {
                override fun onDismissSucceeded() { handOff(payload) }
            })
        } else handOff(payload)
    }

    private fun handOff(payload: MorningCallPayload) {
        startActivity(MorningCallNotifications.mainIntent(this, payload, answer = true))
        finish()
    }

    companion object {
        fun intent(context: Context, payload: MorningCallPayload): Intent =
            Intent(context, MorningCallRingActivity::class.java).apply {
                flags = Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_NO_USER_ACTION
                data = Uri.parse("dokilabs://morning-call-ring/${payload.occurrenceId}")
                putExtra("type", "morning_call")
                putExtra("occurrence_id", payload.occurrenceId.toString())
                putExtra("character_id", payload.characterId)
                putExtra("expires_at", payload.expiresAt.toString())
            }

        private fun payloadFrom(intent: Intent?): MorningCallPayload? {
            val extras = intent?.extras ?: return null
            return MorningCallPayload.parse(
                listOf("type", "occurrence_id", "character_id", "expires_at").associateWith { extras.getString(it).orEmpty() }
            )
        }
    }
}
