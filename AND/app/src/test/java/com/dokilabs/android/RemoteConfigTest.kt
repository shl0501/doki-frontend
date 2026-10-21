package com.dokilabs.android

import com.dokilabs.android.data.CallActionCategory
import com.dokilabs.android.data.CallStage
import com.dokilabs.android.data.RemoteConfig
import com.dokilabs.android.data.RemoteConfigValues
import com.dokilabs.android.data.VoiceGateConfig
import com.dokilabs.android.data.applyPreferredOrder
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test

/** 서버 설정 읽기. 키가 없거나 틀리면 오늘 앱에 박혀 있던 값이어야 한다. */
class RemoteConfigTest {

    private fun config(vararg pairs: Pair<String, String>) = RemoteConfigValues(mapOf(*pairs))

    @Test
    fun `빈 설정은 오늘 값 그대로다`() {
        val empty = RemoteConfigValues()
        assertEquals(10, empty.callTurnLimit)
        assertEquals(3, empty.guestCallTurnLimit)
        assertEquals(3, empty.guestShortsLimit)
        assertEquals(3, empty.girlfriendStage)
        assertEquals(listOf("2", "5", "8"), empty.explorePreferredOrder)
        assertNull(empty.minVersion)
        assertTrue(empty.inAppUpdateEnabled)
        assertEquals(VoiceGateConfig.DEFAULT, empty.voiceGate)
        assertEquals(CallActionCategory.DEFAULTS, empty.actionCategories)
        assertEquals("owner@example.com", empty.supportEmail)
    }

    @Test
    fun `숫자 키는 서버 값을 쓰고 틀린 값은 버린다`() {
        val good = config(
            "game.call_turn_limit" to "12",
            "game.guest_call_turn_limit" to " 5 ",
            "guest.shorts_limit" to "4",
            "game.girlfriend_stage" to "4",
        )
        assertEquals(12, good.callTurnLimit)
        assertEquals(5, good.guestCallTurnLimit)
        assertEquals(4, good.guestShortsLimit)
        assertEquals(4, good.girlfriendStage)

        val bad = config(
            "game.call_turn_limit" to "열",
            "game.guest_call_turn_limit" to "0",
            "guest.shorts_limit" to "-1",
            "game.girlfriend_stage" to "",
        )
        assertEquals(10, bad.callTurnLimit)
        assertEquals(3, bad.guestCallTurnLimit)
        assertEquals(3, bad.guestShortsLimit)
        assertEquals(3, bad.girlfriendStage)
    }

    @Test
    fun `안드로이드 최소 버전을 먼저 보고 0 은 막지 않는다`() {
        assertEquals("1.4.0", config("app.min_version.android" to "1.4.0", "app.min_version" to "1.2.0").minVersion)
        assertEquals("1.2.0", config("app.min_version" to "1.2.0").minVersion)
        assertNull(config("app.min_version.android" to "0", "app.min_version" to "9.0.0").minVersion)
        assertNull(config("app.min_version" to "0").minVersion)
        assertEquals("1.2.0", config("app.min_version.android" to " ", "app.min_version" to "1.2.0").minVersion)
    }

    @Test
    fun `음성 문턱은 필드마다 따로 떨어진다`() {
        val full = VoiceGateConfig.parse(
            """{"open_level":400,"open_level_speaking":2000,"silence_close_ms":800,"min_speech_ms":250,"max_speech_ms":30000,"noise_floor":150}""",
        )
        assertEquals(400.0, full.openLevel, 0.0)
        assertEquals(2000.0, full.openLevelWhileCharacterSpeaks, 0.0)
        assertEquals(0.8, full.silenceToCloseSec, 1e-9)
        assertEquals(0.25, full.minSpeechSec, 1e-9)
        assertEquals(30.0, full.maxSpeechSec, 1e-9)
        assertEquals(150.0, full.initialNoiseFloor, 0.0)

        // 오늘 서버가 보낼 값은 앱 상수와 같다.
        val today = VoiceGateConfig.parse(
            """{"open_level":380,"open_level_speaking":1800,"silence_close_ms":1000,"min_speech_ms":200,"max_speech_ms":45000,"noise_floor":180}""",
        )
        assertEquals(VoiceGateConfig.DEFAULT, today)

        val partial = VoiceGateConfig.parse("""{"open_level":"loud","silence_close_ms":-5,"noise_floor":200}""")
        assertEquals(VoiceGateConfig.DEFAULT.copy(initialNoiseFloor = 200.0), partial)

        assertEquals(VoiceGateConfig.DEFAULT, VoiceGateConfig.parse("{not json"))
        assertEquals(VoiceGateConfig.DEFAULT, VoiceGateConfig.parse("[1,2]"))
        assertEquals(VoiceGateConfig.DEFAULT, VoiceGateConfig.parse(null))
    }

