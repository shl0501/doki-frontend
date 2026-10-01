package com.dokilabs.android.auth

import androidx.test.ext.junit.runners.AndroidJUnit4
import androidx.test.platform.app.InstrumentationRegistry
import java.io.File
import java.util.Base64
import java.security.KeyStore
import org.junit.After
import org.junit.Assert.*
import org.junit.Test
import org.junit.runner.RunWith

@RunWith(AndroidJUnit4::class)
class MemberSessionVaultTest {
    private val context = InstrumentationRegistry.getInstrumentation().targetContext
    private val name = "session_vault_instrumentation_test"
    private val file get() = File(context.noBackupFilesDir, "$name.enc")
    private fun token(exp: Long): String = "header." + Base64.getUrlEncoder().withoutPadding()
        .encodeToString("{\"exp\":$exp,\"sub\":\"test-fixture\"}".toByteArray()) + ".test-signature"
    @After fun cleanup() {
        MemberSessionVault(context, name).save(null)
        KeyStore.getInstance("AndroidKeyStore").apply { load(null); deleteEntry("dokilabs.$name") }
    }
    @Test fun survivesNewInstanceWithoutWritingPlaintextAndLogoutDeletesIt() {
        val original = token(System.currentTimeMillis() / 1000 + 3600)
        MemberSessionVault(context, name).save(original)
        assertFalse(file.readBytes().toString(Charsets.UTF_8).contains(original))
        val restarted = MemberSessionVault(context, name)
        assertEquals(original, restarted.restore())
        restarted.save(null)
        assertNull(MemberSessionVault(context, name).restore())
        assertFalse(file.exists())
    }
    @Test fun expiredAndTamperedSessionsAreDiscarded() {
        val vault = MemberSessionVault(context, name)
        vault.save(token(System.currentTimeMillis() / 1000 - 1))
        assertNull(vault.restore())
        vault.save(token(System.currentTimeMillis() / 1000 + 3600))
        val bytes = file.readBytes()
        bytes[bytes.lastIndex] = (bytes.last().toInt() xor 1).toByte()
        file.writeBytes(bytes)
        assertNull(vault.restore())
        assertFalse(file.exists())
    }
}
