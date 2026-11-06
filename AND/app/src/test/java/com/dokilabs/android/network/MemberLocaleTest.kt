package com.dokilabs.android.network

import com.dokilabs.android.data.MemberProfile
import java.util.Collections
import java.util.Locale
import kotlinx.coroutines.runBlocking
import kotlinx.coroutines.async
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.delay
import java.util.concurrent.CountDownLatch
import java.util.concurrent.TimeUnit
import okhttp3.mockwebserver.Dispatcher
import okhttp3.mockwebserver.MockResponse
import okhttp3.mockwebserver.MockWebServer
import okhttp3.mockwebserver.RecordedRequest
import org.json.JSONObject
import org.junit.Assert.*
import org.junit.After
import org.junit.Test
import com.dokilabs.android.data.LocaleStore

class MemberLocaleTest {
    private val originalLocale: Locale = Locale.getDefault()

    // 통화가 계정 언어로 화면 언어를 맞추면(LocaleStore.select) 전역 상태가 남는다. 다른 테스트에 새지 않게 되돌린다.
    @After
    fun restoreLocale() {
        Locale.setDefault(originalLocale)
        LocaleStore.clearSelectionForTest()
    }

    private class AccountServer(private val rejectContent: Boolean = false, private val holdGet: Boolean = false, private val holdHindi: Boolean = false, private val rejectOnce: Boolean = false, private val missingContentEndpoint: Boolean = false) : AutoCloseable {
        private var rejectionConsumed = false
        val requestHeld = CountDownLatch(1)
        val releaseRequest = CountDownLatch(1)
        @Volatile var pinnedCallLocale: String? = null
        val bodies = Collections.synchronizedList(mutableListOf<Map<String, String>>())
        val owners = Collections.synchronizedList(mutableListOf<Pair<String?, Map<String, String>>>())
        val storyQueries = Collections.synchronizedList(mutableListOf<String>())
        val member = JSONObject().put("preferred_locale", JSONObject.NULL).put("content_locale", "ko")
        private val server = MockWebServer()

        init {
            server.dispatcher = object : Dispatcher() {
                override fun dispatch(request: RecordedRequest): MockResponse {
                    val path = request.requestUrl?.encodedPath
                    if (path == "/api/v1/members/me/preferences" && request.method == "PATCH") {
                        val body = JSONObject(request.body.readUtf8())
                        val values = body.keys().asSequence().associateWith { body.getString(it) }
                        bodies.add(values)
                        owners.add(request.getHeader("Authorization") to values)
                        val status = if (missingContentEndpoint && values.containsKey("content_locale")) 404
                            else if (values.size != 1 || rejectContent && values.containsKey("content_locale")) 422
                            else if (rejectOnce && !rejectionConsumed && values.containsKey("content_locale")) {
                                rejectionConsumed = true; 503
                            } else 200
                        if (holdHindi && values["content_locale"] == "hi" && requestHeld.count > 0) {
                            requestHeld.countDown()
                            check(releaseRequest.await(5, TimeUnit.SECONDS))
                        }
                        if (status == 200) values.forEach { (key, value) -> member.put(key, value) }
                        return MockResponse().setResponseCode(status).setBody(body.toString())
                    }
                    if (path == "/api/v1/characters/7") {
                        storyQueries.add(request.requestUrl?.query.orEmpty())
                        return MockResponse().setBody("""{"id":7,"stage":0,"stages":[]}""")
                    }
                    if (path == "/api/v1/conversations/7/calls") {
                        pinnedCallLocale = member.getString("content_locale")
                        return MockResponse().setBody("""{"call_id":31}""")
                    }
                    if (path == "/api/v1/members/me") {
                        val snapshot = member.toString()
                        if (holdGet) {
                            requestHeld.countDown()
                            check(releaseRequest.await(5, TimeUnit.SECONDS))
                        }
                        return MockResponse().setBody(snapshot)
                    }
                    return MockResponse().setResponseCode(404)
                }
            }
            server.start()
        }

