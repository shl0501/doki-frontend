package com.dokilabs.android.push

import android.content.Context
import android.util.Log
import androidx.core.app.NotificationManagerCompat
import com.dokilabs.android.network.DokiApiClient
import com.dokilabs.android.network.DokiSession
import com.google.firebase.messaging.FirebaseMessaging
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.channels.Channel
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.launch
import org.json.JSONObject
import java.util.UUID

/** 토큰 등록과 로그아웃 해제를 한 큐로 직렬화한다. 요청에는 당시 Bearer를 고정한다. */
object PushRegistration {
    private data class Request(val bearer: String, val token: String, val remove: Boolean)
    private data class PermissionRequest(val bearer: String, val installationId: String, val status: String?, val remove: Boolean)
    private val queue = Channel<Request>(Channel.UNLIMITED)
    private val permissionQueue = Channel<PermissionRequest>(Channel.UNLIMITED)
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
        scope.launch {
            for (request in permissionQueue) {
                val client = DokiApiClient(tokenProvider = { request.bearer })
                val body = JSONObject().put("installation_id", request.installationId)
                if (!request.remove) body.put("platform", "android").put("permission_status", request.status)
                val success = runCatching {
                    if (request.remove) client.delete("/api/v1/me/notification-permission", body.toString())
                    else client.post("/api/v1/me/notification-permission", body.toString())
                }.isSuccess
                if (success && !request.remove) {
                    PushRegistration.context?.getSharedPreferences("notification_permission", Context.MODE_PRIVATE)
                        ?.edit()?.putString("last_status", request.status)
                        ?.putString("last_bearer", request.bearer)
                        ?.putLong("last_sent", System.currentTimeMillis())?.apply()
                }
                if (!success) Log.w("PushRegistration", "Notification permission sync failed")
            }
        }
        refresh()
        reportPermission()
    }

    fun refresh() {
        FirebaseMessaging.getInstance().token.addOnSuccessListener(::newToken)
            .addOnFailureListener { registered.value = false }
        reportPermission()
    }

    @Synchronized fun reportPermission(force: Boolean = false) {
        val app = context ?: return
        val bearer = DokiSession.accessToken ?: return
        val prefs = app.getSharedPreferences("notification_permission", Context.MODE_PRIVATE)
        val id = prefs.getString("installation_id", null) ?: UUID.randomUUID().toString().also {
            prefs.edit().putString("installation_id", it).apply()
        }
        val status = if (NotificationManagerCompat.from(app).areNotificationsEnabled()) "authorized" else "denied"
        val fresh = System.currentTimeMillis() - prefs.getLong("last_sent", 0) < 24 * 60 * 60 * 1000L
        if (!force && fresh && prefs.getString("last_status", null) == status && prefs.getString("last_bearer", null) == bearer) return
        permissionQueue.trySend(PermissionRequest(bearer, id, status, false))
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
        if (previous != null && previous != DokiSession.accessToken) {
            context?.getSharedPreferences("notification_permission", Context.MODE_PRIVATE)
                ?.getString("installation_id", null)?.let { id ->
                    permissionQueue.trySend(PermissionRequest(previous, id, null, true))
                }
        }
        reportPermission(force = true)
    }
}
