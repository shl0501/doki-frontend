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
}
