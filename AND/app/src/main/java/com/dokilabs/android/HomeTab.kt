package com.dokilabs.android

import androidx.compose.animation.core.animateFloatAsState
import androidx.compose.animation.core.tween
import androidx.compose.foundation.BorderStroke
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.interaction.MutableInteractionSource
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.BoxWithConstraints
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.PaddingValues
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxHeight
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.offset
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.requiredWidth
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.statusBarsPadding
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.LazyListState
import androidx.compose.foundation.lazy.LazyRow
import androidx.compose.foundation.lazy.items
import androidx.compose.foundation.pager.HorizontalPager
import androidx.compose.foundation.pager.rememberPagerState
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.interaction.collectIsDraggedAsState
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.filled.ArrowForward
import androidx.compose.material.icons.filled.Bolt
import androidx.compose.material.icons.filled.DarkMode
import androidx.compose.material.icons.filled.KeyboardArrowLeft
import androidx.compose.material.icons.filled.KeyboardArrowRight
import androidx.compose.material.icons.filled.LightMode
import androidx.compose.material.icons.filled.Style
import androidx.compose.material.icons.outlined.Notifications
import androidx.compose.material3.Button
import androidx.compose.material3.Icon
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.collectAsState
import androidx.compose.runtime.rememberCoroutineScope
import kotlinx.coroutines.delay
import kotlinx.coroutines.launch
import androidx.compose.runtime.Stable
import androidx.compose.runtime.derivedStateOf
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.alpha
import androidx.compose.ui.draw.clip
import androidx.compose.ui.draw.shadow
import androidx.compose.ui.graphics.graphicsLayer
import androidx.compose.animation.core.animateFloat
import androidx.compose.foundation.layout.wrapContentSize
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.lerp
import androidx.compose.ui.graphics.vector.ImageVector
import androidx.compose.ui.layout.ContentScale
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.rememberTextMeasurer
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.lerp
import androidx.compose.ui.unit.sp
import com.dokilabs.android.data.CharacterCategories
import com.dokilabs.android.data.DokiCharacter
import com.dokilabs.android.data.HomeBanner
import com.dokilabs.android.data.HomeBannerLink
import com.dokilabs.android.data.HomeCharacterRow
import com.dokilabs.android.data.LocaleStore
import com.dokilabs.android.network.DokiRepository
import com.dokilabs.android.network.DokiSession
import com.dokilabs.android.ui.DokiColors
import com.dokilabs.android.ui.ThemeMode
import com.dokilabs.android.ui.ThemeStore

/*
 * 홈 탭(원격 스위치 `android.home_enabled` 가 켜졌을 때만 있다).
 *
 * 탐색(넘겨보기)은 한 사람씩만 보여서, 어떤 캐릭터가 있는지 훑어볼 길이 없었다. 홈은 배너와
 * 캐릭터 소개 목록으로 한눈에 보여 주고, 넘겨보기는 아래 '넘겨보며 찾기' 버튼으로 연다.
 * 숏츠 목록과 같은 어두운 바탕이다.
 */

// 설정 > 화면 모드를 따른다(ThemeStore). 다크는 시안 G1 그대로, 라이트는 앱의 밝은 바탕.
// 사진·배너 위 글자는 어느 모드든 흰색이다 — 사진 위에 깔린 어둠 때문이다.
private val HomeBackground: Color get() = if (ThemeStore.isDark) Color(0xFF0B0B0E) else Color(0xFFF8F9FB)
private val HomeChipFill: Color get() = if (ThemeStore.isDark) Color(0xFF17181D) else Color(0xFFECEEF2)
private val HomeMuted: Color get() = if (ThemeStore.isDark) Color(0xFF9AA0A8) else Color(0xFF7C8590)
private val HomePhotoFill: Color get() = if (ThemeStore.isDark) Color(0xFF2A2228) else Color(0xFFEDE7EA)
/** 바탕 위 글자. */
private val HomeText: Color get() = if (ThemeStore.isDark) Color.White else Color(0xFF07080A)

/**
 * 홈 화면의 상태. 화면 밖(DokiApp)에 든다 — 프로필을 다녀오면 홈이 컴포지션에서 빠지는데,
 * 그때마다 배너·목록을 다시 받고 스크롤이 맨 위로 튀면 보던 자리를 잃는다.
 */
@Stable
internal class HomeFeedState {
    /** null 이면 아직 못 받았거나 실패 — 둘 다 배너 칸을 숨긴다. */
    var banners by mutableStateOf<List<HomeBanner>?>(null)
    var categories by mutableStateOf<CharacterCategories?>(null)
    /** 고른 칩. null 이면 '전체'. */
    var selectedCategory by mutableStateOf<String?>(null)
    /** 정렬. [HomeSort.Popular] 은 서버가 이번 주 순위를 매긴다(순위 스위치가 꺼져 있으면 순위 없이 온다). */
    var selectedSort by mutableStateOf(HomeSort.Popular)
    /** 칩별로 받은 목록. 칩을 오가도 다시 받지 않는다. '전체'는 키 "". */
    var rows by mutableStateOf<Map<String, List<HomeCharacterRow>>>(emptyMap())
    var loadingKeys by mutableStateOf<Set<String>>(emptySet())
    var failedKeys by mutableStateOf<Set<String>>(emptySet())
    var creditBalance by mutableStateOf<Int?>(null)
    /*
     * 어느 세션·언어 몫으로 받았는가. 로그인·로그아웃하면 잠금·단계가 달라지고, 앱 언어를 바꾸면
     * 소개·칩·배너 글자가 달라져 다시 받는다.
     * 배너·칩은 받기를 **마친 뒤에** 적는다 — 받는 도중 홈을 떠나 취소되면 다음에 다시 받게.
     */
    private var headerSession: String? = null
    private var rowsSession: String? = null
    val listState = LazyListState()

