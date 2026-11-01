package com.dokilabs.android.media

import android.content.Context
import androidx.media3.common.util.UnstableApi
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.Job
import kotlinx.coroutines.SupervisorJob
import kotlinx.coroutines.cancelAndJoin
import kotlinx.coroutines.currentCoroutineContext
import kotlinx.coroutines.isActive
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.first
import kotlinx.coroutines.launch

/**
 * 통화 영상 받기 줄의 순서 규칙. 안드로이드에 기대지 않아 단위 테스트로 잰다.
 *
 * - [append]: 뒤에 붙인다. 이미 줄에 있거나 지금 받는 것은 다시 넣지 않는다.
 * - [prioritize]: 주어진 순서 그대로 맨 앞으로 당긴다. 나머지는 그 뒤에 그대로 남는다.
 * - [replace]: 줄을 비우고 새로 채운다(지금 받는 한 편은 [current] 로 따로 둔다).
 */
internal class CallPrefetchQueue {
    private val pending = ArrayDeque<String>()
    var current: String? = null
        private set

    val snapshot: List<String> get() = pending.toList()

    fun append(urls: List<String>) {
        for (url in urls) {
            if (url.isBlank() || url == current || url in pending) continue
            pending.addLast(url)
        }
    }

    fun prioritize(urls: List<String>) {
        val front = urls.filter { it.isNotBlank() && it != current }.distinct()
        pending.removeAll(front.toSet())
        for (url in front.asReversed()) pending.addFirst(url)
    }

    fun replace(urls: List<String>) {
        pending.clear()
        append(urls)
    }

    fun clear() {
        pending.clear()
        current = null
    }

    /** 다음 한 편을 꺼내 [current] 로 둔다. 비었으면 null. */
    fun take(): String? {
        current = pending.removeFirstOrNull()
        return current
    }

    fun finish(url: String) {
        if (current == url) current = null
    }

    /** 급한 클립이 생기면 진행 중이던 배경 다운로드를 줄 뒤로 돌린다. */
    fun deferCurrent() {
        current?.let { pending.addLast(it) }
        current = null
    }

    /** 이 URL 들이 줄에도, 받는 중에도 없다 — 다 받았거나 실패했거나 줄이 비워졌다. */
    fun settled(urls: Collection<String>): Boolean = urls.none { it == current || it in pending }
}

/**
 * 통화 영상을 **한 줄로, 한 편씩** 받는다(iOS `CallMediaCache.startDraining`/`prefetchOrdered`).
 *
 * 예전에는 스토리 화면·연결 화면·통화 화면이 저마다 따로 받기 작업을 띄웠다. 그래서 통화에
 * 들어선 직후 연결 화면이 남긴 작업과 통화 화면의 배경 받기가 **같은 URL 을 동시에** 받았고,
 * 연결 중에 취소해도 연결 화면이 띄운 작업은 끝까지 받았다.
 *
 * 이제 받는 일은 여기 한 줄뿐이다.
 * - 스토리가 시작되면 그 단계 세트를 줄에 넣는다([replace]).
 * - 연결 화면은 지금 바로 쓸 것을 맨 앞으로 당기고([prioritize]) 마감까지 [awaitSettled] 로 기다린다.
 * - 통화 화면은 나머지를 뒤에 붙인다([append]). 이미 줄에 있거나 받는 중인 것은 건너뛴다.
 * - 연결을 취소하거나 통화를 나가면 [stop] — 받던 한 편도 `CacheWriter.cancel()` 로 끊는다.
 */
@UnstableApi
object CallMediaPrefetcher {
    private val scope = CoroutineScope(SupervisorJob() + Dispatchers.IO)
    private val lock = Any()
    private val queue = CallPrefetchQueue()
    private var worker: Job? = null
    /** 줄이 바뀔 때마다 올라간다. 기다리는 쪽이 이걸 보고 다시 확인한다. */
    private val version = MutableStateFlow(0L)

    fun append(context: Context, urls: List<String>) = edit(context) { queue.append(urls) }

    fun prioritize(context: Context, urls: List<String>) = edit(context) { queue.prioritize(urls) }

    /** 선택된 반응 영상이 배경 다운로드 한 편의 완료를 기다리지 않도록 먼저 받는다. */
    suspend fun prioritizeNow(context: Context, urls: List<String>, playingUrls: Collection<String> = emptyList()) {
        val urgent = urls.filter { it.isNotBlank() }.distinct()
        if (urgent.isEmpty()) return
        val running: Job?
        synchronized(lock) {
            // 화면의 대기 영상 자체를 받는 중이면 끊지 않는다. 그 다운로드를 끊으면
            // 반응 영상이 준비될 때까지 보이는 대기 화면도 버퍼링될 수 있다.
            running = worker.takeIf { queue.current != null && queue.current !in urgent && queue.current !in playingUrls }
            if (running != null) queue.deferCurrent()
            queue.prioritize(urgent)
            // 기존 일꾼을 자리에서 빼기 전에는 edit()가 새 일꾼을 띄우지 않는다.
            if (running == null && worker == null) worker = scope.launch { work(context.applicationContext) }
        }
        version.value += 1
        if (running != null) {
            running.cancelAndJoin()
            synchronized(lock) {
                if (worker === running) worker = null
                if (worker == null) worker = scope.launch { work(context.applicationContext) }
            }
            version.value += 1
        }
    }

    fun replace(context: Context, urls: List<String>) = edit(context) { queue.replace(urls) }

    /** 줄을 비우고 받던 한 편도 끊는다. 받은 조각은 캐시에 남는다. */
    fun stop() {
        val running: Job?
        synchronized(lock) {
            queue.clear()
            running = worker
            worker = null
        }
        running?.cancel()
        version.value += 1
    }

    /** 이 URL 들이 다 받아지거나(실패 포함) 줄에서 빠질 때까지 기다린다. 마감은 부르는 쪽이 건다. */
    suspend fun awaitSettled(urls: Collection<String>) {
        if (urls.isEmpty()) return
        version.first { synchronized(lock) { queue.settled(urls) } }
    }

    private fun edit(context: Context, change: () -> Unit) {
        val app = context.applicationContext
        synchronized(lock) {
            change()
            if (worker == null) worker = scope.launch { work(app) }
        }
        version.value += 1
    }

    private suspend fun work(context: Context) {
        val self = currentCoroutineContext()[Job]
        while (currentCoroutineContext().isActive) {
            // 줄이 비면 일꾼 자리를 같은 잠금 안에서 비운다. 그래야 그 사이 들어온 것을
            // 다음 [edit] 가 새 일꾼으로 받는다(놓치는 틈이 없다).
            val url = synchronized(lock) {
                val next = queue.take()
                if (next == null && worker === self) worker = null
                next
            } ?: break
            version.value += 1
            try {
                ShortsMediaCache.prefetchCall(context, url)
            } finally {
                // stop() 직후 새 통화가 같은 URL을 받기 시작했더라도 이전 일꾼이
                // 새 통화의 current를 지우지 않도록 자신의 작업일 때만 완료 처리한다.
                synchronized(lock) { if (worker === self) queue.finish(url) }
                version.value += 1
            }
        }
    }
}
