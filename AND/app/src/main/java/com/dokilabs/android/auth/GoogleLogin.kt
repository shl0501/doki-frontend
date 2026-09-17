package com.dokilabs.android.auth

import android.content.Context
import android.util.Log
import androidx.credentials.CredentialManager
import androidx.credentials.GetCredentialRequest
import androidx.credentials.exceptions.GetCredentialCancellationException
import androidx.credentials.exceptions.GetCredentialException
import androidx.credentials.exceptions.NoCredentialException
import com.dokilabs.android.BuildConfig
import com.google.android.libraries.identity.googleid.GetGoogleIdOption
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
        /** 이 기기에 쓸 계정이 없다. 범위를 넓혀 다시 물어볼 수 있는 경우다. */
        data object NoAccount : Result
        data class Failed(val message: String) : Result
    }

    suspend fun login(context: Context): Result {
        if (!isConfigured) return Result.Failed("구글 로그인이 설정되지 않았습니다")

        // 먼저 이 앱에 이미 쓰던 계정만 보여 준다 — 하나뿐이면 한 번에 끝난다.
        // 없을 때만 계정 추가까지 열어 다시 묻는다. 첫판부터 전체를 열면 쓰던 계정이
        // 있는 사람도 목록을 훑어야 한다.
        val known = request(context, filterByAuthorizedAccounts = true)
        if (known !is Result.NoAccount) return known
        return request(context, filterByAuthorizedAccounts = false)
    }

    private suspend fun request(context: Context, filterByAuthorizedAccounts: Boolean): Result {
        val option = GetGoogleIdOption.Builder()
            .setServerClientId(BuildConfig.GOOGLE_WEB_CLIENT_ID)
            .setFilterByAuthorizedAccounts(filterByAuthorizedAccounts)
            .setAutoSelectEnabled(false)
            .build()
        val request = GetCredentialRequest.Builder().addCredentialOption(option).build()

        return try {
            val response = CredentialManager.create(context).getCredential(context, request)
            Result.Success(GoogleIdTokenCredential.createFrom(response.credential.data).idToken)
        } catch (cancelled: GetCredentialCancellationException) {
            // 시트를 내린 것이라 오류로 다루지 않는다.
            Result.Cancelled
        } catch (none: NoCredentialException) {
            /*
             * 구글은 두 가지를 같은 예외로 돌려준다: 기기에 계정이 없을 때와,
             * 이 앱의 서명(SHA-1)이 OAuth 클라이언트에 등록되지 않아 요청 자체가
             * 무시될 때다. 화면에는 둘 다 "계정이 없습니다"로 보이므로, 어느 쪽인지는
             * 로그로만 갈린다 — 계정을 넣었는데도 같은 말이 나오면 등록 문제다.
             */
            Log.w("doki.google", "credential 없음 (계정 미등록 or SHA-1 미등록)", none)
            Result.NoAccount
        } catch (error: GetCredentialException) {
            Log.w("doki.google", "type=${error.type} msg=${error.errorMessage}", error)
            Result.Failed(error.errorMessage?.toString() ?: error.toString())
        } catch (error: Throwable) {
            Result.Failed(error.message ?: error.toString())
        }
    }
}