    private fun keyOf(category: String?, sort: HomeSort = selectedSort) = "${category.orEmpty()}|${sort.query}"

    suspend fun loadHeader(repository: DokiRepository, session: String, force: Boolean = false) {
        if (!force && headerSession == session) return
        val loadedBanners = repository.loadHomeBanners()
        val loaded = repository.loadCharacterCategories()
        banners = loadedBanners
        categories = loaded
        headerSession = session
        // 고른 칩이 서버에서 사라졌으면 '전체'로 돌린다.
        if (selectedCategory != null && loaded?.categories?.none { it.key == selectedCategory } != false) {
            selectedCategory = null
        }
    }

    /** 세션이나 언어가 바뀌었으면 받아 둔 목록을 버린다. */
    fun syncSession(session: String) {
        if (rowsSession == session) return
        rowsSession = session
        rows = emptyMap()
        failedKeys = emptySet()
    }

    suspend fun loadRows(repository: DokiRepository, category: String?, force: Boolean = false, sort: HomeSort = selectedSort) {
        val key = keyOf(category, sort)
        if (!force && (key in rows || key in loadingKeys)) return
        loadingKeys = loadingKeys + key
        failedKeys = failedKeys - key
        try {
            val loaded = repository.loadHomeCharacters(category, sort.query)
            if (loaded == null) failedKeys = failedKeys + key else rows = rows + (key to loaded)
        } finally {
            loadingKeys = loadingKeys - key
        }
    }

    fun rowsFor(category: String?) = rows[keyOf(category)]
    fun isLoading(category: String?) = keyOf(category) in loadingKeys
    fun isFailed(category: String?) = keyOf(category) in failedKeys
}

/** 홈 캐릭터 정렬. [query] 는 `GET /characters?sort=` 값. */
internal enum class HomeSort(val query: String) { Popular("popular"), New("new") }

