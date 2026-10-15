package com.dokilabs.android.call

import org.json.JSONObject
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test

class VoiceInputTest {

    /** 판정기와 열고 닫힌 기록. 0.1초 간격으로 같은 크기를 n 번 먹인다. */
    private class Harness {
        val gate = VoiceGate()
        val events = mutableListOf<String>()
        var now = 0.0

        init {
            gate.onOpen = { events += "open" }
            gate.onClose = { events += "close" }
            gate.start()
        }

        fun feed(peak: Double, ticks: Int = 1, speaking: Boolean = false) {
            repeat(ticks) {
                gate.step(peak, now, speaking)
                now += 0.1
            }
        }
    }

    // ---- 판정기 (iOS VoiceGate) ----

    @Test fun quietRoomDoesNotOpen() {
        val h = Harness()
        h.feed(100.0, ticks = 50)
        assertFalse(h.gate.open)
        assertTrue(h.events.isEmpty())
    }

    @Test fun speechOpensImmediately() {
        val h = Harness()
        h.feed(3000.0)
        assertTrue(h.gate.open)
        assertEquals(listOf("open"), h.events)
    }

    @Test fun closesOnlyAfterOneSecondOfSilence() {
        val h = Harness()
        h.feed(3000.0, ticks = 5)
        // 단어 사이 빈틈(0.5초)으로는 닫히지 않는다.
        h.feed(50.0, ticks = 5)
        assertTrue(h.gate.open)
        h.feed(3000.0, ticks = 3)
        h.feed(50.0, ticks = 9)
        assertTrue(h.gate.open)
        h.feed(50.0, ticks = 3)
        assertFalse(h.gate.open)
        assertEquals(listOf("open", "close"), h.events)
    }

    @Test fun characterSpeechRaisesOpenThreshold() {
        val h = Harness()
        // 조용할 때라면 열릴 크기(1000)도 캐릭터가 말하는 동안에는 열지 않는다 — 스피커 잔향.
        h.feed(1000.0, ticks = 5, speaking = true)
        assertFalse(h.gate.open)
        h.feed(1000.0, speaking = false)
        assertTrue(h.gate.open)
    }

    @Test fun loudSpeechStillBargesInWhileCharacterSpeaks() {
        val h = Harness()
        h.feed(VoiceGate.OPEN_LEVEL_WHILE_CHARACTER_SPEAKS, speaking = true)
        assertTrue(h.gate.open)
    }

    @Test fun openSegmentIsNotClosedByCharacterStartingToSpeak() {
        val h = Harness()
        h.feed(3000.0)
        // 열린 뒤에는 닫는 문턱(낮은 쪽)을 쓴다. 끼어들기가 살아 있어야 한다.
        h.feed(800.0, ticks = 20, speaking = true)
        assertTrue(h.gate.open)
    }

    @Test fun shortBlipIsNotLongEnough() {
        val h = Harness()
        h.feed(3000.0, ticks = 1)
        h.feed(10.0, ticks = 12)
        assertFalse(h.gate.open)
        assertFalse(h.gate.lastSpeechWasLongEnough())
    }

    @Test fun realUtteranceIsLongEnough() {
        val h = Harness()
        h.feed(3000.0, ticks = 4)
        h.feed(10.0, ticks = 12)
        assertTrue(h.gate.lastSpeechWasLongEnough())
    }

    @Test fun segmentIsCappedAtFortyFiveSeconds() {
        val h = Harness()
        h.feed(3000.0, ticks = 449)
        assertTrue(h.gate.open)
        h.feed(3000.0, ticks = 2)
        assertEquals("close", h.events[1])
    }

    @Test fun mutingClosesAndStopsOpening() {
        val h = Harness()
        h.feed(3000.0)
        h.gate.setMuted(true)
        assertFalse(h.gate.open)
        h.feed(5000.0, ticks = 5)
        assertFalse(h.gate.open)
        assertEquals(listOf("open", "close"), h.events)
    }

    @Test fun stopClosesOpenSegmentAndIgnoresLaterTicks() {
        val h = Harness()
        h.feed(3000.0)
        h.gate.stop()
        assertFalse(h.gate.running)
        h.feed(5000.0, ticks = 3)
        assertEquals(listOf("open", "close"), h.events)
    }

    @Test fun noisyRoomRaisesTheOpenThreshold() {
        val h = Harness()
        // 꾸준한 소음(400)에 바닥이 따라 올라가면, 처음엔 열렸을 600 이 더는 문을 열지 않는다.
        h.feed(400.0, ticks = 1)
        assertTrue(h.gate.open) // 처음에는 바닥이 낮아 열린다
        h.feed(10.0, ticks = 15)
        assertFalse(h.gate.open)
        h.feed(370.0, ticks = 200)
        assertTrue(h.gate.noiseFloor > 300)
        h.feed(600.0)
        assertFalse(h.gate.open)
    }

    @Test fun twoSpeechTicksAreEnoughForAShortAnswer() {
        val h = Harness()
        h.feed(3000.0, ticks = 2)
        h.feed(10.0, ticks = 12)
        assertFalse(h.gate.open)
        assertTrue(h.gate.lastSpeechWasLongEnough())
    }