    @Test
    fun `행동 탭은 서버 순서와 언어를 따르고 없는 언어는 영어, 영어도 없으면 ko 로 떨어진다`() {
        val tabs = CallActionCategory.parseList(
            """[{"id":"touch","title":{"ko":"장난","en":"Playful"},"description":{"ko":"장난 설명"}},
               {"id":"AEGYO","title":{"ko":"애교"}},
               {"title":{"ko":"id 없음"}},
               {"id":"touch","title":{"ko":"중복"}}]""",
        )
        assertEquals(listOf("touch", "aegyo"), tabs.map { it.id })
        assertEquals("Playful", tabs[0].title("en"))
        assertEquals("Playful", tabs[0].title("ja"))
        assertEquals("장난", tabs[0].title("ko"))
        assertEquals("애교", tabs[1].title("es"))
        assertEquals("장난 설명", tabs[0].description("hi"))
        assertEquals("", tabs[1].description("en"))
    }

    @Test
    fun `행동 탭 목록이 깨졌거나 비면 오늘 네 구역이다`() {
        assertEquals(CallActionCategory.DEFAULTS, CallActionCategory.parseList("{oops"))
        assertEquals(CallActionCategory.DEFAULTS, CallActionCategory.parseList("[]"))
        assertEquals(CallActionCategory.DEFAULTS, CallActionCategory.parseList("""[{"title":"x"}]"""))
        assertEquals(listOf("애교", "상호작용", "매력", "스페셜"), CallActionCategory.DEFAULTS.map { it.title("ko") })
    }

    @Test
    fun `행동 분류는 서버 값이 정본이고 모르는 id 는 첫 탭에 간다`() {
        val tabs = CallActionCategory.DEFAULTS
        assertEquals("allure", CallActionCategory.resolveId("sexy", null, null))
        assertEquals("private", CallActionCategory.resolveId("Private", "hair_flip", null))
        assertEquals("brand_new", CallActionCategory.resolveId("brand_new", "hair_flip", null))
        assertEquals(0, CallActionCategory.tabIndexOf("brand_new", tabs))
        assertEquals(3, CallActionCategory.tabIndexOf("private", tabs))
        // 서버 값이 없을 때만 클립 이름으로 고른다.
        assertEquals("touch", CallActionCategory.resolveId(null, "s2__cheek_poke_good", null))
        assertEquals("allure", CallActionCategory.resolveId("", null, "https://cdn/calls/hair_flip/v.mp4"))
        assertEquals("aegyo", CallActionCategory.resolveId(null, "unknown_clip", null))
    }

    @Test
    fun `탐색 순서는 적힌 id 를 앞에 세우고 나머지는 id 오름차순이다`() {
        val server = listOf("9", "8", "1", "2", "10", "7", "5")
        val order = config("explore.preferred_order" to "2, 5,8,x,2").explorePreferredOrder
        assertEquals(listOf("2", "5", "8"), order)
        assertEquals(listOf("2", "5", "8", "1", "7", "9", "10"), applyPreferredOrder(server, order) { it })
        assertEquals(listOf("1", "2", "5", "7", "8", "9", "10"), applyPreferredOrder(server, emptyList()) { it })
        assertEquals(emptyList<String>(), config("explore.preferred_order" to "a,b").explorePreferredOrder)
    }

    @Test
    fun `저장해 둔 값을 되읽고 깨진 저장값은 버린다`() {
        val values = mapOf("game.call_turn_limit" to "10", "voice.gate" to """{"open_level":380}""")
        assertEquals(values, RemoteConfig.decode(RemoteConfig.encode(values)))
        assertNull(RemoteConfig.decode("not json"))
    }

