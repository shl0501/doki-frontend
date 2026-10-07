package com.dokilabs.android.network

import org.junit.Assert.*
import org.junit.Test
import java.net.ServerSocket
import java.util.concurrent.Executors
import java.util.concurrent.TimeUnit

class ConversationStreamWireTest {
    @Test fun interruptedPostRecoversUsingGetAndTheLastReceivedEventId() {
        ServerSocket(0).use { server ->
            val executor = Executors.newSingleThreadExecutor()
            val requests = mutableListOf<String>()
            val replies = listOf(
                "id: 1\nevent: accepted\ndata: {}\n\nid: 2\nevent: sentence\ndata: {\"text\":\"partial\"}\n\n",
                "id: 3\nevent: output_ready\ndata: {\"segments\":[{\"text\":\"partial answer\"}]}\n\n",
            )
            val serving = executor.submit {
                replies.forEach { body ->
                    server.accept().use { socket ->
                        socket.soTimeout = 5000
                        val reader = socket.getInputStream().bufferedReader()
                        val headers = mutableListOf<String>()
                        while (true) {
                            val line = reader.readLine() ?: break
                            if (line.isEmpty()) break
                            headers += line
                        }
                        val length = headers.firstOrNull { it.startsWith("Content-Length:", ignoreCase = true) }
                            ?.substringAfter(":")?.trim()?.toInt() ?: 0
                        repeat(length) { reader.read() }
                        requests += headers.joinToString("\n")
                        val bytes = body.toByteArray()
                        socket.getOutputStream().apply {
                            write("HTTP/1.1 200 OK\r\nContent-Type: text/event-stream\r\nX-Chat-Turn-ID: same-turn\r\nContent-Length: ${bytes.size}\r\nConnection: close\r\n\r\n".toByteArray())
                            write(bytes)
                            flush()
                        }
                    }
                }
            }
            try {
                val client = DokiApiClient(baseUrl = "http://127.0.0.1:${server.localPort}")
                val progress = ConversationStreamProgress()
                var cursor: String? = null
                var turnId: String? = null
                val presented = mutableListOf<String>()
                client.stream("/messages:stream", "{}", onOpen = { turnId = it }, onEventID = { cursor = it }) { event, data ->
                    presented += progress.accept(event, data)
                }
                assertEquals("same-turn", turnId)
                assertEquals("2", cursor)
                assertFalse(progress.committed)
                client.streamGet("/turns/$turnId/events", lastEventId = cursor, onEventID = { cursor = it }) { event, data ->
                    presented += progress.accept(event, data)
                }
                serving.get(5, TimeUnit.SECONDS)
                assertTrue(progress.committed)
                assertEquals("3", cursor)
                assertEquals(listOf("partial"), presented)
                assertEquals("partial answer", progress.reply)
                assertTrue(requests[0].startsWith("POST /messages:stream"))
                assertTrue(requests[1].startsWith("GET /turns/same-turn/events"))
                assertTrue(requests[1].contains("Last-Event-ID: 2"))
                assertEquals(1, requests.count { it.startsWith("POST") })
            } finally {
                executor.shutdownNow()
            }
        }
    }
}
