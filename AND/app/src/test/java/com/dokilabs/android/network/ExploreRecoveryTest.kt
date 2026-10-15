package com.dokilabs.android.network

import java.util.Locale
import kotlinx.coroutines.runBlocking
import okhttp3.mockwebserver.Dispatcher
import okhttp3.mockwebserver.MockResponse
import okhttp3.mockwebserver.MockWebServer
import okhttp3.mockwebserver.RecordedRequest
import org.junit.Assert.*
import org.junit.Test

class ExploreRecoveryTest {
    @Test fun exploreFailureIsDistinctFromEmptyFeedAndRetryCanRecover() = runBlocking {
        val token = DokiSession.accessToken
        val member = DokiSession.isMember
        val previousLocale = Locale.getDefault()
        DokiSession.update("test-member-token", member = true)
        Locale.setDefault(Locale.US)
        val queries = mutableListOf<String?>()
        val shortsQueries = mutableListOf<String?>()
        var failExplore = true
        val server = MockWebServer()
        server.dispatcher = object : Dispatcher() {
            override fun dispatch(request: RecordedRequest): MockResponse {
                if (request.requestUrl?.encodedPath == DokiEndpoints.EXPLORE) {
                    queries.add(request.requestUrl?.queryParameter("locale"))
                    return if (failExplore) MockResponse().setResponseCode(503)
                    else MockResponse().setBody("""{"characters":[],"next_cursor":null}""")
                }
                if (request.requestUrl?.encodedPath == DokiEndpoints.SHORTS) {
                    shortsQueries.add(request.requestUrl?.queryParameter("locale"))
                }
                return MockResponse().setBody("""{"characters":[],"items":[],"conversations":[]}""")
            }
        }
        server.start()
        try {
            val repository = DokiRepository(DokiApiClient(server.url("/").toString().trimEnd('/')) { "test-member-token" })
            val failed = repository.loadHome()
            assertTrue(failed.exploreLoadFailed)
            assertTrue(failed.characters.isEmpty())
            failExplore = false
            val recovered = repository.loadHome()
            assertFalse(recovered.exploreLoadFailed)
            assertTrue(recovered.characters.isEmpty())
            assertEquals(listOf("en", "en"), queries)
            assertEquals(listOf("en", "en"), shortsQueries)
        } finally {
            server.shutdown()
            DokiSession.update(token, member = member)
            Locale.setDefault(previousLocale)
        }
    }
}
