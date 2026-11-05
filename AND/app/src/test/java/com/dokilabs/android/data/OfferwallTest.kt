package com.dokilabs.android.data

import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test

/** 무료 크레딧 충전소 목록 읽기. 웹 `domain/offerwall.test.js` 와 같은 규칙. */
class OfferwallTest {
    @Test fun readsProviders() {
        val providers = Offerwall.parseProviders(
            """[{"provider":"adpopcorn","title":"애드팝콘","url":"https://offer.example.com/wall?uid=7"},
               {"provider":"dev","title":"개발","url":"http://localhost:8080/wall"}]""",
        )
        assertEquals(
            listOf(
                OfferwallProvider("adpopcorn", "애드팝콘", "https://offer.example.com/wall?uid=7"),
                OfferwallProvider("dev", "개발", "http://localhost:8080/wall"),
            ),
            providers,
        )
    }

    @Test fun keepsOnlyHttpUrls() {
        val providers = Offerwall.parseProviders(
            """[{"provider":"a","title":"A","url":"javascript:alert(1)"},
               {"provider":"b","title":"B","url":"intent://x#Intent;scheme=y;end"},
               {"provider":"c","title":"C","url":"market://details?id=x"},
               {"provider":"d","title":"D","url":"file:///etc/hosts"},
               {"provider":"e","title":"E","url":"https://"},
               {"provider":"f","title":"F","url":"not a url"},
               {"provider":"g","title":"G","url":42},
               {"provider":"h","title":"H","url":" HTTPS://ok.example.com/w "}]""",
        )
        assertEquals(listOf("h"), providers.map { it.provider })
        assertEquals("HTTPS://ok.example.com/w", providers.single().url)
    }

    @Test fun malformedBodyIsEmpty() {
        assertTrue(Offerwall.parseProviders(null).isEmpty())
        assertTrue(Offerwall.parseProviders("").isEmpty())
        assertTrue(Offerwall.parseProviders("not json").isEmpty())
        assertTrue(Offerwall.parseProviders("""{"detail":"Not Found"}""").isEmpty())
        assertTrue(Offerwall.parseProviders("[]").isEmpty())
        assertTrue(Offerwall.parseProviders("""[1,"x",null]""").isEmpty())
    }

    @Test fun dropsMissingProviderAndDuplicatesAndFallsBackTitle() {
        val providers = Offerwall.parseProviders(
            """[{"title":"no id","url":"https://a.example.com"},
               {"provider":"  ","url":"https://a.example.com"},
               {"provider":"x","title":"  ","url":"https://x.example.com"},
               {"provider":"x","title":"second","url":"https://y.example.com"},
               {"provider":"z","title":null,"url":"https://z.example.com"}]""",
        )
        assertEquals(listOf(OfferwallProvider("x", "x", "https://x.example.com"), OfferwallProvider("z", "z", "https://z.example.com")), providers)
    }

    @Test fun safeUrl() {
        assertNull(Offerwall.safeUrl(null))
        assertNull(Offerwall.safeUrl("  "))
        assertNull(Offerwall.safeUrl("javascript:void(0)"))
        assertEquals("https://a.example.com/p", Offerwall.safeUrl("https://a.example.com/p"))
    }

    @Test fun earnedCredits() {
        assertEquals(30, Offerwall.earnedCredits(100, 130))
        assertEquals(0, Offerwall.earnedCredits(100, 90))
        assertEquals(0, Offerwall.earnedCredits(100, 100))
        assertEquals(0, Offerwall.earnedCredits(null, 130))
        assertEquals(0, Offerwall.earnedCredits(100, null))
    }

    @Test fun tnkOpensWithSdkOthersInWebView() {
        assertTrue(Offerwall.opensWithTnkSdk(OfferwallProvider("tnk", "TNK", "https://www.tnkfactory.com/")))
        assertTrue(Offerwall.opensWithTnkSdk(OfferwallProvider("TNK", "TNK", "https://www.tnkfactory.com/")))
        assertFalse(Offerwall.opensWithTnkSdk(OfferwallProvider("adpopcorn", "애드팝콘", "https://offer.example.com/")))
        assertFalse(Offerwall.opensWithTnkSdk(OfferwallProvider("tnk2", "x", "https://offer.example.com/")))
    }

    /** 서버는 TNK 콜백의 md_user_nm 을 회원 번호로 읽는다. 회원을 모르면 열지 않는다. */
    @Test fun tnkUserNameIsMemberId() {
        assertEquals("42", Offerwall.tnkUserName(42))
        assertNull(Offerwall.tnkUserName(null))
        assertNull(Offerwall.tnkUserName(0))
        assertNull(Offerwall.tnkUserName(-1))
    }
}
