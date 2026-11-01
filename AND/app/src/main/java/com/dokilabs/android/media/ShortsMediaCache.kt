package com.dokilabs.android.media

import android.content.Context
import androidx.media3.common.util.UnstableApi
import androidx.media3.datasource.DataSource
import androidx.media3.datasource.DataSpec
import androidx.media3.datasource.DefaultHttpDataSource
import androidx.media3.datasource.cache.CacheDataSource
import androidx.media3.datasource.cache.CacheWriter
import androidx.media3.datasource.cache.LeastRecentlyUsedCacheEvictor
import androidx.media3.datasource.cache.SimpleCache
import androidx.media3.database.StandaloneDatabaseProvider
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.launch
import kotlinx.coroutines.suspendCancellableCoroutine
import kotlin.coroutines.resume

/**
 * 쇼츠 클립을 디스크에 받아 두고 거기서 읽는다.
 *
 * 캐시가 없으면 넘길 때마다, 그리고 **한 바퀴 돌 때마다** 같은 파일을 다시 받는다.
 * 클립이 6초(1.6Mbps)인데 회선 여유가 3배가 안 되면 그 재다운로드가 그대로 끊김으로
 * 보인다. iOS 는 아예 "전체 다운로드가 끝난 파일만" 열고(`ShortsView.prepareFullVideos`),
 * 재생 중에는 네트워크를 쓰지 않는다. 같은 규칙을 여기서도 지킨다.
 */
@UnstableApi
object ShortsMediaCache {
    /**
     * 통화는 열린 다른 단계까지 수백 편을 받을 수 있다. 쇼츠와 한 LRU 캐시를 공유하면
     * 통화 다운로드가 쇼츠를 밀어내므로 디스크 한도 안에서 두 영역을 분리한다.
     */
    private const val SHORTS_MAX_BYTES = 128L * 1024 * 1024
    private const val CALL_MAX_BYTES = 640L * 1024 * 1024

    @Volatile
    private var shortsCache: SimpleCache? = null
    @Volatile
    private var callCache: SimpleCache? = null

    private fun shortsCache(context: Context): SimpleCache =
        shortsCache ?: synchronized(this) {
            shortsCache ?: SimpleCache(
                java.io.File(context.applicationContext.cacheDir, "shorts-media"),
                LeastRecentlyUsedCacheEvictor(SHORTS_MAX_BYTES),
                StandaloneDatabaseProvider(context.applicationContext),
            ).also { shortsCache = it }
        }

    private fun callCache(context: Context): SimpleCache =
        callCache ?: synchronized(this) {
            callCache ?: SimpleCache(
                java.io.File(context.applicationContext.cacheDir, "call-media"),
                LeastRecentlyUsedCacheEvictor(CALL_MAX_BYTES),
                StandaloneDatabaseProvider(context.applicationContext),
            ).also { callCache = it }
        }

    /** 재생기에 물릴 데이터 소스. 받은 조각은 캐시에 남고 다음부터 디스크에서 읽는다. */
    fun dataSourceFactory(context: Context): DataSource.Factory =
        dataSourceFactory(shortsCache(context))

    /** 통화 재생기와 통화 미리 받기가 같은 캐시를 쓰되 쇼츠 캐시와는 분리한다. */
    fun callDataSourceFactory(context: Context): DataSource.Factory =
        dataSourceFactory(callCache(context))

    private fun dataSourceFactory(cache: SimpleCache): DataSource.Factory =
        CacheDataSource.Factory()
            .setCache(cache)
            .setUpstreamDataSourceFactory(
                DefaultHttpDataSource.Factory()
                    .setConnectTimeoutMs(15_000)
                    .setReadTimeoutMs(15_000)
                    .setAllowCrossProtocolRedirects(true),
            )
            // 캐시 쓰기가 실패해도 재생은 계속한다 — 디스크가 꽉 찼다고 화면이 멈추면 안 된다.
            .setFlags(CacheDataSource.FLAG_IGNORE_CACHE_ON_ERROR)

    /**
     * 아직 안 본 편을 미리 받아 둔다.
     *
     * 실패해도 조용히 넘어간다. 미리 받기는 있으면 좋은 것이지 재생의 전제가 아니다 —
     * 여기서 예외를 올리면 다음 편으로 넘기는 것까지 막힌다.
     */
    suspend fun prefetch(context: Context, url: String?) {
        if (url.isNullOrBlank()) return
        prefetch(dataSourceFactory(context), url)
    }

    suspend fun prefetchCall(context: Context, url: String?) {
        if (url.isNullOrBlank()) return
        prefetch(callDataSourceFactory(context), url)
    }

    private suspend fun prefetch(factory: DataSource.Factory, url: String) {
        suspendCancellableCoroutine<Unit> { continuation ->
            val source = factory.createDataSource() as CacheDataSource
            val writer = CacheWriter(source, DataSpec(android.net.Uri.parse(url)), null, null)
            continuation.invokeOnCancellation { writer.cancel() }
            CoroutineScope(Dispatchers.IO).launch {
                runCatching { writer.cache() }
                if (continuation.isActive) continuation.resume(Unit)
            }
        }
    }
}
