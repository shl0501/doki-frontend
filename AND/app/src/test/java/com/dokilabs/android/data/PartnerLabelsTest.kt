package com.dokilabs.android.data

import com.dokilabs.android.network.parseCharacterPartner
import com.dokilabs.android.relationshipShortLabel
import java.util.Locale
import org.json.JSONObject
import org.junit.After
import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Before
import org.junit.Test

/** 관계 호칭: 서버 `partner` 읽기와 "여자친구/남자친구/연인" 글자 고르기. */
class PartnerLabelsTest {
    private lateinit var savedLocale: Locale

    @Before
    fun korean() {
        savedLocale = Locale.getDefault()
        LocaleStore.select("ko-KR")
    }

    @After
    fun reset() {
        RemoteConfig.setForTest(RemoteConfigValues())
        Locale.setDefault(savedLocale)
        LocaleStore.clearSelectionForTest()
    }

    @Test
    fun `partner 가 없거나 모르는 값이면 여자친구`() {
        assertEquals(Partner.Boyfriend, parseCharacterPartner(JSONObject("""{"id":1,"partner":"boyfriend"}""")))
        assertEquals(Partner.Boyfriend, parseCharacterPartner(JSONObject("""{"partner":" BoyFriend "}""")))
        assertEquals(Partner.Girlfriend, parseCharacterPartner(JSONObject("""{"partner":"girlfriend"}""")))
        assertEquals(Partner.Girlfriend, parseCharacterPartner(JSONObject("""{"id":1}""")))
        assertEquals(Partner.Girlfriend, parseCharacterPartner(JSONObject("""{"partner":null}""")))
        assertEquals(Partner.Girlfriend, parseCharacterPartner(JSONObject("""{"partner":"spouse"}""")))
    }

    @Test
    fun `캐릭터 한 명에 붙는 글자는 호칭을 따른다`() {
        assertEquals("여자친구 만들기", PartnerLabels.makeCouple(Partner.Girlfriend))
        assertEquals("남자친구 만들기", PartnerLabels.makeCouple(Partner.Boyfriend))
        assertEquals("여자친구와 통화하기", PartnerLabels.callPartner(Partner.Girlfriend))
        assertEquals("남자친구와 통화하기", PartnerLabels.callPartner(Partner.Boyfriend))
        assertEquals("여자친구", PartnerLabels.title(Partner.Girlfriend))
        assertEquals("남자친구", PartnerLabels.title(Partner.Boyfriend))
        assertEquals("남자친구가 되어라", PartnerLabels.becomeObjective(Partner.Boyfriend))
    }

    @Test
    fun `여러 캐릭터 묶음은 모두 같으면 그 호칭, 섞이면 연인`() {
        assertEquals(Partner.Girlfriend, PartnerLabels.group(emptyList()))
        assertEquals("여자친구", PartnerLabels.groupTitle(listOf(Partner.Girlfriend, Partner.Girlfriend)))
        assertEquals("남자친구", PartnerLabels.groupTitle(listOf(Partner.Boyfriend)))
        assertNull(PartnerLabels.group(listOf(Partner.Girlfriend, Partner.Boyfriend)))
        assertEquals("연인", PartnerLabels.groupTitle(listOf(Partner.Girlfriend, Partner.Boyfriend)))
        assertEquals("내 연인", PartnerLabels.myGroupTitle(listOf(Partner.Boyfriend, Partner.Girlfriend)))
        assertEquals("아침마다 여자친구가 깨워줘요", PartnerLabels.morningCallTeaser(emptyList()))
        assertEquals("아침마다 남자친구가 깨워줘요", PartnerLabels.morningCallTeaser(listOf(Partner.Boyfriend)))
    }

    @Test
    fun `다른 언어는 앱 번역, 서버 문구표가 있으면 그것`() {
        LocaleStore.select("ja-JP")
        assertEquals("彼氏", PartnerLabels.title(Partner.Boyfriend))
        LocaleStore.select("en-US")
        assertEquals("Call your boyfriend", PartnerLabels.callPartner(Partner.Boyfriend))
        RemoteConfig.setForTest(RemoteConfigValues(mapOf(
            "ui.copy" to """{"남자친구 만들기": {"ko": "남친 만들기", "en": "Win him over"}}""",
        )))
        assertEquals("Win him over", PartnerLabels.makeCouple(Partner.Boyfriend))
        LocaleStore.select("ko-KR")
        assertEquals("남친 만들기", PartnerLabels.makeCouple(Partner.Boyfriend))
    }

    @Test
    fun `단계 짧은 이름의 마지막 단계도 호칭을 따른다`() {
        assertEquals("여자친구", relationshipShortLabel(3))
        assertEquals("남자친구", relationshipShortLabel(3, partner = Partner.Boyfriend))
        assertEquals("썸타는 중", relationshipShortLabel(2, partner = Partner.Boyfriend))
    }
}