@Composable
internal fun HomeScreen(
    state: HomeFeedState,
    repository: DokiRepository,
    /** 탐색 목록(이미 받아 둔 것). 넘겨보기 버튼의 얼굴과, 목록이 비었을 때의 대체로 쓴다. */
    knownCharacters: List<DokiCharacter>,
    /** 크레딧 잔액을 보일지(StorePolicy.sellsDigitalGoods + 회원). MY 탭과 같은 조건이다. */
    showsCredits: Boolean,
    onCredits: (() -> Unit)?,
    onNotices: () -> Unit,
    onCharacter: (DokiCharacter) -> Unit,
    onBanner: (HomeBannerLink) -> Unit,
    onSwipe: () -> Unit,
) {
    fun t(ko: String, en: String) = LocaleStore.text(ko, en)
    val session by DokiSession.changes.collectAsState()
    val scope = rememberCoroutineScope()
    val contentKey = "$session|${LocaleStore.language()}"
    LaunchedEffect(contentKey) { state.loadHeader(repository, contentKey) }
    val selected = state.selectedCategory
    val sort = state.selectedSort
    LaunchedEffect(selected, sort, contentKey) {
        state.syncSession(contentKey)
        state.loadRows(repository, selected, sort = sort)
    }
    // 잔액은 통화·구매로 자주 바뀐다. 홈에 올 때마다 다시 읽는다(MY 탭과 같은 /members/me).
    LaunchedEffect(showsCredits) {
        if (showsCredits) repository.loadMemberProfile()?.let { state.creditBalance = it.creditBalance }
    }

    val listState = state.listState
    val density = LocalDensity.current
    val collapsed by remember {
        derivedStateOf {
            listState.firstVisibleItemIndex > 0 ||
                listState.firstVisibleItemScrollOffset > with(density) { 24.dp.toPx() }
        }
    }
    // 배너가 목록보다 늦게 오면 LazyColumn 이 보던 첫 줄('캐릭터 소개')을 붙잡고 있어 배너가 화면 위로
    // 밀려 숨는다. 맨 위에 있던 중이면 배너까지 올려 보여 준다.
    val hasBanners = !state.banners.isNullOrEmpty()
    LaunchedEffect(hasBanners) {
        if (hasBanners && listState.firstVisibleItemIndex <= 1 && listState.firstVisibleItemScrollOffset == 0) {
            listState.scrollToItem(0)
        }
    }
    // 0 = 맨 위(흰 알약), 1 = 내려감(둥근 버튼). 헤더 제목 크기도 같은 값으로 줄인다.
    val progress by animateFloatAsState(if (collapsed) 1f else 0f, tween(320), label = "homeCollapse")

    val rows = state.rowsFor(selected)
    val faces = (state.rowsFor(null) ?: rows).orEmpty().map { it.character }.ifEmpty { knownCharacters }
        .filter { !it.locked && !it.imageUrl.isNullOrBlank() }
        .take(3)

    Box(Modifier.fillMaxSize().background(HomeBackground)) {
        Column(Modifier.fillMaxSize()) {
            HomeHeader(
                progress = progress,
                credits = state.creditBalance.takeIf { showsCredits },
                onCredits = onCredits,
                onNotices = onNotices,
            )
            LazyColumn(
                state = listState,
                modifier = Modifier.fillMaxWidth().weight(1f),
                // 아래 넘겨보기 버튼(56dp + 16dp 띄움)에 마지막 줄이 가리지 않게.
                contentPadding = PaddingValues(bottom = 96.dp),
            ) {
                state.banners?.takeIf { it.isNotEmpty() }?.let { banners ->
                    item(key = "banners") { HomeBannerPager(banners, onBanner) }
                }
                item(key = "section") {
                    Row(
                        Modifier.fillMaxWidth().padding(start = 16.dp, end = 16.dp, top = 20.dp, bottom = 10.dp),
                        verticalAlignment = Alignment.CenterVertically,
                    ) {
                        Text(
                            t("캐릭터", "Characters"),
                            color = HomeText,
                            fontSize = 16.sp,
                            fontWeight = FontWeight.Bold,
                            modifier = Modifier.weight(1f),
                        )
                        HomeSortToggle(sort) { state.selectedSort = it }
                    }
                }
                state.categories?.takeIf { it.categories.isNotEmpty() }?.let { categories ->
                    item(key = "chips") {
                        HomeCategoryChips(categories, selected) { state.selectedCategory = it }
                    }
                }
                // 1~3위 카드. 인기순이고 서버가 순위를 실어 줬을 때만(순위 스위치가 꺼져 있으면 없다).
                val podium = rows?.take(3)?.takeIf { top -> sort == HomeSort.Popular && top.size == 3 && top.all { it.rank != null } }
                if (podium != null) {
                    item(key = "podium") {
                        HomePodium(podium, waveKey = "${selected.orEmpty()}|${sort.query}") { row ->
                            onCharacter(knownCharacters.firstOrNull { it.id == row.character.id } ?: row.character)
                        }
                    }
                }
                when {
                    rows != null && rows.isEmpty() -> item(key = "empty") {
                        Text(
                            t("아직 이 분류의 캐릭터가 없어요", "No characters in this category yet"),
                            color = HomeMuted,
                            fontSize = 14.sp,
                            modifier = Modifier.fillMaxWidth().padding(horizontal = 16.dp, vertical = 40.dp),
                            textAlign = androidx.compose.ui.text.style.TextAlign.Center,
                        )
                    }
                    rows != null -> items(rows, key = { "c-${it.character.id}" }) { row ->
                        // 탐색 목록에 같은 캐릭터가 있으면 그쪽(영상 주소·해시태그가 더 많다)을 쓴다.
                        // 캐릭터 목록 API(`/characters`)는 해시태그를 싣지 않는다.
                        val known = knownCharacters.firstOrNull { it.id == row.character.id }
                        HomeCharacterRowView(row, tags = row.character.tags.ifEmpty { known?.tags.orEmpty() }) {
                            onCharacter(known ?: row.character)
                        }
                    }
                    state.isFailed(selected) -> item(key = "failed") {
                        Column(
                            Modifier.fillMaxWidth().padding(horizontal = 24.dp, vertical = 40.dp),
                            horizontalAlignment = Alignment.CenterHorizontally,
                        ) {
                            EmptyStateContent(
                                t("캐릭터를 불러오지 못했어요", "Couldn't load characters"),
                                t("연결 상태를 확인하고 다시 시도해 주세요.", "Check your connection and try again."),
                                dark = true,
                            )
                            Button(
                                onClick = {
                                    scope.launch {
                                        // 칩 줄도 못 받았으면 함께 다시 받는다.
                                        if (state.categories == null) launch { state.loadHeader(repository, contentKey, force = true) }
                                        state.loadRows(repository, selected, force = true)
                                    }
                                },
                                modifier = Modifier.padding(top = 20.dp),
                            ) { Text(t("다시 시도", "Retry")) }
                        }
                    }
                    // 받는 중에는 아무것도 깔지 않는다(탐색과 같다) — 빈 안내를 잠깐 띄우면 거짓말이 된다.
                    else -> Unit
                }
            }
        }
        // 맨 아래 목록이 버튼 뒤로 스며들게 하는 어둠. 터치는 받지 않는다.
        Box(
            Modifier
                .align(Alignment.BottomCenter)
                .fillMaxWidth()
                .height(110.dp)
                .background(Brush.verticalGradient(listOf(Color.Transparent, HomeBackground.copy(alpha = 0.95f)))),
        )
        SwipeEntryButton(
            progress = progress,
            faces = faces,
            onClick = onSwipe,
            modifier = Modifier.align(Alignment.BottomCenter).padding(bottom = 16.dp),
        )
    }
}