        val client = DokiApiClient(server.url("/").toString().trimEnd('/')) { DokiSession.accessToken ?: "test-member-token" }
        val repository = DokiRepository(client)

        fun profile(ui: String? = null, content: String = "ko") = MemberProfile(
            id = 7, email = null, nickname = "Member", creditBalance = 0, followingCount = 0,
            birthDate = null, gender = null, preferredLocale = ui, contentLocale = content,
        )

        override fun close() { releaseRequest.countDown(); server.shutdown() }
    }

    @Test fun delayedAccountRestoreCannotOverwriteNewJapaneseSelection() = runBlocking {
        val previous = DokiSession.accessToken
        DokiSession.update("test-member-token", member = true)
        try {
            AccountServer(holdGet = true).use { state ->
                state.member.put("preferred_locale", "hi-IN")
                val restore = async(Dispatchers.Default) { state.repository.restorePreferredLocale("en-US") }
                assertTrue(state.requestHeld.await(3, TimeUnit.SECONDS))
                assertTrue(state.repository.updatePreferredLocale("ja-JP"))
                state.releaseRequest.countDown()
                assertNull(restore.await())
                assertEquals("ja", state.member.getString("content_locale"))
            }
        } finally { DokiSession.update(previous) }
    }

    @Test fun guestRestoreSavesCurrentHindiInsteadOfMemberUIPreference() = runBlocking {
        val previous = DokiSession.accessToken
        DokiSession.update("test-guest-token")
        try {
            AccountServer().use { state ->
                state.member.put("preferred_locale", "ja-JP")
                assertEquals("hi-IN", state.repository.restorePreferredLocale("hi-IN", isGuest = true))
                assertEquals(listOf(mapOf("content_locale" to "hi")), state.bodies)
            }
        } finally { DokiSession.update(previous) }
    }

    @Test fun guestCallStillStartsWhenServerLacksLocalePatchEndpoint() = runBlocking {
        val previous = DokiSession.accessToken
        DokiSession.update("test-guest-token")
        try {
            AccountServer(missingContentEndpoint = true).use { state ->
                assertEquals(CallStartResult.Started(31), state.repository.startCall("7"))
                assertEquals("ko", state.pinnedCallLocale)
            }
        } finally { DokiSession.update(previous) }
    }

    @Test fun memberCallDoesNotBypassMissingLocalePatchEndpoint() = runBlocking {
        val previous = DokiSession.accessToken
        DokiSession.update("test-member-token", member = true)
        try {
            AccountServer(missingContentEndpoint = true).use { state ->
                assertEquals(CallStartResult.Failed, state.repository.startCall("7"))
                assertNull(state.pinnedCallLocale)
            }
        } finally { DokiSession.update(previous) }
    }

    @Test fun delayedEarlierSaveCannotWinAgainstLatestSelection() = runBlocking {
        AccountServer(holdHindi = true).use { state ->
            val first = async(Dispatchers.Default) { state.repository.updatePreferredLocale("hi-IN") }
            assertTrue(state.requestHeld.await(3, TimeUnit.SECONDS))
            val latest = async(Dispatchers.Default) { state.repository.updatePreferredLocale("ja-JP") }
            delay(100)
            state.releaseRequest.countDown()
            first.await(); latest.await()
            assertEquals("ja", state.member.getString("content_locale"))
            assertEquals("ja-JP", state.member.getString("preferred_locale"))
        }
    }

    @Test fun freshCallWaitsForHindiContentWrite() = runBlocking {
        val previousToken = DokiSession.accessToken
        val previousLocale = Locale.getDefault()
        DokiSession.update("test-guest-token")
        Locale.setDefault(Locale.forLanguageTag("hi-IN"))
        try {
            AccountServer(holdHindi = true).use { state ->
                val save = async(Dispatchers.Default) { state.repository.updatePreferredLocale("hi-IN") }
                assertTrue(state.requestHeld.await(3, TimeUnit.SECONDS))
                val call = async(Dispatchers.Default) { state.repository.startCall("7") }
                delay(100)
                state.releaseRequest.countDown()
                save.await(); assertEquals(CallStartResult.Started(31), call.await())
                assertEquals("hi", state.pinnedCallLocale)
            }
        } finally { DokiSession.update(previousToken); Locale.setDefault(previousLocale) }
    }

