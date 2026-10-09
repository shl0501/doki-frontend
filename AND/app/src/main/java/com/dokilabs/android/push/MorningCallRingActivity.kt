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
 * 여기서는 **울리고 거절만** 한다. '수신'을 누르면 잠금을 풀게 한 뒤 MainActivity 로 넘겨
 * 거기서 수락·통화 연결을 한다 — 통화(음성 세션·화면 전환)는 MainActivity 만 갖고 있고,
 * 잠금을 풀지 않은 채 통화 화면이 뜨면 잠금 화면 위로 앱 전체가 열린다.
 *
 * 소리·진동은 알림(FLAG_INSISTENT)이 계속 내고 있으므로 이 화면은 진동하지 않는다.
 */
class MorningCallRingActivity : ComponentActivity() {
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
                    onAccepted = { _, _ -> },
                    onClose = {
                        MorningCallNotifications.cancel(this, payload.occurrenceId)
                        MorningCallInbox.finish(payload.occurrenceId)
                        finish()
                    },
                    vibrate = false,
                    onAnswer = { answer(payload) },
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