@Composable
private fun HomeHeader(progress: Float, credits: Int?, onCredits: (() -> Unit)?, onNotices: () -> Unit) {
    Column(Modifier.fillMaxWidth().statusBarsPadding()) {
        Row(
            Modifier.fillMaxWidth().padding(start = 16.dp, end = 16.dp, top = 6.dp, bottom = 10.dp),
            verticalAlignment = Alignment.CenterVertically,
            horizontalArrangement = Arrangement.spacedBy(8.dp),
        ) {
            Text(
                LocaleStore.text("홈", "Home"),
                color = HomeText,
                // 내려가면 22 → 17 로 줄여 목록 자리를 내준다(시안 G3).
                fontSize = (22f - 5f * progress).sp,
                fontWeight = FontWeight.Bold,
                modifier = Modifier.weight(1f),
            )
            if (credits != null) {
                Row(
                    Modifier
                        .clip(RoundedCornerShape(14.dp))
                        .background(HomeChipFill)
                        .then(if (onCredits != null) Modifier.clickable(onClick = onCredits) else Modifier)
                        .padding(horizontal = 10.dp, vertical = 5.dp),
                    verticalAlignment = Alignment.CenterVertically,
                ) {
                    Icon(Icons.Default.Bolt, LocaleStore.text("보유 크레딧", "Credit balance"), tint = DokiColors.CreditOrange, modifier = Modifier.size(15.dp))
                    Spacer(Modifier.width(4.dp))
                    Text("$credits", color = HomeText, fontSize = 13.sp, fontWeight = FontWeight.Bold)
                }
            }
            HomeThemeToggle()
            // 안 읽은 공지를 값싸게 알 길이 없어(서버에 읽음 기록이 없다) 빨간 점은 달지 않는다.
            Box(
                Modifier.size(36.dp).clip(CircleShape).background(HomeChipFill).clickable(onClick = onNotices),
                contentAlignment = Alignment.Center,
            ) {
                Icon(Icons.Outlined.Notifications, LocaleStore.text("공지사항", "Notices"), tint = HomeText, modifier = Modifier.size(20.dp))
            }
        }
        Box(Modifier.fillMaxWidth().height(1.dp).alpha(progress).background(HomeText.copy(alpha = 0.08f)))
    }
}

/** 지금과 반대 모드로 바꾸는 버튼. 설정 > 화면 모드와 같은 값을 쓴다(기기에만 저장). */
@Composable
private fun HomeThemeToggle() {
    val context = LocalContext.current
    val dark = ThemeStore.isDark
    Box(
        Modifier.size(36.dp).clip(CircleShape).background(HomeChipFill)
            .clickable { ThemeStore.set(context, if (dark) ThemeMode.Light else ThemeMode.Dark) },
        contentAlignment = Alignment.Center,
    ) {
        Icon(
            if (dark) Icons.Default.LightMode else Icons.Default.DarkMode,
            if (dark) LocaleStore.text("라이트 모드로 바꾸기", "Switch to light mode") else LocaleStore.text("다크 모드로 바꾸기", "Switch to dark mode"),
            tint = HomeText,
            modifier = Modifier.size(20.dp),
        )
    }
}

/** 배너가 다음 장으로 저절로 넘어가는 간격. */
private const val BANNER_AUTO_MS = 4_000L

/** 배너 칸을 몇 바퀴 길이로 둘까. 하루 종일 넘겨도 끝에 닿지 않을 만큼. */
private const val BANNER_LOOP_ROUNDS = 10_000