    @Test fun freshCallUsesSavedHindiWhileInitialAccountGETIsDelayed() = runBlocking {
        val previous = DokiSession.accessToken
        val previousLocale = Locale.getDefault()
        DokiSession.update("test-member-token", member = true)
        Locale.setDefault(Locale.forLanguageTag("en-US"))
        try {
            AccountServer(holdGet = true).use { state ->
                state.member.put("preferred_locale", "hi-IN")
                val restore = async(Dispatchers.Default) { state.repository.restorePreferredLocale("en-US") }
                assertTrue(state.requestHeld.await(3, TimeUnit.SECONDS))
                val call = async(Dispatchers.Default) { state.repository.startCall("7") }
                delay(100); state.releaseRequest.countDown()
                restore.await(); assertEquals(CallStartResult.Started(31), call.await())
                assertEquals("hi", state.pinnedCallLocale)
            }
        } finally { DokiSession.update(previous); Locale.setDefault(previousLocale) }
    }

    @Test fun queuedOldAccountSelectionCannotUseNewMemberToken() = runBlocking {
        val previous = DokiSession.accessToken
        DokiSession.update("member-a-token", member = true)
        try {
            AccountServer(holdHindi = true).use { state ->
                val first = async(Dispatchers.Default) { state.repository.updatePreferredLocale("hi-IN") }
                assertTrue(state.requestHeld.await(3, TimeUnit.SECONDS))
                val oldChoice = state.repository.recordLocaleSelection("ja-JP")
                DokiSession.update("member-b-token", member = true)
                val stale = async(Dispatchers.Default) { state.repository.updatePreferredLocale("ja-JP", intentVersion = oldChoice) }
                delay(100); state.releaseRequest.countDown()
                first.await(); stale.await()
                assertFalse(state.owners.any { it.first == "Bearer member-b-token" && it.second.values.any { value -> value == "ja" || value == "ja-JP" } })
            }
        } finally { DokiSession.update(previous) }
    }

    @Test fun guestSelectionSavesOnlyContentWithItsAuthentication() = runBlocking {
        val previous = DokiSession.accessToken
        DokiSession.update("test-guest-token")
        try {
            AccountServer().use { state ->
                val choice = state.repository.recordLocaleSelection("hi-IN")
                assertTrue(state.repository.updatePreferredLocale("hi-IN", isGuest = true, intentVersion = choice))
                assertEquals(listOf(mapOf("content_locale" to "hi")), state.bodies)
                assertEquals("Bearer test-guest-token", state.owners.single().first)
            }
        } finally { DokiSession.update(previous) }
    }

    @Test fun recoveredServerRetriesDirtyHindiBeforeFreshCall() = runBlocking {
        val previous = DokiSession.accessToken
        DokiSession.update("test-guest-token")
        try {
            AccountServer(rejectOnce = true).use { state ->
                assertFalse(state.repository.updatePreferredLocale("hi-IN", isGuest = true))
                assertEquals(CallStartResult.Started(31), state.repository.startCall("7"))
                assertEquals("hi", state.pinnedCallLocale)
            }
        } finally { DokiSession.update(previous) }
    }

    @Test fun newAccountRestoreDoesNotWaitForOldAccountWrite() = runBlocking {
        val previous = DokiSession.accessToken
        DokiSession.update("member-a-token", member = true)
        try {
            AccountServer(holdHindi = true).use { state ->
                val first = async(Dispatchers.Default) { state.repository.updatePreferredLocale("hi-IN") }
                assertTrue(state.requestHeld.await(3, TimeUnit.SECONDS))
                DokiSession.update("member-b-token", member = true)
                state.member.put("preferred_locale", "en-US")
                val restore = async(Dispatchers.Default) { state.repository.restorePreferredLocale("hi-IN") }
                try { assertEquals("en-US", kotlinx.coroutines.withTimeout(1000) { restore.await() }) }
                finally { state.releaseRequest.countDown(); first.await() }
                assertTrue(state.owners.any { it.first == "Bearer member-b-token" && it.second == mapOf("content_locale" to "en") })
            }
        } finally { DokiSession.update(previous) }
    }

