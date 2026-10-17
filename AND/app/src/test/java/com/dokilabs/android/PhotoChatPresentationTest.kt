package com.dokilabs.android

import com.dokilabs.android.network.DokiRepository
import com.dokilabs.android.network.parseStageIntroPanels
import org.json.JSONArray
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test

class PhotoChatPresentationTest {
    @Test fun photoChatFieldsAreParsed() {
        val panels = parseStageIntroPanels(JSONArray("""[
            {"no": 2, "type": "MESSAGE", "text": "hi"},
            {"no": 1, "type": "MONOLOGUE", "text": "intro", "presentation": {
                "title": "T", "subtitle": "S", "relationship": "R", "place": "P", "time": "오후 2:10",
                "prologue_panel_nos": [1], "layout": "photo_chat", "ending_line": "어, 또 만났네요?",
                "timing": {"typing_ms": 300, "crossfade_ms": 800, "future_key": 5, "bad": "x"},
                "unknown_field": {"nested": true}
            }}
        ]"""))
        assertEquals(listOf(1, 2), panels.map { it.no })
        val frame = panels.first().presentation!!
        assertEquals("photo_chat", frame.layout)
        assertEquals("어, 또 만났네요?", frame.endingLine)
        assertEquals(mapOf("typing_ms" to 300, "crossfade_ms" to 800, "future_key" to 5), frame.timing)
        assertTrue(isPhotoChatLayout(panels))

        val timing = PhotoChatTiming.from(frame.timing)
        assertEquals(300L, timing.typingMs)
        assertEquals(800L, timing.crossfadeMs)
        assertEquals(PhotoChatTiming().charMs, timing.charMs)   // 덮지 않은 키는 기본값
    }

    @Test fun oldPayloadWithoutNewFieldsStillParses() {
        val panels = parseStageIntroPanels(JSONArray("""[
            {"no": 1, "type": "MONOLOGUE", "text": "intro", "presentation": {
                "title": "T", "subtitle": "S", "relationship": "R", "place": "P", "time": "night", "prologue_panel_nos": [1]
            }},
            {"no": 2, "type": "PHOTO", "text": "cap", "image": "https://example.com/a.png"}
        ]"""))
        val frame = panels.first().presentation!!
        assertNull(frame.layout)
        assertNull(frame.endingLine)
        assertTrue(frame.timing.isEmpty())
        assertFalse(isPhotoChatLayout(panels))
        assertEquals(PhotoChatTiming(), PhotoChatTiming.from(frame.timing))
    }

    @Test fun explicitNullsAreTreatedAsAbsent() {
        val panels = parseStageIntroPanels(JSONArray("""[
            {"no": 1, "type": "MONOLOGUE", "text": "x", "presentation": {
                "title": "T", "subtitle": "S", "relationship": "R", "place": "P", "time": "t", "prologue_panel_nos": [],
                "layout": null, "ending_line": null, "timing": null
            }}
        ]"""))
        val frame = panels.first().presentation!!
        assertNull(frame.layout); assertNull(frame.endingLine); assertTrue(frame.timing.isEmpty())
    }

    @Test fun feedSkipsPrologueUnknownTypesAndPhotosWithoutImage() {
        val frame = DokiRepository.StageIntroPresentation("T", "S", "R", "P", "t", listOf(1), layout = "photo_chat")
        val panels = listOf(
            DokiRepository.StageIntroPanel(1, "MONOLOGUE", "pro", null, presentation = frame),
            DokiRepository.StageIntroPanel(2, "MESSAGE", "hi", null),
            DokiRepository.StageIntroPanel(3, "FUTURE", "?", null),
            DokiRepository.StageIntroPanel(4, "PHOTO", "no image", null),
            DokiRepository.StageIntroPanel(5, "PHOTO", "cap", "https://example.com/a.png"),
            DokiRepository.StageIntroPanel(6, "ARRIVAL", "here", null),
        )
        assertEquals(listOf(2, 5, 6), photoChatFeed(panels).map { it.no })
    }

    @Test fun defaultTimingIsFasterTextAndInstantErase() {
        // 2026-10-18: 글자 속도 45ms 로 통일(프롤로그·자막·첫마디), 프롤로그는 한 번에 비운다.
        val base = PhotoChatTiming()
        assertEquals(45L, base.charMs)
        assertEquals(45L, base.subCharMs)
        assertEquals(45L, base.endingCharMs)
        assertEquals(0L, base.eraseCharMs)
    }