@Composable
private fun HomeBannerPager(banners: List<HomeBanner>, onBanner: (HomeBannerLink) -> Unit) {
    val count = banners.size
    // 끝에서 첫 장으로 이어지게 칸을 길게 두고, 칸 번호를 장 수로 나눠 어느 장인지 정한다.
    // 가운데서 시작해 양쪽 어디로 넘겨도 끝이 나오지 않는다.
    val loopPages = if (count > 1) count * BANNER_LOOP_ROUNDS else count
    val pager = rememberPagerState(initialPage = if (count > 1) count * (BANNER_LOOP_ROUNDS / 2) else 0) { loopPages }
    val scope = rememberCoroutineScope()
    val shown = if (count > 0) pager.currentPage % count else 0
    fun go(page: Int) { scope.launch { pager.animateScrollToPage(page) } }
    // 혼자 넘기는 동안은 멈추고, 넘긴 뒤에는 그 장에서 다시 센다.
    val dragged by pager.interactionSource.collectIsDraggedAsState()
    LaunchedEffect(count, pager.settledPage, dragged) {
        if (count < 2 || dragged) return@LaunchedEffect
        delay(BANNER_AUTO_MS)
        pager.animateScrollToPage(pager.settledPage + 1)
    }
    Box(
        Modifier
            .padding(start = 16.dp, end = 16.dp, top = 14.dp)
            .fillMaxWidth()
            .height(250.dp)
            .clip(RoundedCornerShape(18.dp)),
    ) {
        HorizontalPager(state = pager, modifier = Modifier.fillMaxSize()) { page ->
            val banner = banners[page % count]
            BoxWithConstraints(
                Modifier
                    .fillMaxSize()
                    .background(
                        Brush.linearGradient(
                            listOf(Color(0xFF5A4A55), Color(0xFF2A2228), Color(0xFF121014)),
                        ),
                    )
                    .clickable { onBanner(banner.link) },
            ) {
                if (!banner.imageUrl.isNullOrBlank()) {
                    DokiImage(
                        banner.imageUrl,
                        null,
                        ContentScale.Crop,
                        Modifier.align(Alignment.CenterEnd).fillMaxHeight().width(maxWidth * 0.62f),
                    )
                }
                Box(
                    Modifier.fillMaxSize().background(
                        Brush.horizontalGradient(
                            0f to Color.Black.copy(alpha = 0.8f),
                            0.55f to Color.Black.copy(alpha = 0.4f),
                            1f to Color.Transparent,
                        ),
                    ),
                )
                Column(Modifier.padding(start = if (count > 1) 52.dp else 16.dp, top = 16.dp, end = 120.dp)) {
                    banner.badge?.let { badge ->
                        Text(
                            badge,
                            color = Color.White,
                            fontSize = 11.sp,
                            fontWeight = FontWeight.Bold,
                            maxLines = 1,
                            modifier = Modifier
                                .padding(bottom = 10.dp)
                                .clip(RoundedCornerShape(10.dp))
                                .background(DokiColors.RomancePink)
                                .padding(horizontal = 8.dp, vertical = 3.dp),
                        )
                    }
                    Text(
                        banner.title,
                        color = Color.White,
                        fontSize = 19.sp,
                        lineHeight = 25.sp,
                        fontWeight = FontWeight.Bold,
                        maxLines = 2,
                        overflow = TextOverflow.Ellipsis,
                    )
                    banner.subtitle?.let {
                        Text(
                            it,
                            color = Color.White.copy(alpha = 0.8f),
                            fontSize = 12.sp,
                            maxLines = 1,
                            overflow = TextOverflow.Ellipsis,
                            modifier = Modifier.padding(top = 4.dp),
                        )
                    }
                }
            }
        }
        if (banners.size > 1) {
            HomeBannerArrow(
                Icons.Default.KeyboardArrowLeft,
                LocaleStore.text("이전 배너", "Previous banner"),
                Modifier.align(Alignment.CenterStart).padding(start = 8.dp),
            ) { go(pager.currentPage - 1) }
            HomeBannerArrow(
                Icons.Default.KeyboardArrowRight,
                LocaleStore.text("다음 배너", "Next banner"),
                Modifier.align(Alignment.CenterEnd).padding(end = 8.dp),
            ) { go(pager.currentPage + 1) }
            Row(
                Modifier.align(Alignment.BottomStart).padding(start = 16.dp, bottom = 14.dp),
                horizontalArrangement = Arrangement.spacedBy(4.dp),
            ) {
                banners.indices.forEach { index ->
                    val active = index == shown
                    Box(
                        Modifier
                            .width(if (active) 16.dp else 6.dp)
                            .height(6.dp)
                            .clip(CircleShape)
                            .background(if (active) Color.White else Color.White.copy(alpha = 0.4f)),
                    )
                }
            }
            Text(
                "${shown + 1} / ${banners.size}",
                color = Color.White,
                fontSize = 11.sp,
                fontWeight = FontWeight.Bold,
                modifier = Modifier
                    .align(Alignment.BottomEnd)
                    .padding(end = 12.dp, bottom = 12.dp)
                    .clip(RoundedCornerShape(10.dp))
                    .background(Color.Black.copy(alpha = 0.35f))
                    .padding(horizontal = 8.dp, vertical = 3.dp),
            )
        }
    }
}

@Composable
private fun HomeBannerArrow(icon: ImageVector, label: String, modifier: Modifier, onClick: () -> Unit) {
    Box(
        modifier.size(34.dp).clip(CircleShape).background(Color.Black.copy(alpha = 0.35f)).clickable(onClick = onClick),
        contentAlignment = Alignment.Center,
    ) {
        Icon(icon, label, tint = Color.White, modifier = Modifier.size(22.dp))
    }
}

@Composable
private fun HomeCategoryChips(categories: CharacterCategories, selected: String?, onSelect: (String?) -> Unit) {
    val chips = listOf<Pair<String?, String>>(null to categories.allLabel) + categories.categories.map { it.key to it.label }
    LazyRow(
        contentPadding = PaddingValues(start = 16.dp, end = 16.dp, bottom = 12.dp),
        horizontalArrangement = Arrangement.spacedBy(6.dp),
    ) {
        items(chips, key = { it.first ?: "" }) { (key, label) ->
            val active = key == selected
            Box(
                Modifier
                    .height(32.dp)
                    .clip(RoundedCornerShape(16.dp))
                    .background(if (active) HomeText else HomeChipFill)
                    .clickable { onSelect(key) }
                    .padding(horizontal = 14.dp),
                contentAlignment = Alignment.Center,
            ) {
                Text(
                    label,
                    color = if (active) HomeBackground else HomeText.copy(alpha = 0.8f),
                    fontSize = 13.sp,
                    fontWeight = if (active) FontWeight.Bold else FontWeight.SemiBold,
                    maxLines = 1,
                )
            }
        }
    }
}

