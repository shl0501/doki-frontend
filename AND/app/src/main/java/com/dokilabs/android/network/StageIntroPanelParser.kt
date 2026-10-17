package com.dokilabs.android.network

import org.json.JSONArray
import org.json.JSONObject

/**
 * 스테이지 카드의 `intro_panels` 를 읽는다. Android 의존이 없는 순수 함수라 JVM 단위 테스트에서 그대로 돈다.
 *
 * 모르는 키는 무시하고, `presentation` 의 새 선택 칸(`layout`·`ending_line`·`timing`)·PHOTO 의 `profile` 이 없는 옛 응답도 그대로 읽힌다.
 */
internal fun parseStageIntroPanels(rows: JSONArray?): List<DokiRepository.StageIntroPanel> =
    (0 until (rows?.length() ?: 0)).mapNotNull { j ->
        val panelRow = rows?.optJSONObject(j) ?: return@mapNotNull null
        val type = panelRow.introString("type") ?: return@mapNotNull null
        DokiRepository.StageIntroPanel(
            no = panelRow.optInt("no", j + 1),
            type = type,
            text = panelRow.introString("text"),
            image = panelRow.introString("image"),
            label = panelRow.introString("label"),
            actionText = panelRow.introString("action_text"),
            presentation = panelRow.optJSONObject("presentation")?.let(::parseStageIntroPresentation),
            // 없거나 null 이거나 name 이 비면 평범한 장면 사진이다.
            profile = panelRow.optJSONObject("profile")?.let { row ->
                row.introString("name")?.let { DokiRepository.StageIntroProfile(it, row.introString("status")) }
            },
            choices = panelRow.optJSONArray("choices")?.let { choices ->
                (0 until choices.length()).mapNotNull choiceRow@{ k ->
                    val choice = choices.optJSONObject(k) ?: return@choiceRow null
                    val id = choice.introString("id") ?: return@choiceRow null
                    val text = choice.introString("text") ?: return@choiceRow null
                    val response = choice.introString("response") ?: return@choiceRow null
                    DokiRepository.StageIntroChoice(id, text, response, choice.introString("response_type") ?: "MESSAGE")
                }
            } ?: emptyList(),
        )
    }.sortedBy { it.no }

internal fun parseStageIntroPresentation(frame: JSONObject): DokiRepository.StageIntroPresentation {
    val numbers = frame.optJSONArray("prologue_panel_nos")
    // timing 은 {키: ms}. 숫자가 아닌 값은 버린다 — 앱이 모르는 키는 화면에서 읽지 않을 뿐이다.
    val timing = frame.optJSONObject("timing")?.let { map ->
        buildMap {
            map.keys().forEach { key ->
                val value = map.opt(key)
                if (value is Number) put(key, value.toInt())
            }
        }
    }.orEmpty()
    return DokiRepository.StageIntroPresentation(
        frame.optString("title"), frame.optString("subtitle"), frame.optString("relationship"),
        frame.optString("place"), frame.optString("time"),
        (0 until (numbers?.length() ?: 0)).map { numbers!!.optInt(it) },
        layout = frame.introString("layout"),
        endingLine = frame.introString("ending_line"),
        timing = timing,
    )
}

private fun JSONObject.introString(name: String): String? =
    optString(name).takeIf { it.isNotBlank() && it != "null" }
