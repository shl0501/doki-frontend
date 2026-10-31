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
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.filled.ArrowForward
import androidx.compose.material.icons.filled.Bolt
import androidx.compose.material.icons.filled.Style
import androidx.compose.material.icons.outlined.Notifications
import androidx.compose.material3.Button
import androidx.compose.material3.Icon
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.collectAsState
import androidx.compose.runtime.rememberCoroutineScope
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
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.lerp
import androidx.compose.ui.layout.ContentScale
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.text.TextStyle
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

/*
 * 홈 탭(원격 스위치 `android.home_enabled` 가 켜졌을 때만 있다).
 *
 * 탐색(넘겨보기)은 한 사람씩만 보여서, 어떤 캐릭터가 있는지 훑어볼 길이 없었다. 홈은 배너와
 * 캐릭터 소개 목록으로 한눈에 보여 주고, 넘겨보기는 아래 '넘겨보며 찾기' 버튼으로 연다.
 * 숏츠 목록과 같은 어두운 바탕이다.
 */

private val HomeBackground = Color(0xFF0B0B0E)
private val HomeChipFill = Color(0xFF17181D)
private val HomeMuted = Color(0xFF9AA0A8)
private val HomePhotoFill = Color(0xFF2A2228)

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
    /** 칩별로 받은 목록. 칩을 오가도 다시 받지 않는다. '전체'는 키 "". */
    var rows by mutableStateOf<Map<String, List<HomeCharacterRow>>>(emptyMap())
    var loadingKeys by mutableStateOf<Set<String>>(emptySet())
    var failedKeys by mutableStateOf<Set<String>>(emptySet())
    var creditBalance by mutableStateOf<Int?>(null)
    /*
     * 어느 세션 몫으로 받았는가. 로그인·로그아웃하면 잠금·단계가 달라져 다시 받는다.
     * 배너·칩은 받기를 **마친 뒤에** 적는다 — 받는 도중 홈을 떠나 취소되면 다음에 다시 받게.
     */
    private var headerSession = -1L
    private var rowsSession = -1L
    val listState = LazyListState()

    private fun keyOf(category: String?) = category.orEmpty()

    suspend fun loadHeader(repository: DokiRepository, session: Long, force: Boolean = false) {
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

    /** 세션이 바뀌었으면 받아 둔 목록을 버린다. */
    fun syncSession(session: Long) {
        if (rowsSession == session) return
        rowsSession = session
        rows = emptyMap()
        failedKeys = emptySet()
    }

    suspend fun loadRows(repository: DokiRepository, category: String?, force: Boolean = false) {
        val key = keyOf(category)
        if (!force && (key in rows || key in loadingKeys)) return
        loadingKeys = loadingKeys + key
        failedKeys = failedKeys - key
        try {
            val loaded = repository.loadHomeCharacters(category)
            if (loaded == null) failedKeys = failedKeys + key else rows = rows + (key to loaded)
        } finally {
            loadingKeys = loadingKeys - key
        }
    }

    fun rowsFor(category: String?) = rows[keyOf(category)]
    fun isLoading(category: String?) = keyOf(category) in loadingKeys
    fun isFailed(category: String?) = keyOf(category) in failedKeys
}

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
    LaunchedEffect(session) { state.loadHeader(repository, session) }
    val selected = state.selectedCategory
    LaunchedEffect(selected, session) {
        state.syncSession(session)
        state.loadRows(repository, selected)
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
                    Text(
                        t("캐릭터 소개", "Characters"),
                        color = Color.White,
                        fontSize = 16.sp,
                        fontWeight = FontWeight.Bold,
                        modifier = Modifier.padding(start = 16.dp, end = 16.dp, top = 20.dp, bottom = 10.dp),
                    )
                }
                state.categories?.takeIf { it.categories.isNotEmpty() }?.let { categories ->
                    item(key = "chips") {
                        HomeCategoryChips(categories, selected) { state.selectedCategory = it }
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
                        HomeCharacterRowView(row) {
                            // 탐색 목록에 같은 캐릭터가 있으면 그쪽(영상 주소 등이 더 많다)으로 연다.
                            onCharacter(knownCharacters.firstOrNull { it.id == row.character.id } ?: row.character)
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
                                        if (state.categories == null) launch { state.loadHeader(repository, session, force = true) }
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
                color = Color.White,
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
                    Text("$credits", color = Color.White, fontSize = 13.sp, fontWeight = FontWeight.Bold)
                }
            }
            // 안 읽은 공지를 값싸게 알 길이 없어(서버에 읽음 기록이 없다) 빨간 점은 달지 않는다.
            Box(
                Modifier.size(36.dp).clip(CircleShape).background(HomeChipFill).clickable(onClick = onNotices),
                contentAlignment = Alignment.Center,
            ) {
                Icon(Icons.Outlined.Notifications, LocaleStore.text("공지사항", "Notices"), tint = Color.White, modifier = Modifier.size(20.dp))
            }
        }
        Box(Modifier.fillMaxWidth().height(1.dp).alpha(progress).background(Color.White.copy(alpha = 0.08f)))
    }
}