    @Test fun directColdStartRestoresSavedHindiWithoutRootEffect() = runBlocking {
        val previous = DokiSession.accessToken
        val previousLocale = Locale.getDefault()
        DokiSession.update("test-member-token", member = true)
        Locale.setDefault(Locale.forLanguageTag("en-US"))
        try {
            AccountServer().use { state ->
                state.member.put("preferred_locale", "hi-IN")
                assertEquals(CallStartResult.Started(31), state.repository.startCall("7"))
                assertEquals("hi", state.pinnedCallLocale)
            }
        } finally { DokiSession.update(previous); Locale.setDefault(previousLocale) }
    }

    @Test fun hindiSelectionPersistsBothAccountLanguages() = runBlocking {
        AccountServer().use { state ->
            assertTrue(state.repository.updatePreferredLocale("hi-IN"))
            val saved = JSONObject(state.client.get("/api/v1/members/me"))
            assertEquals("hi", saved.getString("content_locale"))
            assertEquals("hi-IN", saved.getString("preferred_locale"))
            assertEquals(listOf(mapOf("content_locale" to "hi"), mapOf("preferred_locale" to "hi-IN")), state.bodies)
        }
    }

    @Test fun existingLanguagesKeepTheirContentMapping() = runBlocking {
        for ((ui, content) in listOf("ko-KR" to "ko", "en-US" to "en", "ja-JP" to "ja")) {
            AccountServer().use { state ->
                assertTrue(state.repository.updatePreferredLocale(ui))
                assertEquals(content, JSONObject(state.client.get("/api/v1/members/me")).getString("content_locale"))
            }
        }
    }

    @Test fun rejectedContentDoesNotPublishUIPreference() = runBlocking {
        AccountServer(rejectContent = true).use { state ->
            assertFalse(state.repository.updatePreferredLocale("hi-IN"))
            assertEquals(listOf(mapOf("content_locale" to "hi")), state.bodies)
            assertTrue(JSONObject(state.client.get("/api/v1/members/me")).isNull("preferred_locale"))
        }
    }

    @Test fun firstSynchronizationPersistsDetectedHindi() = runBlocking {
        AccountServer().use { state ->
            assertEquals("hi-IN", state.repository.syncPreferredLocale("hi-IN", state.profile()))
            assertEquals("hi", JSONObject(state.client.get("/api/v1/members/me")).getString("content_locale"))
        }
    }

    @Test fun savedHindiRepairsLegacyContentWithoutRewritingUIPreference() = runBlocking {
        AccountServer().use { state ->
            assertEquals("hi-IN", state.repository.syncPreferredLocale("en-US", state.profile("hi-IN")))
            assertEquals(listOf(mapOf("content_locale" to "hi")), state.bodies)
        }
    }

    @Test fun synchronizedAccountDoesNotRewritePreferences() = runBlocking {
        AccountServer().use { state ->
            assertEquals("hi-IN", state.repository.syncPreferredLocale("ja-JP", state.profile("hi-IN", "hi")))
            assertTrue(state.bodies.isEmpty())
        }
    }

    @Test fun hindiStoryRequestsUseContentCodeForBothStageLoaders() = runBlocking {
        val previous = Locale.getDefault()
        try {
            Locale.setDefault(Locale.forLanguageTag("hi-IN"))
            AccountServer().use { state ->
                state.repository.fetchStageArtwork("7")
                state.repository.fetchStageCatalog("7")
                assertEquals(listOf("locale=hi", "locale=hi"), state.storyQueries)
            }
        } finally {
            Locale.setDefault(previous)
        }
    }
}