    // ---- 확정 자막 처리 (iOS autoSendDictation) ----

    @Test fun emptyTranscriptIsIgnored() {
        assertEquals(DictationAction.Ignore, decideDictation("   ", longEnough = true, draft = ""))
    }

    @Test fun tooShortSegmentIsNotSent() {
        assertEquals(DictationAction.Ignore, decideDictation("응", longEnough = false, draft = ""))
    }

    @Test fun transcriptIsSentWhenInputIsEmpty() {
        assertEquals(DictationAction.Send("안녕 뭐 해?"), decideDictation(" 안녕 뭐 해? ", longEnough = true, draft = "  "))
    }

    @Test fun transcriptIsAppendedWhenUserWasTyping() {
        assertEquals(
            DictationAction.Append("오늘 날씨 좋다"),
            decideDictation("날씨 좋다", longEnough = true, draft = "오늘 "),
        )
    }

    // ---- ctrl 채널 (게이트웨이 transport.py) ----

    @Test fun parsesPartialTranscript() {
        assertEquals(
            AsrEvent.Transcript("아까 네가 말한", isFinal = false),
            parseAsrEvent("""{"event":"asr","text":"아까 네가 말한","final":false}"""),
        )
    }

    @Test fun parsesFinalTranscript() {
        assertEquals(
            AsrEvent.Transcript("보고 싶었어", isFinal = true),
            parseAsrEvent("""{"event":"asr","text":"보고 싶었어","final":true}"""),
        )
    }

    @Test fun parsesReviewTranscriptWithoutChangingOldEvents() {
        assertEquals(
            AsrEvent.Transcript("음", isFinal = true, review = true),
            parseAsrEvent("""{"event":"asr","text":"음","final":true,"review":true}"""),
        )
    }

    @Test fun missingFieldsDefaultToEmptyPartial() {
        assertEquals(AsrEvent.Transcript("", isFinal = false), parseAsrEvent("""{"event":"asr"}"""))
    }

    @Test fun parsesErrorWithServerMessage() {
        assertEquals(
            AsrEvent.Failed("음성 인식 서비스의 사용 한도가 소진됐어요."),
            parseAsrEvent("""{"event":"asr_error","code":"quota_exhausted","message":"음성 인식 서비스의 사용 한도가 소진됐어요.","final":true}"""),
        )
    }

    @Test fun errorWithoutMessageUsesFallback() {
        assertEquals(AsrEvent.Failed(ASR_ERROR_FALLBACK), parseAsrEvent("""{"event":"asr_error"}"""))
    }

    @Test fun otherEventsAndGarbageAreIgnored() {
        assertNull(parseAsrEvent("""{"event":"hello","session_id":"abc"}"""))
        assertNull(parseAsrEvent("not json"))
        assertNull(parseAsrEvent("""{"text":"x"}"""))
    }

    @Test fun ctrlPayloadMatchesGatewayContract() {
        assertEquals("asr_start", JSONObject(asrCtrlPayload(true)).getString("event"))
        assertEquals("asr_stop", JSONObject(asrCtrlPayload(false)).getString("event"))
    }

    @Test fun asrStartPinsConversationLanguageAndStopOmitsIt() {
        for (language in listOf("ko", "en", "ja", "hi")) {
            assertEquals(language, JSONObject(asrCtrlPayload(true, language)).getString("language"))
            assertFalse(JSONObject(asrCtrlPayload(false, language)).has("language"))
        }
        assertFalse(JSONObject(asrCtrlPayload(true, null)).has("language"))
        assertFalse(JSONObject(asrCtrlPayload(true, "")).has("language"))
    }

    // ---- 크기 재기 (iOS noteInputLevel) ----

    @Test fun rmsOfSilenceIsZero() {
        assertEquals(0.0, pcm16Rms(ByteArray(640)), 0.0)
        assertEquals(0.0, pcm16Rms(ByteArray(0)), 0.0)
    }

    @Test fun rmsOfConstantSignalIsItsMagnitude() {
        val samples = 320
        val data = ByteArray(samples * 2)
        for (i in 0 until samples) {
            val v = if (i % 2 == 0) 2000 else -2000
            data[i * 2] = (v and 0xFF).toByte()
            data[i * 2 + 1] = (v shr 8).toByte()
        }
        assertEquals(2000.0, pcm16Rms(data, stride = 1), 0.001)
        // 16 샘플마다 하나만 봐도(짝수 자리만 보게 된다) 같은 크기가 나온다.
        assertEquals(2000.0, pcm16Rms(data), 0.001)
    }

    @Test fun rmsReadsOnlyFirstChannelOfStereo() {
        val frames = 160
        val data = ByteArray(frames * 4)
        for (i in 0 until frames) {
            val left = 1000
            data[i * 4] = (left and 0xFF).toByte()
            data[i * 4 + 1] = (left shr 8).toByte()
            // 오른쪽은 큰 값이지만 보지 않는다.
            data[i * 4 + 2] = 0xFF.toByte()
            data[i * 4 + 3] = 0x7F
        }
        assertEquals(1000.0, pcm16Rms(data, channels = 2, stride = 1), 0.001)
    }
}