    @Test
    fun `여자친구 단계와 다음 단계는 서버 값을 따른다`() {
        assertFalse(isGirlfriendStage(3, girlfriendStage = 4))
        assertTrue(isGirlfriendStage(4, girlfriendStage = 4))

        val fallback = listOf(CallStage(1, "알아가는 중", ""), CallStage(2, "썸타는 중", ""), CallStage(3, "여자친구", ""))
        val server = listOf(CallStage(1, "첫 만남", ""), CallStage(2, "설렘", ""), CallStage(3, "연인", ""), CallStage(4, "특전", ""))
        assertEquals("설렘", nextRelationshipStage(1, server, fallback, girlfriendStage = 3)?.title)
        assertEquals("썸타는 중", nextRelationshipStage(1, null, fallback, girlfriendStage = 3)?.title)
        // 여자친구가 된 뒤에는 특전 단계가 있어도 다음 관계 단계가 아니다.
        assertNull(nextRelationshipStage(3, server, fallback, girlfriendStage = 3))
    }

    @Test
    fun `통화 탭 상태말은 서버 단계 이름을 먼저 쓴다`() {
        val labels = mapOf(1 to "첫 만남", 2 to "설렘", 3 to "연인")
        assertEquals("첫 대화 전", relationshipShortLabel(0, labels))
        assertEquals("설렘", relationshipShortLabel(2, labels))
        assertEquals("연인", relationshipShortLabel(7, labels))
        assertEquals("썸타는 중", relationshipShortLabel(2))
    }

    @Test
    fun `스토어 정책 키가 없거나 틀리면 꺼짐이다`() {
        val empty = config()
        assertFalse(empty.androidSellsDigitalGoods)
        assertFalse(empty.androidAdultContent)
        for (bad in listOf("", " ", "yes", "on", "2", "null", "truee")) {
            val values = config("android.store.sells_digital_goods" to bad, "android.store.adult_content" to bad)
            assertFalse("sells '$bad'", values.androidSellsDigitalGoods)
            assertFalse("adult '$bad'", values.androidAdultContent)
        }
    }

    @Test
    fun `스토어 정책 키는 true false 1 0 을 대소문자 없이 받는다`() {
        for (on in listOf("true", "TRUE", "True", " true ", "1")) {
            val values = config("android.store.sells_digital_goods" to on, "android.store.adult_content" to on)
            assertTrue("sells '$on'", values.androidSellsDigitalGoods)
            assertTrue("adult '$on'", values.androidAdultContent)
        }
        for (off in listOf("false", "FALSE", "0")) {
            assertFalse(config("android.store.sells_digital_goods" to off).androidSellsDigitalGoods)
            assertFalse(config("android.store.adult_content" to off).androidAdultContent)
        }
        // 두 키는 서로 독립이다.
        val sellsOnly = config("android.store.sells_digital_goods" to "true")
        assertTrue(sellsOnly.androidSellsDigitalGoods)
        assertFalse(sellsOnly.androidAdultContent)
    }

    @Test fun androidReadsItsOwnIdentityAndAdultSwitches() {
        // 안드로이드 본인인증 진입점은 `android.identity_verification` 만 본다 — iOS 키(`app.identity_verification`)와 나뉘었다.
        assertFalse(RemoteConfigValues().identityVerificationEnabled)
        assertFalse(RemoteConfigValues(mapOf("app.identity_verification" to "true")).identityVerificationEnabled)
        assertTrue(RemoteConfigValues(mapOf("android.identity_verification" to "true")).identityVerificationEnabled)
        assertFalse(RemoteConfigValues(mapOf("android.identity_verification" to "yes")).identityVerificationEnabled)

        assertFalse(RemoteConfigValues().androidAdultContentEnabled)
        assertTrue(RemoteConfigValues(mapOf("android.adult_content_enabled" to "true")).androidAdultContentEnabled)
    }

    @Test
    fun `인앱 업데이트 스위치는 false 일 때만 꺼진다`() {
        assertFalse(config("android.in_app_update_enabled" to "false").inAppUpdateEnabled)
        assertFalse(config("android.in_app_update_enabled" to "0").inAppUpdateEnabled)
        assertTrue(config("android.in_app_update_enabled" to "true").inAppUpdateEnabled)
        assertTrue(config("android.in_app_update_enabled" to "nope").inAppUpdateEnabled)
    }
}