@Composable
private fun HomeCharacterRowView(row: HomeCharacterRow, tags: List<String>, onClick: () -> Unit) {
    val character = row.character
    val meta = listOfNotNull(
        character.age?.takeIf { it.isNotBlank() }?.let { LocaleStore.text("{n}세", "Age {n}").replace("{n}", it) },
        character.job?.takeIf { it.isNotBlank() },
    ).joinToString(" · ")
    val line = row.tagline?.takeIf { it.isNotBlank() } ?: character.description.takeIf { it.isNotBlank() }
    Row(
        Modifier
            .fillMaxWidth()
            .clickable(onClick = onClick)
            .padding(start = 16.dp, end = 16.dp, bottom = 12.dp),
        horizontalArrangement = Arrangement.spacedBy(12.dp),
        verticalAlignment = Alignment.CenterVertically,
    ) {
        Box(
            Modifier
                .width(84.dp)
                .height(108.dp)
                .clip(RoundedCornerShape(12.dp))
                .background(HomePhotoFill),
        ) {
            if (!character.imageUrl.isNullOrBlank()) {
                DokiImage(character.imageUrl, character.name, ContentScale.Crop, Modifier.fillMaxSize())
            }
            row.rank?.let { rank ->
                Text(
                    "$rank",
                    color = Color.White,
                    fontSize = 12.sp,
                    fontWeight = FontWeight.Black,
                    textAlign = androidx.compose.ui.text.style.TextAlign.Center,
                    modifier = Modifier
                        .align(Alignment.TopStart)
                        .padding(6.dp)
                        .size(22.dp)
                        .clip(CircleShape)
                        .background(if (rank <= 3) DokiColors.RomancePink else Color.Black.copy(alpha = 0.65f))
                        .wrapContentSize(Alignment.Center),
                )
            }
            if (row.rank == null) row.badge?.let { badge ->
                Text(
                    badge,
                    color = Color.White,
                    fontSize = 10.sp,
                    fontWeight = FontWeight.Black,
                    maxLines = 1,
                    modifier = Modifier
                        .align(Alignment.TopStart)
                        .padding(6.dp)
                        .clip(RoundedCornerShape(8.dp))
                        .background(DokiColors.RomancePink)
                        .padding(horizontal = 6.dp, vertical = 2.dp),
                )
            }
        }
        Column(Modifier.weight(1f)) {
            Row(verticalAlignment = Alignment.Bottom, horizontalArrangement = Arrangement.spacedBy(6.dp)) {
                Text(
                    character.name,
                    color = HomeText,
                    fontSize = 15.sp,
                    fontWeight = FontWeight.Bold,
                    maxLines = 1,
                    // 이름은 줄이지 않는다. 길면 나이·직업 쪽이 말줄임으로 줄어든다.
                    softWrap = false,
                    modifier = Modifier.alignByBaseline(),
                )
                if (meta.isNotEmpty()) {
                    Text(
                        meta,
                        color = HomeMuted,
                        fontSize = 12.sp,
                        maxLines = 1,
                        overflow = TextOverflow.Ellipsis,
                        modifier = Modifier.alignByBaseline().weight(1f, fill = row.rankChange != null),
                    )
                }
                row.rankChange?.let { change -> RankChangeLabel(change, Modifier.alignByBaseline()) }
            }
            line?.let {
                Text(
                    it,
                    color = HomeText.copy(alpha = 0.8f),
                    fontSize = 13.sp,
                    lineHeight = 19.sp,
                    maxLines = 2,
                    overflow = TextOverflow.Ellipsis,
                    modifier = Modifier.padding(top = 5.dp),
                )
            }
            if (tags.isNotEmpty()) {
                Text(
                    tags.take(3).joinToString(" ") { "#$it" },
                    color = HomeMuted,
                    fontSize = 11.sp,
                    maxLines = 1,
                    overflow = TextOverflow.Ellipsis,
                    modifier = Modifier.padding(top = 5.dp),
                )
            }
        }
    }
}

/**
 * '넘겨보며 찾기'. 맨 위에서는 바 위 가운데 흰 알약(얼굴 셋 + 글자 + 화살표), 내려가면
 * 오른쪽 아래 둥근 분홍 버튼으로 줄어든다(시안 G1→G2→G3). [progress] 0 = 알약, 1 = 둥근 버튼.
 */