    /** 13개 키 모두 웹 WEB/src/call/photoChatTiming.ts 와 같은 기본값, 같은 서버 키로 덮인다. */
    @Test fun timingDefaultsAndKeysMatchWeb() {
        val web = mapOf(
            "typing_ms" to 600, "message_gap_ms" to 900, "char_ms" to 45, "sub_char_ms" to 45,
            "prologue_hold_ms" to 1000, "sub_hold_ms" to 900, "photo_loading_ms" to 1300, "photo_hold_ms" to 900,
            "expand_ms" to 750, "crossfade_ms" to 1600, "choice_confirm_ms" to 320, "erase_char_ms" to 0, "ending_char_ms" to 45,
        )
        assertEquals(PhotoChatTiming(), PhotoChatTiming.from(web))
        // 키마다 1 을 더해 덮으면 모두 바뀐다 — 키 이름이 하나라도 틀리면 기본값과 같아진다.
        val bumped = PhotoChatTiming.from(web.mapValues { it.value + 1 })
        val base = PhotoChatTiming()
        assertEquals(
            listOf(base.typingMs, base.messageGapMs, base.charMs, base.subCharMs, base.prologueHoldMs, base.subHoldMs, base.photoLoadingMs,
                base.photoHoldMs, base.expandMs, base.crossfadeMs, base.choiceConfirmMs, base.eraseCharMs, base.endingCharMs).map { it + 1 },
            listOf(bumped.typingMs, bumped.messageGapMs, bumped.charMs, bumped.subCharMs, bumped.prologueHoldMs, bumped.subHoldMs, bumped.photoLoadingMs,
                bumped.photoHoldMs, bumped.expandMs, bumped.crossfadeMs, bumped.choiceConfirmMs, bumped.eraseCharMs, bumped.endingCharMs),
        )
    }

    @Test fun serverTimingOverridesNewKeys() {
        val timing = PhotoChatTiming.from(mapOf("erase_char_ms" to 14, "ending_char_ms" to 60, "char_ms" to 45, "sub_char_ms" to -1))
        assertEquals(14L, timing.eraseCharMs)
        assertEquals(60L, timing.endingCharMs)
        assertEquals(45L, timing.charMs)
        assertEquals(45L, timing.subCharMs)   // 음수는 버린다
    }

    @Test fun profilePhotoIsParsedTolerantly() {
        val panels = parseStageIntroPanels(JSONArray("""[
            {"no": 1, "type": "PHOTO", "image": "https://example.com/p.png", "text": "프로필",
             "profile": {"name": "인포 지우", "status": "상담은 카톡 채널로 편하게 :)", "future": 1}},
            {"no": 2, "type": "PHOTO", "image": "https://example.com/q.png", "profile": {"name": "지우", "status": null}},
            {"no": 3, "type": "PHOTO", "image": "https://example.com/r.png", "profile": null},
            {"no": 4, "type": "PHOTO", "image": "https://example.com/s.png"},
            {"no": 5, "type": "PHOTO", "image": "https://example.com/t.png", "profile": {"status": "이름 없음"}},
            {"no": 6, "type": "PHOTO", "image": "https://example.com/u.png", "profile": "bad"}
        ]"""))
        assertEquals(DokiRepository.StageIntroProfile("인포 지우", "상담은 카톡 채널로 편하게 :)"), panels[0].profile)
        assertEquals(DokiRepository.StageIntroProfile("지우", null), panels[1].profile)
        assertNull(panels[2].profile); assertNull(panels[3].profile); assertNull(panels[4].profile); assertNull(panels[5].profile)
        assertEquals(listOf(true, true, false, false, false, false), panels.map(::isProfilePhoto))
    }

    @Test fun profilePhotoIsAvatarAndNotAScenePhoto() {
        val feed = listOf(
            DokiRepository.StageIntroPanel(1, "MESSAGE", "hi", null),
            DokiRepository.StageIntroPanel(2, "PHOTO", "p", "https://example.com/profile.png", profile = DokiRepository.StageIntroProfile("지우")),
            DokiRepository.StageIntroPanel(3, "PHOTO", "s", "https://example.com/scene.png"),
        )
        assertEquals(listOf("https://example.com/scene.png"), photoChatScenePhotos(feed))
        assertEquals("https://example.com/profile.png", photoChatAvatar(feed, "https://example.com/given.png", null))
        assertEquals("https://example.com/given.png", photoChatAvatar(feed.filterNot(::isProfilePhoto), "https://example.com/given.png", null))
    }

    @Test fun allTwentyOneSampleStagesParseAsPhotoChat() {
        // debug 자산과 같은 파일(docs/specs/stage-photo-chat-all.json). 테스트 작업 디렉터리는 app/.
        val file = java.io.File("src/debug/assets/stage-photo-chat-all.json")
        val json = org.json.JSONObject(file.readText())
        assertEquals(21, json.length())
        val chatless = mutableListOf<String>(); val photoless = mutableListOf<String>()
        json.keys().forEach { key ->
            val panels = parseStageIntroPanels(json.getJSONArray(key))
            assertTrue(key, isPhotoChatLayout(panels))
            val feed = photoChatFeed(panels)
            assertEquals(key, "ARRIVAL", feed.last().type)
            if (feed.none { it.type == "MESSAGE" }) chatless += key
            if (feed.none { it.type == "PHOTO" }) photoless += key
        }
        assertEquals(setOf("sera-1", "haeun-1", "somin-1", "jian-1", "gyuri-1", "harin-1"), chatless.toSet())
        assertEquals(setOf("gyuri-1", "gyuri-2", "gyuri-3", "harin-1", "harin-2", "harin-3"), photoless.toSet())
        // 서연 1단계에는 프로필 사진 훔쳐보기 예시가 하나 있다.
        val seoyeon = photoChatFeed(parseStageIntroPanels(json.getJSONArray("seoyeon-1")))
        assertEquals(1, seoyeon.count(::isProfilePhoto))
    }
}
