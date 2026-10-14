package com.dokilabs.android.auth

import com.dokilabs.android.data.LocaleStore
import android.content.Context
import com.dokilabs.android.BuildConfig
import com.kakao.sdk.auth.model.OAuthToken
import com.kakao.sdk.common.model.ClientError
import com.kakao.sdk.common.model.ClientErrorCause
import com.kakao.sdk.auth.TokenManagerProvider
import com.kakao.sdk.user.UserApiClient
import kotlin.coroutines.resume
import kotlinx.coroutines.suspendCancellableCoroutine

/**
 * 카카오 로그인 한 번을 코루틴 한 줄로 만든다.
 *
 * 카카오톡이 깔려 있으면 앱으로 보내고(비밀번호를 다시 칠 필요가 없다), 없거나 실패하면
 * 웹 로그인으로 물러선다. **취소는 실패가 아니다** — 사용자가 뒤로 눌러 돌아온 것뿐인데
 * 여기서 웹 로그인을 다시 띄우면 빠져나갈 수 없는 굴레가 된다.
 */
object KakaoLogin {
    /** 키가 없으면 카카오 로그인만 비활성한다. 앱은 정상 실행된다. */
    val isConfigured: Boolean get() = BuildConfig.KAKAO_NATIVE_APP_KEY.isNotBlank()

    sealed interface Result {
        data class Success(val accessToken: String) : Result
        data object Cancelled : Result
        data class Failed(val message: String) : Result
    }

    /**
     * 이미 카카오 세션이 있으면 그 토큰을 돌려준다.
     *
     * 카카오 로그인은 브라우저(또는 카카오톡)를 다녀오는 사이 우리 액티비티가 새로 만들어질
     * 수 있다. 그러면 결과를 기다리던 코루틴이 사라져서, 사용자는 분명히 로그인을 마쳤는데
     * 앱은 아무 일도 없던 것처럼 보인다(그래서 한 번 더 눌러야 했다).
     *
     * 돌아온 뒤 이 함수로 다시 물어보면 그 유실을 메울 수 있다 — SDK 는 토큰을 저장해 두므로
     * 사람이 다시 로그인할 필요가 없다.
     */
    fun storedToken(): String? =
        if (!isConfigured) null
        else TokenManagerProvider.instance.manager.getToken()?.accessToken?.takeIf { it.isNotBlank() }

    /** 로그아웃할 때 카카오 세션도 지운다. 남겨 두면 다음 실행에서 저절로 다시 로그인된다. */
    suspend fun clearSession() {
        if (!isConfigured) return
        runCatching {
            suspendCancellableCoroutine { continuation ->
                UserApiClient.instance.logout { _ -> if (continuation.isActive) continuation.resume(Unit) }
            }
        }
    }

    suspend fun login(context: Context): Result {
        if (!isConfigured) return Failed(LocaleStore.text("카카오 로그인이 설정되지 않았습니다", "Kakao sign-in isn't set up"))
        val client = UserApiClient.instance
        if (client.isKakaoTalkLoginAvailable(context)) {
            val talk = loginWith { callback -> client.loginWithKakaoTalk(context, callback = callback) }
            // 카카오톡에서 취소했으면 거기서 끝낸다. 웹으로 다시 밀면 사용자가 방금 한
            // '그만두기'를 앱이 무시하는 셈이다.
            if (talk is Result.Success || talk is Result.Cancelled) return talk
        }
        return loginWith { callback -> client.loginWithKakaoAccount(context, callback = callback) }
    }

    private suspend fun loginWith(
        start: ((OAuthToken?, Throwable?) -> Unit) -> Unit,
    ): Result = suspendCancellableCoroutine { continuation ->
        start { token, error ->
            val result = when {
                error != null && error is ClientError && error.reason == ClientErrorCause.Cancelled ->
                    Result.Cancelled
                error != null -> Result.Failed(error.message ?: error.toString())
                token != null -> Result.Success(token.accessToken)
                else -> Result.Failed(LocaleStore.text("카카오 로그인에 실패했습니다", "Kakao sign-in failed"))
            }
            if (continuation.isActive) continuation.resume(result)
        }
    }
}

private fun Failed(message: String) = KakaoLogin.Result.Failed(message)