@Composable
private fun SwipeEntryButton(
    progress: Float,
    faces: List<DokiCharacter>,
    onClick: () -> Unit,
    modifier: Modifier = Modifier,
) {
    val title = LocaleStore.text("넘겨보며 찾기", "Swipe to discover")
    val subtitle = LocaleStore.text("캐릭터를 넘겨보며 찾아보세요", "Swipe through characters")
    val titleStyle = TextStyle(fontSize = 15.sp, fontWeight = FontWeight.Bold)
    val subtitleStyle = TextStyle(fontSize = 11.sp)
    // 알약 폭은 글자에 맞춘다. 언어마다 글자 길이가 달라 고정 폭(시안 240)이면 영어가 잘린다.
    val measurer = rememberTextMeasurer()
    val density = LocalDensity.current
    val labelWidth = remember(title, subtitle) {
        with(density) {
            maxOf(
                measurer.measure(title, titleStyle, softWrap = false, maxLines = 1).size.width,
                measurer.measure(subtitle, subtitleStyle, softWrap = false, maxLines = 1).size.width,
            ).toDp()
        }
    }
    val facesWidth = if (faces.isEmpty()) 0.dp else 36.dp + 24.dp * (faces.size - 1)
    val fab = 56.dp
    // 눈에 잘 띄게: 분홍 알약 뒤로 2.4초마다 퍼지는 물결, 화살표는 오른쪽으로 살짝 밀었다 돌아온다.
    val pulse = androidx.compose.animation.core.rememberInfiniteTransition(label = "swipePulse")
    val ring by pulse.animateFloat(
        initialValue = 0f,
        targetValue = 1f,
        animationSpec = androidx.compose.animation.core.infiniteRepeatable(
            androidx.compose.animation.core.tween(2400, easing = androidx.compose.animation.core.FastOutSlowInEasing),
        ),
        label = "swipeRing",
    )
    val nudge by pulse.animateFloat(
        initialValue = 0f,
        targetValue = 1f,
        animationSpec = androidx.compose.animation.core.infiniteRepeatable(
            androidx.compose.animation.core.keyframes {
                durationMillis = 2400
                0f at 0
                0f at 1500
                1f at 1750
                0f at 2000
            },
        ),
        label = "swipeNudge",
    )
    BoxWithConstraints(modifier.fillMaxWidth().height(fab)) {
        // 앞 여백 10 + 얼굴 + 사이 10 + 글자 + 사이 10 + 화살표 동그라미 28(물결 때 5 밀림) + 뒤 여백 18.
        val natural = 10.dp + facesWidth + (if (faces.isEmpty()) 0.dp else 10.dp) + labelWidth + 10.dp + 33.dp + 18.dp
        val pillWidth = natural.coerceIn(fab, maxWidth - 32.dp)
        val width = lerp(pillWidth, fab, progress)
        val x = lerp((maxWidth - pillWidth) / 2, maxWidth - 16.dp - fab, progress)
        val pillAlpha = (1f - progress * 2f).coerceIn(0f, 1f)
        val fabAlpha = (progress * 2f - 1f).coerceIn(0f, 1f)
        Box(
            Modifier
                .offset(x = x)
                .width(width)
                .height(fab)
                .graphicsLayer {
                    // 긴 알약은 가로로 조금만(퍼센트가 같으면 옆으로 너무 퍼진다), 둥근 버튼은 고르게.
                    scaleX = 1f + ring * (0.08f + 0.27f * progress)
                    scaleY = 1f + ring * 0.35f
                    alpha = 0.55f * (1f - ring)
                }
                .clip(CircleShape)
                .background(Brush.linearGradient(listOf(DokiColors.RomancePink, DokiColors.ChallengeOrange))),
        )
        Box(
            Modifier
                .offset(x = x)
                .width(width)
                .height(fab)
                .shadow(
                    12.dp,
                    CircleShape,
                    ambientColor = DokiColors.RomancePink,
                    spotColor = DokiColors.RomancePink,
                )
                .clip(CircleShape)
                .background(Brush.linearGradient(listOf(DokiColors.RomancePink, DokiColors.ChallengeOrange)))
                .clickable(onClick = onClick),
            contentAlignment = Alignment.Center,
        ) {
            if (pillAlpha > 0f) {
                Row(
                    Modifier
                        .align(Alignment.CenterStart)
                        .requiredWidth(pillWidth)
                        .alpha(pillAlpha)
                        .padding(start = 10.dp, end = 18.dp),
                    verticalAlignment = Alignment.CenterVertically,
                    horizontalArrangement = Arrangement.spacedBy(10.dp),
                ) {
                    if (faces.isNotEmpty()) {
                        Box(Modifier.width(facesWidth).height(36.dp)) {
                            faces.forEachIndexed { index, face ->
                                Box(
                                    Modifier
                                        .offset(x = 24.dp * index)
                                        .size(36.dp)
                                        .clip(CircleShape)
                                        .background(HomePhotoFill)
                                        .border(BorderStroke(2.dp, Color.White), CircleShape),
                                ) {
                                    DokiImage(face.imageUrl, null, ContentScale.Crop, Modifier.fillMaxSize().padding(2.dp).clip(CircleShape))
                                }
                            }
                        }
                    }
                    Column(Modifier.weight(1f)) {
                        Text(title, style = titleStyle, color = Color.White, maxLines = 1, overflow = TextOverflow.Ellipsis)
                        Text(subtitle, style = subtitleStyle, color = Color.White.copy(alpha = 0.85f), maxLines = 1, overflow = TextOverflow.Ellipsis)
                    }
                    Box(
                        Modifier
                            .offset(x = (5f * nudge).dp)
                            .size(28.dp)
                            .clip(CircleShape)
                            .background(Color.White),
                        contentAlignment = Alignment.Center,
                    ) {
                        Icon(Icons.Default.ArrowForward, null, tint = DokiColors.RomancePinkAction, modifier = Modifier.size(18.dp))
                    }
                }
            }
            if (fabAlpha > 0f) {
                Icon(
                    Icons.Default.Style,
                    contentDescription = title,
                    tint = Color.White,
                    modifier = Modifier.size(28.dp).alpha(fabAlpha),
                )
            }
        }
    }
}


