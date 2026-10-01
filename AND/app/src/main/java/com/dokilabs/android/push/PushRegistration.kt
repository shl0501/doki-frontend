package com.dokilabs.android.push

import android.content.Context
import android.util.Log
import com.dokilabs.android.network.DokiApiClient
import com.dokilabs.android.network.DokiSession
import com.google.firebase.messaging.FirebaseMessaging
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.channels.Channel
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.launch
import org.json.JSONObject

/** 토큰 등록과 로그아웃 해제를 한 큐로 직렬화한다. 요청에는 당시 Bearer를 고정한다. */
object PushRegistration {
    private data class Request(val bearer: String, val token: String, val remove: Boolean)
    private val queue = Channel<Request>(Channel.UNLIMITED)
    private var token: String? = null
    private var context: Context? = null
    val registered = MutableStateFlow(false)

    fun initialize(context: Context, scope: CoroutineScope) {
        this.context = context.applicationContext
        token = context.getSharedPreferences("push_registration", Context.MODE_PRIVATE).getString("token", null)
        MorningCallNotifications.createChannel(context)
        scope.launch {
            for (request in queue) {
                val client = DokiApiClient(tokenProvider = { request.bearer })
                val body = JSONObject().put("token", request.token).put("device_type", "android").toString()
                val success = runCatching {
                    if (request.remove) client.delete("/api/v1/me/push-token", body)
                    else client.post("/api/v1/me/push-token", body)
                }.isSuccess
                if (!request.remove && DokiSession.isMember && DokiSession.accessToken == request.bearer && token == request.token) {
                    registered.value = success
                }
                if (!success) Log.w("PushRegistration", "Push registration sync failed")
            }
        }
        refresh()
    }

    fun refresh() {
        FirebaseMessaging.getInstance().token.addOnSuccessListener(::newToken)
            .addOnFailureListener { registered.value = false }
    }

    @Synchronized fun newToken(value: String) {
        val bearer = DokiSession.accessToken.takeIf { DokiSession.isMember }
        if (value != token) {
            bearer?.let { auth -> token?.let { queue.trySend(Request(auth, it, true)) } }
            registered.value = false
        }
        token = value
        context?.getSharedPreferences("push_registration", Context.MODE_PRIVATE)?.edit()?.putString("token", value)?.apply()
        bearer?.let { queue.trySend(Request(it, value, false)) }
    }

    @Synchronized fun sessionChanged(previous: String?, current: String?) {
        if (previous != current) {
            registered.value = false
            if (previous != null) {
                MorningCallInbox.clear()
                context?.let { MorningCallNotifications.cancelAll(it) }
                token?.let { queue.trySend(Request(previous, it, true)) }
            }
        }
        current?.let { bearer -> token?.let { queue.trySend(Request(bearer, it, false)) } }
    }
}