@Composable
private fun HomeBannerPager(banners: List<HomeBanner>, onBanner: (HomeBannerLink) -> Unit) {
    val pager = rememberPagerState { banners.size }
    Box(
        Modifier
            .padding(start = 16.dp, end = 16.dp, top = 14.dp)
            .fillMaxWidth()
            .height(168.dp)
            .clip(RoundedCornerShape(18.dp)),
    ) {
        HorizontalPager(state = pager, modifier = Modifier.fillMaxSize()) { page ->
            val banner = banners[page]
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
                Column(Modifier.padding(start = 16.dp, top = 16.dp, end = 140.dp)) {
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
            Row(
                Modifier.align(Alignment.BottomStart).padding(start = 16.dp, bottom = 14.dp),
                horizontalArrangement = Arrangement.spacedBy(4.dp),
            ) {
                banners.indices.forEach { index ->
                    val active = index == pager.currentPage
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
                "${pager.currentPage + 1} / ${banners.size}",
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
                    .background(if (active) Color.White else HomeChipFill)
                    .clickable { onSelect(key) }
                    .padding(horizontal = 14.dp),
                contentAlignment = Alignment.Center,
            ) {
                Text(
                    label,
                    color = if (active) DokiColors.PrimaryText else Color.White.copy(alpha = 0.8f),
                    fontSize = 13.sp,
                    fontWeight = if (active) FontWeight.Bold else FontWeight.SemiBold,
                    maxLines = 1,
                )
            }
        }
    }
}

@Composable
private fun HomeCharacterRowView(row: HomeCharacterRow, onClick: () -> Unit) {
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
            row.badge?.let { badge ->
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
                    color = Color.White,
                    fontSize = 15.sp,
                    fontWeight = FontWeight.Bold,
                    maxLines = 1,
                    overflow = TextOverflow.Ellipsis,
                    modifier = Modifier.alignByBaseline().weight(1f, fill = false),
                )
                if (meta.isNotEmpty()) {
                    Text(
                        meta,
                        color = HomeMuted,
                        fontSize = 12.sp,
                        maxLines = 1,
                        overflow = TextOverflow.Ellipsis,
                        modifier = Modifier.alignByBaseline(),
                    )
                }
            }
            line?.let {
                Text(
                    it,
                    color = Color.White.copy(alpha = 0.8f),
                    fontSize = 13.sp,
                    lineHeight = 19.sp,
                    maxLines = 2,
                    overflow = TextOverflow.Ellipsis,
                    modifier = Modifier.padding(top = 5.dp),
                )
            }
            if (character.tags.isNotEmpty()) {
                Text(
                    character.tags.take(3).joinToString(" ") { "#$it" },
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
    BoxWithConstraints(modifier.fillMaxWidth().height(fab)) {
        // 앞 여백 10 + 얼굴 + 사이 10 + 글자 + 사이 10 + 화살표 20 + 뒤 여백 18.
        val natural = 10.dp + facesWidth + (if (faces.isEmpty()) 0.dp else 10.dp) + labelWidth + 10.dp + 20.dp + 18.dp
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
                .shadow(
                    12.dp,
                    CircleShape,
                    ambientColor = lerp(Color.Black, DokiColors.RomancePink, progress),
                    spotColor = lerp(Color.Black, DokiColors.RomancePink, progress),
                )
                .clip(CircleShape)
                .background(Brush.linearGradient(listOf(DokiColors.RomancePink, DokiColors.ChallengeOrange)))
                .background(Color.White.copy(alpha = 1f - progress))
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
                        Text(title, style = titleStyle, color = DokiColors.PrimaryText, maxLines = 1, overflow = TextOverflow.Ellipsis)
                        Text(subtitle, style = subtitleStyle, color = DokiColors.SecondaryText, maxLines = 1, overflow = TextOverflow.Ellipsis)
                    }
                    Icon(Icons.Default.ArrowForward, null, tint = DokiColors.RomancePinkAction, modifier = Modifier.size(20.dp))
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