@Composable
private fun HomeSortToggle(sort: HomeSort, onSelect: (HomeSort) -> Unit) {
    Row(
        Modifier.clip(RoundedCornerShape(14.dp)).background(HomeChipFill).padding(2.dp),
    ) {
        listOf(
            HomeSort.Popular to LocaleStore.text("인기순", "Popular"),
            HomeSort.New to LocaleStore.text("새로 온 순", "Newest"),
        ).forEach { (value, label) ->
            val active = value == sort
            Text(
                label,
                color = if (active) HomeText else HomeMuted,
                fontSize = 12.sp,
                fontWeight = FontWeight.Bold,
                modifier = Modifier
                    .clip(RoundedCornerShape(12.dp))
                    .background(if (active) HomeText.copy(alpha = 0.12f) else Color.Transparent)
                    .clickable { onSelect(value) }
                    .padding(horizontal = 10.dp, vertical = 4.dp),
            )
        }
    }
}

/** 지난주 대비 변동. 올라가면 분홍 ▲, 내려가면 파랑 ▼, 그대로면 '–'. */
@Composable
private fun RankChangeLabel(change: Int, modifier: Modifier = Modifier) {
    val (text, color) = when {
        change > 0 -> "▲ $change" to DokiColors.RomancePink
        change < 0 -> "▼ ${-change}" to Color(0xFF5B8CFF)
        else -> "–" to HomeMuted
    }
    Text(text, color = color, fontSize = 11.sp, fontWeight = FontWeight.Bold, maxLines = 1, modifier = modifier.padding(start = 6.dp))
}

/*
 * 1~3위 카드(시안 H11). 2위·1위·3위를 왼쪽부터 놓고, 화면에 들어올 때 물결처럼 왼쪽부터 차례로
 * 아래에서 튀어 오른다(살짝 넘쳤다 제자리). 다 올라온 뒤에는 세 장이 박자를 달리해 아주 작게 출렁인다.
 * [waveKey] 가 바뀌면(칩·정렬을 바꾸면) 다시 튀어 오른다.
 */
@Composable
private fun HomePodium(top: List<HomeCharacterRow>, waveKey: String, onClick: (HomeCharacterRow) -> Unit) {
    val order = listOf(top[1] to 2, top[0] to 1, top[2] to 3)
    val bob = androidx.compose.animation.core.rememberInfiniteTransition(label = "podiumBob")
    Row(
        Modifier.fillMaxWidth().padding(start = 16.dp, end = 16.dp, top = 2.dp, bottom = 14.dp),
        horizontalArrangement = Arrangement.spacedBy(8.dp),
        verticalAlignment = Alignment.Bottom,
    ) {
        order.forEachIndexed { slot, (row, rank) ->
            val rise = remember(waveKey) { androidx.compose.animation.core.Animatable(0f) }
            LaunchedEffect(waveKey) {
                rise.snapTo(0f)
                kotlinx.coroutines.delay(140L * slot)
                rise.animateTo(1f, androidx.compose.animation.core.spring(dampingRatio = 0.55f, stiffness = 260f))
            }
            val wave by bob.animateFloat(
                initialValue = 0f,
                targetValue = 1f,
                animationSpec = androidx.compose.animation.core.infiniteRepeatable(
                    androidx.compose.animation.core.tween(2400, easing = androidx.compose.animation.core.LinearEasing),
                    initialStartOffset = androidx.compose.animation.core.StartOffset(280 * slot),
                ),
                label = "podiumWave$slot",
            )
            val density = LocalDensity.current
            Column(
                Modifier
                    .weight(1f)
                    .graphicsLayer {
                        val progress = rise.value
                        alpha = progress.coerceIn(0f, 1f)
                        val bobPx = with(density) { 5.dp.toPx() } * kotlin.math.sin(wave * 2f * Math.PI.toFloat()).toFloat() * progress.coerceIn(0f, 1f)
                        translationY = (1f - progress) * with(density) { 46.dp.toPx() } - bobPx
                        val scale = 0.92f + 0.08f * progress
                        scaleX = scale
                        scaleY = scale
                    }
                    .clickable { onClick(row) },
            ) {
                Box(
                    Modifier
                        .fillMaxWidth()
                        .height(if (rank == 1) 176.dp else 150.dp)
                        .clip(RoundedCornerShape(14.dp))
                        .background(HomePhotoFill),
                ) {
                    if (!row.character.imageUrl.isNullOrBlank()) {
                        DokiImage(row.character.imageUrl, row.character.name, ContentScale.Crop, Modifier.fillMaxSize())
                    }
                    Text(
                        "$rank",
                        color = Color.White,
                        fontSize = 13.sp,
                        fontWeight = FontWeight.Black,
                        textAlign = androidx.compose.ui.text.style.TextAlign.Center,
                        modifier = Modifier
                            .padding(7.dp)
                            .size(24.dp)
                            .clip(CircleShape)
                            .background(if (rank == 1) DokiColors.RomancePink else Color.Black.copy(alpha = 0.65f))
                            .wrapContentSize(Alignment.Center),
                    )
                }
                Text(row.character.name, color = HomeText, fontSize = 13.sp, fontWeight = FontWeight.Bold, maxLines = 1, overflow = TextOverflow.Ellipsis, modifier = Modifier.padding(top = 6.dp))
                row.character.job?.takeIf { it.isNotBlank() }?.let {
                    Text(it, color = HomeMuted, fontSize = 11.sp, maxLines = 1, overflow = TextOverflow.Ellipsis)
                }
            }
        }
    }
}
