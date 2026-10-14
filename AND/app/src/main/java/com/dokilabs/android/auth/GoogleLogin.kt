package com.dokilabs.android.auth

import android.content.Context
import android.util.Log
import androidx.credentials.CredentialManager
import androidx.credentials.GetCredentialRequest
import androidx.credentials.exceptions.GetCredentialCancellationException
import androidx.credentials.exceptions.GetCredentialException
import androidx.credentials.exceptions.NoCredentialException
import com.dokilabs.android.BuildConfig
import com.google.android.libraries.identity.googleid.GetSignInWithGoogleOption
import com.dokilabs.android.data.LocaleStore
import kotlinx.coroutines.CancellationException
import com.google.android.libraries.identity.googleid.GoogleIdTokenCredential

/**
 * 구글 로그인 한 번.
 *
 * 계정 고르기는 Credential Manager(시스템 UI)가 맡고, 우리는 받은 ID 토큰만 서버로 넘긴다.
 * 서버는 그 토큰의 `aud` 가 등록된 클라이언트 ID 인지 본다 — 그래서 여기서 넘기는
 * `serverClientId` 는 **웹 클라이언트 ID** 여야 한다. 안드로이드 클라이언트 ID 를 넣으면
 * 토큰은 발급되지만 서버가 audience 불일치로 거절한다.
 */
object GoogleLogin {
    val isConfigured: Boolean get() = BuildConfig.GOOGLE_WEB_CLIENT_ID.isNotBlank()

    sealed interface Result {
        data class Success(val idToken: String) : Result
        data object Cancelled : Result
        data class Failed(val message: String) : Result
    }

    suspend fun login(context: Context): Result {
        if (!isConfigured) return Result.Failed(LocaleStore.text("구글 로그인이 설정되지 않았습니다", "Google sign-in isn't set up"))

        // 명시적인 로그인 버튼은 계정 선택·재인증·계정 추가를 지원하는 전용 흐름을 쓴다.
        val option = GetSignInWithGoogleOption.Builder(BuildConfig.GOOGLE_WEB_CLIENT_ID)
            .build()
        val request = GetCredentialRequest.Builder().addCredentialOption(option).build()

        return try {
            val response = CredentialManager.create(context).getCredential(context, request)
            Result.Success(GoogleIdTokenCredential.createFrom(response.credential.data).idToken)
        } catch (cancelled: GetCredentialCancellationException) {
            // 시트를 내린 것이라 오류로 다루지 않는다.
            Result.Cancelled
        } catch (none: NoCredentialException) {
            // 인증 정보가 없다는 응답만으로 기기에 계정이 없다고 판단할 수 없다.
            Log.w("doki.google", "Google credential unavailable", none)
            Result.Failed(LocaleStore.text(
                "구글 로그인 정보를 가져오지 못했어요. 잠시 후 다시 시도해 주세요. 계속 실패하면 다른 로그인 방법을 이용해 주세요.",
                "Couldn't get your Google sign-in information. Please try again shortly, or use another sign-in method.",
            ))
        } catch (error: GetCredentialException) {
            Log.w("doki.google", "type=${error.type} msg=${error.errorMessage}", error)
            Result.Failed(error.errorMessage?.toString() ?: error.toString())
        } catch (cancelled: CancellationException) {
            throw cancelled
        } catch (error: Exception) {
            Result.Failed(error.message ?: error.toString())
        }
    }
}
