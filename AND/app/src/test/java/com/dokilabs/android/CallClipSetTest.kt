package com.dokilabs.android

import com.dokilabs.android.network.parseCallClipSet
import org.json.JSONObject
import org.junit.Assert.assertEquals
import org.junit.Test

class CallClipSetTest {
    private val body = JSONObject(
        """
        {"character_id": 7, "stage": 2,
         "idle": {"good": [{"clip_key": "idle_good", "url": "https://cdn/g.mp4"}],
                  "bad": [{"clip_key": "idle_bad", "url": "https://cdn/b.mp4"}]},
         "speaking": [{"clip_key": "speaking", "url": "https://cdn/s.mp4"}],
         "reaction": [{"clip_key": "laugh_good", "url": "https://cdn/l.mp4"},
                      {"clip_key": "wave_hello", "url": "https://cdn/w.mp4"},
                      {"clip_key": "broken", "url": null}],
         "followup": []}
        """,
    )

    @Test
    fun readsIdleByMoodAndFallsBackWhenMoodMissing() {
        val set = parseCallClipSet(body)
        assertEquals(2, set.stage)
        assertEquals(listOf("https://cdn/b.mp4"), set.idleUrls("bad"))
        // 그 무드가 없으면 아무 무드나 쓴다(iOS idleURLs(mood:) 와 같다).
        assertEquals(setOf("https://cdn/g.mp4", "https://cdn/b.mp4"), set.idleUrls("sad").toSet())
    }

    @Test
    fun greetingsAreWaveGreetBowOnlyAndBlankUrlsDropped() {
        val set = parseCallClipSet(body)
        assertEquals(listOf("https://cdn/w.mp4"), set.greetingUrls)
        assertEquals(2, set.reaction.size)
        assertEquals(listOf("https://cdn/s.mp4"), set.speaking)
    }
}
