package com.dokilabs.android.call

import android.media.AudioDeviceInfo
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test
import java.nio.ByteBuffer
import java.nio.ByteOrder

class SpeechActivityTest {
    private class Clock { var now = 10_000L }

    private fun activity(clock: Clock) = SpeechActivity(clock = { clock.now })

    @Test fun opensImmediatelyAndClosesAfterHangover() {
        val clock = Clock()
        val speech = activity(clock)
        assertFalse(speech.isSpeaking)
        speech.noteLevel(0.2)
        assertTrue(speech.isSpeaking)
        clock.now += 200
        speech.noteLevel(0.001) // 단어 사이 빈틈
        assertTrue("250ms 여운 안에서는 계속 말하는 중", speech.isSpeaking)
        clock.now += 60
        assertFalse(speech.isSpeaking)
    }

    @Test fun expectSoonHoldsUntilSoundArrivesOrWindowEnds() {
        val clock = Clock()
        val speech = activity(clock)
        speech.expectSoon()
        clock.now += 7_000
        assertTrue("소리가 오기 전에도 8초 동안은 말할 참이다", speech.isSpeaking)
        clock.now += 1_100
        assertFalse(speech.isSpeaking)

        speech.expectSoon()
        clock.now += 100
        speech.noteLevel(0.3)
        clock.now += 300
        assertFalse("소리가 온 뒤로는 소리를 따른다", speech.isSpeaking)
    }

    @Test fun silenceClosesAtOnceForBargeIn() {
        val clock = Clock()
        val speech = activity(clock)
        speech.expectSoon()
        speech.noteLevel(0.5)
        speech.silence()
        assertFalse(speech.isSpeaking)
    }

    @Test fun pcmRmsIsNormalizedAndLeavesBufferPositionAlone() {
        val frames = 480
        val buffer = ByteBuffer.allocateDirect(frames * 2).order(ByteOrder.LITTLE_ENDIAN)
        repeat(frames) { buffer.putShort(16384) } // 0.5 크기의 직류
        buffer.flip()
        assertEquals(0.5, pcm16RmsNormalized(buffer, 1, frames), 0.0001)
        assertEquals(0, buffer.position())

        val silent = ByteBuffer.allocateDirect(frames * 2)
        assertEquals(0.0, pcm16RmsNormalized(silent, 1, frames), 0.0)
        assertEquals(0.0, pcm16RmsNormalized(silent, 1, 0), 0.0)
    }

    @Test fun headsetWinsOverSpeaker() {
        val speaker = AudioDeviceInfo.TYPE_BUILTIN_SPEAKER
        val earpiece = AudioDeviceInfo.TYPE_BUILTIN_EARPIECE
        assertEquals(speaker, preferredCallDeviceType(listOf(earpiece, speaker)))
        assertEquals(AudioDeviceInfo.TYPE_WIRED_HEADSET,
            preferredCallDeviceType(listOf(earpiece, speaker, AudioDeviceInfo.TYPE_WIRED_HEADSET)))
        assertEquals(AudioDeviceInfo.TYPE_BLUETOOTH_SCO,
            preferredCallDeviceType(listOf(speaker, AudioDeviceInfo.TYPE_BLUETOOTH_SCO)))
        assertEquals("유선이 꽂혀 있으면 블루투스보다 유선",
            AudioDeviceInfo.TYPE_USB_HEADSET,
            preferredCallDeviceType(listOf(AudioDeviceInfo.TYPE_BLUETOOTH_SCO, AudioDeviceInfo.TYPE_USB_HEADSET)))
        assertNull(preferredCallDeviceType(listOf(earpiece)))
    }
}
