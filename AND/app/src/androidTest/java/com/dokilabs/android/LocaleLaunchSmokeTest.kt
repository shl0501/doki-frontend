package com.dokilabs.android

import android.content.Context
import android.content.Intent
import androidx.test.ext.junit.runners.AndroidJUnit4
import androidx.test.platform.app.InstrumentationRegistry
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNotNull
import org.junit.Test
import org.junit.runner.RunWith
import java.io.File
import java.util.Locale

/** Real activity launches with isolated QA locale preferences; never alters login/session data. */
@RunWith(AndroidJUnit4::class)
class LocaleLaunchSmokeTest {
    @Test fun supportedLocalesLaunchAndCapture() {
        val instrumentation = InstrumentationRegistry.getInstrumentation()
        val context = instrumentation.targetContext
        val prefs = context.getSharedPreferences("dokilabs.preferences", Context.MODE_PRIVATE)
        val original = prefs.getString("preferred_locale", null)
        val originalDefault = Locale.getDefault()
        val output = File(context.getExternalFilesDir(null), "qa-locales").apply { mkdirs() }
        try {
            for (tag in listOf("ko-KR", "en-US", "ja-JP", "hi-IN", "es-ES", "zh-HK")) {
                check(prefs.edit().putString("preferred_locale", tag).commit())
                val intent = context.packageManager.getLaunchIntentForPackage(context.packageName)!!
                    .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_CLEAR_TASK)
                val activity = instrumentation.startActivitySync(intent)
                try {
                    instrumentation.waitForIdleSync()
                    assertFalse(activity.isFinishing)
                    val bitmap = instrumentation.uiAutomation.takeScreenshot()
                    assertNotNull(bitmap)
                    File(output, "$tag.png").outputStream().use {
                        check(bitmap.compress(android.graphics.Bitmap.CompressFormat.PNG, 100, it))
                    }
                    bitmap.recycle()
                } finally {
                    activity.finish()
                    instrumentation.waitForIdleSync()
                }
            }
        } finally {
            prefs.edit().apply {
                if (original == null) remove("preferred_locale") else putString("preferred_locale", original)
            }.commit()
            Locale.setDefault(originalDefault)
        }
    }
}
