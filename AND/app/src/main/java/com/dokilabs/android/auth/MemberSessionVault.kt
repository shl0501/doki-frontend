package com.dokilabs.android.auth

import android.content.Context
import android.security.keystore.KeyGenParameterSpec
import android.security.keystore.KeyProperties
import android.util.AtomicFile
import java.io.File
import java.security.KeyStore
import java.util.Base64
import javax.crypto.Cipher
import javax.crypto.KeyGenerator
import javax.crypto.SecretKey
import javax.crypto.spec.GCMParameterSpec
import org.json.JSONObject

/** 계정 토큰은 Android Keystore 키로 암호화하고 백업에서 제외한다. */
class MemberSessionVault(context: Context, name: String = "member_session_v1") {
    private val alias = "dokilabs.$name"
    private val file = AtomicFile(File(context.noBackupFilesDir, "$name.enc"))
    private fun key(): SecretKey {
        val store = KeyStore.getInstance("AndroidKeyStore").apply { load(null) }
        (store.getKey(alias, null) as? SecretKey)?.let { return it }
        return KeyGenerator.getInstance(KeyProperties.KEY_ALGORITHM_AES, "AndroidKeyStore").apply {
            init(KeyGenParameterSpec.Builder(alias, KeyProperties.PURPOSE_ENCRYPT or KeyProperties.PURPOSE_DECRYPT)
                .setBlockModes(KeyProperties.BLOCK_MODE_GCM)
                .setEncryptionPaddings(KeyProperties.ENCRYPTION_PADDING_NONE).build())
        }.generateKey()
    }

    @Synchronized fun save(token: String?) {
        if (token == null) { file.delete(); return }
        val cipher = Cipher.getInstance("AES/GCM/NoPadding")
        cipher.init(Cipher.ENCRYPT_MODE, key())
        val sealed = cipher.doFinal(token.toByteArray(Charsets.UTF_8))
        val stream = file.startWrite()
        try { stream.write(cipher.iv + sealed); file.finishWrite(stream) }
        catch (failure: Exception) { file.failWrite(stream); throw failure }
    }

    @Synchronized fun restore(): String? {
        return runCatching {
            val bytes = file.readFully()
            require(bytes.size > 28)
            val cipher = Cipher.getInstance("AES/GCM/NoPadding")
            cipher.init(Cipher.DECRYPT_MODE, key(), GCMParameterSpec(128, bytes.copyOfRange(0, 12)))
            val token = String(cipher.doFinal(bytes.copyOfRange(12, bytes.size)), Charsets.UTF_8)
            // 로컬 exp는 복원 여부만 결정한다. 실제 인증·권한 검증은 모든 요청에서 서버가 한다.
            val payload = JSONObject(String(Base64.getUrlDecoder().decode(token.split('.')[1]), Charsets.UTF_8))
            require(payload.getLong("exp") > System.currentTimeMillis() / 1000 + 30)
            token
        }.getOrElse { file.delete(); null }
    }
}

object MemberSessionPersistence {
    private var vault: MemberSessionVault? = null
    fun initialize(context: Context): String? {
        vault = MemberSessionVault(context)
        return vault?.restore()
    }
    fun save(token: String?) {
        runCatching { vault?.save(token) }.onFailure {
            // 암호화 저장 실패 시 이전 계정의 토큰을 남기지 않는다.
            runCatching { vault?.save(null) }
            android.util.Log.w("MemberSession", "Session persistence unavailable")
        }
    }
}
