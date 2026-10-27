package com.dokilabs.android

import android.content.Context
import android.os.Bundle
import com.facebook.FacebookSdk
import com.facebook.appevents.AppEventsConstants
import com.facebook.appevents.AppEventsLogger
import com.google.firebase.analytics.FirebaseAnalytics

/**
 * 사용자가 무엇을 했는지 남긴다. Firebase 콘솔 → Analytics 에서 본다(2026-10-24).
 *
 * 이름은 iOS `Track.swift` 와 같게 둔다 — 두 플랫폼을 한 화면에서 비교하려고. 첫 실행(first_open)·
 * 세션·국가·Play 유입 경로는 SDK 가 알아서 남기므로 여기서 따로 쏘지 않는다.
 *
 * 이름은 영문 소문자·숫자·밑줄 40자 이내, 값은 문자열 100자·숫자만. 개인정보는 넣지 않는다.
 */
object Track {
    private var analytics: FirebaseAnalytics? = null
    private var meta: AppEventsLogger? = null

    fun init(context: Context) {
        if (analytics == null) analytics = FirebaseAnalytics.getInstance(context.applicationContext)
        // 메타 SDK 는 매니페스트(AutoInitEnabled)로 켜진 빌드에서만 초기화돼 있다. 설치·실행은 SDK 가 보내고,
        // 여기서는 광고 최적화에 쓸 가입만 더 보낸다.
        if (meta == null && FacebookSdk.isFullyInitialized()) meta = AppEventsLogger.newLogger(context.applicationContext)
    }

    fun event(name: String, vararg params: Pair<String, Any>) {
        val bundle = Bundle()
        for ((key, value) in params) {
            when (value) {
                is Int -> bundle.putLong(key, value.toLong())
                is Long -> bundle.putLong(key, value)
                is Double -> bundle.putDouble(key, value)
                is Boolean -> bundle.putLong(key, if (value) 1 else 0)
                else -> bundle.putString(key, value.toString().take(100))
            }
        }
        analytics?.logEvent(name, bundle)
    }

    // ---- 가입·로그인. GA 권장 이벤트 이름(sign_up·login)이라 보고서에 바로 잡힌다.

    fun signUp(method: String) {
        event("sign_up", "method" to method)
        meta?.logEvent(
            AppEventsConstants.EVENT_NAME_COMPLETED_REGISTRATION,
            Bundle().apply { putString(AppEventsConstants.EVENT_PARAM_REGISTRATION_METHOD, method) },
        )
    }

    fun login(method: String) = event("login", "method" to method)

    // ---- 통화(핵심 퍼널)

    fun callStart(characterId: String, stage: Int) = event("call_start", "character_id" to characterId, "stage" to stage)

    fun callResult(characterId: String, success: Boolean, stage: Int) =
        event("call_result", "character_id" to characterId, "result" to if (success) "success" else "fail", "stage" to stage)

    // ---- 과금

    fun openPlans(from: String) = event("plans_open", "from" to from)
}
