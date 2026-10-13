package com.dokilabs.android

import android.content.Intent
import android.graphics.Bitmap
import android.graphics.Rect
import android.os.Bundle
import android.os.SystemClock
import android.util.Log
import android.view.InputDevice
import android.view.MotionEvent
import android.view.accessibility.AccessibilityNodeInfo
import androidx.test.ext.junit.runners.AndroidJUnit4
import androidx.test.platform.app.InstrumentationRegistry
import org.junit.Assert.assertNotNull
import org.junit.Assert.assertNotEquals
import org.junit.Test
import org.junit.runner.RunWith
import java.io.File

/** Uses a disposable emulator guest fixture; it makes no claim about a user's age or account. */
@RunWith(AndroidJUnit4::class)
class GuestNavigationSmokeTest {
    @Test fun guestTextCallWithoutMicrophone() {
        val instrumentation = InstrumentationRegistry.getInstrumentation()
        val context = instrumentation.targetContext
        val prefs = context.getSharedPreferences("dokilabs_session", 0)
        val oldGuest = prefs.getBoolean("guest", false)
        val oldSignedIn = prefs.getBoolean("signedIn", false)
        prefs.edit().putBoolean("guest", true).putBoolean("signedIn", false).commit()
        try {
            val intent = Intent(context, MainActivity::class.java)
                .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_CLEAR_TASK)
            val activity = instrumentation.startActivitySync(intent) as MainActivity
            instrumentation.waitForIdleSync()
            val automation = instrumentation.uiAutomation
            val profile = waitForNode(automation, "Profile", "프로필")
            assertNotNull("Profile action missing", profile)
            generateSequence(profile) { it.parent }.firstOrNull { it.isClickable }
                ?.performAction(AccessibilityNodeInfo.ACTION_CLICK)
            repeat(20) {
                if (find(automation.rootInActiveWindow, "Explore") == null) return@repeat
                SystemClock.sleep(250)
            }
            Log.i("GuestNavigationQA", "profile=${flatten(automation.rootInActiveWindow).take(3000)}")
            org.junit.Assert.assertNull("Profile screen did not open", find(automation.rootInActiveWindow, "Explore"))
            val stageButton = waitForNode(automation, "Become a couple", "여자친구 만들기")
            assertNotNull("Stage action missing", stageButton)
            generateSequence(stageButton) { it.parent }.firstOrNull { it.isClickable }
                ?.performAction(AccessibilityNodeInfo.ACTION_CLICK)
            val stageScreen = waitForNode(automation, "STAGE 1", "Stage 1", "스테이지 도전하기")
            Log.i("GuestNavigationQA", "stage=${flatten(automation.rootInActiveWindow).take(3000)}")
            assertNotNull("Stage picker did not open", stageScreen)
            val challenge = waitForNode(automation, "스테이지 도전하기")
            assertNotNull("Stage challenge action missing", challenge)
            generateSequence(challenge) { it.parent }.firstOrNull { it.isClickable }
                ?.performAction(AccessibilityNodeInfo.ACTION_CLICK)
            val story = waitForNode(automation, "Skip and call", "Skip story and meet", "건너뛰고 통화하기", "이야기 건너뛰고 만나기")
            Log.i("GuestNavigationQA", "story=${flatten(automation.rootInActiveWindow).take(3000)}")
            assertNotNull("Stage story did not open", story)
            generateSequence(story) { it.parent }.firstOrNull { it.isClickable }
                ?.performAction(AccessibilityNodeInfo.ACTION_CLICK)
            val storyTree = flatten(automation.rootInActiveWindow)
            var callTree = storyTree
            repeat(40) {
                if (callTree != storyTree) return@repeat
                SystemClock.sleep(250)
                callTree = flatten(automation.rootInActiveWindow)
            }
            Log.i("GuestNavigationQA", "call-entry=${callTree.take(3000)}")
            assertNotEquals("Call entry did not change screen", storyTree, callTree)
            val deny = waitForNode(automation, "Don’t allow", "Don't allow", "허용 안 함")
            if (deny != null) {
                generateSequence(deny) { it.parent }.firstOrNull { it.isClickable }
                    ?.performAction(AccessibilityNodeInfo.ACTION_CLICK)
            }
            val textOnly = waitForNode(automation, "Start without microphone", "마이크 없이 시작")
            Log.i("GuestNavigationQA", "mic-denied=${flatten(automation.rootInActiveWindow).take(3000)}")
            assertNotNull("Text-only call option missing", textOnly)
            generateSequence(textOnly) { it.parent }.firstOrNull { it.isClickable }
                ?.performAction(AccessibilityNodeInfo.ACTION_CLICK)
            SystemClock.sleep(1500)
            Log.i("GuestNavigationQA", "text-call-entry=${flatten(automation.rootInActiveWindow).take(3000)}")
            var connected = ""
            for (attempt in 0 until 60) {
                connected = flatten(automation.rootInActiveWindow)
                if (connected.contains("Turn mic on") || connected.contains("Turn mic off") ||
                    connected.contains("마이크 켜기") || connected.contains("마이크 끄기")) break
                SystemClock.sleep(500)
            }
            Log.i("GuestNavigationQA", "text-call-result=${connected.take(3000)}")
            org.junit.Assert.assertTrue("Text-only call screen did not open", connected.contains("Turn mic") || connected.contains("마이크 "))
            SystemClock.sleep(1500)
            Log.i("GuestNavigationQA", "text-call-settled=${flatten(automation.rootInActiveWindow).take(3000)}")
            org.junit.Assert.assertNull("Call start failed after opening", find(automation.rootInActiveWindow, "Couldn't start the call"))
            val screenshot = automation.takeScreenshot()
            if (screenshot != null) {
                val output = File(requireNotNull(context.getExternalFilesDir(null)), "qa-text-call.png")
                output.outputStream().use { screenshot.compress(Bitmap.CompressFormat.PNG, 100, it) }
            }
            val editor = findEditable(automation.rootInActiveWindow)
            assertNotNull("Text message input missing", editor)
            val message = "안녕, 만나서 반가워."
            val arguments = Bundle().apply {
                putCharSequence(AccessibilityNodeInfo.ACTION_ARGUMENT_SET_TEXT_CHARSEQUENCE, message)
            }
            org.junit.Assert.assertTrue("Could not enter text message", editor!!.performAction(AccessibilityNodeInfo.ACTION_SET_TEXT, arguments))
            Log.i("GuestNavigationQA", "text-entered=${flatten(automation.rootInActiveWindow).take(3000)}")
            var sendButton: AccessibilityNodeInfo? = null
            for (attempt in 0 until 30) {
                val send = find(automation.rootInActiveWindow, "전송") ?: find(automation.rootInActiveWindow, "Send")
                sendButton = generateSequence(send) { it.parent }.firstOrNull { it.isClickable && it.isEnabled }
                if (sendButton != null) break
                SystemClock.sleep(250)
            }
            Log.i("GuestNavigationQA", "send-ready=${flatten(automation.rootInActiveWindow).take(3000)}")
            assertNotNull("Send button not clickable", sendButton)
            val bounds = Rect().also { sendButton!!.getBoundsInScreen(it) }
            Log.i("GuestNavigationQA", "send-bounds=$bounds")
            val downTime = SystemClock.uptimeMillis()
            val down = MotionEvent.obtain(downTime, downTime, MotionEvent.ACTION_DOWN, bounds.exactCenterX(), bounds.exactCenterY(), 0)
            val up = MotionEvent.obtain(downTime, downTime + 80, MotionEvent.ACTION_UP, bounds.exactCenterX(), bounds.exactCenterY(), 0)
            down.source = InputDevice.SOURCE_TOUCHSCREEN
            up.source = InputDevice.SOURCE_TOUCHSCREEN
            automation.injectInputEvent(down, true)
            automation.injectInputEvent(up, true)
            down.recycle()
            up.recycle()
            SystemClock.sleep(2500)
            Log.i("GuestNavigationQA", "text-call-sent=${flatten(automation.rootInActiveWindow).take(3000)}")
            val turnAdvanced = find(automation.rootInActiveWindow, "1/10") != null
            if (!turnAdvanced) {
                val error = waitForNode(automation,
                    "Couldn't create a reply. Please try again later.",
                    "답변을 만들지 못했어요. 잠시 후 다시 시도해 주세요.",
                    "Couldn't get a response. Check your connection and try again.",
                    "응답을 받지 못했어요. 연결을 확인하고 다시 시도해 주세요.")
                assertNotNull("Neither a reply nor a visible failure appeared", error)
                assertNotNull("Failed turn was not refunded", waitForNode(automation, "0/10"))
                assertNotNull("Failed message was not kept in the editor", waitForNode(automation, message))
                Log.i("GuestNavigationQA", "turn-outcome=provider-error-refunded")
            } else {
                Log.i("GuestNavigationQA", "turn-outcome=sent")
            }
            automation.takeScreenshot()?.let { outcome ->
                val output = File(requireNotNull(context.getExternalFilesDir(null)), "qa-text-call-outcome.png")
                output.outputStream().use { outcome.compress(Bitmap.CompressFormat.PNG, 100, it) }
            }
            org.junit.Assert.assertNotEquals(
                android.content.pm.PackageManager.PERMISSION_GRANTED,
                androidx.core.content.ContextCompat.checkSelfPermission(context, android.Manifest.permission.RECORD_AUDIO),
            )
            activity.finish()
        } finally {
            prefs.edit().putBoolean("guest", oldGuest).putBoolean("signedIn", oldSignedIn).commit()
        }
    }

    @Test fun guestTabsOpenWithoutCrashing() {
        val instrumentation = InstrumentationRegistry.getInstrumentation()
        val context = instrumentation.targetContext
        val prefs = context.getSharedPreferences("dokilabs_session", 0)
        val oldGuest = prefs.getBoolean("guest", false)
        val oldSignedIn = prefs.getBoolean("signedIn", false)
        prefs.edit().putBoolean("guest", true).putBoolean("signedIn", false).commit()
        try {
            val intent = Intent(context, MainActivity::class.java)
                .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_CLEAR_TASK)
            val activity = instrumentation.startActivitySync(intent) as MainActivity
            instrumentation.waitForIdleSync()
            val automation = instrumentation.uiAutomation
            Log.i("GuestNavigationQA", "initial=${flatten(automation.rootInActiveWindow).take(3000)}")
            find(automation.rootInActiveWindow, "OK")?.let { ok ->
                generateSequence(ok) { it.parent }.firstOrNull { it.isClickable }
                    ?.performAction(AccessibilityNodeInfo.ACTION_CLICK)
                instrumentation.waitForIdleSync()
            }
            for ((english, korean) in listOf("Shorts" to "숏츠", "Calls" to "통화", "MY" to "MY", "Explore" to "탐색")) {
                val target = waitForNode(automation, english, korean)
                val before = flatten(automation.rootInActiveWindow)
                Log.i("GuestNavigationQA", "before=$english tree=${before.take(3000)}")
                assertNotNull("Tab missing: $english", target)
                val clickable = generateSequence(target) { it.parent }.firstOrNull { it.isClickable }
                assertNotNull("Tab is not clickable: $english", clickable)
                clickable!!.performAction(AccessibilityNodeInfo.ACTION_CLICK)
                instrumentation.waitForIdleSync()
                var after = flatten(automation.rootInActiveWindow)
                repeat(20) {
                    if (after != before) return@repeat
                    SystemClock.sleep(250)
                    after = flatten(automation.rootInActiveWindow)
                }
                Log.i("GuestNavigationQA", "tab=$english tree=${after.take(3000)}")
                assertNotEquals("Tab did not change screen: $english", before, after)
            }
            activity.finish()
        } finally {
            prefs.edit().putBoolean("guest", oldGuest).putBoolean("signedIn", oldSignedIn).commit()
        }
    }

    private fun waitForNode(automation: android.app.UiAutomation, vararg labels: String): AccessibilityNodeInfo? {
        repeat(20) {
            for (label in labels) find(automation.rootInActiveWindow, label)?.let { return it }
            SystemClock.sleep(250)
        }
        return null
    }

    private fun find(node: AccessibilityNodeInfo?, label: String): AccessibilityNodeInfo? {
        if (node == null) return null
        if (node.text?.toString() == label || node.contentDescription?.toString() == label) return node
        for (i in 0 until node.childCount) find(node.getChild(i), label)?.let { return it }
        return null
    }

    private fun findEditable(node: AccessibilityNodeInfo?): AccessibilityNodeInfo? {
        if (node == null) return null
        if (node.isEditable) return node
        for (i in 0 until node.childCount) findEditable(node.getChild(i))?.let { return it }
        return null
    }

    private fun flatten(node: AccessibilityNodeInfo?): String {
        if (node == null) return ""
        val text = listOfNotNull(node.text, node.contentDescription).joinToString("/")
        return buildString {
            if (text.isNotBlank()) append("[$text]")
            for (i in 0 until node.childCount) append(flatten(node.getChild(i)))
        }
    }
}
