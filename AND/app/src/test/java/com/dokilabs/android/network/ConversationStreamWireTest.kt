package com.dokilabs.android.network

import org.junit.Assert.*
import org.junit.Test
import java.net.ServerSocket
import java.util.concurrent.CountDownLatch
import java.util.concurrent.Executors
import java.util.concurrent.TimeUnit

class ConversationStreamWireTest {
    @Test fun completeTurnReturnsWhileServerKeepsStreamOpen() {
        ServerSocket(0).use { server ->
            val executor = Executors.newFixedThreadPool(2)
            val releaseServer = CountDownLatch(1)
            val serving = executor.submit {
                server.accept().use { socket ->
                    socket.soTimeout = 5000
                    val reader = socket.getInputStream().bufferedReader()
                    var length = 0
                    while (true) {
                        val line = reader.readLine() ?: break
                        if (line.isEmpty()) break
                        if (line.startsWith("Content-Length:", ignoreCase = true)) {
                            length = line.substringAfter(":").trim().toInt()
                        }
                    }
                    repeat(length) { reader.read() }
                    socket.getOutputStream().apply {
                        write("HTTP/1.1 200 OK\r\nContent-Type: text/event-stream\r\nX-Chat-Turn-ID: complete-turn\r\nConnection: keep-alive\r\n\r\n".toByteArray())
                        write("id: 1\nevent: output_ready\ndata: {}\n\nid: 2\nevent: assessment_ready\ndata: {}\n\n".toByteArray())
                        flush()
                    }
                    releaseServer.await(5, TimeUnit.SECONDS)
                }
            }
            try {
                val client = DokiApiClient(baseUrl = "http://127.0.0.1:${server.localPort}")
                val events = mutableListOf<String>()
                var cursor: String? = null
                val receiving = executor.submit<String?> {
                    client.stream("/messages:stream", "{}", onEventID = { cursor = it },
                        stopWhen = { events.contains("output_ready") && events.contains("assessment_ready") }) { event, _ ->
                        events += event
                    }
                }
                assertEquals("complete-turn", receiving.get(2, TimeUnit.SECONDS))
                assertEquals(listOf("output_ready", "assessment_ready"), events)
                assertEquals("2", cursor)
            } finally {
                releaseServer.countDown()
                serving.get(5, TimeUnit.SECONDS)
                executor.shutdownNow()
            }
        }
    }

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
