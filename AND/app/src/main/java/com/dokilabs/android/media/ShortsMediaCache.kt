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
     * 숏츠(1~2MB)와 통화 영상(5~8MB, 한 단계 세트가 40~60편)이 함께 쓴다. 통화 한 단계 세트를
     * 통째로 미리 받아도 숏츠가 밀려나지 않게 넉넉히 둔다. 오래된 것부터 버린다.
     */
    private const val MAX_BYTES = 768L * 1024 * 1024

    @Volatile
    private var cache: SimpleCache? = null

    private fun cache(context: Context): SimpleCache =
        cache ?: synchronized(this) {
            cache ?: SimpleCache(
                java.io.File(context.applicationContext.cacheDir, "shorts-media"),
                LeastRecentlyUsedCacheEvictor(MAX_BYTES),
                StandaloneDatabaseProvider(context.applicationContext),
            ).also { cache = it }
        }

    /** 재생기에 물릴 데이터 소스. 받은 조각은 캐시에 남고 다음부터 디스크에서 읽는다. */
    fun dataSourceFactory(context: Context): DataSource.Factory =
        CacheDataSource.Factory()
            .setCache(cache(context))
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
        suspendCancellableCoroutine<Unit> { continuation ->
            val source = dataSourceFactory(context).createDataSource() as CacheDataSource
            val writer = CacheWriter(source, DataSpec(android.net.Uri.parse(url)), null, null)
            continuation.invokeOnCancellation { writer.cancel() }
            CoroutineScope(Dispatchers.IO).launch {
                runCatching { writer.cache() }
                if (continuation.isActive) continuation.resume(Unit)
            }
        }
    }
}
