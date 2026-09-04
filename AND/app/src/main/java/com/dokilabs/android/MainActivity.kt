package com.dokilabs.android

import android.app.Activity
import android.content.Intent
import android.net.Uri
import android.os.Bundle
import android.provider.Settings
import android.view.LayoutInflater
import androidx.activity.ComponentActivity
import androidx.activity.compose.BackHandler
import androidx.activity.compose.setContent
import androidx.activity.enableEdgeToEdge
import androidx.compose.animation.AnimatedVisibility
import androidx.compose.animation.core.Animatable
import androidx.compose.animation.core.Spring
import androidx.compose.animation.core.animateFloatAsState
import androidx.compose.animation.core.spring
import androidx.compose.animation.core.tween
import androidx.compose.foundation.BorderStroke
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.interaction.MutableInteractionSource
import androidx.compose.foundation.interaction.collectIsPressedAsState
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.RowScope
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.WindowInsets
import androidx.compose.foundation.layout.aspectRatio
import androidx.compose.foundation.layout.fillMaxHeight
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.navigationBarsPadding
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.statusBarsPadding
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.widthIn
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.LazyRow
import androidx.compose.foundation.lazy.grid.GridCells
import androidx.compose.foundation.lazy.grid.LazyVerticalGrid
import androidx.compose.foundation.lazy.grid.items
import androidx.compose.foundation.lazy.grid.rememberLazyGridState
import androidx.compose.foundation.lazy.items
import androidx.compose.foundation.lazy.itemsIndexed
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.gestures.detectDragGestures
import androidx.compose.material.icons.filled.PersonAdd
import androidx.compose.foundation.gestures.detectTapGestures
import androidx.compose.foundation.pager.HorizontalPager
import androidx.compose.foundation.pager.rememberPagerState
import androidx.compose.foundation.verticalScroll
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.filled.ArrowBack
import androidx.compose.material.icons.filled.WbTwilight
import androidx.compose.material.icons.filled.AutoAwesome
import androidx.compose.material.icons.filled.Bolt
import androidx.compose.material.icons.filled.Diamond
import androidx.compose.material.icons.filled.Badge
import androidx.compose.material.icons.filled.Block
import androidx.compose.material.icons.filled.CallEnd
import androidx.compose.material.icons.filled.ChatBubble
import androidx.compose.material.icons.filled.Check
import androidx.compose.material.icons.filled.ChevronRight
import androidx.compose.material.icons.filled.Close
import androidx.compose.material.icons.filled.ClosedCaption
import androidx.compose.material.icons.filled.Explore
import androidx.compose.material.icons.filled.ExpandLess
import androidx.compose.material.icons.filled.ExpandMore
import androidx.compose.material.icons.filled.Favorite
import androidx.compose.material.icons.filled.GridView
import androidx.compose.material.icons.filled.FavoriteBorder
import androidx.compose.material.icons.filled.LocalFireDepartment
import androidx.compose.material.icons.filled.Lock
import androidx.compose.material.icons.filled.Language
import androidx.compose.material.icons.filled.Notifications
import androidx.compose.material.icons.filled.Mic
import androidx.compose.material.icons.filled.MoreHoriz
import androidx.compose.material.icons.filled.Person
import androidx.compose.material.icons.filled.Photo
import androidx.compose.material.icons.filled.PersonPin
import androidx.compose.material.icons.filled.PhoneIphone
import androidx.compose.material.icons.filled.Pause
import androidx.compose.material.icons.filled.Policy
import androidx.compose.material.icons.filled.PlayArrow
import androidx.compose.material.icons.filled.Search
import androidx.compose.material.icons.filled.Send
import androidx.compose.material.icons.filled.Settings
import androidx.compose.material.icons.filled.SmartDisplay
import androidx.compose.material.icons.filled.Star
import androidx.compose.material.icons.filled.Sync
import androidx.compose.material.icons.filled.Videocam
import androidx.compose.material.icons.filled.VideocamOff
import androidx.compose.material.icons.filled.VolumeUp
import androidx.compose.material.icons.filled.VolumeOff
import androidx.compose.material3.Button
import androidx.compose.material3.ButtonDefaults
import androidx.compose.material3.AlertDialog
import androidx.compose.material3.Card
import androidx.compose.material3.CardDefaults
import androidx.compose.material3.CircularProgressIndicator
import androidx.compose.material3.DropdownMenu
import androidx.compose.material3.DropdownMenuItem
import androidx.compose.material3.Icon
import androidx.compose.material3.IconButton
import androidx.compose.material3.OutlinedButton
import androidx.compose.material3.Surface
import androidx.compose.material3.Switch
import androidx.compose.material3.SwitchDefaults
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.material3.TextField
import androidx.compose.material3.TextFieldDefaults
import androidx.compose.runtime.Composable
import androidx.compose.runtime.DisposableEffect
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.SideEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableIntStateOf
import androidx.compose.runtime.mutableFloatStateOf
import androidx.compose.runtime.mutableLongStateOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.snapshotFlow
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.alpha
import androidx.compose.ui.draw.blur
import androidx.compose.ui.draw.clip
import androidx.compose.ui.draw.shadow
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.graphicsLayer
import androidx.compose.ui.graphics.vector.ImageVector
import androidx.compose.ui.layout.ContentScale
import androidx.compose.ui.layout.onSizeChanged
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.text.style.TextDecoration
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.lifecycle.LifecycleEventObserver
import androidx.lifecycle.Lifecycle
import androidx.lifecycle.compose.LocalLifecycleOwner
import androidx.compose.ui.input.pointer.pointerInput
import androidx.compose.ui.platform.LocalConfiguration
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.platform.LocalView
import androidx.compose.ui.viewinterop.AndroidView
import androidx.compose.ui.zIndex
import androidx.core.app.NotificationManagerCompat
import androidx.core.view.WindowCompat
import androidx.media3.common.MediaItem
import androidx.media3.common.Player
import androidx.media3.exoplayer.ExoPlayer
import androidx.media3.exoplayer.source.DefaultMediaSourceFactory
import androidx.media3.ui.PlayerView
import androidx.media3.ui.AspectRatioFrameLayout
import coil.compose.AsyncImage
import com.dokilabs.android.data.CallStage
import com.dokilabs.android.data.BlockedCharacter
import com.dokilabs.android.data.ChatMessage
import com.dokilabs.android.data.ChatRow
import com.dokilabs.android.data.DokiCharacter
import com.dokilabs.android.data.DokiPost
import com.dokilabs.android.data.LikedGalleryMedia
import com.dokilabs.android.data.LikedShort
import com.dokilabs.android.data.MemberProfile
import com.dokilabs.android.data.MessageKind
import com.dokilabs.android.data.NoticeItem
import com.dokilabs.android.data.ShortItem
import com.dokilabs.android.data.StaticData
import com.dokilabs.android.data.SubscriptionPlan
import com.dokilabs.android.data.TermsDocument
import com.dokilabs.android.network.DokiHomeData
import com.dokilabs.android.network.DokiRepository
import com.dokilabs.android.network.DokiSession
import com.dokilabs.android.auth.GoogleLogin
import com.dokilabs.android.auth.KakaoLogin
import com.dokilabs.android.media.ShortsMediaCache
import com.dokilabs.android.ui.DokiColors
import com.dokilabs.android.ui.DokiConfig
import com.dokilabs.android.ui.DokiMetrics
import com.dokilabs.android.ui.DokiTheme
import kotlinx.coroutines.delay
import kotlinx.coroutines.launch

private fun isGirlfriend(character: DokiCharacter): Boolean = (character.stage ?: 0) >= 3

class MainActivity : ComponentActivity() {
    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        enableEdgeToEdge()
        setContent {
            DokiTheme {
                DokiApp()
            }
        }
    }
}

private sealed interface AppScreen {
    data object Login : AppScreen
    /** 로그인 화면에서 연 약관. `documentKey` 를 주면 그 문서를 바로 펼친다. */
    data class LoginPolicies(val documentKey: String? = null) : AppScreen
    data object Explore : AppScreen
    data object Shorts : AppScreen
    data object Chat : AppScreen
    data object Settings : AppScreen
    data object Search : AppScreen
    data class SearchResults(val query: String) : AppScreen
    data object Following : AppScreen
    data class ShortsPlayer(val startId: Int?) : AppScreen
    data object SettingsDetail : AppScreen
    data object AccountSettings : AppScreen
    data object NotificationSettings : AppScreen
    data object BlockedList : AppScreen
    data object Notices : AppScreen
    data class NoticeDetail(val notice: NoticeItem) : AppScreen
    data object AppInfo : AppScreen
    data object TermsPolicies : AppScreen
    data object Support : AppScreen
    data object Plans : AppScreen
    data object MorningCall : AppScreen
    data class Profile(val character: DokiCharacter) : AppScreen
    data class ChatRoom(val character: DokiCharacter) : AppScreen
    data class CallStagePicker(val character: DokiCharacter) : AppScreen
    data class CallConnecting(val character: DokiCharacter, val stage: CallStage) : AppScreen
    data class VideoCall(val character: DokiCharacter, val stage: CallStage?) : AppScreen
}

private enum class NavTab(val title: String, val icon: ImageVector) {
    Explore("탐색", Icons.Default.Explore),
    Shorts("숏츠", Icons.Default.SmartDisplay),
    Chat("통화", Icons.Default.Videocam),
    Profile("MY", Icons.Default.Person),
}

@Composable
private fun DokiApp() {
    val context = LocalContext.current
    val sessionPreferences = remember {
        context.getSharedPreferences("dokilabs_session", android.content.Context.MODE_PRIVATE)
    }
    val repository = remember { DokiRepository() }
    val appScope = rememberCoroutineScope()

    var homeData by remember {
        mutableStateOf(
            DokiHomeData(
                apiConnected = false,
                errorMessage = null,
                characters = emptyList(),
                posts = emptyList(),
                shorts = emptyList(),
                chatRows = emptyList(),
                following = emptyList(),
                likedShorts = emptyList(),
                likedGallery = emptyList(),
            ),
        )
    }
    var screen by remember {
        mutableStateOf<AppScreen>(
            // 게스트로 둘러보던 사람도, 로그인해 둔 사람도 로그인 화면을 다시 볼 이유가 없다.
            if (sessionPreferences.getBoolean("guest", false) ||
                sessionPreferences.getBoolean("signedIn", false)
            ) {
                AppScreen.Explore
            } else {
                AppScreen.Login
            },
        )
    }
    var previousScreen by remember { mutableStateOf<AppScreen>(AppScreen.Explore) }
    var activeTab by remember { mutableStateOf(NavTab.Explore) }

    // 기기 뒤로가기.
    //
    // 없으면 어느 화면에서 눌러도 앱이 그대로 닫힌다 — 화면마다 뒤로 버튼을 그려 놓고
    // 정작 안드로이드가 기대하는 동작은 없는 셈이라, 실수로 한 번 누르면 보던 것을 잃는다.
    // 탭 화면(탐색·숏츠·통화·MY)과 로그인에서는 시스템에 넘겨 앱을 닫게 둔다.
    fun parentOf(current: AppScreen): AppScreen? = when (current) {
        AppScreen.Login, AppScreen.Explore, AppScreen.Shorts, AppScreen.Chat, AppScreen.Settings -> null
        is AppScreen.LoginPolicies -> AppScreen.Login
        AppScreen.Search -> AppScreen.Explore
        is AppScreen.SearchResults -> AppScreen.Search
        AppScreen.Following, AppScreen.Plans, AppScreen.MorningCall, AppScreen.SettingsDetail -> AppScreen.Settings
        AppScreen.AccountSettings, AppScreen.NotificationSettings, AppScreen.BlockedList,
        AppScreen.Notices, AppScreen.AppInfo, AppScreen.TermsPolicies, AppScreen.Support,
        -> AppScreen.SettingsDetail
        is AppScreen.NoticeDetail -> AppScreen.Notices
        // 아래는 어디서 들어왔는지에 따라 돌아갈 곳이 달라서, 탭 기준으로 되돌린다.
        is AppScreen.ShortsPlayer -> AppScreen.Shorts
        is AppScreen.Profile, is AppScreen.ChatRoom, is AppScreen.CallStagePicker,
        is AppScreen.CallConnecting, is AppScreen.VideoCall,
        -> when (activeTab) {
            NavTab.Explore -> AppScreen.Explore
            NavTab.Shorts -> AppScreen.Shorts
            NavTab.Chat -> AppScreen.Chat
            NavTab.Profile -> AppScreen.Settings
        }
    }

    BackHandler(enabled = parentOf(screen) != null) {
        parentOf(screen)?.let { screen = it }
    }

    // 카카오·구글 로그인은 브라우저나 시스템 UI 를 다녀오는 사이 이 액티비티가 새로 만들어질
    // 수 있다. 그러면 결과를 기다리던 코루틴이 사라져 로그인이 조용히 유실된다 — 사용자는
    // 분명히 로그인을 마쳤는데 앱은 그대로다(한 번 더 눌러야 되던 증상).
    //
    // 그래서 결과를 '기다리는 것'에만 기대지 않는다. 화면으로 돌아올 때마다 SDK 가 저장해 둔
    // 토큰이 있는지 보고, 있는데 우리 세션이 아직 없으면 그 자리에서 교환한다.
    val lifecycleOwner = LocalLifecycleOwner.current
    DisposableEffect(lifecycleOwner) {
        val observer = LifecycleEventObserver { _, event ->
            if (event != Lifecycle.Event.ON_RESUME) return@LifecycleEventObserver
            // 이미 이 프로세스에서 회원 세션을 세웠으면 할 일이 없다. `signedIn` 은
            // '로그인한 적 있다'는 기록일 뿐이라 판단 근거로 쓰면 안 된다 — 앱을 껐다 켜면
            // 토큰은 사라지는데 그 기록은 남아 있어서, 회원인데 게스트로 도는 상태가 된다.
            if (DokiSession.isMember) return@LifecycleEventObserver
            val token = KakaoLogin.storedToken() ?: return@LifecycleEventObserver
            appScope.launch {
                if (repository.signInWithKakao(token)) {
                    sessionPreferences.edit()
                        .putBoolean("signedIn", true)
                        .putBoolean("guest", false)
                        .apply()
                    screen = AppScreen.Explore
                    activeTab = NavTab.Explore
                }
            }
        }
        lifecycleOwner.lifecycle.addObserver(observer)
        onDispose { lifecycleOwner.lifecycle.removeObserver(observer) }
    }
    var videoCallReturn by remember { mutableStateOf<AppScreen>(AppScreen.Chat) }
    var shortsReturn by remember { mutableStateOf<AppScreen>(AppScreen.Shorts) }
    val view = LocalView.current

    val usesDarkSystemBars = when (screen) {
        AppScreen.Login,
        AppScreen.Explore,
        is AppScreen.Profile,
        is AppScreen.ShortsPlayer,
        is AppScreen.CallConnecting,
        is AppScreen.VideoCall -> true
        else -> false
    }
    SideEffect {
        val activity = view.context as? Activity ?: return@SideEffect
        WindowCompat.getInsetsController(activity.window, view).apply {
            isAppearanceLightStatusBars = !usesDarkSystemBars
            isAppearanceLightNavigationBars = !usesDarkSystemBars
        }
    }

    LaunchedEffect(Unit) {
        homeData = repository.loadHome()
    }

    fun openProfile(character: DokiCharacter) {
        previousScreen = screen
        screen = AppScreen.Profile(character)
    }

    fun openChat(character: DokiCharacter) {
        previousScreen = screen
        screen = AppScreen.ChatRoom(character)
    }

    fun openVideoCall(character: DokiCharacter) {
        previousScreen = screen
        screen = AppScreen.CallStagePicker(character)
    }

    fun openShortsPlayer(shortId: Int?) {
        shortsReturn = screen
        screen = AppScreen.ShortsPlayer(shortId)
    }

    val showsBottomBar = when (screen) {
        AppScreen.Login,
        is AppScreen.LoginPolicies,
        // 검색은 바를 단다 — iOS 와 같다. 여기서 바가 사라지면 다른 탭으로 가는 길이
        // 뒤로가기 하나뿐이 된다.
        AppScreen.Plans,
        is AppScreen.Profile,
        is AppScreen.ChatRoom,
        AppScreen.Following,
        is AppScreen.ShortsPlayer,
        is AppScreen.CallStagePicker,
        is AppScreen.CallConnecting,
        is AppScreen.VideoCall -> false
        else -> true
    }
    val overlaysBottomBar = screen == AppScreen.Explore

    fun selectTab(tab: NavTab) {
        activeTab = tab
        screen = when (tab) {
            NavTab.Explore -> AppScreen.Explore
            NavTab.Shorts -> AppScreen.Shorts
            NavTab.Chat -> AppScreen.Chat
            NavTab.Profile -> AppScreen.Settings
        }
    }

    Box(
        modifier = Modifier
            .fillMaxSize()
            .background(DokiColors.Background),
    ) {
        Column(Modifier.fillMaxSize()) {
        Box(modifier = Modifier.weight(1f)) {
            when (val current = screen) {
                AppScreen.Login -> LoginScreen(
                    repository = repository,
                    onSignedIn = {
                        // 회원 세션이 섰으므로 게스트 표시를 지운다.
                        sessionPreferences.edit()
                            .putBoolean("signedIn", true)
                            .putBoolean("guest", false)
                            .apply()
                        screen = AppScreen.Explore
                        activeTab = NavTab.Explore
                    },
                    onGuest = {
                        sessionPreferences.edit().putBoolean("guest", true).apply()
                        screen = AppScreen.Explore
                        activeTab = NavTab.Explore
                    },
                    onPolicies = { key -> screen = AppScreen.LoginPolicies(key) },
                )
                is AppScreen.LoginPolicies -> TermsPoliciesScreen(
                    repository = repository,
                    onBack = { screen = AppScreen.Login },
                    initialDocumentKey = current.documentKey,
                )

                AppScreen.Explore -> ExploreScreen(
                    repository = repository,
                    characters = homeData.characters,
                    posts = homeData.posts,
                    onSearch = { screen = AppScreen.Search },
                    onProfile = ::openProfile,
                    onChat = ::openChat,
                    onVideoCall = ::openVideoCall,
                )

                AppScreen.Search -> SearchScreen(
                    recents = listOf("사진학과", "차분한", "몽환적인", "여자친구"),
                    onBack = { screen = AppScreen.Explore },
                    onResults = { screen = AppScreen.SearchResults(it) },
                )

                is AppScreen.SearchResults -> SearchResultsScreen(
                    query = current.query,
                    characters = homeData.characters,
                    onBack = { screen = AppScreen.Search },
                    onProfile = ::openProfile,
                )

                AppScreen.Shorts -> ShortsGridScreen(
                    onLoadMore = {
                        val more = repository.loadMoreShorts(homeData.characters)
                        if (more.isNotEmpty()) {
                            // 같은 편이 두 번 들어오지 않게 id 로 거른다.
                            val known = homeData.shorts.map { it.id }.toSet()
                            homeData = homeData.copy(
                                shorts = homeData.shorts + more.filterNot { it.id in known },
                            )
                        }
                        more.isNotEmpty()
                    },
                    shorts = homeData.shorts,
                    onPlayShort = ::openShortsPlayer,
                )

                is AppScreen.ShortsPlayer -> ShortsPlayerScreen(
                    repository = repository,
                    shorts = current.startId?.let { start ->
                        homeData.shorts.sortedBy { if (it.id == start) 0 else 1 }
                    } ?: homeData.shorts,
                    onBack = { screen = shortsReturn },
                    onProfile = ::openProfile,
                    onVideoCall = ::openVideoCall,
                    onSignOut = {
                        sessionPreferences.edit().clear().apply()
                        appScope.launch { KakaoLogin.clearSession() }
                        screen = AppScreen.Login
                    },
                )

                AppScreen.Chat -> ChatListScreen(
                    chatRows = homeData.chatRows,
                    fallbackCharacter = homeData.characters.firstOrNull(),
                    onRoom = ::openChat,
                    onProfile = ::openProfile,
                    onVideoCall = ::openVideoCall,
                )

                AppScreen.Settings -> SettingsScreen(
                    repository = repository,
                    characters = homeData.characters,
                    following = homeData.following,
                    likedShorts = homeData.likedShorts,
                    likedGallery = homeData.likedGallery,
                    onOpenCharacter = ::openProfile,
                    onViewAllFollowing = { screen = AppScreen.Following },
                    onViewAllShorts = {
                        activeTab = NavTab.Shorts
                        screen = AppScreen.Shorts
                    },
                    onPlayShort = ::openShortsPlayer,
                    onOpenPlans = { screen = AppScreen.Plans },
                    onOpenMorningCall = { screen = AppScreen.MorningCall },
                    onOpenSettings = { screen = AppScreen.SettingsDetail },
                    isGuest = sessionPreferences.getBoolean("guest", false),
                    onLogin = {
                        sessionPreferences.edit().clear().apply()
                        appScope.launch { KakaoLogin.clearSession() }
                        screen = AppScreen.Login
                    },
                )

                AppScreen.Following -> FollowingScreen(
                    characters = homeData.following,
                    onBack = { screen = AppScreen.Settings },
                    onProfile = ::openProfile,
                )

                AppScreen.SettingsDetail -> SettingsDetailScreen(
                    repository = repository,
                    onBack = { screen = AppScreen.Settings },
                    onOpenAccount = { screen = AppScreen.AccountSettings },
                    onOpenNotifications = { screen = AppScreen.NotificationSettings },
                    onOpenBlocked = { screen = AppScreen.BlockedList },
                    onOpenNotices = { screen = AppScreen.Notices },
                    onOpenAppInfo = { screen = AppScreen.AppInfo },
                    onOpenPolicies = { screen = AppScreen.TermsPolicies },
                    onOpenSupport = { screen = AppScreen.Support },
                    isGuest = sessionPreferences.getBoolean("guest", false),
                    onSignOut = {
                        sessionPreferences.edit().clear().apply()
                        appScope.launch { KakaoLogin.clearSession() }
                        screen = AppScreen.Login
                    },
                )
                AppScreen.AccountSettings -> AccountSettingsScreen(
                    repository = repository,
                    isGuest = sessionPreferences.getBoolean("guest", false),
                    onBack = { screen = AppScreen.SettingsDetail },
                    onSignOut = {
                        sessionPreferences.edit().clear().apply()
                        appScope.launch { KakaoLogin.clearSession() }
                        screen = AppScreen.Login
                    },
                )
                AppScreen.NotificationSettings -> NotificationSettingsScreen(
                    repository = repository,
                    isGuest = sessionPreferences.getBoolean("guest", false),
                    onBack = { screen = AppScreen.SettingsDetail },
                )
                AppScreen.BlockedList -> BlockedListScreen(
                    repository = repository,
                    onBack = { screen = AppScreen.SettingsDetail },
                )
                AppScreen.Notices -> NoticeListScreen(
                    repository = repository,
                    onBack = { screen = AppScreen.SettingsDetail },
                    onOpen = { screen = AppScreen.NoticeDetail(it) },
                )
                is AppScreen.NoticeDetail -> NoticeDetailScreen(
                    notice = current.notice,
                    onBack = { screen = AppScreen.Notices },
                )
                AppScreen.AppInfo -> AppInfoScreen(
                    repository = repository,
                    onBack = { screen = AppScreen.SettingsDetail },
                )
                AppScreen.Support -> SupportScreen(
                    repository = repository,
                    onBack = { screen = AppScreen.SettingsDetail },
                )

                AppScreen.TermsPolicies -> TermsPoliciesScreen(
                    repository = repository,
                    onBack = { screen = AppScreen.SettingsDetail },
                )
                AppScreen.Plans -> PlansScreen(onBack = { screen = AppScreen.Settings })
                AppScreen.MorningCall -> MorningCallScreen(onBack = { screen = AppScreen.Settings })
                is AppScreen.Profile -> ProfileScreen(
                    repository = repository,
                    character = current.character,
                    posts = homeData.posts.filter { it.characterId == current.character.id },
                    shorts = homeData.shorts.filter { it.character.id == current.character.id },
                    onBack = { screen = previousScreen },
                    onChat = { openChat(current.character) },
                    onVideoCall = { openVideoCall(current.character) },
                    onPlayShort = ::openShortsPlayer,
                )

                is AppScreen.ChatRoom -> ChatRoomScreen(
                    character = current.character,
                    repository = repository,
                    onBack = { screen = previousScreen },
                    onVideoCall = { openVideoCall(current.character) },
                )

                is AppScreen.CallStagePicker -> CallStagePickerScreen(
                    character = current.character,
                    onBack = { screen = previousScreen },
                    onStart = { stage ->
                        videoCallReturn = previousScreen
                        screen = AppScreen.CallConnecting(current.character, stage)
                    },
                )

                is AppScreen.CallConnecting -> CallConnectingScreen(
                    character = current.character,
                    stage = current.stage,
                    onConnected = { screen = AppScreen.VideoCall(current.character, current.stage) },
                    onCancel = { screen = AppScreen.CallStagePicker(current.character) },
                )

                is AppScreen.VideoCall -> VideoCallScreen(
                    character = current.character,
                    stage = current.stage,
                    onBack = { screen = videoCallReturn },
                    onProfile = {
                        previousScreen = videoCallReturn
                        screen = AppScreen.Profile(current.character)
                    },
                )
            }
        }

        if (!overlaysBottomBar) {
            CustomBottomBar(activeTab, showsBottomBar, onSelect = ::selectTab)
        }
        }
        if (overlaysBottomBar) {
            CustomBottomBar(
                activeTab = activeTab,
                isVisible = showsBottomBar,
                onSelect = ::selectTab,
                floating = true,
                modifier = Modifier.align(Alignment.BottomCenter),
            )
        }
    }
}

@Composable
private fun LoginScreen(
    repository: DokiRepository,
    onGuest: () -> Unit,
    onPolicies: (String?) -> Unit,
    onSignedIn: () -> Unit,
) {
    val context = LocalContext.current
    var unavailableProvider by remember { mutableStateOf<String?>(null) }
    var loginError by remember { mutableStateOf<String?>(null) }
    var signingIn by remember { mutableStateOf(false) }
    val scope = rememberCoroutineScope()
    loginError?.let { message ->
        AlertDialog(
            onDismissRequest = { loginError = null },
            title = { Text("로그인하지 못했어요") },
            text = { Text(message) },
            confirmButton = { Button(onClick = { loginError = null }) { Text("확인") } },
        )
    }
    unavailableProvider?.let { provider ->
        AlertDialog(
            onDismissRequest = { unavailableProvider = null },
            title = { Text("$provider 로그인 준비 중") },
            text = { Text("Android 소셜 로그인 키가 연결되면 이 버튼에서 바로 로그인할 수 있어요.") },
            confirmButton = { Button(onClick = { unavailableProvider = null }) { Text("확인") } },
        )
    }
    Box(Modifier.fillMaxSize().background(Color.Black)) {
        ResourceVideo(
            uri = "android.resource://${context.packageName}/${R.raw.login_bg}",
            modifier = Modifier.fillMaxSize(),
            isPlaying = true,
            isMuted = true,
        )
        Box(
            Modifier.fillMaxSize().background(
                Brush.verticalGradient(
                    listOf(
                        Color.Black.copy(alpha = 0.4f),
                        Color.Black.copy(alpha = 0.15f),
                        Color.Black.copy(alpha = 0.6f),
                        Color.Black.copy(alpha = 0.94f),
                    ),
                ),
            ),
        )
        Column(
            modifier = Modifier.align(Alignment.BottomCenter).fillMaxWidth().navigationBarsPadding().padding(horizontal = 24.dp),
            horizontalAlignment = Alignment.CenterHorizontally,
        ) {
            Text("dokilabs", color = Color.White, fontSize = 40.sp, fontWeight = FontWeight.Bold)
            Text(
                "AI 캐릭터와 나누는\n오늘의 특별한 순간",
                color = Color.White.copy(alpha = 0.9f),
                fontSize = 16.sp,
                lineHeight = 21.sp,
                textAlign = TextAlign.Center,
                modifier = Modifier.padding(top = 10.dp, bottom = 36.dp),
            )
            Column(verticalArrangement = Arrangement.spacedBy(12.dp)) {
                SocialButton("카카오로 계속하기", Icons.Default.ChatBubble, DokiColors.KakaoYellow, Color.Black.copy(alpha = 0.85f)) {
                    if (signingIn) return@SocialButton
                    signingIn = true
                    scope.launch {
                        when (val result = KakaoLogin.login(context)) {
                            is KakaoLogin.Result.Success ->
                                if (repository.signInWithKakao(result.accessToken)) {
                                    onSignedIn()
                                } else {
                                    loginError = "로그인에 실패했습니다. 잠시 후 다시 시도해 주세요."
                                }
                            // 사용자가 그만둔 것이라 알림을 띄우지 않는다. 취소했는데 오류가
                            // 뜨면 자기가 뭘 잘못한 줄 안다.
                            KakaoLogin.Result.Cancelled -> Unit
                            is KakaoLogin.Result.Failed -> loginError = result.message
                        }
                        signingIn = false
                    }
                }
                SocialButton("Google로 계속하기", Icons.Default.Language, Color.White, Color.Black.copy(alpha = 0.82f)) {
                    if (signingIn) return@SocialButton
                    signingIn = true
                    scope.launch {
                        when (val result = GoogleLogin.login(context)) {
                            is GoogleLogin.Result.Success ->
                                if (repository.signInWithGoogle(result.idToken)) {
                                    onSignedIn()
                                } else {
                                    loginError = "로그인에 실패했습니다. 잠시 후 다시 시도해 주세요."
                                }
                            GoogleLogin.Result.Cancelled -> Unit
                            GoogleLogin.Result.NoAccount ->
                                loginError = "이 기기에 구글 계정이 없습니다. 설정에서 계정을 추가해 주세요."
                            is GoogleLogin.Result.Failed -> loginError = result.message
                        }
                        signingIn = false
                    }
                }
                SocialButton("Apple로 계속하기", Icons.Default.PhoneIphone, Color.Black, Color.White, border = Color.White.copy(alpha = 0.3f)) { unavailableProvider = "Apple" }
            }
            Text(
                "로그인 없이 둘러보기",
                color = Color.White.copy(alpha = 0.75f),
                fontSize = 14.sp,
                fontWeight = FontWeight.SemiBold,
                textAlign = TextAlign.Center,
                modifier = Modifier.fillMaxWidth().height(50.dp).clickable(onClick = onGuest).padding(top = 15.dp),
            )
            // 문장 전체를 누르게 두면 어디를 눌러야 무엇이 열리는지 알 수 없다. 문장과
            // 링크를 나누고, 링크는 44dp 높이를 확보한다(작은 글씨는 손끝보다 좁다).
            Text(
                "계속 진행하면 아래 약관에 동의하게 됩니다",
                color = Color.White.copy(alpha = 0.55f),
                fontSize = 11.sp,
                lineHeight = 16.sp,
                textAlign = TextAlign.Center,
                modifier = Modifier.padding(horizontal = 20.dp).padding(top = 14.dp),
            )
            Row(
                verticalAlignment = Alignment.CenterVertically,
                horizontalArrangement = Arrangement.spacedBy(2.dp),
            ) {
                LoginTermsLink("이용약관") { onPolicies("terms_of_service") }
                Text("·", color = Color.White.copy(alpha = 0.4f), fontSize = 11.sp)
                LoginTermsLink("개인정보처리방침") { onPolicies("privacy_policy") }
            }
            Spacer(Modifier.height(20.dp))
        }
    }
}

@Composable
private fun LoginTermsLink(title: String, onClick: () -> Unit) {
    Box(
        Modifier.heightIn(min = 44.dp).clickable(onClick = onClick).padding(horizontal = 6.dp),
        contentAlignment = Alignment.Center,
    ) {
        Text(
            title,
            color = Color.White.copy(alpha = 0.8f),
            fontSize = 11.sp,
            fontWeight = FontWeight.SemiBold,
            textDecoration = TextDecoration.Underline,
        )
    }
}

@Composable
private fun SocialButton(
    label: String,
    icon: ImageVector,
    background: Color,
    content: Color,
    border: Color? = null,
    onClick: () -> Unit,
) {
    Button(
        onClick = onClick,
        modifier = Modifier
            .fillMaxWidth()
            .height(54.dp),
        shape = CircleShape,
        border = border?.let { BorderStroke(1.dp, it) },
        colors = ButtonDefaults.buttonColors(containerColor = background, contentColor = content),
    ) {
        Icon(icon, null, modifier = Modifier.size(17.dp))
        Spacer(Modifier.width(10.dp))
        Text(label, fontSize = 15.sp, fontWeight = FontWeight.SemiBold)
    }
}

@Composable
private fun EmptyState(title: String, message: String) {
    Box(
        Modifier
            .fillMaxSize()
            .background(DokiColors.Background)
            .statusBarsPadding()
            .navigationBarsPadding(),
        contentAlignment = Alignment.Center,
    ) {
        EmptyStateContent(title, message, Modifier.padding(24.dp))
    }
}

@Composable
private fun EmptyStateContent(title: String, message: String, modifier: Modifier = Modifier) {
    Column(modifier, horizontalAlignment = Alignment.CenterHorizontally) {
        Text(title, color = DokiColors.PrimaryText, fontSize = 18.sp, fontWeight = FontWeight.Bold, textAlign = TextAlign.Center)
        Text(
            message,
            color = DokiColors.SecondaryText,
            fontSize = 13.sp,
            lineHeight = 19.sp,
            textAlign = TextAlign.Center,
            modifier = Modifier.padding(top = 8.dp),
        )
    }
}

@Composable
private fun SearchScreen(
    recents: List<String>,
    onBack: () -> Unit,
    onResults: (String) -> Unit,
) {
    var query by remember { mutableStateOf("") }
    Column(Modifier.fillMaxSize().statusBarsPadding().background(DokiColors.Background)) {
        Row(Modifier.fillMaxWidth().padding(horizontal = 12.dp, vertical = 10.dp), verticalAlignment = Alignment.CenterVertically) {
            IconButton(onClick = onBack) { Icon(Icons.Default.ArrowBack, "뒤로", tint = DokiColors.PrimaryText) }
            TextField(
                value = query,
                onValueChange = { query = it },
                placeholder = { Text("캐릭터 이름, 세계관, 키워드", color = DokiColors.SecondaryText, fontSize = 13.sp) },
                singleLine = true,
                shape = CircleShape,
                colors = TextFieldDefaults.colors(
                    focusedContainerColor = DokiColors.MutedFill,
                    unfocusedContainerColor = DokiColors.MutedFill,
                    focusedIndicatorColor = Color.Transparent,
                    unfocusedIndicatorColor = Color.Transparent,
                ),
                modifier = Modifier.weight(1f).height(52.dp),
            )
            IconButton(onClick = { onResults(query) }) { Icon(Icons.Default.Search, "검색", tint = DokiColors.PrimaryText) }
        }
        LazyColumn(Modifier.padding(horizontal = 20.dp), verticalArrangement = Arrangement.spacedBy(10.dp)) {
            item {
                Text("최근검색어", color = DokiColors.PrimaryText, fontSize = 14.sp, fontWeight = FontWeight.Bold, modifier = Modifier.padding(top = 12.dp, bottom = 4.dp))
            }
            items(recents) { term ->
                Row(
                    Modifier.fillMaxWidth().clip(RoundedCornerShape(14.dp)).clickable { onResults(term) }.background(DokiColors.Surface).border(1.dp, DokiColors.Border, RoundedCornerShape(14.dp)).padding(horizontal = 16.dp).height(52.dp),
                    verticalAlignment = Alignment.CenterVertically,
                ) {
                    Text(term, color = DokiColors.PrimaryText, fontSize = 14.sp)
                    Spacer(Modifier.weight(1f))
                    Icon(Icons.Default.Search, null, tint = DokiColors.SecondaryText, modifier = Modifier.size(16.dp))
                }
            }
        }
    }
}

@Composable
private fun SearchResultsScreen(
    query: String,
    characters: List<DokiCharacter>,
    onBack: () -> Unit,
    onProfile: (DokiCharacter) -> Unit,
) {
    val normalized = query.trim()
    val results = characters.filter { character ->
        normalized.isNotEmpty() && (
            character.name.contains(normalized, ignoreCase = true) ||
                character.handle.contains(normalized, ignoreCase = true) ||
                character.description.contains(normalized, ignoreCase = true) ||
                character.tags.any { it.contains(normalized, ignoreCase = true) }
            )
    }
    Column(Modifier.fillMaxSize().statusBarsPadding().background(DokiColors.Background)) {
        TopBar(normalized.ifBlank { "검색 결과" }, onBack)
        if (results.isEmpty()) {
            EmptyStateContent("검색 결과가 없습니다", "서버에서 받은 캐릭터 중 일치하는 결과가 없습니다.", Modifier.fillMaxWidth().padding(top = 72.dp, start = 24.dp, end = 24.dp))
        } else {
            LazyColumn(Modifier.padding(horizontal = 16.dp), verticalArrangement = Arrangement.spacedBy(10.dp)) {
                items(results) { character ->
                    CharacterResultRow(character, onClick = { onProfile(character) })
                }
            }
        }
    }
}

@Composable
private fun FollowingScreen(
    characters: List<DokiCharacter>,
    onBack: () -> Unit,
    onProfile: (DokiCharacter) -> Unit,
) {
    Column(Modifier.fillMaxSize().statusBarsPadding().background(DokiColors.Background)) {
        TopBar("관심있는 캐릭터", onBack)
        if (characters.isEmpty()) {
            EmptyStateContent("아직 관심있는 캐릭터가 없어요", "탐색에서 하트를 누른 캐릭터가 여기에 모입니다.", Modifier.fillMaxWidth().padding(top = 72.dp, start = 24.dp, end = 24.dp))
        } else {
            LazyColumn(Modifier.padding(horizontal = 16.dp), verticalArrangement = Arrangement.spacedBy(10.dp)) {
                items(characters) { character ->
                    CharacterResultRow(character, onClick = { onProfile(character) })
                }
            }
        }
    }
}

@Composable
private fun CharacterResultRow(character: DokiCharacter, onClick: () -> Unit) {
    Row(
        Modifier.fillMaxWidth().clip(RoundedCornerShape(16.dp)).clickable(onClick = onClick).background(DokiColors.Surface).border(1.dp, DokiColors.Border, RoundedCornerShape(16.dp)).padding(14.dp),
        verticalAlignment = Alignment.CenterVertically,
    ) {
        Avatar(character, 46)
        Spacer(Modifier.width(12.dp))
        Column(Modifier.weight(1f)) {
            Text(character.name, color = DokiColors.PrimaryText, fontSize = 15.sp, fontWeight = FontWeight.Bold)
            Text(character.description, color = DokiColors.SecondaryText, fontSize = 12.sp, maxLines = 1, overflow = TextOverflow.Ellipsis)
        }
        Icon(Icons.Default.ChevronRight, null, tint = DokiColors.SecondaryText)
    }
}

@Composable
private fun ExploreScreen(
    repository: DokiRepository,
    characters: List<DokiCharacter>,
    posts: List<DokiPost>,
    onSearch: () -> Unit,
    onProfile: (DokiCharacter) -> Unit,
    onChat: (DokiCharacter) -> Unit,
    onVideoCall: (DokiCharacter) -> Unit,
) {
    if (characters.isEmpty()) {
        EmptyState("탐색할 캐릭터가 없습니다", "API 응답에 캐릭터가 없습니다.")
        return
    }

    val scope = rememberCoroutineScope()
    var index by remember { mutableIntStateOf(0) }
    var drag by remember { mutableStateOf(Offset.Zero) }
    var likedIds by remember(characters) {
        mutableStateOf(characters.filter { it.isFollowing }.map { it.id }.toSet())
    }
    var likeBurst by remember { mutableIntStateOf(0) }
    var chatLockedToast by remember { mutableStateOf(false) }
    val character = characters[index % characters.size]
    val nextCharacter = characters[(index + 1) % characters.size]
    val post = posts.getOrNull(index % maxOf(posts.size, 1))
    val nextPost = posts.getOrNull((index + 1) % maxOf(posts.size, 1))
    val isGirlfriend = isGirlfriend(character)
    val isLiked = likedIds.contains(character.id)
    val swipeRatio = (kotlin.math.abs(drag.x) / 900f).coerceIn(0f, 1f)

    fun advance(action: String) {
        val currentId = character.id
        scope.launch { repository.recordExploreSwipe(currentId, action) }
        index = (index + 1) % characters.size
        drag = Offset.Zero
    }

    fun toggleLike() {
        val willFollow = !isLiked
        likedIds = if (willFollow) likedIds + character.id else likedIds - character.id
        if (willFollow) likeBurst += 1
        scope.launch {
            val ok = repository.setFollowed(character.id, willFollow)
            if (!ok) {
                likedIds = if (willFollow) likedIds - character.id else likedIds + character.id
            }
        }
    }

    Box(
        Modifier
            .fillMaxSize()
            .background(Color.Black)
            .pointerInput(character.id, isLiked) {
                detectTapGestures(onDoubleTap = {
                    if (!isLiked) toggleLike() else likeBurst += 1
                })
            }
            .pointerInput(character.id) {
                detectDragGestures(
                    onDrag = { change, delta ->
                        change.consume()
                        drag += delta
                    },
                    onDragEnd = {
                        when {
                            drag.x < -120f -> advance("pass")
                            drag.x > 120f -> advance("hold")
                            else -> drag = Offset.Zero
                        }
                    },
                    onDragCancel = { drag = Offset.Zero },
                )
            }
    ) {
        ExploreCardMedia(
            character = nextCharacter,
            imageUrl = nextPost?.imageUrl ?: nextCharacter.imageUrl,
            isPlaying = false,
            modifier = Modifier
                .fillMaxSize()
                .graphicsLayer {
                    scaleX = 0.9f + 0.1f * swipeRatio
                    scaleY = 0.9f + 0.1f * swipeRatio
                    alpha = 0.55f + 0.45f * swipeRatio
                },
        )
        ExploreCardMedia(
            character = character,
            imageUrl = post?.imageUrl ?: character.imageUrl,
            isPlaying = true,
            modifier = Modifier
                .fillMaxSize()
                .graphicsLayer {
                    translationX = drag.x
                    translationY = drag.y * 0.15f
                    val ratio = swipeRatio.coerceIn(0f, 0.95f)
                    scaleX = 1f - 0.95f * ratio * ratio
                    scaleY = 1f - 0.95f * ratio * ratio
                    alpha = 1f - ratio * ratio * ratio
                },
        )

        Row(
            Modifier
                .fillMaxWidth()
                .statusBarsPadding()
                .padding(horizontal = 20.dp, vertical = 12.dp),
            verticalAlignment = Alignment.CenterVertically,
        ) {
            Spacer(Modifier.weight(1f))
            IconButton(
                onClick = onSearch,
                modifier = Modifier
                    .size(38.dp)
                    .clip(CircleShape)
                    .background(Color.Black.copy(alpha = 0.25f)),
            ) {
                Icon(Icons.Default.Search, null, tint = Color.White, modifier = Modifier.size(20.dp))
            }
        }

        Column(
            Modifier
                .align(Alignment.BottomStart)
                .fillMaxWidth()
                .navigationBarsPadding()
                .padding(start = 20.dp, end = 20.dp, top = 16.dp, bottom = 88.dp),
        ) {
            if (isGirlfriend) {
                Text(
                    "여자친구",
                    color = Color.White,
                    fontSize = 11.sp,
                    fontWeight = FontWeight.Bold,
                    modifier = Modifier
                        .padding(bottom = 6.dp)
                        .clip(CircleShape)
                        .background(DokiColors.RomanceRose)
                        .padding(horizontal = 9.dp, vertical = 4.dp),
                )
            }
            // 이름과 나이·직업은 한 줄이다. 줄을 나누면 이름이 제목처럼 커지고 그 아래
            // 설명이 붙은 꼴이 되는데, 이 카드에서 읽어야 하는 건 사람 한 명이다.
            Row(verticalAlignment = Alignment.CenterVertically) {
                Row(
                    Modifier.weight(1f),
                    verticalAlignment = Alignment.Bottom,
                    horizontalArrangement = Arrangement.spacedBy(8.dp),
                ) {
                    Text(character.name, color = Color.White, fontSize = 26.sp, fontWeight = FontWeight.Bold)
                    val meta = listOfNotNull(
                        character.age?.takeIf { it.isNotBlank() }?.let { "${it}세" },
                        character.job?.takeIf { it.isNotBlank() },
                    ).joinToString(" · ")
                    if (meta.isNotBlank()) {
                        Text(
                            meta,
                            color = Color.White.copy(alpha = 0.85f),
                            fontSize = 13.sp,
                            fontWeight = FontWeight.SemiBold,
                            modifier = Modifier.padding(bottom = 2.dp),
                        )
                    }
                }
                IconButton(
                    onClick = { toggleLike() },
                    modifier = Modifier.size(44.dp).clip(CircleShape).background(Color.Black.copy(alpha = 0.3f)).border(1.5.dp, Color.White.copy(alpha = 0.35f), CircleShape),
                ) {
                    Icon(Icons.Default.Favorite, null, tint = if (isLiked) DokiColors.RomanceRose else Color.White)
                }
            }
            if (character.tags.isNotEmpty()) {
                LazyRow(Modifier.padding(top = 7.dp), horizontalArrangement = Arrangement.spacedBy(6.dp)) {
                    items(character.tags.take(4)) { tag ->
                        Text("#$tag", color = Color.White, fontSize = 11.sp, modifier = Modifier.clip(CircleShape).background(Color.White.copy(alpha = 0.16f)).padding(horizontal = 9.dp, vertical = 4.dp))
                    }
                }
            }
            // 탐색은 사람을 고르는 자리라 관계 쪽 색(로즈)을 쓴다. 초록은 통화라는 기능의
            // 색이고, 여기서 고르는 건 기능이 아니라 사람이다.
            //
            // 통화가 남는 폭을 다 갖고 프로필은 정해진 폭만 지킨다 — 둘이 같은 크기면
            // 어느 쪽이 이 화면의 일인지 흐려진다.
            Row(
                Modifier.padding(top = 12.dp),
                horizontalArrangement = Arrangement.spacedBy(8.dp),
                verticalAlignment = Alignment.CenterVertically,
            ) {
                val callEnabled = character.callEnabled
                Box(
                    Modifier
                        .weight(1f)
                        .height(46.dp)
                        .clip(CircleShape)
                        .background(if (callEnabled) DokiColors.RomanceRose else Color.White.copy(alpha = 0.1f))
                        .clickable(enabled = callEnabled) { onVideoCall(character) },
                    contentAlignment = Alignment.Center,
                ) {
                    Row(verticalAlignment = Alignment.CenterVertically) {
                        Icon(
                            when {
                                !callEnabled -> Icons.Default.VideocamOff
                                isGirlfriend -> Icons.Default.Videocam
                                else -> Icons.Default.Favorite
                            },
                            contentDescription = null,
                            tint = Color.White.copy(alpha = if (callEnabled) 1f else 0.5f),
                            modifier = Modifier.size(17.dp),
                        )
                        Spacer(Modifier.width(6.dp))
                        // 아직 여자친구가 아니면 이 통화는 그냥 통화가 아니라 미션이다.
                        Text(
                            when {
                                !callEnabled -> "통화 준비 중"
                                isGirlfriend -> "통화하기"
                                else -> "여자친구 만들기"
                            },
                            color = Color.White.copy(alpha = if (callEnabled) 1f else 0.5f),
                            fontSize = 15.sp,
                            fontWeight = FontWeight.Bold,
                        )
                    }
                }
                // 프로필은 통화로 가기 전에 들르는 곳이라 속을 비우고 테두리만 남긴다.
                Box(
                    Modifier
                        .width(88.dp)
                        .height(46.dp)
                        .clip(CircleShape)
                        .border(1.dp, Color.White.copy(alpha = 0.45f), CircleShape)
                        .clickable { onProfile(character) },
                    contentAlignment = Alignment.Center,
                ) {
                    Text("프로필", color = Color.White, fontSize = 13.sp, fontWeight = FontWeight.SemiBold)
                }
            }
        }

        if (chatLockedToast) {
            Text(
                "여자친구가 되면 채팅할 수 있어요",
                color = Color.White,
                fontSize = 13.sp,
                fontWeight = FontWeight.SemiBold,
                modifier = Modifier.align(Alignment.BottomCenter).navigationBarsPadding().padding(bottom = 214.dp).clip(CircleShape).background(Color.Black.copy(alpha = 0.82f)).padding(horizontal = 16.dp, vertical = 11.dp),
            )
        }
        HeartBurstEffect(trigger = likeBurst)
    }
}

@Composable
private fun ExploreCardMedia(
    character: DokiCharacter,
    imageUrl: String?,
    isPlaying: Boolean,
    modifier: Modifier = Modifier,
) {
    Box(modifier.background(Color.Black)) {
        if (!character.videoUrl.isNullOrBlank()) {
            ResourceVideo(uri = character.videoUrl, isPlaying = isPlaying, modifier = Modifier.fillMaxSize())
        } else {
            DokiImage(
                imageUrl = imageUrl,
                contentDescription = null,
                contentScale = ContentScale.Crop,
                modifier = Modifier.fillMaxSize(),
            )
        }
        Box(
            Modifier
                .fillMaxSize()
                .background(
                    Brush.verticalGradient(
                        listOf(
                            Color.Transparent,
                            Color.Black.copy(alpha = 0.25f),
                            Color.Black.copy(alpha = 0.92f),
                        ),
                    ),
                ),
        )
    }
}

@Composable
private fun ShortsGridScreen(
    shorts: List<ShortItem>,
    onPlayShort: (Int) -> Unit,
    /** 다음 장을 받아 붙인다. 더 받았으면 true. */
    onLoadMore: suspend () -> Boolean,
) {
    if (shorts.isEmpty()) {
        EmptyState("표시할 숏츠가 없습니다", "API 응답에 숏츠가 없습니다.")
        return
    }

    val gridState = rememberLazyGridState()
    var loading by remember { mutableStateOf(false) }
    var exhausted by remember { mutableStateOf(false) }

    // 끝에서 여섯 칸 남았을 때 미리 부른다. 바닥에 닿고서야 부르면 스크롤이 한 번 멈춘다.
    LaunchedEffect(gridState, shorts.size, exhausted) {
        snapshotFlow {
            gridState.layoutInfo.visibleItemsInfo.lastOrNull()?.index ?: 0
        }.collect { lastVisible ->
            if (exhausted || loading) return@collect
            if (lastVisible < shorts.size - 6) return@collect
            loading = true
            val more = onLoadMore()
            if (!more) exhausted = true
            loading = false
        }
    }

    LazyVerticalGrid(
        state = gridState,
        columns = GridCells.Fixed(3),
        modifier = Modifier
            .fillMaxSize()
            .statusBarsPadding()
            .background(Color.White),
        horizontalArrangement = Arrangement.spacedBy(1.5.dp),
        verticalArrangement = Arrangement.spacedBy(1.5.dp),
    ) {
        items(shorts) { item ->
            val interaction = remember { MutableInteractionSource() }
            val pressed by interaction.collectIsPressedAsState()
            val scale by animateFloatAsState(if (pressed) 0.96f else 1f, spring(dampingRatio = 0.7f), label = "shortTile")
            Box(
                Modifier
                    .fillMaxWidth()
                    .aspectRatio(9f / (16f * 0.82f))
                    .graphicsLayer { scaleX = scale; scaleY = scale }
                    .clickable(interactionSource = interaction, indication = null) { onPlayShort(item.id) }
                    .background(Color.Black)
            ) {
                DokiImage(
                    imageUrl = item.thumbnailUrl,
                    contentDescription = null,
                    contentScale = ContentScale.Crop,
                    modifier = Modifier.fillMaxSize(),
                )
                Box(
                    Modifier
                        .fillMaxSize()
                        .background(Brush.verticalGradient(listOf(Color.Transparent, Color.Black.copy(alpha = 0.32f)))),
                )
                Box(
                    Modifier
                        .align(Alignment.TopEnd)
                        .padding(6.dp)
                        .clip(CircleShape)
                        .background(Color.Black.copy(alpha = 0.32f))
                        .padding(5.dp),
                ) {
                    Icon(
                        if (item.isPhoto) Icons.Default.Photo else Icons.Default.PlayArrow,
                        contentDescription = null,
                        tint = Color.White,
                        modifier = Modifier.size(10.dp),
                    )
                }
            }
        }
    }
}

@Composable
private fun ShortsPlayerScreen(
    repository: DokiRepository,
    shorts: List<ShortItem>,
    onBack: () -> Unit,
    onProfile: (DokiCharacter) -> Unit,
    onVideoCall: (DokiCharacter) -> Unit,
    onSignOut: () -> Unit,
) {
    if (shorts.isEmpty()) {
        EmptyState("표시할 숏츠가 없습니다", "API 응답에 숏츠가 없습니다.")
        return
    }

    val context = LocalContext.current
    val scope = rememberCoroutineScope()
    var index by remember { mutableIntStateOf(0) }
    var followingOnly by remember { mutableStateOf(false) }
    var likedIds by remember(shorts) { mutableStateOf(shorts.filter { it.liked }.map { it.id }.toSet()) }
    val visibleShorts = if (followingOnly) shorts.filter { it.character.isFollowing } else shorts
    if (visibleShorts.isEmpty()) {
        EmptyState("표시할 숏츠가 없습니다", "선택한 필터에 해당하는 숏츠가 없습니다.")
        return
    }
    val item = visibleShorts[index % visibleShorts.size]
    val liked = likedIds.contains(item.id)
    var drag by remember { mutableStateOf(Offset.Zero) }
    var paused by remember(item.id) { mutableStateOf(false) }
    var muted by remember { mutableStateOf(false) }
    var burst by remember { mutableIntStateOf(0) }
    var showMenu by remember { mutableStateOf(false) }
    var showReport by remember { mutableStateOf(false) }
    var showBlockConfirm by remember { mutableStateOf(false) }
    var notice by remember { mutableStateOf<String?>(null) }
    var guestWall by remember { mutableStateOf(false) }

    // 게스트가 펼쳐 본 편을 센다. 목록은 다 열어 두고 네 번째에 가입을 청한다
    // (iOS `GuestShortsGate` 와 같은 규칙·같은 값).
    LaunchedEffect(item.id) {
        if (GuestShortsGate.record(context, item.id)) guestWall = true
    }

    // 재생기를 화면이 들고 있어야 진행 위치를 읽고 되감을 수 있다.
    val player = remember {
        // 캐시를 거쳐 읽는다. 두 번째부터는 디스크에서 나오므로 되감기·반복이 끊기지 않는다.
        ExoPlayer.Builder(context)
            .setMediaSourceFactory(DefaultMediaSourceFactory(ShortsMediaCache.dataSourceFactory(context)))
            .build()
            .apply { repeatMode = Player.REPEAT_MODE_ONE }
    }
    DisposableEffect(player) { onDispose { player.release() } }

    LaunchedEffect(item.videoUrl, item.isPhoto) {
        val uri = if (item.isPhoto) null else item.videoUrl
        if (uri.isNullOrBlank()) {
            player.stop()
            player.clearMediaItems()
        } else {
            player.setMediaItem(MediaItem.fromUri(uri))
            player.prepare()
        }
    }

    // 다음 편들을 미리 받아 둔다. 넘기는 순간 받기 시작하면 그 몇 초가 그대로 검은 화면이다.
    LaunchedEffect(index, visibleShorts.size) {
        val size = visibleShorts.size
        for (offset in 1..UPCOMING_PREFETCH) {
            if (offset >= size) break
            val next = visibleShorts[(index + offset) % size]
            if (!next.isPhoto) ShortsMediaCache.prefetch(context, next.videoUrl)
        }
    }
    LaunchedEffect(paused, muted, guestWall) {
        // 벽이 서면 뒤에서 영상이 계속 도는 것도 멈춘다.
        player.playWhenReady = !paused && !guestWall
        player.volume = if (muted) 0f else 1f
    }

    var position by remember { mutableLongStateOf(0L) }
    var duration by remember { mutableLongStateOf(0L) }
    var scrubbing by remember { mutableStateOf(false) }
    LaunchedEffect(item.id) {
        position = 0L
        duration = 0L
        while (true) {
            if (!scrubbing) {
                position = player.currentPosition.coerceAtLeast(0L)
                duration = player.duration.let { if (it > 0) it else 0L }
            }
            delay(200)
        }
    }

    fun moveBy(delta: Int) {
        val size = visibleShorts.size
        index = (index + delta + size) % size
        drag = Offset.Zero
    }

    Box(
        Modifier
            .fillMaxSize()
            .background(Color.Black)
            .pointerInput(item.id, liked) {
                detectTapGestures(
                    onTap = { paused = !paused },
                    onDoubleTap = {
                        if (!liked) {
                            likedIds = likedIds + item.id
                            scope.launch { repository.setShortLiked(item.id, true) }
                        }
                        burst += 1
                    },
                )
            }
            .pointerInput(visibleShorts.size) {
                detectDragGestures(
                    onDrag = { change, delta ->
                        change.consume()
                        drag += delta
                    },
                    onDragEnd = {
                        when {
                            drag.y < -90f -> moveBy(1)
                            drag.y > 90f -> moveBy(-1)
                            else -> drag = Offset.Zero
                        }
                    },
                    onDragCancel = { drag = Offset.Zero },
                )
            },
    ) {
        // 영상은 비율 그대로 보여 준다(iOS `.resizeAspect`). 꽉 채우면 세로가 아닌 편이
        // 위아래로 잘리고, 하필 그 자리가 상태바·하단 인디케이터에 걸린다.
        //
        // 하단 바가 있던 높이는 비워 둔다. 그래야 프로필·재생바가 화면 맨 끝까지
        // 내려가지 않고 다른 화면과 같은 눈높이에 선다.
        val mediaModifier = Modifier
            .fillMaxSize()
            .padding(bottom = DokiMetrics.BottomBarOverlayHeight)
            .navigationBarsPadding()
        if (item.isPhoto) {
            // 사진 게시물도 쇼츠로 온다. 재생기에 넣으면 검은 화면만 뜨므로 그림 한 장을
            // 그린다. 세로가 아닌 사진도 잘리지 않게 전부 보여 준다.
            DokiImage(
                imageUrl = item.thumbnailUrl ?: item.videoUrl,
                contentDescription = null,
                contentScale = ContentScale.Fit,
                modifier = mediaModifier,
            )
        } else {
            AndroidView(
                modifier = mediaModifier,
                factory = { viewContext ->
                    (LayoutInflater.from(viewContext).inflate(R.layout.view_player_texture, null) as PlayerView).apply {
                        resizeMode = AspectRatioFrameLayout.RESIZE_MODE_FIT
                        this.player = player
                    }
                },
                update = { view -> if (view.player !== player) view.player = player },
            )
        }
        Box(
            Modifier
                .fillMaxSize()
                .background(Brush.verticalGradient(listOf(Color.Black.copy(alpha = 0.1f), Color.Transparent, Color.Black.copy(alpha = 0.72f)))),
        )

        AnimatedVisibility(visible = paused, modifier = Modifier.align(Alignment.Center)) {
            Box(Modifier.size(64.dp).clip(CircleShape).background(Color.Black.copy(alpha = 0.45f)), contentAlignment = Alignment.Center) {
                Icon(Icons.Default.PlayArrow, "재생", tint = Color.White, modifier = Modifier.size(38.dp))
            }
        }

        Box(
            Modifier
                .align(Alignment.TopCenter)
                .fillMaxWidth()
                .statusBarsPadding()
                .padding(horizontal = 20.dp, vertical = 14.dp),
        ) {
            IconButton(
                onClick = onBack,
                modifier = Modifier
                    .align(Alignment.CenterStart)
                    .size(38.dp)
                    .clip(CircleShape)
                    .background(Color.Black.copy(alpha = 0.35f)),
            ) {
                Icon(Icons.Default.ArrowBack, null, tint = Color.White)
            }
            Row(
                Modifier
                    .align(Alignment.Center)
                    .clip(CircleShape)
                    .background(Color.Black.copy(alpha = 0.35f))
                    .padding(4.dp),
            ) {
                FilterChip("전체", !followingOnly) { followingOnly = false }
                FilterChip("팔로잉", followingOnly) { followingOnly = true }
            }
        }

        Column(
            Modifier
                .align(Alignment.CenterEnd)
                .padding(end = 20.dp),
            horizontalAlignment = Alignment.CenterHorizontally,
            verticalArrangement = Arrangement.spacedBy(14.dp),
        ) {
            IconCircle(
                Icons.Default.Favorite,
                "좋아요",
                emphasized = liked,
                onClick = {
                    val willLike = !liked
                    likedIds = if (willLike) likedIds + item.id else likedIds - item.id
                    if (willLike) burst += 1
                    scope.launch {
                        val ok = repository.setShortLiked(item.id, willLike)
                        if (!ok) likedIds = if (willLike) likedIds - item.id else likedIds + item.id
                    }
                },
            )
            Text("${item.likes}", color = Color.White, fontSize = 11.sp, fontWeight = FontWeight.Bold)
            IconCircle(if (muted) Icons.Default.VolumeOff else Icons.Default.VolumeUp, "소리", onClick = { muted = !muted })
            IconCircle(Icons.Default.Videocam, "영상통화", tint = DokiColors.CallGreen, onClick = { onVideoCall(item.character) })
            // 신고·차단. App Store 1.2 — 부적절 콘텐츠에 대한 조치 수단이라 재생기에도 둔다.
            IconCircle(Icons.Default.MoreHoriz, "더보기", onClick = { showMenu = true })
        }

        // 프로필과 재생바는 하단 바가 있던 자리 위에 고정한다. 편마다 영상 밑변을
        // 따라가게 하면 넘길 때마다 손가락이 새 자리를 찾아야 한다.
        Column(
            Modifier
                .align(Alignment.BottomStart)
                .fillMaxWidth()
                .navigationBarsPadding()
                .padding(bottom = DokiMetrics.BottomBarOverlayHeight),
        ) {
            Row(
                Modifier
                    .fillMaxWidth()
                    .padding(horizontal = 20.dp),
                verticalAlignment = Alignment.Bottom,
            ) {
                // iOS 는 이름 한 줄만 둔다. 핸들·캡션까지 얹으면 영상 위에 글자가 쌓여
                // 정작 봐야 할 얼굴을 가린다.
                Row(
                    Modifier.weight(1f).clickable { onProfile(item.character) },
                    verticalAlignment = Alignment.CenterVertically,
                ) {
                    Avatar(item.character, 40)
                    Spacer(Modifier.width(10.dp))
                    Text(item.character.name, color = Color.White, fontSize = 15.sp, fontWeight = FontWeight.Bold)
                }
            }
            Spacer(Modifier.height(14.dp))
            if (!item.isPhoto) ShortsScrubBar(
                position = position,
                duration = duration,
                onBegin = {
                    scrubbing = true
                    player.playWhenReady = false
                },
                onCommit = { seconds ->
                    player.seekTo(seconds)
                    position = seconds
                    scrubbing = false
                    if (!paused && !guestWall) player.playWhenReady = true
                },
                modifier = Modifier.padding(horizontal = 20.dp),
            )
        }

        if (guestWall) {
            GuestShortsWall(
                onLogin = onSignOut,
                onList = {
                    guestWall = false
                    onBack()
                },
            )
        }

        HeartBurstEffect(trigger = burst)
    }

    if (showMenu) {
        AlertDialog(
            onDismissRequest = { showMenu = false },
            title = { Text("${item.character.name} 관리") },
            text = { Text("불편한 콘텐츠를 신고하거나 캐릭터를 차단할 수 있어요.") },
            confirmButton = {
                Button(onClick = { showMenu = false; showReport = true }) { Text("신고하기") }
            },
            dismissButton = {
                OutlinedButton(onClick = { showMenu = false; showBlockConfirm = true }) {
                    Text("이 캐릭터 차단", color = DokiColors.UrgentRed)
                }
            },
        )
    }
    if (showReport) {
        ShortReportDialog(
            shortId = item.id,
            repository = repository,
            onDismiss = { showReport = false },
            onComplete = {
                showReport = false
                notice = "신고가 접수되었습니다"
            },
        )
    }
    if (showBlockConfirm) {
        AlertDialog(
            onDismissRequest = { showBlockConfirm = false },
            title = { Text("${item.character.name}을 차단할까요?") },
            text = { Text("차단하면 이 캐릭터의 콘텐츠가 더 이상 표시되지 않습니다. 설정 > 차단 목록에서 해제할 수 있습니다.") },
            confirmButton = {
                Button(onClick = {
                    showBlockConfirm = false
                    item.character.id.toIntOrNull()?.let { id ->
                        scope.launch {
                            if (repository.blockCharacter(id)) onBack()
                            else notice = "차단하지 못했습니다. 다시 시도해 주세요."
                        }
                    }
                }) { Text("차단하기") }
            },
            dismissButton = { OutlinedButton(onClick = { showBlockConfirm = false }) { Text("취소") } },
        )
    }
    notice?.let { message ->
        AlertDialog(
            onDismissRequest = { notice = null },
            title = { Text(message) },
            confirmButton = { Button(onClick = { notice = null }) { Text("확인") } },
        )
    }
}

/**
 * 숏츠 하단의 재생 진행 막대.
 *
 * 평소에는 얇게 두고 손을 대면 두꺼워진다. 보이는 두께(3dp)와 잡히는 두께(24dp)를
 * 따로 둔다 — 화면을 가리지 않으면서도 잡기는 쉬워야 한다. iOS `VideoScrubBar` 와 같다.
 */
@Composable
private fun ShortsScrubBar(
    position: Long,
    duration: Long,
    onBegin: () -> Unit,
    onCommit: (Long) -> Unit,
    modifier: Modifier = Modifier,
) {
    if (duration <= 0L) {
        Spacer(modifier.fillMaxWidth().height(24.dp))
        return
    }

    var dragging by remember { mutableStateOf(false) }
    var dragRatio by remember { mutableFloatStateOf(0f) }
    var width by remember { mutableFloatStateOf(0f) }
    val ratio = if (dragging) dragRatio else (position.toFloat() / duration.toFloat()).coerceIn(0f, 1f)
    val thickness = if (dragging) 6.dp else 3.dp

    Box(
        modifier
            .fillMaxWidth()
            .height(24.dp)
            .onSizeChanged { width = it.width.toFloat() }
            .pointerInput(duration) {
                detectDragGestures(
                    onDragStart = { offset ->
                        dragging = true
                        dragRatio = if (width > 0f) (offset.x / width).coerceIn(0f, 1f) else 0f
                        onBegin()
                    },
                    onDrag = { change, delta ->
                        change.consume()
                        if (width > 0f) dragRatio = (dragRatio + delta.x / width).coerceIn(0f, 1f)
                    },
                    onDragEnd = {
                        onCommit((dragRatio * duration).toLong())
                        dragging = false
                    },
                    onDragCancel = { dragging = false },
                )
            },
        contentAlignment = Alignment.CenterStart,
    ) {
        Box(
            Modifier
                .fillMaxWidth()
                .height(thickness)
                .clip(CircleShape)
                .background(Color.White.copy(alpha = 0.25f)),
        )
        Box(
            Modifier
                .fillMaxWidth(ratio)
                .height(thickness)
                .clip(CircleShape)
                .background(Color.White),
        )
    }
}

/**
 * 게스트가 쇼츠를 볼 만큼 봤을 때 덮는 화면.
 *
 * 뒤에서 영상이 계속 돌면 덮인 줄 모르고 기다리게 되므로 아예 가린다.
 */
@Composable
private fun GuestShortsWall(onLogin: () -> Unit, onList: () -> Unit) {
    Box(
        Modifier
            .fillMaxSize()
            .background(Color.Black.copy(alpha = 0.94f))
            .pointerInput(Unit) { detectTapGestures { } },
        contentAlignment = Alignment.Center,
    ) {
        Column(
            horizontalAlignment = Alignment.CenterHorizontally,
            verticalArrangement = Arrangement.spacedBy(14.dp),
            modifier = Modifier.padding(horizontal = 40.dp),
        ) {
            Icon(
                Icons.Default.PersonAdd,
                contentDescription = null,
                tint = Color.White.copy(alpha = 0.5f),
                modifier = Modifier.size(44.dp),
            )
            Text("여기까지가 미리보기예요", color = Color.White, fontSize = 20.sp, fontWeight = FontWeight.Bold)
            Text(
                "게스트는 ${GuestShortsGate.LIMIT}편까지 펼쳐 볼 수 있어요.\n로그인하면 전부 이어서 볼 수 있어요.",
                color = Color.White.copy(alpha = 0.65f),
                fontSize = 14.sp,
                textAlign = TextAlign.Center,
                lineHeight = 20.sp,
            )
            Button(
                onClick = onLogin,
                modifier = Modifier.fillMaxWidth().height(50.dp),
                shape = RoundedCornerShape(14.dp),
                colors = ButtonDefaults.buttonColors(containerColor = DokiColors.AccentBlue),
            ) {
                Text("로그인", color = Color.White, fontSize = 15.sp, fontWeight = FontWeight.Bold)
            }
            // 목록으로는 돌아갈 수 있다. 훑는 것까지 막으면 무엇을 놓치는지 볼 길이
            // 없어져서, 가입할 이유도 같이 사라진다.
            TextButton(onClick = onList) {
                Text("목록으로", color = Color.White.copy(alpha = 0.5f), fontSize = 15.sp, fontWeight = FontWeight.SemiBold)
            }
        }
    }
}

/**
 * 게스트가 펼쳐 본 쇼츠를 센다.
 *
 * 목록은 다 열어 두고 **펼쳐서 본 편**만 센다 — 세 칸만 보여 주면 볼 것이 없는 앱처럼
 * 보이고, 무엇을 놓치는지조차 알 수 없다. 같은 편을 다시 봐도 한 번으로 센다.
 * iOS `GuestShortsGate` 와 같은 규칙이다.
 */
/** 미리 받아 둘 다음 편 수. iOS 는 다섯 편을 받는다 — 에뮬레이터 회선을 고려해 셋으로 둔다. */
private const val UPCOMING_PREFETCH = 3

private object GuestShortsGate {
    const val LIMIT = 3
    private const val PREFS = "dokilabs_session"
    private const val KEY = "guest.shorts.opened"

    /** 이 편을 본 것으로 적고, 한도를 넘었는지 알려 준다. */
    fun record(context: android.content.Context, id: Int): Boolean {
        val prefs = context.getSharedPreferences(PREFS, android.content.Context.MODE_PRIVATE)
        if (!prefs.getBoolean("guest", false)) return false
        val seen = prefs.getStringSet(KEY, emptySet())?.toMutableSet() ?: mutableSetOf()
        if (seen.add(id.toString())) prefs.edit().putStringSet(KEY, seen).apply()
        return seen.size > LIMIT
    }
}

@Composable
private fun ChatListScreen(
    chatRows: List<ChatRow>,
    fallbackCharacter: DokiCharacter?,
    onRoom: (DokiCharacter) -> Unit,
    onProfile: (DokiCharacter) -> Unit,
    onVideoCall: (DokiCharacter) -> Unit,
) {
    var tab by remember { mutableStateOf("girlfriend") }
    val girlfriendRows = chatRows.filter { isGirlfriend(it.character) }
    val challengingRows = chatRows.filter { !isGirlfriend(it.character) }
    val visibleRows = if (tab == "girlfriend") girlfriendRows else challengingRows

    Column(
        Modifier
            .fillMaxSize()
            .statusBarsPadding()
            .background(DokiColors.Background),
    ) {
        // 비어 있어도 세그먼트는 남긴다. 감추면 '여자친구'와 '도전 중'이 갈린다는 것을
        // 알 길이 없어서, 첫 대화를 트기 전에는 이 탭이 무엇을 담는 곳인지 안 보인다.
        RelationTabBar(
            selected = tab,
            girlfriendCount = girlfriendRows.size,
            challengingCount = challengingRows.size,
            onSelect = { tab = it },
            modifier = Modifier.padding(horizontal = 16.dp, vertical = 10.dp),
        )

        LazyColumn(
            modifier = Modifier.fillMaxSize(),
            contentPadding = androidx.compose.foundation.layout.PaddingValues(horizontal = 20.dp, vertical = 10.dp),
            verticalArrangement = Arrangement.spacedBy(10.dp),
        ) {
            if (visibleRows.isEmpty()) {
                item {
                    EmptyStateContent(
                        if (tab == "girlfriend") "아직 여자친구가 된 상대가 없어요" else "아직 도전 중인 상대가 없어요",
                        "탐색에서 마음에 드는 캐릭터와 먼저 이야기해보세요",
                        Modifier.fillMaxWidth().padding(top = 52.dp),
                    )
                }
            } else if (visibleRows.isEmpty()) {
                item {
                    Text(
                        if (tab == "girlfriend") "아직 여자친구가 된 상대가 없어요" else "도전 중인 상대가 없어요",
                        color = DokiColors.SecondaryText.copy(alpha = 0.8f),
                        fontSize = 12.sp,
                        textAlign = TextAlign.Center,
                        modifier = Modifier.fillMaxWidth().padding(vertical = 36.dp),
                    )
                }
            } else {
                items(visibleRows) { row ->
                    if (tab == "girlfriend") {
                        GirlfriendConversationCard(row = row, onRoom = { onRoom(row.character) }, onVideoCall = { onVideoCall(row.character) })
                    } else {
                        ChallengeConversationCard(row = row, onProfile = { onProfile(row.character) }, onVideoCall = { onVideoCall(row.character) })
                    }
                }
            }
        }
    }
}

@Composable
private fun RelationTabBar(
    selected: String,
    girlfriendCount: Int,
    challengingCount: Int,
    onSelect: (String) -> Unit,
    modifier: Modifier = Modifier,
) {
    Row(
        modifier
            .fillMaxWidth()
            .clip(CircleShape)
            .background(DokiColors.Surface.copy(alpha = 0.45f))
            .padding(4.dp),
    ) {
        RelationTabButton("girlfriend", "여자친구", girlfriendCount, selected == "girlfriend", DokiColors.RomancePink, onSelect)
        RelationTabButton("challenging", "도전 중", challengingCount, selected == "challenging", DokiColors.ChallengeOrange, onSelect)
    }
}

@Composable
private fun RowScope.RelationTabButton(
    id: String,
    label: String,
    count: Int,
    selected: Boolean,
    tint: Color,
    onSelect: (String) -> Unit,
) {
    Row(
        modifier = Modifier
            .weight(1f)
            .height(44.dp)
            .clip(CircleShape)
            .clickable { onSelect(id) }
            .background(if (selected) DokiColors.Surface else Color.Transparent)
            .border(if (selected) 1.dp else 0.dp, if (selected) tint.copy(alpha = 0.45f) else Color.Transparent, CircleShape),
        horizontalArrangement = Arrangement.Center,
        verticalAlignment = Alignment.CenterVertically,
    ) {
        Icon(
            // 불꽃이다(iOS flame.fill). 번개는 크레딧에 쓰는 기호라 뜻이 겹친다.
            if (id == "girlfriend") Icons.Default.Favorite else Icons.Default.LocalFireDepartment,
            null,
            tint = if (selected) tint else DokiColors.SecondaryText,
            modifier = Modifier.size(14.dp),
        )
        Spacer(Modifier.width(6.dp))
        Text(label, color = if (selected) DokiColors.PrimaryText else DokiColors.SecondaryText, fontSize = 15.sp, fontWeight = FontWeight.Bold)
        Spacer(Modifier.width(6.dp))
        Text(
            "$count",
            color = if (selected) tint else DokiColors.SecondaryText.copy(alpha = 0.7f),
            fontSize = 12.sp,
            fontWeight = FontWeight.Bold,
            modifier = Modifier.clip(CircleShape).background((if (selected) tint else DokiColors.SecondaryText).copy(alpha = 0.16f)).padding(horizontal = 6.dp, vertical = 2.dp),
        )
    }
}

@Composable
private fun GirlfriendConversationCard(row: ChatRow, onRoom: () -> Unit, onVideoCall: () -> Unit) {
    Column(
        Modifier
            .fillMaxWidth()
            .clip(RoundedCornerShape(18.dp))
            .background(DokiColors.Surface)
            .border(1.dp, DokiColors.RomancePink.copy(alpha = 0.3f), RoundedCornerShape(18.dp))
            .padding(14.dp),
        verticalArrangement = Arrangement.spacedBy(12.dp),
    ) {
        Row(Modifier.clickable(onClick = onRoom), verticalAlignment = Alignment.CenterVertically) {
            Avatar(row.character, 52)
            Spacer(Modifier.width(12.dp))
            Column(Modifier.weight(1f)) {
                Row(verticalAlignment = Alignment.CenterVertically) {
                    Text(row.character.name, color = DokiColors.PrimaryText, fontSize = 16.sp, fontWeight = FontWeight.Bold)
                    Spacer(Modifier.width(7.dp))
                    Text(row.time, color = DokiColors.SecondaryText, fontSize = 11.sp)
                }
                Text(row.preview, color = DokiColors.SecondaryText, fontSize = 13.sp, maxLines = 1, overflow = TextOverflow.Ellipsis)
            }
        }
        Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
            CapsuleAction("채팅하기", Icons.Default.ChatBubble, light = true, modifier = Modifier.weight(1f), onClick = onRoom)
            CapsuleAction("영상통화", Icons.Default.Videocam, light = false, modifier = Modifier.weight(1f), onClick = onVideoCall)
        }
    }
}

@Composable
private fun ChallengeConversationCard(row: ChatRow, onProfile: () -> Unit, onVideoCall: () -> Unit) {
    val step = (row.character.stage ?: 0).coerceIn(0, 3)
    Column(
        Modifier
            .fillMaxWidth()
            .clip(RoundedCornerShape(18.dp))
            .background(DokiColors.Surface)
            .border(1.dp, DokiColors.ChallengeOrange.copy(alpha = 0.25f), RoundedCornerShape(18.dp))
            .padding(14.dp),
        verticalArrangement = Arrangement.spacedBy(12.dp),
    ) {
        Row(verticalAlignment = Alignment.CenterVertically) {
            Avatar(row.character, 52)
            Spacer(Modifier.width(12.dp))
            Column(Modifier.weight(1f)) {
                Text(row.character.name, color = DokiColors.PrimaryText, fontSize = 15.sp, fontWeight = FontWeight.Bold)
                Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(7.dp)) {
                    Row(horizontalArrangement = Arrangement.spacedBy(4.dp)) {
                        repeat(3) { i ->
                            Box(Modifier.size(6.dp).clip(CircleShape).background(if (i < step) DokiColors.CallGreen else DokiColors.SecondaryText.copy(alpha = 0.3f)))
                        }
                    }
                    Text(if (step == 0) "첫 만남 전" else "${step}단계 진행 중", color = DokiColors.SecondaryText, fontSize = 12.sp, fontWeight = FontWeight.SemiBold)
                }
            }
        }
        Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
            CapsuleAction("프로필 보기", Icons.Default.Person, light = true, modifier = Modifier.weight(1f), onClick = onProfile)
            CapsuleAction("통화 도전", Icons.Default.Videocam, light = false, modifier = Modifier.weight(1f), onClick = onVideoCall)
        }
    }
}

@Composable
private fun CapsuleAction(label: String, icon: ImageVector, light: Boolean, modifier: Modifier = Modifier, onClick: () -> Unit) {
    Row(
        modifier
            .height(40.dp)
            .clip(CircleShape)
            .clickable(onClick = onClick)
            .background(if (light) DokiColors.Surface else DokiColors.CallGreen)
            .border(if (light) 1.dp else 0.dp, if (light) DokiColors.Border else Color.Transparent, CircleShape)
            .padding(horizontal = 12.dp),
        horizontalArrangement = Arrangement.Center,
        verticalAlignment = Alignment.CenterVertically,
    ) {
        Icon(icon, null, tint = if (light) DokiColors.PrimaryText else Color.White, modifier = Modifier.size(13.dp))
        Spacer(Modifier.width(6.dp))
        Text(label, color = if (light) DokiColors.PrimaryText else Color.White, fontSize = 13.sp, fontWeight = FontWeight.Bold)
    }
}

@Composable
private fun ChatRoomScreen(
    character: DokiCharacter,
    repository: DokiRepository,
    onBack: () -> Unit,
    onVideoCall: () -> Unit,
) {
    val scope = rememberCoroutineScope()
    var messages by remember(character.id) { mutableStateOf(emptyList<ChatMessage>()) }
    var draft by remember { mutableStateOf("") }
    var isSending by remember { mutableStateOf(false) }
    var roomStatus by remember { mutableStateOf<String?>(null) }
    var confirmLeave by remember { mutableStateOf(false) }

    fun submitMessage(raw: String) {
        val text = raw.trim()
        if (text.isEmpty() || isSending) return
        draft = ""
        isSending = true
        messages = messages + ChatMessage(System.nanoTime().toInt(), true, text)
        scope.launch {
            runCatching { repository.sendMessage(character.id, text) }
                .onSuccess { replies -> messages = messages + replies.filter { !it.fromMe } }
            isSending = false
        }
    }

    LaunchedEffect(character.id) {
        runCatching { repository.fetchMessages(character.id) }
            .onSuccess { if (it.isNotEmpty()) messages = it }
    }
    LaunchedEffect(roomStatus) {
        if (roomStatus != null) {
            delay(1800)
            roomStatus = null
        }
    }

    if (confirmLeave) {
        AlertDialog(
            onDismissRequest = { confirmLeave = false },
            title = { Text("채팅방을 나갈까요?") },
            text = { Text("대화 목록에서 이 채팅방이 사라집니다.") },
            confirmButton = { Button(onClick = { confirmLeave = false; onBack() }) { Text("나가기") } },
            dismissButton = { OutlinedButton(onClick = { confirmLeave = false }) { Text("취소") } },
        )
    }

    Column(Modifier.fillMaxSize().background(DokiColors.Background)) {
        RoomHeader(character, onBack, onVideoCall) { action ->
            when (action) {
                "채팅방 나가기" -> confirmLeave = true
                "핀 고정하기" -> roomStatus = "채팅방을 상단에 고정했어요"
                else -> roomStatus = "채팅방 알림을 설정했어요"
            }
        }
        AnimatedVisibility(roomStatus != null) {
            Text(
                roomStatus.orEmpty(),
                color = DokiColors.PrimaryText,
                fontSize = 12.sp,
                fontWeight = FontWeight.SemiBold,
                textAlign = TextAlign.Center,
                modifier = Modifier.fillMaxWidth().background(DokiColors.MutedFill).padding(vertical = 8.dp),
            )
        }
        LazyColumn(
            modifier = Modifier
                .weight(1f)
                .padding(horizontal = 16.dp),
            verticalArrangement = Arrangement.spacedBy(10.dp),
            reverseLayout = false,
        ) {
            if (messages.isEmpty()) {
                item {
                    EmptyStateContent("메시지가 없습니다", "서버에 저장된 대화 이력이 없습니다.", Modifier.fillMaxWidth().padding(top = 48.dp))
                }
            }
            items(messages) { message ->
                MessageBubble(message, character)
            }
        }
        QuickRequestBar(
            enabled = !isSending,
            onRequest = { kind -> submitMessage("${kind} 보내줘") },
        )
        ChatInput(
            value = draft,
            onValueChange = { draft = it },
            enabled = !isSending,
            onSend = { submitMessage(draft) },
        )
    }
}

@Composable
private fun ProfileScreen(
    repository: DokiRepository,
    character: DokiCharacter,
    posts: List<DokiPost>,
    shorts: List<ShortItem>,
    onBack: () -> Unit,
    onChat: () -> Unit,
    onVideoCall: () -> Unit,
    onPlayShort: (Int) -> Unit,
) {
    var profileCharacter by remember(character.id) { mutableStateOf(character) }
    var profilePosts by remember(character.id) { mutableStateOf(posts) }
    var profileShorts by remember(character.id) { mutableStateOf(shorts) }
    var isLoadingProfile by remember(character.id) { mutableStateOf(true) }
    // 통화 한 번에 드는 크레딧. 서버 운영 설정이 정본이고, 값을 못 받으면 0 으로 둔다
    // (iOS `PricingConfig.value("call_credit_cost")` 와 같다 — 정해지기 전의 표시가 0 이다).
    var callCreditCost by remember { mutableIntStateOf(0) }
    LaunchedEffect(Unit) {
        callCreditCost = repository.loadAppConfig()["price.call_credit_cost"]?.toIntOrNull() ?: 0
    }
    var feedTab by remember(character.id) { mutableStateOf(ProfileFeedTab.Posts) }
    LaunchedEffect(character.id) {
        isLoadingProfile = true
        runCatching { repository.loadProfile(character) }
            .onSuccess { data ->
                profileCharacter = data.character
                profilePosts = data.posts
                profileShorts = data.shorts
            }
        isLoadingProfile = false
    }

    val currentCharacter = profileCharacter
    val publicPosts = profilePosts.filter { !it.isGirlfriendOnly }
    val girlfriendOnlyPosts = profilePosts.filter { it.isGirlfriendOnly }
    val feedTiles = publicPosts.map(ProfileFeedTile::Post) + profileShorts.map(ProfileFeedTile::Short)
    val girlfriendOnlyTiles = girlfriendOnlyPosts.map(ProfileFeedTile::Post)
    val heroHeight = (LocalConfiguration.current.screenHeightDp - 112).coerceAtLeast(620).dp
    val isGirlfriend = isGirlfriend(currentCharacter)
    var showIntroCard by remember(currentCharacter.id) { mutableStateOf(false) }
    var isFollowing by remember(currentCharacter.id) { mutableStateOf(currentCharacter.isFollowing) }
    var followBurst by remember { mutableIntStateOf(0) }
    var chatLockedToast by remember { mutableStateOf(false) }
    var showManageDialog by remember { mutableStateOf(false) }
    var showReportDialog by remember { mutableStateOf(false) }
    var showBlockConfirm by remember { mutableStateOf(false) }
    var moderationMessage by remember { mutableStateOf<String?>(null) }
    val scope = rememberCoroutineScope()

    if (chatLockedToast) {
        LaunchedEffect(currentCharacter.id, chatLockedToast) {
            delay(2200)
            chatLockedToast = false
        }
    }

    Box(Modifier.fillMaxSize().background(Color.Black)) {
        LazyColumn(Modifier.fillMaxSize()) {
            item {
                Box(
                    Modifier.fillMaxWidth().height(heroHeight).pointerInput(currentCharacter.id, isFollowing) {
                        detectTapGestures(onDoubleTap = {
                            if (!isFollowing) {
                                isFollowing = true
                                scope.launch { repository.setFollowed(currentCharacter.id, true) }
                            }
                            followBurst += 1
                        })
                    },
                ) {
                    // 프로필 표지는 **사진 한 장**이다(iOS ParallaxCoverHeader).
                    //
                    // 영상을 틀면 탐색 카드와 구분이 사라진다 — 탐색은 넘기며 훑는 자리라
                    // 움직임이 필요하지만, 프로필은 읽으러 들어온 화면이다. 게다가 여기서
                    // 재생기를 세우면 아래 게시물 그리드와 재생기가 동시에 돌아 버벅인다.
                    DokiImage(
                        imageUrl = currentCharacter.imageUrl,
                        contentDescription = null,
                        contentScale = ContentScale.Crop,
                        modifier = Modifier.fillMaxSize(),
                    )
                    Box(
                        Modifier
                            .fillMaxSize()
                            .background(
                                Brush.verticalGradient(
                                    listOf(
                                        Color.Black.copy(alpha = 0.08f),
                                        Color.Transparent,
                                        Color.Black.copy(alpha = 0.9f),
                                    ),
                                ),
                            ),
                    )
                    Row(
                        Modifier.fillMaxWidth().statusBarsPadding().padding(10.dp),
                        horizontalArrangement = Arrangement.SpaceBetween,
                    ) {
                        IconButton(
                            onClick = onBack,
                            modifier = Modifier.size(36.dp).clip(CircleShape).background(Color.Black.copy(alpha = 0.4f)),
                        ) {
                            Icon(Icons.Default.ArrowBack, null, tint = Color.White, modifier = Modifier.size(20.dp))
                        }
                        IconButton(
                            onClick = { showManageDialog = true },
                            modifier = Modifier.size(36.dp).clip(CircleShape).background(Color.Black.copy(alpha = 0.4f)),
                        ) {
                            Icon(Icons.Default.MoreHoriz, "캐릭터 관리", tint = Color.White, modifier = Modifier.size(20.dp))
                        }
                    }
                    Column(
                        Modifier
                            .align(Alignment.BottomStart)
                            .fillMaxWidth()
                            .padding(horizontal = 20.dp, vertical = 14.dp),
                    ) {
                        Row(verticalAlignment = Alignment.CenterVertically) {
                            Column(Modifier.weight(1f)) {
                                Row(verticalAlignment = Alignment.CenterVertically) {
                                    Text(currentCharacter.name, color = Color.White, fontSize = 24.sp, fontWeight = FontWeight.Bold, maxLines = 1)
                                    if (isGirlfriend) {
                                        Spacer(Modifier.width(7.dp))
                                        Row(
                                            Modifier
                                                .height(20.dp)
                                                .clip(CircleShape)
                                                .background(DokiColors.RomancePink)
                                                .padding(horizontal = 8.dp),
                                            verticalAlignment = Alignment.CenterVertically,
                                        ) {
                                            Icon(Icons.Default.Favorite, null, tint = Color.White, modifier = Modifier.size(9.dp))
                                            Spacer(Modifier.width(3.dp))
                                            Text("여자친구", color = Color.White, fontSize = 10.sp, fontWeight = FontWeight.Bold)
                                        }
                                    }
                                }
                                val subtitle = listOfNotNull(
                                    currentCharacter.age?.takeIf { it.isNotBlank() }?.let { "${it}세" },
                                    currentCharacter.job?.takeIf { it.isNotBlank() },
                                ).joinToString(" · ")
                                if (subtitle.isNotBlank()) {
                                    Text(subtitle, color = Color.White.copy(alpha = 0.75f), fontSize = 12.sp, fontWeight = FontWeight.Medium)
                                }
                            }
                            IconButton(
                                onClick = {
                                    val next = !isFollowing
                                    isFollowing = next
                                    if (next) followBurst += 1
                                    scope.launch {
                                        if (!repository.setFollowed(currentCharacter.id, next)) isFollowing = !next
                                    }
                                },
                                modifier = Modifier.size(54.dp).clip(CircleShape).background(Color.Black.copy(alpha = 0.35f)).border(2.dp, if (isFollowing) DokiColors.RomancePink else Color.White.copy(alpha = 0.7f), CircleShape),
                            ) {
                                val heartScale by animateFloatAsState(if (isFollowing) 1.12f else 1f, spring(dampingRatio = Spring.DampingRatioMediumBouncy), label = "profileHeart")
                                Icon(if (isFollowing) Icons.Default.Favorite else Icons.Default.FavoriteBorder, null, tint = if (isFollowing) DokiColors.RomancePink else Color.White, modifier = Modifier.size(28.dp).graphicsLayer { scaleX = heartScale; scaleY = heartScale })
                            }
                            Spacer(Modifier.width(8.dp))
                            IconButton(
                                onClick = {
                                    if (isGirlfriend) {
                                        onChat()
                                    } else {
                                        chatLockedToast = true
                                    }
                                },
                                modifier = Modifier.size(46.dp).clip(CircleShape).background(Color.Black.copy(alpha = 0.3f)).border(1.5.dp, Color.White.copy(alpha = if (isGirlfriend) 0.5f else 0.22f), CircleShape),
                            ) {
                                Box(Modifier.fillMaxSize(), contentAlignment = Alignment.Center) {
                                    Icon(Icons.Default.ChatBubble, null, tint = Color.White.copy(alpha = if (isGirlfriend) 0.9f else 0.35f), modifier = Modifier.size(18.dp))
                                    if (!isGirlfriend) {
                                        Box(
                                            Modifier
                                                .align(Alignment.BottomEnd)
                                                .size(16.dp)
                                                .clip(CircleShape)
                                                .background(Color(0xFF404040))
                                                .border(1.dp, Color.White.copy(alpha = 0.3f), CircleShape),
                                            contentAlignment = Alignment.Center,
                                        ) {
                                            Icon(Icons.Default.Lock, null, tint = Color.White.copy(alpha = 0.75f), modifier = Modifier.size(8.dp))
                                        }
                                    }
                                }
                            }
                        }
                        ProfileIntroButton(onClick = { showIntroCard = true }, modifier = Modifier.padding(top = 10.dp, bottom = 10.dp))
                        ProfileCallCard(
                            character = currentCharacter,
                            isGirlfriend = isGirlfriend,
                            callCreditCost = callCreditCost,
                            onVideoCall = onVideoCall,
                        )
                    }
                }
            }
            item {
                ProfileFeedHeader(
                    selected = feedTab,
                    postCount = feedTiles.size,
                    lockedCount = girlfriendOnlyTiles.size,
                    isGirlfriend = isGirlfriend,
                    onSelect = { feedTab = it },
                )
            }
            item {
                when (feedTab) {
                    ProfileFeedTab.Posts -> ProfileFeedContent(
                        tiles = feedTiles,
                        isLoading = isLoadingProfile,
                        emptyTitle = "아직 올라온 게시물이 없어요",
                        onPlayShort = onPlayShort,
                    )
                    ProfileFeedTab.OnlyYou -> {
                        if (!isGirlfriend) {
                            ProfileGirlfriendOnlyLocked(count = girlfriendOnlyTiles.size)
                        } else {
                            ProfileFeedContent(
                                tiles = girlfriendOnlyTiles,
                                isLoading = isLoadingProfile,
                                emptyTitle = "아직 너에게만 보여준 게 없어요",
                                onPlayShort = onPlayShort,
                            )
                        }
                    }
                }
            }
            item { Spacer(Modifier.height(56.dp)) }
        }

        if (chatLockedToast) {
            Text(
                "여자친구가 되면 채팅할 수 있어요",
                color = Color.White,
                fontSize = 13.sp,
                fontWeight = FontWeight.SemiBold,
                modifier = Modifier.align(Alignment.BottomCenter).padding(bottom = 120.dp).clip(CircleShape).background(Color.Black.copy(alpha = 0.82f)).border(1.dp, Color.White.copy(alpha = 0.15f), CircleShape).padding(horizontal = 16.dp, vertical = 11.dp),
            )
        }

        if (showIntroCard) {
            Box(
                Modifier
                    .fillMaxSize()
                    .zIndex(2f)
                    .background(Color.Black.copy(alpha = 0.65f))
                    .clickable { showIntroCard = false },
            ) {
                ProfileIntroCard(
                    character = currentCharacter,
                    modifier = Modifier
                        .align(Alignment.Center)
                        .padding(horizontal = 24.dp),
                )
                IconButton(
                    onClick = { showIntroCard = false },
                    modifier = Modifier
                        .align(Alignment.TopEnd)
                        .statusBarsPadding()
                        .padding(horizontal = 24.dp, vertical = 20.dp)
                        .size(40.dp)
                        .clip(CircleShape)
                        .background(Color.White.copy(alpha = 0.18f)),
                ) {
                    Icon(Icons.Default.Close, null, tint = Color.White, modifier = Modifier.size(18.dp))
                }
            }
        }

        if (showManageDialog) {
            AlertDialog(
                onDismissRequest = { showManageDialog = false },
                title = { Text("${currentCharacter.name} 관리") },
                text = { Text("불편한 콘텐츠를 신고하거나 캐릭터를 차단할 수 있어요.") },
                confirmButton = {
                    Button(onClick = { showManageDialog = false; showReportDialog = true }) { Text("신고하기") }
                },
                dismissButton = {
                    OutlinedButton(onClick = { showManageDialog = false; showBlockConfirm = true }) {
                        Text("차단", color = DokiColors.UrgentRed)
                    }
                },
            )
        }
        if (showReportDialog) {
            CharacterReportDialog(
                character = currentCharacter,
                repository = repository,
                onDismiss = { showReportDialog = false },
                onComplete = {
                    showReportDialog = false
                    moderationMessage = "신고가 접수되었습니다"
                },
            )
        }
        if (showBlockConfirm) {
            AlertDialog(
                onDismissRequest = { showBlockConfirm = false },
                title = { Text("${currentCharacter.name}을 차단할까요?") },
                text = { Text("탐색과 대화 목록에서 더 이상 표시되지 않습니다.") },
                confirmButton = {
                    Button(onClick = {
                        showBlockConfirm = false
                        currentCharacter.id.toIntOrNull()?.let { id ->
                            scope.launch {
                                if (repository.blockCharacter(id)) onBack()
                                else moderationMessage = "차단하지 못했습니다. 다시 시도해 주세요."
                            }
                        }
                    }) { Text("차단") }
                },
                dismissButton = { OutlinedButton(onClick = { showBlockConfirm = false }) { Text("취소") } },
            )
        }
        moderationMessage?.let { message ->
            AlertDialog(
                onDismissRequest = { moderationMessage = null },
                title = { Text(message) },
                confirmButton = { Button(onClick = { moderationMessage = null }) { Text("확인") } },
            )
        }
        HeartBurstEffect(trigger = followBurst)
    }
}

@Composable
private fun CharacterReportDialog(
    character: DokiCharacter,
    repository: DokiRepository,
    onDismiss: () -> Unit,
    onComplete: () -> Unit,
) {
    val id = character.id.toIntOrNull()
    ReportDialog(
        onDismiss = onDismiss,
        onComplete = onComplete,
        submit = { reason, detail ->
            id != null && repository.reportCharacter(id, reason, detail)
        },
    )
}

@Composable
private fun ShortReportDialog(
    shortId: Int,
    repository: DokiRepository,
    onDismiss: () -> Unit,
    onComplete: () -> Unit,
) {
    ReportDialog(
        onDismiss = onDismiss,
        onComplete = onComplete,
        submit = { reason, detail -> repository.reportShort(shortId, reason, detail) },
    )
}

/**
 * 신고 사유를 고르는 창.
 *
 * 대상(캐릭터·숏츠)만 다르고 사유 목록과 흐름은 같으므로 한 곳에 둔다. 사유 문자열은
 * 서버가 받는 값이라 iOS `ModerationAPI.ReportReason` 과 같아야 한다.
 */
@Composable
private fun ReportDialog(
    onDismiss: () -> Unit,
    onComplete: () -> Unit,
    submit: suspend (reason: String, detail: String) -> Boolean,
) {
    val reasons = listOf(
        "sexual" to "음란성 또는 선정적인 내용",
        "violence" to "폭력적이거나 혐오스러운 내용",
        "illegal" to "불법 정보 또는 위험한 내용",
        "privacy" to "개인정보 또는 권리 침해",
        "other" to "기타",
    )
    var selected by remember { mutableStateOf<String?>(null) }
    var detail by remember { mutableStateOf("") }
    var submitting by remember { mutableStateOf(false) }
    var failed by remember { mutableStateOf(false) }
    val scope = rememberCoroutineScope()
    AlertDialog(
        onDismissRequest = { if (!submitting) onDismiss() },
        title = { Text("신고하기") },
        text = {
            Column(Modifier.verticalScroll(rememberScrollState()), verticalArrangement = Arrangement.spacedBy(8.dp)) {
                Text("신고 사유를 선택해 주세요", color = DokiColors.SecondaryText, fontSize = 13.sp)
                reasons.forEach { reason ->
                    Row(
                        Modifier.fillMaxWidth().clip(RoundedCornerShape(12.dp)).clickable { selected = reason.first }.border(1.dp, if (selected == reason.first) DokiColors.AccentBlue else DokiColors.Border, RoundedCornerShape(12.dp)).padding(12.dp),
                        verticalAlignment = Alignment.CenterVertically,
                    ) {
                        Text(reason.second, color = DokiColors.PrimaryText, fontSize = 13.sp, modifier = Modifier.weight(1f))
                        if (selected == reason.first) Icon(Icons.Default.Check, null, tint = DokiColors.AccentBlue, modifier = Modifier.size(18.dp))
                    }
                }
                TextField(
                    value = detail,
                    onValueChange = { detail = it },
                    placeholder = { Text("상세 내용 (선택)") },
                    modifier = Modifier.fillMaxWidth(),
                    minLines = 2,
                    maxLines = 4,
                )
                if (failed) Text("신고 접수에 실패했습니다.", color = DokiColors.UrgentRed, fontSize = 12.sp)
            }
        },
        confirmButton = {
            Button(
                enabled = selected != null && !submitting,
                onClick = {
                    val reason = selected ?: return@Button
                    submitting = true
                    scope.launch {
                        val ok = submit(reason, detail)
                        submitting = false
                        if (ok) onComplete() else failed = true
                    }
                },
            ) { Text(if (submitting) "제출 중" else "제출") }
        },
        dismissButton = { OutlinedButton(onClick = onDismiss, enabled = !submitting) { Text("닫기") } },
    )
}

@Composable
private fun HeartBurstEffect(trigger: Int) {
    if (trigger <= 0) return
    val progress = remember { Animatable(1f) }
    LaunchedEffect(trigger) {
        progress.snapTo(0f)
        progress.animateTo(1f, tween(900))
    }
    val value = progress.value
    val mainScale = when {
        value < 0.22f -> 0.2f + value / 0.22f * 1.05f
        value < 0.5f -> 1.25f - (value - 0.22f) / 0.28f * 0.25f
        else -> 1f - (value - 0.5f) * 1.3f
    }.coerceAtLeast(0.2f)
    Box(Modifier.fillMaxSize().zIndex(10f)) {
        Icon(
            Icons.Default.Favorite,
            contentDescription = null,
            // 하트 버스트는 좋아요 분홍보다 밝은 색을 쓴다(iOS SharedComponents 와 같은 값).
            tint = Color(0xFFFF73A3).copy(alpha = (1f - value).coerceIn(0f, 1f)),
            modifier = Modifier.align(Alignment.Center).size(92.dp).graphicsLayer {
                scaleX = mainScale
                scaleY = mainScale
                translationX = 220f * value
                translationY = -380f * value
                rotationZ = 12f * value
            },
        )
        repeat(9) { index ->
            val direction = (index - 4) / 4f
            val delayed = ((value - index * 0.025f) / 0.8f).coerceIn(0f, 1f)
            Icon(
                Icons.Default.Favorite,
                contentDescription = null,
                tint = Color(0xFFFF73A3).copy(alpha = (1f - delayed).coerceIn(0f, 0.9f)),
                modifier = Modifier.align(Alignment.BottomEnd).padding(end = 74.dp, bottom = 160.dp).size((14 + index % 4 * 4).dp).graphicsLayer {
                    translationX = direction * 190f * delayed
                    translationY = -(180f + (index % 3) * 95f) * delayed
                    rotationZ = direction * 55f * delayed
                    scaleX = 0.5f + delayed
                    scaleY = 0.5f + delayed
                },
            )
        }
    }
}

@Composable
private fun ProfileIntroButton(onClick: () -> Unit, modifier: Modifier = Modifier) {
    Row(
        modifier
            .fillMaxWidth()
            .height(42.dp)
            .clip(RoundedCornerShape(14.dp))
            .clickable(onClick = onClick)
            .background(Color.White.copy(alpha = 0.14f))
            .border(1.dp, Color.White.copy(alpha = 0.25f), RoundedCornerShape(14.dp))
            .padding(horizontal = 16.dp),
        verticalAlignment = Alignment.CenterVertically,
    ) {
        // 신분증 모양이다(iOS person.text.rectangle.fill). 사람 아이콘은 프로필 사진과 뜻이 겹친다.
        Icon(Icons.Default.Badge, null, tint = Color.White, modifier = Modifier.size(18.dp))
        Spacer(Modifier.width(10.dp))
        Text("프로필 소개", color = Color.White, fontSize = 14.sp, fontWeight = FontWeight.Bold)
        Spacer(Modifier.weight(1f))
        Icon(Icons.Default.Sync, null, tint = Color.White.copy(alpha = 0.7f), modifier = Modifier.size(17.dp))
    }
}

@Composable
private fun ProfileIntroCard(character: DokiCharacter, modifier: Modifier = Modifier) {
    var showingIntro by remember(character.id) { mutableStateOf(false) }
    var shown by remember(character.id) { mutableStateOf(false) }
    val rotation by animateFloatAsState(
        if (showingIntro) 180f else 0f,
        spring(dampingRatio = 0.72f, stiffness = Spring.StiffnessMediumLow),
        label = "profileFlip",
    )
    val entryScale by animateFloatAsState(if (shown) 1f else 0.82f, spring(dampingRatio = 0.72f, stiffness = Spring.StiffnessMediumLow), label = "profileEntry")
    val density = LocalDensity.current.density
    LaunchedEffect(character.id) { shown = true }
    Box(
        modifier
            .widthIn(max = 345.dp)
            .fillMaxWidth()
            .height(560.dp)
            .clip(RoundedCornerShape(26.dp))
            .clickable { showingIntro = !showingIntro }
            .graphicsLayer {
                rotationY = rotation
                cameraDistance = 12f * density
                scaleX = entryScale
                scaleY = entryScale
                alpha = entryScale
            }
            .background(Color(0xFF141419))
            .border(1.dp, Color.White.copy(alpha = 0.25f), RoundedCornerShape(26.dp))
            .shadow(30.dp, RoundedCornerShape(26.dp), ambientColor = Color.Black.copy(alpha = 0.55f), spotColor = Color.Black.copy(alpha = 0.55f)),
    ) {
        if (rotation < 90f) {
            DokiImage(
                imageUrl = character.imageUrl,
                contentDescription = null,
                contentScale = ContentScale.Crop,
                modifier = Modifier.fillMaxSize(),
            )
            Box(
                Modifier
                    .fillMaxSize()
                    .background(
                        Brush.verticalGradient(
                            listOf(Color.Transparent, Color.Black.copy(alpha = 0.25f), Color.Black.copy(alpha = 0.9f)),
                        ),
                    ),
            )
            Column(
                Modifier
                    .align(Alignment.BottomCenter)
                    .padding(bottom = 30.dp),
                horizontalAlignment = Alignment.CenterHorizontally,
                verticalArrangement = Arrangement.spacedBy(8.dp),
            ) {
                Text(character.name, color = Color.White, fontSize = 28.sp, fontWeight = FontWeight.Bold)
                Row(verticalAlignment = Alignment.CenterVertically) {
                    Icon(Icons.Default.PersonPin, null, tint = Color.White.copy(alpha = 0.8f), modifier = Modifier.size(14.dp))
                    Spacer(Modifier.width(6.dp))
                    Text("탭하여 소개 보기", color = Color.White.copy(alpha = 0.8f), fontSize = 12.sp, fontWeight = FontWeight.Medium)
                }
            }
        } else {
            Column(
                Modifier
                    .fillMaxSize()
                    .graphicsLayer { rotationY = 180f }
                    .padding(24.dp),
                verticalArrangement = Arrangement.spacedBy(20.dp),
            ) {
                Row(verticalAlignment = Alignment.CenterVertically) {
                    Icon(Icons.Default.Star, null, tint = DokiColors.CallGreen, modifier = Modifier.size(16.dp))
                    Spacer(Modifier.width(7.dp))
                    Text("프로필 소개", color = DokiColors.CallGreen, fontSize = 13.sp, fontWeight = FontWeight.Bold)
                }
                Text(
                    character.description,
                    color = Color.White.copy(alpha = 0.92f),
                    fontSize = 16.sp,
                    lineHeight = 24.sp,
                    modifier = Modifier.weight(1f).verticalScroll(rememberScrollState()),
                )
                Row(verticalAlignment = Alignment.CenterVertically) {
                    Icon(Icons.Default.Sync, null, tint = Color.White.copy(alpha = 0.5f), modifier = Modifier.size(15.dp))
                    Spacer(Modifier.width(6.dp))
                    Text("탭하면 카드가 뒤집혀요", color = Color.White.copy(alpha = 0.5f), fontSize = 11.sp)
                }
            }
        }
    }
}

private sealed interface ProfileFeedTile {
    data class Post(val post: DokiPost) : ProfileFeedTile
    data class Short(val short: ShortItem) : ProfileFeedTile
}

private enum class ProfileFeedTab {
    Posts,
    OnlyYou,
}

@Composable
private fun ProfileFeedContent(
    tiles: List<ProfileFeedTile>,
    isLoading: Boolean,
    emptyTitle: String,
    onPlayShort: (Int) -> Unit,
) {
    if (isLoading && tiles.isEmpty()) {
        ProfileDarkEmptyState(Icons.Default.SmartDisplay, "불러오는 중")
    } else if (tiles.isEmpty()) {
        ProfileDarkEmptyState(Icons.Default.SmartDisplay, emptyTitle)
    } else {
        val rows = ((tiles.size + 2) / 3).coerceAtLeast(1)
        LazyVerticalGrid(
            columns = GridCells.Fixed(3),
            modifier = Modifier.height((rows * 118).dp).padding(horizontal = 16.dp),
            horizontalArrangement = Arrangement.spacedBy(6.dp),
            verticalArrangement = Arrangement.spacedBy(6.dp),
            userScrollEnabled = false,
        ) {
            items(tiles) { tile ->
                ProfileFeedTileView(tile = tile, onPlayShort = onPlayShort)
            }
        }
    }
}

@Composable
private fun ProfileDarkEmptyState(icon: ImageVector, text: String, subtext: String? = null) {
    Column(
        Modifier
            .fillMaxWidth()
            .padding(vertical = 32.dp),
        horizontalAlignment = Alignment.CenterHorizontally,
        verticalArrangement = Arrangement.spacedBy(8.dp),
    ) {
        Icon(icon, null, tint = Color.White.copy(alpha = 0.3f), modifier = Modifier.size(28.dp))
        Text(text, color = Color.White.copy(alpha = 0.55f), fontSize = 12.sp, fontWeight = FontWeight.SemiBold, textAlign = TextAlign.Center)
        if (!subtext.isNullOrBlank()) {
            Text(subtext, color = Color.White.copy(alpha = 0.45f), fontSize = 12.sp, textAlign = TextAlign.Center)
        }
    }
}

@Composable
private fun ProfileGirlfriendOnlyLocked(count: Int) {
    ProfileDarkEmptyState(
        icon = Icons.Default.Lock,
        text = "여자친구가 되면 너에게만 보여줄게",
        subtext = if (count > 0) "${count}개가 기다리고 있어요" else "통화로 관계를 올려보세요",
    )
}

@Composable
private fun ProfileFeedTileView(tile: ProfileFeedTile, onPlayShort: (Int) -> Unit) {
    val modifier = Modifier
        .fillMaxWidth()
        .aspectRatio(1f)
        .clip(RoundedCornerShape(10.dp))
        .background(Color.Black)
    when (tile) {
        is ProfileFeedTile.Post -> {
            Box(modifier) {
                DokiImage(
                    imageUrl = tile.post.imageUrl ?: tile.post.fullUrl,
                    contentDescription = null,
                    contentScale = ContentScale.Crop,
                    modifier = Modifier.fillMaxSize(),
                )
                if (tile.post.isVideo) {
                    Icon(Icons.Default.PlayArrow, null, tint = Color.White, modifier = Modifier.align(Alignment.Center).size(28.dp))
                }
            }
        }
        is ProfileFeedTile.Short -> {
            Box(modifier.clickable { onPlayShort(tile.short.id) }) {
                DokiImage(
                    imageUrl = tile.short.thumbnailUrl,
                    contentDescription = null,
                    contentScale = ContentScale.Crop,
                    modifier = Modifier.fillMaxSize(),
                )
                Box(Modifier.fillMaxSize().background(Brush.verticalGradient(listOf(Color.Transparent, Color.Black.copy(alpha = 0.38f)))))
                Icon(Icons.Default.PlayArrow, null, tint = Color.White, modifier = Modifier.align(Alignment.Center).size(30.dp))
            }
        }
    }
}

@Composable
private fun ProfileCallCard(
    character: DokiCharacter,
    isGirlfriend: Boolean,
    callCreditCost: Int,
    onVideoCall: () -> Unit,
) {
    val stage = (character.stage ?: 0).coerceIn(0, 3)
    val callEnabled = character.callEnabled
    // 아직 여자친구가 아니면 이 통화는 그냥 통화가 아니라 미션이다. '영상통화 도전하기'는
    // 무슨 일이 벌어지는지만 말하고 무엇을 걸고 하는지는 말하지 않는다. 바로 위 사다리가
    // '알아가는 중 → 썸타는 중 → 여자친구'라고 적어 두었으니 버튼은 그 끝을 가리킨다.
    val title = when {
        isGirlfriend -> "여자친구와 통화하기"
        !callEnabled -> "통화 준비 중"
        else -> "여자친구 만들기"
    }
    Column(
        Modifier
            .fillMaxWidth()
            .clip(RoundedCornerShape(22.dp))
            .background(if (isGirlfriend) DokiColors.RomancePink.copy(alpha = 0.18f) else Color.Black.copy(alpha = 0.35f))
            .border(1.dp, if (isGirlfriend) DokiColors.RomancePink.copy(alpha = 0.55f) else Color.White.copy(alpha = 0.14f), RoundedCornerShape(22.dp))
            .padding(horizontal = 14.dp, vertical = 10.dp),
        verticalArrangement = Arrangement.spacedBy(10.dp),
    ) {
        if (!isGirlfriend) {
            ProfileStageLadder(current = stage)
        }
        Row(
            Modifier
                .fillMaxWidth()
                .height(44.dp)
                .clip(CircleShape)
                .clickable(enabled = callEnabled, onClick = onVideoCall)
                // 관계를 한 칸 올리려는 시도라 탐색 카드와 같은 장미빛을 쓴다.
                // 초록은 통화라는 기능의 색이고, 여기서 누르는 건 기능이 아니라 관계다.
                .background(if (callEnabled) DokiColors.RomanceRose else Color.White.copy(alpha = 0.08f))
                .border(1.dp, Color.White.copy(alpha = if (callEnabled) 0.25f else 0.12f), CircleShape)
                .padding(horizontal = 16.dp),
            verticalAlignment = Alignment.CenterVertically,
        ) {
            // 여자친구면 그냥 거는 전화라 카메라, 아니면 마음을 얻으러 가는 길이라 하트다.
            Icon(
                when {
                    !callEnabled -> Icons.Default.VideocamOff
                    isGirlfriend -> Icons.Default.Videocam
                    else -> Icons.Default.Favorite
                },
                null,
                tint = Color.White.copy(alpha = if (callEnabled) 1f else 0.5f),
                modifier = Modifier.size(18.dp),
            )
            Spacer(Modifier.width(8.dp))
            Text(
                title,
                color = Color.White.copy(alpha = if (callEnabled) 1f else 0.5f),
                fontSize = 16.sp,
                fontWeight = FontWeight.Bold,
            )
            Spacer(Modifier.weight(1f))
            // 값은 서버 운영 설정(app_config)이 정본이다. 앱에 박아 두면 가격을 바꿀 때
            // 스토어 심사를 다시 받아야 한다.
            Row(Modifier.height(24.dp).clip(CircleShape).background(Color.Black.copy(alpha = 0.22f)).padding(horizontal = 9.dp), verticalAlignment = Alignment.CenterVertically) {
                Icon(Icons.Default.Diamond, null, tint = Color.White.copy(alpha = 0.92f), modifier = Modifier.size(12.dp))
                Spacer(Modifier.width(4.dp))
                Text("$callCreditCost", color = Color.White.copy(alpha = 0.92f), fontSize = 13.sp, fontWeight = FontWeight.Bold)
            }
        }
    }
}

@Composable
private fun ProfileStageLadder(current: Int) {
    val names = listOf("알아가는 중", "썸타는 중", "여자친구")
    Box(Modifier.fillMaxWidth().height(40.dp)) {
        Row(
            Modifier
                .align(Alignment.TopCenter)
                .fillMaxWidth()
                .padding(horizontal = 42.dp, vertical = 7.dp),
        ) {
            repeat(2) { index ->
                Box(
                    Modifier
                        .weight(1f)
                        .height(2.dp)
                        .background(if (index + 1 < current) DokiColors.CallGreen else Color.White.copy(alpha = 0.18f)),
                )
            }
        }
        Row(Modifier.fillMaxWidth()) {
            names.forEachIndexed { index, name ->
                val step = index + 1
                val reached = step <= current
                val completed = step < current
                Column(Modifier.weight(1f), horizontalAlignment = Alignment.CenterHorizontally, verticalArrangement = Arrangement.spacedBy(5.dp)) {
                    Box(
                        Modifier
                            .size(16.dp)
                            .clip(CircleShape)
                            .background(if (reached) DokiColors.CallGreen else Color.White.copy(alpha = 0.18f)),
                        contentAlignment = Alignment.Center,
                    ) {
                        when {
                            step == 3 -> Icon(Icons.Default.ChatBubble, null, tint = Color.White.copy(alpha = if (reached) 1f else 0.45f), modifier = Modifier.size(8.dp))
                            completed -> Icon(Icons.Default.Check, null, tint = Color.White, modifier = Modifier.size(9.dp))
                        }
                    }
                    Text(name, color = Color.White.copy(alpha = if (reached) 1f else 0.55f), fontSize = 10.sp, fontWeight = if (reached) FontWeight.Bold else FontWeight.Medium, maxLines = 1)
                }
            }
        }
    }
}

@Composable
private fun ProfileFeedHeader(
    selected: ProfileFeedTab,
    postCount: Int,
    lockedCount: Int,
    isGirlfriend: Boolean,
    onSelect: (ProfileFeedTab) -> Unit,
) {
    Row(Modifier.fillMaxWidth().padding(horizontal = 16.dp, vertical = 16.dp)) {
        ProfileFeedTabButton(
            title = "게시물",
            // 격자다. 재생 아이콘을 쓰면 영상만 있는 탭처럼 읽히는데 사진도 함께 온다.
            icon = Icons.Default.GridView,
            count = postCount,
            selected = selected == ProfileFeedTab.Posts,
            onClick = { onSelect(ProfileFeedTab.Posts) },
        )
        ProfileFeedTabButton(
            title = "너에게만",
            icon = if (isGirlfriend) Icons.Default.Favorite else Icons.Default.Lock,
            count = lockedCount,
            selected = selected == ProfileFeedTab.OnlyYou,
            onClick = { onSelect(ProfileFeedTab.OnlyYou) },
        )
    }
}

@Composable
private fun RowScope.ProfileFeedTabButton(
    title: String,
    icon: ImageVector,
    count: Int,
    selected: Boolean,
    onClick: () -> Unit,
) {
    Column(
        Modifier
            .weight(1f)
            .height(42.dp)
            .clickable(onClick = onClick),
        horizontalAlignment = Alignment.CenterHorizontally,
        verticalArrangement = Arrangement.spacedBy(8.dp),
    ) {
        Row(verticalAlignment = Alignment.CenterVertically) {
            Icon(icon, null, tint = Color.White.copy(alpha = if (selected) 1f else 0.45f), modifier = Modifier.size(14.dp))
            Spacer(Modifier.width(6.dp))
            Text(title, color = Color.White.copy(alpha = if (selected) 1f else 0.45f), fontSize = 15.sp, fontWeight = FontWeight.Bold)
            if (count > 0) {
                Spacer(Modifier.width(6.dp))
                Text(
                    "$count",
                    color = Color.White.copy(alpha = if (selected) 1f else 0.6f),
                    fontSize = 11.sp,
                    fontWeight = FontWeight.Bold,
                    modifier = Modifier.height(19.dp).clip(CircleShape).background(Color.White.copy(alpha = if (selected) 0.18f else 0.1f)).padding(horizontal = 7.dp),
                )
            }
        }
        Box(Modifier.fillMaxWidth().height(2.dp).background(if (selected) Color.White else Color.Transparent))
    }
}

@Composable
private fun SettingsScreen(
    repository: DokiRepository,
    characters: List<DokiCharacter>,
    following: List<DokiCharacter>,
    likedShorts: List<LikedShort>,
    likedGallery: List<LikedGalleryMedia>,
    onOpenCharacter: (DokiCharacter) -> Unit,
    onViewAllFollowing: () -> Unit,
    onViewAllShorts: () -> Unit,
    onPlayShort: (Int) -> Unit,
    onOpenPlans: () -> Unit,
    onOpenMorningCall: () -> Unit,
    onOpenSettings: () -> Unit,
    isGuest: Boolean,
    onLogin: () -> Unit,
) {
    // 게스트에게는 이 화면을 열지 않는다. 좋아요·관심 캐릭터·대화 기록이 모두 계정에
    // 매달려 있어서, 로그인 전에는 빈 칸만 늘어놓는 꼴이 된다. iOS `SettingsView` 와 같다.
    if (isGuest) {
        GuestSettingsPrompt(onLogin = onLogin)
        return
    }

    // 이름·크레딧은 서버가 정본이다. 예전에는 화면에 값이 박혀 있어서 누가 로그인하든
    // 같은 이름과 같은 크레딧이 보였다.
    var memberProfile by remember { mutableStateOf<MemberProfile?>(null) }
    LaunchedEffect(Unit) { memberProfile = repository.loadMemberProfile() }

    val girlfriends = following.filter { isGirlfriend(it) }
    val interested = following.filter { !isGirlfriend(it) }
    LazyColumn(
        Modifier
            .fillMaxSize()
            .statusBarsPadding()
            .padding(horizontal = 20.dp),
        contentPadding = androidx.compose.foundation.layout.PaddingValues(top = 8.dp, bottom = 24.dp),
        verticalArrangement = Arrangement.spacedBy(24.dp),
    ) {
        item {
            MyHeader(
                avatarCharacter = characters.firstOrNull(),
                profile = memberProfile,
                onOpenSettings = onOpenSettings,
            )
        }
        if (DokiConfig.PAYMENTS_ENABLED) {
            item {
                MembershipBanner(onClick = onOpenPlans)
            }
        }
        item {
            MorningCallTeaser(onClick = onOpenMorningCall, enabled = girlfriends.isNotEmpty())
        }
        if (girlfriends.isNotEmpty()) {
            item {
                MySectionHeader("내 여자친구", Icons.Default.Favorite, DokiColors.RomancePink)
                CharacterCircleRow(girlfriends, DokiColors.RomancePink, onOpenCharacter)
            }
        }
        item {
            MySectionHeader("관심있는 캐릭터", Icons.Default.AutoAwesome, DokiColors.PrimaryText, action = "전체보기", onClick = onViewAllFollowing)
            if (interested.isEmpty()) {
                Text("아직 관심있는 캐릭터가 없어요", color = DokiColors.SecondaryText.copy(alpha = 0.8f), fontSize = 12.sp, modifier = Modifier.padding(vertical = 10.dp))
            } else {
                CharacterCircleRow(interested, DokiColors.SecondaryText, onOpenCharacter)
            }
        }
        item {
            MySectionHeader("좋아요한 숏츠", Icons.Default.SmartDisplay, DokiColors.PrimaryText, action = if (likedShorts.isEmpty()) null else "전체보기", onClick = onViewAllShorts)
            if (likedShorts.isEmpty()) {
                Text("아직 좋아요한 숏츠가 없어요", color = DokiColors.SecondaryText.copy(alpha = 0.8f), fontSize = 12.sp, modifier = Modifier.padding(vertical = 10.dp))
            } else {
                LazyRow(horizontalArrangement = Arrangement.spacedBy(10.dp)) {
                    items(likedShorts) { item -> LikedShortThumb(item) { onPlayShort(item.id) } }
                }
            }
        }
        item {
            MySectionHeader("좋아요한 게시물", Icons.Default.Favorite, DokiColors.PrimaryText, action = if (likedGallery.isEmpty()) null else "전체보기")
            if (likedGallery.isEmpty()) {
                Text("아직 좋아요한 게시물이 없어요", color = DokiColors.SecondaryText.copy(alpha = 0.8f), fontSize = 12.sp, modifier = Modifier.padding(vertical = 10.dp))
            } else {
                LazyRow(horizontalArrangement = Arrangement.spacedBy(10.dp)) {
                    items(likedGallery) { item -> LikedGalleryThumb(item) }
                }
            }
        }
        item {
            Column(verticalArrangement = Arrangement.spacedBy(10.dp)) {
                // 눌러서 아무 데도 안 가는 줄은 넣지 않는다 — 심사자가 제일 먼저 누르는
                // 자리이고, 반응 없는 메뉴는 동작하지 않는 기능으로 읽힌다.
                if (DokiConfig.PAYMENTS_ENABLED) {
                    SettingsRow(Icons.Default.Bolt, "무료 크레딧", "매일 받을 수 있는 보너스", onClick = {})
                    SettingsRow(Icons.Default.Star, "결제내역", "구독과 크레딧 사용 기록", onClick = {})
                }
                SettingsRow(Icons.Default.Videocam, "모닝콜", "캐릭터가 깨워주는 알림", onClick = onOpenMorningCall)
            }
        }
    }
}

@Composable
private fun MyHeader(
    avatarCharacter: DokiCharacter?,
    profile: MemberProfile?,
    onOpenSettings: () -> Unit,
) {
    // 서버 값이 최신이다. 이름이 비어 있으면 이메일 앞부분으로 대신한다 — iOS 와 같은 규칙.
    val displayName = profile?.nickname?.takeIf { it.isNotBlank() }
        ?: profile?.email?.takeIf { it.isNotBlank() }?.substringBefore("@")
        ?: "사용자"
    val displayHandle = profile?.email?.takeIf { it.isNotBlank() } ?: "@user"

    Row(verticalAlignment = Alignment.CenterVertically) {
        if (avatarCharacter != null) {
            Avatar(avatarCharacter, 56)
        } else {
            Box(Modifier.size(56.dp).clip(CircleShape).background(DokiColors.Surface).border(1.dp, DokiColors.Border, CircleShape), contentAlignment = Alignment.Center) {
                Icon(Icons.Default.Person, null, tint = DokiColors.SecondaryText)
            }
        }
        Spacer(Modifier.width(14.dp))
        Column(Modifier.weight(1f)) {
            Text(displayName, color = DokiColors.PrimaryText, fontSize = 18.sp, fontWeight = FontWeight.Bold)
            Text(displayHandle, color = DokiColors.SecondaryText, fontSize = 13.sp)
        }
        CreditChip(profile?.creditBalance ?: 0)
        Spacer(Modifier.width(8.dp))
        IconButton(
            onClick = onOpenSettings,
            modifier = Modifier.size(34.dp).clip(CircleShape).background(DokiColors.Surface).border(1.dp, DokiColors.Border, CircleShape),
        ) {
            Icon(Icons.Default.Settings, null, tint = DokiColors.PrimaryText, modifier = Modifier.size(18.dp))
        }
    }
}

@Composable
private fun CreditChip(amount: Int) {
    Row(
        Modifier
            .height(34.dp)
            .clip(CircleShape)
            .background(DokiColors.Surface)
            .border(1.dp, DokiColors.Border, CircleShape)
            .padding(horizontal = 12.dp),
        verticalAlignment = Alignment.CenterVertically,
    ) {
        Icon(Icons.Default.Bolt, null, tint = DokiColors.CreditOrange, modifier = Modifier.size(13.dp))
        Spacer(Modifier.width(5.dp))
        Text("$amount", color = DokiColors.PrimaryText, fontSize = 13.sp, fontWeight = FontWeight.Bold)
    }
}

@Composable
private fun GuestSettingsPrompt(onLogin: () -> Unit) {
    Column(
        Modifier.fillMaxSize().padding(horizontal = 40.dp),
        horizontalAlignment = Alignment.CenterHorizontally,
        verticalArrangement = Arrangement.Center,
    ) {
        Icon(
            Icons.Default.PersonAdd,
            contentDescription = null,
            tint = DokiColors.SecondaryText.copy(alpha = 0.6f),
            modifier = Modifier.size(44.dp),
        )
        Spacer(Modifier.height(14.dp))
        Text("로그인할까요?", color = DokiColors.PrimaryText, fontSize = 20.sp, fontWeight = FontWeight.Bold)
        Spacer(Modifier.height(8.dp))
        Text(
            "좋아요와 관심 캐릭터, 대화 기록은\n계정에 저장돼요.",
            color = DokiColors.SecondaryText,
            fontSize = 14.sp,
            textAlign = TextAlign.Center,
            lineHeight = 20.sp,
        )
        Spacer(Modifier.height(22.dp))
        Button(
            onClick = onLogin,
            modifier = Modifier.fillMaxWidth().height(50.dp),
            shape = RoundedCornerShape(14.dp),
            colors = ButtonDefaults.buttonColors(containerColor = DokiColors.AccentBlue),
        ) {
            Text("로그인", color = Color.White, fontSize = 15.sp, fontWeight = FontWeight.Bold)
        }
    }
}

@Composable
private fun MorningCallTeaser(onClick: () -> Unit, enabled: Boolean) {
    Column(verticalArrangement = Arrangement.spacedBy(14.dp)) {
        MySectionHeader("모닝콜", Icons.Default.WbTwilight, DokiColors.MorningCallTint)
        Row(
            Modifier
                .fillMaxWidth()
                .clip(RoundedCornerShape(18.dp))
                .clickable(onClick = onClick)
                .background(DokiColors.MorningCallGradient)
                .padding(16.dp),
            verticalAlignment = Alignment.CenterVertically,
        ) {
            Box(Modifier.size(44.dp).clip(CircleShape).background(Color.White.copy(alpha = 0.2f)), contentAlignment = Alignment.Center) {
                Icon(Icons.Default.WbTwilight, null, tint = Color.White)
            }
            Spacer(Modifier.width(14.dp))
            Column(Modifier.weight(1f)) {
                Text("아침마다 여자친구가 깨워줘요", color = Color.White, fontSize = 14.sp, fontWeight = FontWeight.Bold, maxLines = 1, overflow = TextOverflow.Ellipsis)
                Text(if (enabled) "캐릭터마다 따로 신청해요" else "여자친구가 되면 신청할 수 있어요", color = Color.White.copy(alpha = 0.85f), fontSize = 12.sp, maxLines = 1)
            }
            // 결제가 붙기 전까지는 값을 매기지 않는다 — 결제되지 않는 가격표는 심사에서 걸린다.
            Text(
                if (DokiConfig.PAYMENTS_ENABLED) "월 4,900원" else "무료",
                color = Color.White,
                fontSize = 12.sp,
                fontWeight = FontWeight.Bold,
                modifier = Modifier.clip(CircleShape).background(Color.White.copy(alpha = 0.22f)).padding(horizontal = 10.dp, vertical = 7.dp),
            )
        }
    }
}

@Composable
private fun MySectionHeader(
    title: String,
    icon: ImageVector,
    tint: Color,
    action: String? = null,
    onClick: (() -> Unit)? = null,
) {
    Row(Modifier.fillMaxWidth(), verticalAlignment = Alignment.CenterVertically) {
        Icon(icon, null, tint = tint, modifier = Modifier.size(15.dp))
        Spacer(Modifier.width(6.dp))
        Text(title, color = DokiColors.PrimaryText, fontSize = 16.sp, fontWeight = FontWeight.Bold, modifier = Modifier.weight(1f))
        if (action != null) {
            Text(
                action,
                color = DokiColors.SecondaryText,
                fontSize = 12.sp,
                fontWeight = FontWeight.SemiBold,
                modifier = if (onClick == null) Modifier else Modifier.clip(CircleShape).clickable(onClick = onClick).padding(horizontal = 8.dp, vertical = 4.dp),
            )
        }
    }
}

@Composable
private fun CharacterCircleRow(characters: List<DokiCharacter>, tint: Color, onOpenCharacter: (DokiCharacter) -> Unit) {
    LazyRow(horizontalArrangement = Arrangement.spacedBy(16.dp)) {
        items(characters) { character ->
            Column(
                modifier = Modifier.width(70.dp).clickable { onOpenCharacter(character) },
                horizontalAlignment = Alignment.CenterHorizontally,
                verticalArrangement = Arrangement.spacedBy(8.dp),
            ) {
                Box {
                    DokiImage(
                        imageUrl = character.imageUrl,
                        contentDescription = character.name,
                        contentScale = ContentScale.Crop,
                        modifier = Modifier.size(64.dp).clip(CircleShape).border(2.dp, tint.copy(alpha = 0.35f), CircleShape),
                    )
                    if (isGirlfriend(character)) {
                        Box(
                            Modifier
                                .align(Alignment.BottomEnd)
                                .size(20.dp)
                                .clip(CircleShape)
                                .background(DokiColors.RomancePink)
                                .border(2.dp, DokiColors.Background, CircleShape),
                            contentAlignment = Alignment.Center,
                        ) {
                            Icon(Icons.Default.Favorite, null, tint = Color.White, modifier = Modifier.size(10.dp))
                        }
                    }
                }
                Text(character.name, color = DokiColors.PrimaryText, fontSize = 12.sp, fontWeight = FontWeight.Medium, maxLines = 1, overflow = TextOverflow.Ellipsis)
            }
        }
    }
}

@Composable
private fun PlansScreen(onBack: () -> Unit) {
    var selected by remember { mutableStateOf("light") }
    Column(Modifier.fillMaxSize().statusBarsPadding().background(DokiColors.Background)) {
        TopBar("플랜", onBack)
        LazyColumn(
            modifier = Modifier.weight(1f).padding(horizontal = 20.dp),
            verticalArrangement = Arrangement.spacedBy(12.dp),
        ) {
            item {
                Text("나에게 맞는 통화 크레딧을 선택하세요.", color = DokiColors.SecondaryText, fontSize = 14.sp, modifier = Modifier.padding(bottom = 8.dp))
            }
            items(StaticData.plans) { plan ->
                PlanCard(plan, selected == plan.id) { selected = plan.id }
            }
        }
        Button(
            onClick = {},
            modifier = Modifier.fillMaxWidth().navigationBarsPadding().padding(20.dp).height(52.dp),
            shape = CircleShape,
            colors = ButtonDefaults.buttonColors(containerColor = DokiColors.PrimaryText),
        ) {
            Text("선택한 플랜으로 계속하기", color = Color.White, fontWeight = FontWeight.Bold)
        }
    }
}

@Composable
private fun SettingsDetailScreen(
    repository: DokiRepository,
    onBack: () -> Unit,
    onOpenAccount: () -> Unit,
    onOpenNotifications: () -> Unit,
    onOpenBlocked: () -> Unit,
    onOpenNotices: () -> Unit,
    onOpenAppInfo: () -> Unit,
    onOpenPolicies: () -> Unit,
    onOpenSupport: () -> Unit,
    onSignOut: () -> Unit,
    isGuest: Boolean,
) {
    val context = LocalContext.current
    var supportEmail by remember { mutableStateOf("support@dokilabs.com") }
    var confirmSignOut by remember { mutableStateOf(false) }
    LaunchedEffect(Unit) {
        supportEmail = repository.loadAppConfig()["support_email"] ?: supportEmail
    }

    if (confirmSignOut) {
        AlertDialog(
            onDismissRequest = { confirmSignOut = false },
            title = { Text(if (isGuest) "로그인 화면으로 이동할까요?" else "로그아웃할까요?") },
            text = {
                Text(
                    if (isGuest) "게스트로 만든 대화 기록은 다시 찾지 못할 수 있어요."
                    else "다시 로그인하면 이어서 쓸 수 있어요.",
                )
            },
            confirmButton = {
                Button(onClick = { confirmSignOut = false; onSignOut() }) {
                    Text(if (isGuest) "이동" else "로그아웃")
                }
            },
            dismissButton = {
                OutlinedButton(onClick = { confirmSignOut = false }) { Text("취소") }
            },
        )
    }

    LazyColumn(
        Modifier.fillMaxSize().statusBarsPadding().background(DokiColors.Background),
        contentPadding = androidx.compose.foundation.layout.PaddingValues(horizontal = 20.dp, vertical = 8.dp),
        verticalArrangement = Arrangement.spacedBy(10.dp),
    ) {
        item { TopBar("설정", onBack) }
        item { SettingsGroupTitle("알림 및 계정") }
        item { SettingsRow(Icons.Default.Notifications, "알림 설정", "마케팅 수신, 푸시 알림 관리", onOpenNotifications) }
        item { SettingsRow(Icons.Default.Person, "계정 설정", "프로필 수정, 로그아웃, 회원 탈퇴", onOpenAccount) }
        item { SettingsRow(Icons.Default.Policy, "개인정보 보호", "개인정보처리방침 확인", onOpenPolicies) }
        item { SettingsRow(Icons.Default.Block, "차단 목록", "차단한 캐릭터 관리", onOpenBlocked) }
        item { Spacer(Modifier.height(8.dp)); SettingsGroupTitle("지원") }
        item { SettingsRow(Icons.Default.Star, "공지사항", "최신 업데이트 및 이벤트", onOpenNotices) }
        item {
            SettingsRow(Icons.Default.ChatBubble, "고객센터", "문의 및 지원", onOpenSupport)
        }
        item { Spacer(Modifier.height(8.dp)); SettingsGroupTitle("앱 정보") }
        item { SettingsRow(Icons.Default.Settings, "앱 정보", null, onOpenAppInfo) }
        item { SettingsRow(Icons.Default.Policy, "약관 및 정책", null, onOpenPolicies) }
        item {
            // 게스트에게 '로그아웃'은 어색하다 — 로그인 화면으로 보내는 버튼이다.
            Text(
                if (isGuest) "로그인하기" else "로그아웃",
                color = if (isGuest) DokiColors.AccentBlue else DokiColors.UrgentRed,
                fontSize = 13.sp,
                fontWeight = FontWeight.SemiBold,
                modifier = Modifier
                    .fillMaxWidth()
                    .clickable { if (isGuest) onSignOut() else confirmSignOut = true }
                    .padding(vertical = 18.dp),
                textAlign = TextAlign.Center,
            )
        }
    }
}

@Composable
private fun SettingsGroupTitle(title: String) {
    Text(
        title,
        color = DokiColors.SecondaryText,
        fontSize = 12.sp,
        fontWeight = FontWeight.SemiBold,
        modifier = Modifier.padding(start = 4.dp, top = 4.dp),
    )
}

@Composable
private fun AccountSettingsScreen(
    repository: DokiRepository,
    onBack: () -> Unit,
    onSignOut: () -> Unit,
    isGuest: Boolean,
) {
    var profile by remember { mutableStateOf<MemberProfile?>(null) }
    var loading by remember { mutableStateOf(true) }
    LaunchedEffect(Unit) {
        profile = repository.loadMemberProfile()
        loading = false
    }

    Column(Modifier.fillMaxSize().statusBarsPadding().background(DokiColors.Background)) {
        TopBar("계정 설정", onBack)
        Column(Modifier.padding(horizontal = 20.dp), verticalArrangement = Arrangement.spacedBy(10.dp)) {
            Card(
                colors = CardDefaults.cardColors(containerColor = DokiColors.Surface),
                border = BorderStroke(1.dp, DokiColors.Border),
                shape = RoundedCornerShape(16.dp),
                modifier = Modifier.fillMaxWidth(),
            ) {
                if (loading) {
                    Box(Modifier.fillMaxWidth().height(100.dp), contentAlignment = Alignment.Center) {
                        CircularProgressIndicator(Modifier.size(24.dp), color = DokiColors.AccentBlue)
                    }
                } else {
                    Column(Modifier.padding(16.dp), verticalArrangement = Arrangement.spacedBy(12.dp)) {
                        // 게스트에게는 상태 한 줄만, 회원에게는 계정 내용을 보여 준다.
                        // 예전에는 로그인해도 '게스트'라고 적혀 있었다 — 화면에 값이 박혀 있었다.
                        if (isGuest) {
                            AccountInfoRow("이용 상태", "게스트 (로그인 안 함)")
                            profile?.let {
                                AccountInfoRow("보유 크레딧", "${it.creditBalance}")
                                AccountInfoRow("팔로잉", "${it.followingCount}명")
                            }
                        } else {
                            AccountInfoRow("닉네임", profile?.nickname?.takeIf { it.isNotBlank() } ?: "-")
                            AccountInfoRow("이메일", profile?.email?.takeIf { it.isNotBlank() } ?: "-")
                            profile?.birthDate?.takeIf { it.isNotBlank() }?.let {
                                AccountInfoRow("생년월일", it)
                            }
                            profile?.gender?.takeIf { it.isNotBlank() && it != "none" }?.let {
                                AccountInfoRow("성별", if (it == "female") "여성" else "남성")
                            }
                            profile?.let {
                                AccountInfoRow("보유 크레딧", "${it.creditBalance}")
                                AccountInfoRow("팔로잉", "${it.followingCount}명")
                                AccountInfoRow("회원번호", "#${it.id}")
                            }
                        }
                    }
                }
            }
            if (isGuest) Text(
                "소셜 계정으로 로그인하면 프로필 수정과 계정 관리 기능을 사용할 수 있어요.",
                color = DokiColors.SecondaryText,
                fontSize = 13.sp,
                lineHeight = 19.sp,
                modifier = Modifier.fillMaxWidth().clip(RoundedCornerShape(16.dp)).background(DokiColors.MutedFill).padding(16.dp),
            )
            OutlinedButton(
                onClick = onSignOut,
                modifier = Modifier.fillMaxWidth().height(52.dp),
                shape = RoundedCornerShape(16.dp),
                border = BorderStroke(1.dp, DokiColors.Border),
            ) {
                Text(
                    if (isGuest) "로그인하러 가기" else "로그아웃",
                    color = if (isGuest) DokiColors.PrimaryText else DokiColors.UrgentRed,
                    fontWeight = FontWeight.SemiBold,
                )
            }
        }
    }
}

@Composable
private fun AccountInfoRow(label: String, value: String) {
    Row(Modifier.fillMaxWidth()) {
        Text(label, color = DokiColors.SecondaryText, fontSize = 13.sp)
        Spacer(Modifier.weight(1f))
        Text(value, color = DokiColors.PrimaryText, fontSize = 14.sp, fontWeight = FontWeight.SemiBold)
    }
}

@Composable
private fun NotificationSettingsScreen(
    repository: DokiRepository,
    isGuest: Boolean,
    onBack: () -> Unit,
) {
    val context = LocalContext.current
    val enabled = remember { NotificationManagerCompat.from(context).areNotificationsEnabled() }
    val scope = rememberCoroutineScope()
    var marketingOptIn by remember { mutableStateOf(false) }
    var saving by remember { mutableStateOf(false) }
    var saveFailed by remember { mutableStateOf(false) }
    LaunchedEffect(isGuest) {
        if (!isGuest) marketingOptIn = repository.loadMarketingOptIn() ?: false
    }

    Column(Modifier.fillMaxSize().statusBarsPadding().background(DokiColors.Background)) {
        TopBar("알림 설정", onBack)
        Column(Modifier.padding(horizontal = 20.dp), verticalArrangement = Arrangement.spacedBy(10.dp)) {
            if (isGuest) {
                // 게스트는 계정이 없어 마케팅 수신을 관리할 수 없다. 이유를 보여 준다.
                Text(
                    "로그인하면 마케팅 수신 설정을 관리할 수 있어요",
                    color = DokiColors.SecondaryText,
                    fontSize = 13.sp,
                    modifier = Modifier.fillMaxWidth().clip(RoundedCornerShape(16.dp)).background(DokiColors.MutedFill).padding(16.dp),
                )
            } else {
                Row(
                    Modifier
                        .fillMaxWidth()
                        .clip(RoundedCornerShape(16.dp))
                        .background(DokiColors.Surface)
                        .border(1.dp, DokiColors.Border, RoundedCornerShape(16.dp))
                        .padding(horizontal = 16.dp, vertical = 14.dp),
                    verticalAlignment = Alignment.CenterVertically,
                ) {
                    Column(Modifier.weight(1f), verticalArrangement = Arrangement.spacedBy(3.dp)) {
                        Text("마케팅 정보 수신", color = DokiColors.PrimaryText, fontSize = 14.sp, fontWeight = FontWeight.SemiBold)
                        Text("새 캐릭터, 이벤트 및 혜택 소식", color = DokiColors.SecondaryText, fontSize = 12.sp)
                    }
                    Switch(
                        checked = marketingOptIn,
                        enabled = !saving,
                        onCheckedChange = { next ->
                            // 화면을 먼저 바꾸고 서버에 보낸다. 실패하면 되돌리고 알린다 —
                            // 스위치가 눌린 채 멈춰 있으면 저장된 줄 안다.
                            val previous = marketingOptIn
                            marketingOptIn = next
                            saving = true
                            scope.launch {
                                if (!repository.updateMarketingOptIn(next)) {
                                    marketingOptIn = previous
                                    saveFailed = true
                                }
                                saving = false
                            }
                        },
                        colors = SwitchDefaults.colors(checkedTrackColor = DokiColors.AccentBlue),
                    )
                }
                if (saveFailed) {
                    Text(
                        "변경 사항이 적용되지 않았습니다. 잠시 후 다시 시도해 주세요.",
                        color = DokiColors.UrgentRed,
                        fontSize = 12.sp,
                    )
                }
                if (marketingOptIn && !enabled) {
                    Text(
                        "수신 동의는 저장됐지만, 기기 알림이 꺼져 있어 소식을 받을 수 없어요. 설정에서 알림을 켜 주세요.",
                        color = DokiColors.SecondaryText,
                        fontSize = 12.sp,
                        lineHeight = 18.sp,
                    )
                }
            }
            SettingsRow(
                Icons.Default.Notifications,
                "푸시 알림",
                if (enabled) "허용됨 - Android 설정에서 변경" else "꺼져 있어요 - Android 설정에서 켤 수 있어요",
            ) {
                val intent = Intent(Settings.ACTION_APP_NOTIFICATION_SETTINGS)
                    .putExtra(Settings.EXTRA_APP_PACKAGE, context.packageName)
                context.startActivity(intent)
            }
        }
    }
}

@Composable
private fun BlockedListScreen(repository: DokiRepository, onBack: () -> Unit) {
    var blocks by remember { mutableStateOf<List<BlockedCharacter>>(emptyList()) }
    var loading by remember { mutableStateOf(true) }
    val scope = rememberCoroutineScope()
    LaunchedEffect(Unit) {
        blocks = repository.loadBlockedCharacters()
        loading = false
    }
    Column(Modifier.fillMaxSize().statusBarsPadding().background(DokiColors.Background)) {
        TopBar("차단 목록", onBack)
        when {
            loading -> Box(Modifier.fillMaxSize(), contentAlignment = Alignment.Center) {
                CircularProgressIndicator(color = DokiColors.AccentBlue)
            }
            blocks.isEmpty() -> EmptyStateContent("차단한 캐릭터가 없습니다", "", Modifier.fillMaxSize())
            else -> LazyColumn(
                contentPadding = androidx.compose.foundation.layout.PaddingValues(horizontal = 20.dp),
                verticalArrangement = Arrangement.spacedBy(10.dp),
            ) {
                items(blocks, key = { it.characterId }) { block ->
                    Card(
                        colors = CardDefaults.cardColors(containerColor = DokiColors.Surface),
                        border = BorderStroke(1.dp, DokiColors.Border),
                        shape = RoundedCornerShape(16.dp),
                    ) {
                        Row(Modifier.fillMaxWidth().padding(16.dp), verticalAlignment = Alignment.CenterVertically) {
                            Text(block.name ?: "캐릭터 ${block.characterId}", color = DokiColors.PrimaryText, fontSize = 14.sp, fontWeight = FontWeight.SemiBold, modifier = Modifier.weight(1f))
                            OutlinedButton(onClick = {
                                val before = blocks
                                blocks = blocks.filterNot { it.characterId == block.characterId }
                                scope.launch {
                                    if (!repository.unblockCharacter(block.characterId)) blocks = before
                                }
                            }, shape = CircleShape) {
                                Text("차단 해제", color = DokiColors.AccentBlue, fontSize = 12.sp)
                            }
                        }
                    }
                }
            }
        }
    }
}

@Composable
private fun NoticeListScreen(
    repository: DokiRepository,
    onBack: () -> Unit,
    onOpen: (NoticeItem) -> Unit,
) {
    var notices by remember { mutableStateOf<List<NoticeItem>>(emptyList()) }
    var loading by remember { mutableStateOf(true) }
    LaunchedEffect(Unit) {
        notices = repository.loadNotices()
        loading = false
    }
    Column(Modifier.fillMaxSize().statusBarsPadding().background(DokiColors.Background)) {
        TopBar("공지사항", onBack)
        when {
            loading -> Box(Modifier.fillMaxSize(), contentAlignment = Alignment.Center) { CircularProgressIndicator(color = DokiColors.AccentBlue) }
            notices.isEmpty() -> EmptyStateContent("등록된 공지가 없습니다", "", Modifier.fillMaxSize())
            else -> LazyColumn(
                contentPadding = androidx.compose.foundation.layout.PaddingValues(horizontal = 20.dp),
                verticalArrangement = Arrangement.spacedBy(10.dp),
            ) {
                items(notices, key = { it.id }) { notice ->
                    Card(
                        onClick = { onOpen(notice) },
                        colors = CardDefaults.cardColors(containerColor = DokiColors.Surface),
                        border = BorderStroke(1.dp, DokiColors.Border),
                        shape = RoundedCornerShape(16.dp),
                    ) {
                        Row(Modifier.fillMaxWidth().padding(16.dp), verticalAlignment = Alignment.CenterVertically) {
                            if (notice.isPinned) {
                                Icon(Icons.Default.Star, null, tint = DokiColors.AccentBlue, modifier = Modifier.size(15.dp))
                                Spacer(Modifier.width(10.dp))
                            }
                            Column(Modifier.weight(1f)) {
                                Text(notice.title, color = DokiColors.PrimaryText, fontSize = 14.sp, fontWeight = FontWeight.SemiBold)
                                Text(notice.createdAt, color = DokiColors.SecondaryText, fontSize = 12.sp, modifier = Modifier.padding(top = 4.dp))
                            }
                            Icon(Icons.Default.ChevronRight, null, tint = DokiColors.SecondaryText)
                        }
                    }
                }
            }
        }
    }
}

@Composable
private fun NoticeDetailScreen(notice: NoticeItem, onBack: () -> Unit) {
    Column(Modifier.fillMaxSize().statusBarsPadding().background(DokiColors.Background)) {
        TopBar("공지사항", onBack)
        Column(Modifier.verticalScroll(rememberScrollState()).padding(20.dp)) {
            Text(notice.title, color = DokiColors.PrimaryText, fontSize = 18.sp, fontWeight = FontWeight.Bold)
            Text(notice.createdAt, color = DokiColors.SecondaryText, fontSize = 12.sp, modifier = Modifier.padding(top = 8.dp, bottom = 18.dp))
            Box(Modifier.fillMaxWidth().height(1.dp).background(DokiColors.Border))
            Text(notice.body, color = DokiColors.PrimaryText, fontSize = 14.sp, lineHeight = 21.sp, modifier = Modifier.padding(top = 18.dp))
        }
    }
}

@Composable
private fun AppInfoScreen(repository: DokiRepository, onBack: () -> Unit) {
    var companyInfo by remember { mutableStateOf("") }
    LaunchedEffect(Unit) { companyInfo = repository.loadAppConfig()["company_info"].orEmpty() }
    Column(Modifier.fillMaxSize().statusBarsPadding().background(DokiColors.Background)) {
        TopBar("앱 정보", onBack)
        Column(Modifier.verticalScroll(rememberScrollState()).padding(horizontal = 20.dp), verticalArrangement = Arrangement.spacedBy(12.dp)) {
            SettingsGroupTitle("버전")
            Card(colors = CardDefaults.cardColors(containerColor = DokiColors.Surface), border = BorderStroke(1.dp, DokiColors.Border), shape = RoundedCornerShape(16.dp)) {
                Row(Modifier.fillMaxWidth().padding(16.dp)) {
                    Text("앱 버전", color = DokiColors.PrimaryText, fontSize = 14.sp, fontWeight = FontWeight.SemiBold)
                    Spacer(Modifier.weight(1f))
                    Text("${BuildConfig.VERSION_NAME} (${BuildConfig.VERSION_CODE})", color = DokiColors.SecondaryText, fontSize = 14.sp)
                }
            }
            if (companyInfo.isNotBlank()) {
                SettingsGroupTitle("사업자 정보")
                Text(companyInfo, color = DokiColors.PrimaryText, fontSize = 13.sp, lineHeight = 19.sp, modifier = Modifier.fillMaxWidth().clip(RoundedCornerShape(16.dp)).background(DokiColors.Surface).border(1.dp, DokiColors.Border, RoundedCornerShape(16.dp)).padding(16.dp))
            }
            SettingsGroupTitle("오픈소스 라이선스")
            // 실제로 앱에 들어가는 것만 적는다. 의존성을 더하면 여기도 한 줄 더한다 —
            // 목록이 실물과 어긋나면 고지 자체가 무의미하다.
            listOf(
                "Jetpack Compose" to "Apache-2.0",
                "Coil" to "Apache-2.0",
                "OkHttp" to "Apache-2.0",
                "AndroidX Media3" to "Apache-2.0",
                "Kakao Android SDK" to "Apache-2.0",
                "AndroidX Credentials" to "Apache-2.0",
                "Google Identity Services" to "Apache-2.0",
            ).forEach { item ->
                Card(colors = CardDefaults.cardColors(containerColor = DokiColors.Surface), border = BorderStroke(1.dp, DokiColors.Border), shape = RoundedCornerShape(16.dp)) {
                    Row(Modifier.fillMaxWidth().padding(16.dp)) {
                        Text(item.first, color = DokiColors.PrimaryText, fontSize = 14.sp, fontWeight = FontWeight.SemiBold)
                        Spacer(Modifier.weight(1f))
                        Text(item.second, color = DokiColors.SecondaryText, fontSize = 12.sp)
                    }
                }
            }
        }
    }
}

/**
 * 고객센터.
 *
 * 문의 메일의 절반은 이미 답이 있는 것들이다 — 크레딧이 왜 줄었는지, 단계가 왜 안 열리는지.
 * 먼저 읽게 두고, 그래도 안 풀리면 메일로 보낸다. iOS `SupportView` 와 같은 문답을 쓴다:
 * 두 앱이 다른 답을 하면 어느 쪽이 맞는지 사용자가 알 길이 없다.
 */
@Composable
private fun SupportScreen(repository: DokiRepository, onBack: () -> Unit) {
    val context = LocalContext.current
    var email by remember { mutableStateOf("support@dokilabs.com") }
    LaunchedEffect(Unit) {
        repository.loadAppConfig()["support_email"]?.takeIf { it.isNotBlank() }?.let { email = it }
    }
    var opened by remember { mutableStateOf<Int?>(null) }

    val questions = listOf(
        "통화 중에 목소리가 안 들려요" to
            "무음 모드거나 볼륨이 내려가 있는 경우가 가장 많아요. 옆면 볼륨 버튼을 올려 보세요.\n\n" +
            "그래도 안 들리면 통화를 나갔다 다시 들어와 주세요. 연결이 끊기면 자막만 나오는 상태가 될 수 있어요.",
        "대화 횟수는 어떻게 세나요" to
            "한 번의 통화에서 내가 보내는 말만 세요. 캐릭터가 하는 대답은 횟수에 들어가지 않아요.\n\n" +
            "횟수를 다 쓰면 그 통화는 거기서 끝나고, 결과를 볼지 물어봐요.",
        "고백은 언제 할 수 있나요" to
            "몇 마디 나눈 뒤부터 언제든 할 수 있어요. 횟수를 다 쓸 때까지 기다리지 않아도 돼요.\n\n" +
            "다만 한 통화에 한 번뿐이고, 고백하면 그 자리에서 결과가 나요. 남은 횟수는 사라져요.",
        "다음 단계가 안 열려요" to
            "단계는 앞 단계를 넘겨야 열려요. 통화가 끝나면 나눈 이야기를 보고 넘겼는지 정해져요.\n\n" +
            "넘기지 못했다면 같은 단계를 다시 도전할 수 있어요.",
        "계정을 지우고 싶어요" to
            "설정 > 계정 설정 > 회원 탈퇴에서 직접 지울 수 있어요.\n\n" +
            "지우면 대화 기록과 진행 상황이 함께 사라지고 되돌릴 수 없어요.",
    )

    Column(Modifier.fillMaxSize().statusBarsPadding().background(DokiColors.Background)) {
        TopBar("고객센터", onBack)
        LazyColumn(
            contentPadding = androidx.compose.foundation.layout.PaddingValues(20.dp),
            verticalArrangement = Arrangement.spacedBy(10.dp),
        ) {
            item {
                Column(verticalArrangement = Arrangement.spacedBy(6.dp)) {
                    Text("무엇을 도와드릴까요", color = DokiColors.PrimaryText, fontSize = 20.sp, fontWeight = FontWeight.Bold)
                    Text(
                        "아래에서 답을 찾지 못하셨다면 메일로 알려 주세요.",
                        color = DokiColors.SecondaryText,
                        fontSize = 13.sp,
                    )
                    Spacer(Modifier.height(6.dp))
                    Text("자주 묻는 것", color = DokiColors.PrimaryText, fontSize = 14.sp, fontWeight = FontWeight.SemiBold)
                }
            }
            itemsIndexed(questions) { index, (ask, answer) ->
                val isOpen = opened == index
                Column(
                    Modifier
                        .fillMaxWidth()
                        .clip(RoundedCornerShape(16.dp))
                        .background(DokiColors.Surface)
                        .border(1.dp, DokiColors.Border, RoundedCornerShape(16.dp))
                        .clickable { opened = if (isOpen) null else index }
                        .padding(16.dp),
                    verticalArrangement = Arrangement.spacedBy(if (isOpen) 10.dp else 0.dp),
                ) {
                    Row(verticalAlignment = Alignment.CenterVertically) {
                        Text(
                            ask,
                            color = DokiColors.PrimaryText,
                            fontSize = 14.sp,
                            fontWeight = FontWeight.SemiBold,
                            modifier = Modifier.weight(1f),
                        )
                        Icon(
                            if (isOpen) Icons.Default.ExpandLess else Icons.Default.ExpandMore,
                            contentDescription = null,
                            tint = DokiColors.SecondaryText,
                            modifier = Modifier.size(20.dp),
                        )
                    }
                    if (isOpen) {
                        Text(answer, color = DokiColors.SecondaryText, fontSize = 13.sp, lineHeight = 20.sp)
                    }
                }
            }
            item {
                // 주소를 눈에 보이게 둔다 — 메일 앱이 없는 기기에서도 어디로 보내야 하는지는
                // 알 수 있어야 한다.
                Column(
                    Modifier
                        .fillMaxWidth()
                        .padding(top = 12.dp)
                        .clip(RoundedCornerShape(16.dp))
                        .background(DokiColors.Surface)
                        .border(1.dp, DokiColors.Border, RoundedCornerShape(16.dp))
                        .padding(16.dp),
                    verticalArrangement = Arrangement.spacedBy(12.dp),
                ) {
                    Text("그래도 안 풀렸다면", color = DokiColors.PrimaryText, fontSize = 14.sp, fontWeight = FontWeight.SemiBold)
                    Text(email, color = DokiColors.SecondaryText, fontSize = 13.sp)
                    Button(
                        onClick = {
                            val uri = Uri.parse("mailto:$email?subject=${Uri.encode("dokilabs 문의")}")
                            runCatching { context.startActivity(Intent(Intent.ACTION_SENDTO, uri)) }
                        },
                        modifier = Modifier.fillMaxWidth().height(48.dp),
                        shape = RoundedCornerShape(14.dp),
                        colors = ButtonDefaults.buttonColors(containerColor = DokiColors.AccentBlue),
                    ) {
                        Text("메일로 문의하기", color = Color.White, fontSize = 15.sp, fontWeight = FontWeight.Bold)
                    }
                }
            }
        }
    }
}

@Composable
private fun TermsPoliciesScreen(
    repository: DokiRepository,
    onBack: () -> Unit,
    /** 바로 펼칠 문서의 doc_key. 로그인 화면에서 '이용약관'을 누른 사람에게 목록을 다시
     *  고르게 하면, 방금 누른 것을 또 찾아야 한다. */
    initialDocumentKey: String? = null,
) {
    var documents by remember { mutableStateOf<List<TermsDocument>>(emptyList()) }
    var selected by remember { mutableStateOf<TermsDocument?>(null) }
    var loading by remember { mutableStateOf(true) }
    LaunchedEffect(Unit) {
        documents = repository.loadTerms()
        selected = initialDocumentKey?.let { key -> documents.firstOrNull { it.key == key } }
        loading = false
    }
    Column(Modifier.fillMaxSize().statusBarsPadding().background(DokiColors.Background)) {
        TopBar(selected?.title ?: "약관 및 정책") { if (selected != null) selected = null else onBack() }
        when {
            loading -> Box(Modifier.fillMaxSize(), contentAlignment = Alignment.Center) { CircularProgressIndicator(color = DokiColors.AccentBlue) }
            selected != null -> Text(
                selected!!.body,
                color = DokiColors.PrimaryText,
                fontSize = 14.sp,
                lineHeight = 21.sp,
                modifier = Modifier.verticalScroll(rememberScrollState()).padding(20.dp),
            )
            documents.isEmpty() -> EmptyStateContent("약관을 불러오지 못했습니다", "네트워크 연결 후 다시 시도해 주세요.", Modifier.fillMaxSize())
            else -> LazyColumn(
                contentPadding = androidx.compose.foundation.layout.PaddingValues(horizontal = 20.dp),
                verticalArrangement = Arrangement.spacedBy(10.dp),
            ) {
                items(documents, key = { it.key }) { document ->
                    SettingsRow(Icons.Default.Policy, document.title, "버전 ${document.version}") { selected = document }
                }
            }
        }
    }
}

@Composable
private fun MorningCallScreen(onBack: () -> Unit) {
    Column(Modifier.fillMaxSize().statusBarsPadding().background(DokiColors.Background)) {
        TopBar("모닝콜", onBack)
        Column(Modifier.padding(20.dp), verticalArrangement = Arrangement.spacedBy(14.dp)) {
            Text("모닝콜", color = DokiColors.PrimaryText, fontSize = 26.sp, fontWeight = FontWeight.Bold)
            Text("오전 7:30", color = DokiColors.PrimaryText, fontSize = 42.sp, fontWeight = FontWeight.Bold)
            Text("캐릭터가 짧은 음성과 메시지로 하루를 시작하게 해줘요.", color = DokiColors.SecondaryText, fontSize = 14.sp)
            SettingsRow(Icons.Default.VolumeUp, "알림음", "부드러운 벨", onClick = {})
            SettingsRow(Icons.Default.ChatBubble, "첫 메시지", "잘 잤어? 오늘도 같이 시작하자.", onClick = {})
        }
    }
}

@Composable
private fun CallStagePickerScreen(
    character: DokiCharacter,
    onBack: () -> Unit,
    onStart: (CallStage) -> Unit,
) {
    val stages = StaticData.stagesFor(character)
    val pagerState = rememberPagerState(initialPage = ((character.stage ?: 1) - 1).coerceIn(stages.indices), pageCount = { stages.size })
    var storyStage by remember { mutableStateOf<CallStage?>(null) }
    Box(Modifier.fillMaxSize().background(DokiColors.Background)) {
        Column(Modifier.fillMaxSize().statusBarsPadding()) {
            Row(Modifier.fillMaxWidth().padding(horizontal = 12.dp, vertical = 8.dp), verticalAlignment = Alignment.CenterVertically) {
                IconButton(onClick = onBack, modifier = Modifier.size(42.dp)) {
                    Icon(Icons.Default.ArrowBack, "뒤로", tint = DokiColors.PrimaryText)
                }
                Spacer(Modifier.weight(1f))
                Text("${character.name}와 통화", color = DokiColors.SecondaryText, fontSize = 13.sp, fontWeight = FontWeight.SemiBold)
                Spacer(Modifier.width(54.dp))
            }
            HorizontalPager(
                state = pagerState,
                contentPadding = androidx.compose.foundation.layout.PaddingValues(horizontal = 44.dp),
                pageSpacing = 12.dp,
                modifier = Modifier.weight(1f),
            ) { page ->
                val stage = stages[page]
                val selected = pagerState.currentPage == page
                val scale by animateFloatAsState(if (selected) 1f else 0.9f, spring(dampingRatio = 0.85f), label = "stageCard")
                Box(
                    Modifier.fillMaxSize().padding(vertical = 18.dp).graphicsLayer { scaleX = scale; scaleY = scale; alpha = if (selected) 1f else 0.55f }.clip(RoundedCornerShape(26.dp)).clickable { storyStage = stage }.background(Color.Black).border(if (selected && !stage.locked) 2.dp else 1.dp, if (selected && !stage.locked) DokiColors.LikePink else Color.White.copy(alpha = 0.25f), RoundedCornerShape(26.dp)),
                ) {
                    DokiImage(character.imageUrl, null, ContentScale.Crop, Modifier.fillMaxSize())
                    Box(Modifier.fillMaxSize().background(Brush.verticalGradient(listOf(Color.Black.copy(alpha = 0.45f), Color.Transparent, Color.Black.copy(alpha = 0.88f)))))
                    if (stage.locked) Box(Modifier.fillMaxSize().background(Color.Black.copy(alpha = 0.4f)))
                    Row(Modifier.fillMaxWidth().padding(18.dp), verticalAlignment = Alignment.Top) {
                        Text("STAGE ${stage.index}", color = Color.White, fontSize = 11.sp, fontWeight = FontWeight.Bold, modifier = Modifier.clip(CircleShape).background(Color.Black.copy(alpha = 0.4f)).border(1.dp, Color.White.copy(alpha = 0.28f), CircleShape).padding(horizontal = 10.dp, vertical = 7.dp))
                        Spacer(Modifier.weight(1f))
                        if (stage.locked) Icon(Icons.Default.Lock, null, tint = Color.White, modifier = Modifier.size(24.dp))
                    }
                    if (stage.locked) {
                        Column(Modifier.align(Alignment.Center), horizontalAlignment = Alignment.CenterHorizontally) {
                            Box(Modifier.size(56.dp).clip(CircleShape).background(Color(0xFF4B4B52)), contentAlignment = Alignment.Center) { Icon(Icons.Default.Lock, null, tint = Color.White) }
                            Text("아직 잠긴 단계", color = Color.White, fontSize = 17.sp, fontWeight = FontWeight.Bold, modifier = Modifier.padding(top = 10.dp))
                        }
                    }
                    Column(Modifier.align(Alignment.BottomStart).padding(18.dp)) {
                        Text(stage.title, color = Color.White, fontSize = 26.sp, fontWeight = FontWeight.Bold)
                        Text(stage.subtitle, color = Color.White.copy(alpha = 0.75f), fontSize = 12.sp, lineHeight = 17.sp, modifier = Modifier.padding(top = 6.dp))
                        Row(Modifier.padding(top = 12.dp).clip(CircleShape).background(Color.White.copy(alpha = 0.18f)).border(1.dp, Color.White.copy(alpha = 0.35f), CircleShape).padding(horizontal = 11.dp, vertical = 8.dp), verticalAlignment = Alignment.CenterVertically) {
                            Icon(Icons.Default.Policy, null, tint = Color.White, modifier = Modifier.size(13.dp))
                            Spacer(Modifier.width(6.dp))
                            Text("어떤 이야기인지 보기", color = Color.White, fontSize = 11.sp, fontWeight = FontWeight.Bold)
                        }
                    }
                }
            }
            Row(
                Modifier.fillMaxWidth().padding(top = 4.dp),
                horizontalArrangement = Arrangement.Center,
            ) {
                stages.forEachIndexed { index, _ ->
                    Box(
                        Modifier
                            .padding(horizontal = 3.dp)
                            .width(if (pagerState.currentPage == index) 20.dp else 6.dp)
                            .height(6.dp)
                            .clip(CircleShape)
                            .background(if (pagerState.currentPage == index) DokiColors.RomancePink else DokiColors.Border),
                    )
                }
            }
            val current = stages[pagerState.currentPage]
            Button(
                onClick = { storyStage = current },
                enabled = !current.locked,
                modifier = Modifier.fillMaxWidth().navigationBarsPadding().padding(horizontal = 22.dp, vertical = 12.dp).height(54.dp),
                shape = CircleShape,
                colors = ButtonDefaults.buttonColors(containerColor = DokiColors.RomancePink, disabledContainerColor = DokiColors.MutedFill, disabledContentColor = DokiColors.SecondaryText),
            ) {
                Icon(if (current.locked) Icons.Default.Lock else Icons.Default.Videocam, null)
                Spacer(Modifier.width(8.dp))
                Text(if (current.locked) "이전 단계를 넘어야 열려요" else "스테이지 도전하기", fontWeight = FontWeight.Bold)
            }
        }
        storyStage?.let { selected ->
            StageStoryOverlay(character, selected, onClose = { storyStage = null }, onStart = { storyStage = null; onStart(selected) })
        }
    }
}

@Composable
private fun StageStoryOverlay(
    character: DokiCharacter,
    stage: CallStage,
    onClose: () -> Unit,
    onStart: () -> Unit,
) {
    val story = when (stage.index) {
        1 -> listOf("소개로 오늘 처음 만난 사이", "약속 장소 앞 카페 · 토요일 오후", "이름과 취미, 좋아하는 것부터 하나씩 물어보세요.")
        2 -> listOf("먼저 연락하는 쪽이 누구인지 둘 다 세고 있어요", "각자 집으로 가는 퇴근길 · 평일 밤", "떠보지만 말고 오늘은 마음을 한 번 드러내 보세요.")
        else -> listOf("마음은 서로 알아요. 이제 말로 확인할 시간", "둘이 자주 걷던 강변 · 고백하기로 마음먹은 밤", "돌려 말하지 말고 ${character.name}에게 제대로 고백하세요.")
    }
    Box(Modifier.fillMaxSize().zIndex(20f).background(Color.Black)) {
        DokiImage(character.imageUrl, null, ContentScale.Crop, Modifier.fillMaxSize())
        Box(Modifier.fillMaxSize().background(Brush.verticalGradient(listOf(Color.Black.copy(alpha = 0.45f), Color.Black.copy(alpha = 0.08f), Color.Black.copy(alpha = 0.96f)))))
        IconButton(onClick = onClose, modifier = Modifier.statusBarsPadding().padding(16.dp).size(42.dp).clip(CircleShape).background(Color.Black.copy(alpha = 0.35f))) {
            Icon(Icons.Default.Close, "닫기", tint = Color.White)
        }
        Column(Modifier.align(Alignment.BottomStart).fillMaxWidth().navigationBarsPadding().padding(24.dp)) {
            Text("STAGE ${stage.index}", color = DokiColors.RomancePink, fontSize = 12.sp, fontWeight = FontWeight.Bold)
            Text(story[0], color = Color.White, fontSize = 27.sp, fontWeight = FontWeight.Bold, lineHeight = 34.sp, modifier = Modifier.padding(top = 10.dp))
            Text(story[1], color = Color.White.copy(alpha = 0.7f), fontSize = 13.sp, modifier = Modifier.padding(top = 10.dp))
            Text(story[2], color = Color.White.copy(alpha = 0.88f), fontSize = 15.sp, lineHeight = 22.sp, modifier = Modifier.padding(top = 20.dp))
            Button(onClick = onStart, modifier = Modifier.fillMaxWidth().padding(top = 26.dp).height(54.dp), shape = CircleShape, colors = ButtonDefaults.buttonColors(containerColor = DokiColors.RomancePink)) {
                Icon(Icons.Default.Videocam, null)
                Spacer(Modifier.width(8.dp))
                Text("도전 시작하기", fontWeight = FontWeight.Bold)
            }
        }
    }
}

@Composable
private fun CallConnectingScreen(
    character: DokiCharacter,
    stage: CallStage,
    onConnected: () -> Unit,
    onCancel: () -> Unit,
) {
    val pulse = remember { Animatable(0f) }
    var dots by remember { mutableIntStateOf(0) }
    LaunchedEffect(character.id, stage.index) {
        delay(3000)
        onConnected()
    }
    LaunchedEffect(character.id) {
        while (true) {
            pulse.snapTo(0f)
            pulse.animateTo(1f, tween(1700))
        }
    }
    LaunchedEffect(character.id) {
        while (true) {
            delay(450)
            dots = (dots + 1) % 4
        }
    }
    Box(Modifier.fillMaxSize().background(Color.Black)) {
        DokiImage(character.imageUrl, null, ContentScale.Crop, Modifier.fillMaxSize().blur(28.dp).alpha(0.5f))
        Box(Modifier.fillMaxSize().background(Brush.verticalGradient(listOf(Color.Black.copy(alpha = 0.55f), Color.Black.copy(alpha = 0.25f), Color.Black.copy(alpha = 0.8f)))))
        Column(Modifier.align(Alignment.Center), horizontalAlignment = Alignment.CenterHorizontally) {
            Box(Modifier.size(220.dp), contentAlignment = Alignment.Center) {
                Box(
                    Modifier
                        .size(136.dp)
                        .graphicsLayer {
                            scaleX = 1f + pulse.value * 0.6f
                            scaleY = 1f + pulse.value * 0.6f
                            alpha = 0.85f * (1f - pulse.value)
                        }
                        .border(2.dp, DokiColors.CallGreen.copy(alpha = 0.55f), CircleShape),
                )
                Box(Modifier.shadow(24.dp, CircleShape).border(1.dp, Color.White.copy(alpha = 0.28f), CircleShape)) {
                    Avatar(character, 136)
                }
            }
            Text(character.name, color = Color.White, fontSize = 28.sp, fontWeight = FontWeight.Bold, modifier = Modifier.padding(top = 2.dp))
            Text("연결 중${".".repeat(dots)}", color = Color.White.copy(alpha = 0.65f), fontSize = 14.sp, modifier = Modifier.padding(top = 6.dp))
            Text(stage.title, color = Color.White.copy(alpha = 0.85f), fontSize = 11.sp, fontWeight = FontWeight.Bold, modifier = Modifier.padding(top = 18.dp).clip(CircleShape).background(Color.White.copy(alpha = 0.14f)).border(1.dp, Color.White.copy(alpha = 0.25f), CircleShape).padding(horizontal = 11.dp, vertical = 7.dp))
        }
        IconButton(
            onClick = onCancel,
            modifier = Modifier.align(Alignment.BottomCenter).navigationBarsPadding().padding(bottom = 46.dp).size(64.dp).clip(CircleShape).background(DokiColors.HangUpRed),
        ) {
            Icon(Icons.Default.Close, "통화 취소", tint = Color.White, modifier = Modifier.size(26.dp))
        }
    }
}

@Composable
private fun VideoCallScreen(
    character: DokiCharacter,
    stage: CallStage?,
    onBack: () -> Unit,
    onProfile: () -> Unit,
) {
    var speaking by remember { mutableStateOf(false) }
    var captions by remember { mutableStateOf(true) }
    var remainingTurns by remember { mutableIntStateOf(10) }
    var draft by remember { mutableStateOf("") }
    var subtitle by remember { mutableStateOf("${character.name}와 눈을 맞추고 대화를 시작해 보세요.") }
    var showActions by remember { mutableStateOf(false) }
    var showTranscript by remember { mutableStateOf(false) }
    var confirmEnd by remember { mutableStateOf(false) }
    val transcript = remember { mutableStateOf(listOf<String>()) }
    val mission = when (stage?.index) {
        1 -> "서로의 이름과 좋아하는 것을 알아내세요"
        2 -> "오늘은 마음을 한 번 솔직하게 드러내세요"
        3 -> "${character.name}에게 진심을 담아 고백하세요"
        else -> "${character.name}와 즐거운 대화를 나누세요"
    }
    if (confirmEnd) {
        AlertDialog(
            onDismissRequest = { confirmEnd = false },
            title = { Text("통화를 종료할까요?") },
            text = { Text("지금까지의 대화는 채팅방에 남아요.") },
            confirmButton = { Button(onClick = { confirmEnd = false; onBack() }) { Text("종료") } },
            dismissButton = { OutlinedButton(onClick = { confirmEnd = false }) { Text("계속 통화") } },
        )
    }
    if (showActions) {
        AlertDialog(
            onDismissRequest = { showActions = false },
            title = { Text("통화 액션") },
            text = {
                Column(verticalArrangement = Arrangement.spacedBy(8.dp)) {
                    listOf("손 흔들기", "하트 보내기", "포즈 부탁하기", "갈아입기").forEach { action ->
                        OutlinedButton(onClick = { subtitle = "$action 액션을 보냈어요"; showActions = false }, modifier = Modifier.fillMaxWidth()) { Text(action) }
                    }
                }
            },
            confirmButton = {},
        )
    }
    if (showTranscript) {
        AlertDialog(
            onDismissRequest = { showTranscript = false },
            title = { Text("통화 기록") },
            text = { Text(transcript.value.ifEmpty { listOf("아직 주고받은 메시지가 없어요.") }.joinToString("\n\n")) },
            confirmButton = { Button(onClick = { showTranscript = false }) { Text("닫기") } },
        )
    }
    Box(Modifier.fillMaxSize().background(Color.Black)) {
        ResourceVideo(uri = character.videoUrl, modifier = Modifier.fillMaxSize(), isMuted = false)
        Box(Modifier.fillMaxSize().background(Brush.verticalGradient(listOf(Color.Black.copy(alpha = 0.42f), Color.Transparent, Color.Black.copy(alpha = 0.72f)))))
        Row(
            Modifier
                .fillMaxWidth()
                .statusBarsPadding()
                .padding(16.dp),
            verticalAlignment = Alignment.CenterVertically,
        ) {
            IconCircle(Icons.Default.ArrowBack, "뒤로", onClick = { confirmEnd = true })
            Spacer(Modifier.width(12.dp))
            Column(Modifier.weight(1f).clickable(onClick = onProfile)) {
                Text(character.name, color = Color.White, fontSize = 18.sp, fontWeight = FontWeight.Bold)
                Text("${stage?.title ?: "영상통화"} · ${remainingTurns}회 남음", color = Color.White.copy(alpha = 0.72f), fontSize = 12.sp)
            }
            IconButton(
                onClick = { confirmEnd = true },
                modifier = Modifier.size(46.dp).clip(CircleShape).background(DokiColors.HangUpRed),
            ) {
                Icon(Icons.Default.CallEnd, null, tint = Color.White)
            }
        }
        Row(
            Modifier.align(Alignment.TopCenter).statusBarsPadding().padding(top = 82.dp, start = 18.dp, end = 18.dp).fillMaxWidth().clip(RoundedCornerShape(16.dp)).background(Color.Black.copy(alpha = 0.38f)).border(1.dp, Color.White.copy(alpha = 0.18f), RoundedCornerShape(16.dp)).padding(13.dp),
            verticalAlignment = Alignment.CenterVertically,
        ) {
            Icon(Icons.Default.Star, null, tint = DokiColors.RomancePink, modifier = Modifier.size(17.dp))
            Spacer(Modifier.width(9.dp))
            Column(Modifier.weight(1f)) {
                Text("이번 통화 미션", color = DokiColors.RomancePink, fontSize = 10.sp, fontWeight = FontWeight.Bold)
                Text(mission, color = Color.White, fontSize = 12.sp, fontWeight = FontWeight.SemiBold, modifier = Modifier.padding(top = 2.dp))
            }
        }
        AnimatedVisibility(visible = captions, modifier = Modifier.align(Alignment.BottomCenter).navigationBarsPadding().padding(bottom = 92.dp)) {
            Text(subtitle, color = Color.White, fontSize = 14.sp, fontWeight = FontWeight.SemiBold, textAlign = TextAlign.Center, modifier = Modifier.padding(horizontal = 28.dp).clip(RoundedCornerShape(12.dp)).background(Color.Black.copy(alpha = 0.62f)).padding(horizontal = 14.dp, vertical = 10.dp))
        }
        Column(
            Modifier
                .align(Alignment.BottomCenter)
                .fillMaxWidth()
                .navigationBarsPadding()
                .padding(18.dp),
        ) {
            AnimatedVisibility(speaking) {
                Text(
                    "말하는 중",
                    color = Color.White,
                    fontSize = 12.sp,
                    fontWeight = FontWeight.Bold,
                    modifier = Modifier.align(Alignment.CenterHorizontally).clip(CircleShape).background(DokiColors.CallGreen).padding(horizontal = 12.dp, vertical = 6.dp),
                )
            }
            Row(Modifier.padding(top = 12.dp), verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(10.dp)) {
                IconCircle(Icons.Default.ClosedCaption, "자막", emphasized = captions, onClick = { captions = !captions })
                IconCircle(Icons.Default.Mic, "마이크", emphasized = speaking, onClick = { speaking = !speaking })
                IconCircle(Icons.Default.Favorite, "액션", onClick = { showActions = true })
                TextField(
                    value = draft,
                    onValueChange = { draft = it },
                    placeholder = { Text("메시지", color = Color.White.copy(alpha = 0.6f), fontSize = 13.sp) },
                    singleLine = true,
                    shape = CircleShape,
                    colors = TextFieldDefaults.colors(focusedContainerColor = Color.White.copy(alpha = 0.16f), unfocusedContainerColor = Color.White.copy(alpha = 0.16f), focusedTextColor = Color.White, unfocusedTextColor = Color.White, focusedIndicatorColor = Color.Transparent, unfocusedIndicatorColor = Color.Transparent),
                    trailingIcon = {
                        IconButton(onClick = {
                            val sent = draft.trim()
                            if (sent.isNotEmpty() && remainingTurns > 0) {
                                transcript.value = transcript.value + "나: $sent"
                                subtitle = sent
                                draft = ""
                                remainingTurns -= 1
                            }
                        }) { Icon(Icons.Default.Send, "전송", tint = Color.White) }
                    },
                    modifier = Modifier.weight(1f).height(50.dp),
                )
            }
            Text("통화 기록 보기", color = Color.White.copy(alpha = 0.65f), fontSize = 11.sp, fontWeight = FontWeight.SemiBold, modifier = Modifier.align(Alignment.End).clickable { showTranscript = true }.padding(top = 8.dp, end = 8.dp))
        }
    }
}

@Composable
private fun CustomBottomBar(
    activeTab: NavTab,
    isVisible: Boolean,
    onSelect: (NavTab) -> Unit,
    floating: Boolean = false,
    modifier: Modifier = Modifier,
) {
    AnimatedVisibility(visible = isVisible, modifier = modifier) {
        Surface(color = if (floating) Color.Transparent else DokiColors.Background) {
            Row(
                Modifier
                    .fillMaxWidth()
                    .navigationBarsPadding()
                    .padding(horizontal = 16.dp, vertical = 6.dp)
                    .shadow(10.dp, RoundedCornerShape(18.dp), ambientColor = Color.Black.copy(alpha = 0.07f), spotColor = Color.Black.copy(alpha = 0.07f))
                    .clip(RoundedCornerShape(18.dp))
                    .background(DokiColors.Surface)
                    .border(1.dp, DokiColors.Border, RoundedCornerShape(18.dp))
                    .padding(horizontal = 8.dp, vertical = 5.dp),
                horizontalArrangement = Arrangement.spacedBy(0.dp),
            ) {
                NavTab.entries.forEach { tab ->
                    val active = tab == activeTab
                    val color = if (active) Color.White else DokiColors.SecondaryText
                    val bg = when {
                        !active -> Color.Transparent
                        tab == NavTab.Chat -> DokiColors.CallGreen
                        else -> DokiColors.PrimaryText
                    }
                    Column(
                        horizontalAlignment = Alignment.CenterHorizontally,
                        modifier = Modifier
                            .weight(1f)
                            .clickable { onSelect(tab) }
                            .padding(vertical = 2.dp),
                    ) {
                        Box(
                            Modifier
                                .size(width = 34.dp, height = 26.dp)
                                .clip(RoundedCornerShape(10.dp))
                                .background(bg),
                            contentAlignment = Alignment.Center,
                        ) {
                            Icon(tab.icon, contentDescription = tab.title, tint = color, modifier = Modifier.size(18.dp))
                        }
                        Text(tab.title, color = if (active) DokiColors.PrimaryText else DokiColors.SecondaryText, fontSize = 8.sp, fontWeight = FontWeight.SemiBold)
                    }
                }
            }
        }
    }
}

@Composable
private fun ResourceVideo(
    uri: String?,
    modifier: Modifier = Modifier,
    isPlaying: Boolean = true,
    isMuted: Boolean = true,
) {
    if (uri.isNullOrBlank()) {
        Box(modifier.background(Color.Black))
        return
    }

    val context = LocalContext.current
    val player = remember(uri) {
        ExoPlayer.Builder(context).build().apply {
            repeatMode = Player.REPEAT_MODE_ONE
            volume = if (isMuted) 0f else 1f
            playWhenReady = isPlaying
            setMediaItem(MediaItem.fromUri(uri))
            prepare()
        }
    }
    DisposableEffect(player) {
        onDispose {
            player.release()
        }
    }

    AndroidView(
        modifier = modifier,
        factory = { viewContext ->
            (LayoutInflater.from(viewContext).inflate(R.layout.view_player_texture, null) as PlayerView).apply {
                this.player = player
            }
        },
        update = { view ->
            if (view.player !== player) view.player = player
            player.playWhenReady = isPlaying
            player.volume = if (isMuted) 0f else 1f
            if (isPlaying) {
                player.play()
            } else {
                player.pause()
            }
        },
    )
}

@Composable
private fun DokiImage(
    imageUrl: String?,
    contentDescription: String?,
    contentScale: ContentScale,
    modifier: Modifier = Modifier,
) {
    if (imageUrl.isNullOrBlank()) {
        Box(modifier.background(DokiColors.MutedFill))
    } else {
        AsyncImage(
            model = imageUrl,
            contentDescription = contentDescription,
            contentScale = contentScale,
            modifier = modifier,
        )
    }
}

@Composable
private fun Avatar(character: DokiCharacter, size: Int) {
    Box(Modifier.size(size.dp)) {
        DokiImage(
            imageUrl = character.imageUrl,
            contentDescription = character.name,
            contentScale = ContentScale.Crop,
            modifier = Modifier.fillMaxSize().clip(CircleShape).border(2.dp, Color.White.copy(alpha = 0.8f), CircleShape),
        )
        if (character.online) {
            Box(
                Modifier
                    .align(Alignment.BottomEnd)
                    .size((size * 0.22f).dp)
                    .clip(CircleShape)
                    .background(DokiColors.CallGreen)
                    .border(2.dp, DokiColors.Surface, CircleShape),
            )
        }
    }
}

@Composable
private fun IconCircle(
    icon: ImageVector,
    contentDescription: String,
    modifier: Modifier = Modifier,
    tint: Color = Color.White,
    emphasized: Boolean = false,
    onClick: () -> Unit,
) {
    IconButton(
        onClick = onClick,
        modifier = modifier
            .size(44.dp)
            .clip(CircleShape)
            .background(if (emphasized) DokiColors.LikePink else Color.Black.copy(alpha = 0.35f))
            .border(1.dp, Color.White.copy(alpha = 0.45f), CircleShape),
    ) {
        Icon(icon, contentDescription = contentDescription, tint = tint)
    }
}

@Composable
private fun OverlayButton(label: String, icon: ImageVector, onClick: () -> Unit) {
    Row(
        modifier = Modifier
            .height(32.dp)
            .clip(CircleShape)
            .clickable(onClick = onClick)
            .background(Color.White.copy(alpha = 0.18f))
            .border(1.dp, Color.White.copy(alpha = 0.28f), CircleShape)
            .padding(horizontal = 14.dp),
        verticalAlignment = Alignment.CenterVertically,
    ) {
        Icon(icon, null, tint = Color.White, modifier = Modifier.size(13.dp))
        Spacer(Modifier.width(5.dp))
        Text(label, color = Color.White, fontSize = 11.sp, fontWeight = FontWeight.SemiBold)
    }
}

@Composable
private fun FilterChip(label: String, selected: Boolean, onClick: () -> Unit) {
    Text(
        label,
        color = if (selected) Color.White else Color.White.copy(alpha = 0.62f),
        fontSize = 13.sp,
        fontWeight = FontWeight.SemiBold,
        modifier = Modifier
            .clip(CircleShape)
            .background(if (selected) Color.White.copy(alpha = 0.25f) else Color.Transparent)
            .clickable(onClick = onClick)
            .padding(horizontal = 14.dp, vertical = 8.dp),
    )
}

@Composable
private fun CallBanner(onClick: () -> Unit) {
    Card(
        onClick = onClick,
        shape = RoundedCornerShape(18.dp),
        colors = CardDefaults.cardColors(containerColor = Color.Transparent),
    ) {
        Row(
            Modifier
                .fillMaxWidth()
                .background(DokiColors.CallBannerGradient)
                .padding(18.dp),
            verticalAlignment = Alignment.CenterVertically,
        ) {
            Icon(Icons.Default.Videocam, null, tint = Color.White, modifier = Modifier.size(32.dp))
            Spacer(Modifier.width(12.dp))
            Column(Modifier.weight(1f)) {
                Text("지금 받을 수 있는 영상통화", color = Color.White, fontSize = 16.sp, fontWeight = FontWeight.Bold)
                Text("연결 가능한 캐릭터가 기다리고 있어요", color = Color.White.copy(alpha = 0.78f), fontSize = 12.sp)
            }
            Icon(Icons.Default.ChevronRight, null, tint = Color.White)
        }
    }
}

@Composable
private fun ChatRowCard(row: ChatRow, onClick: () -> Unit, onProfile: () -> Unit) {
    Card(
        onClick = onClick,
        shape = RoundedCornerShape(16.dp),
        colors = CardDefaults.cardColors(containerColor = DokiColors.Surface),
        border = BorderStroke(1.dp, DokiColors.Border),
    ) {
        Row(Modifier.fillMaxWidth().padding(14.dp), verticalAlignment = Alignment.CenterVertically) {
            Box(Modifier.clickable(onClick = onProfile)) { Avatar(row.character, 48) }
            Spacer(Modifier.width(12.dp))
            Column(Modifier.weight(1f)) {
                Row(verticalAlignment = Alignment.CenterVertically) {
                    Text(row.character.name, color = DokiColors.PrimaryText, fontSize = 15.sp, fontWeight = FontWeight.Bold)
                    if (row.urgent) {
                        Text(" LIVE", color = DokiColors.CallGreen, fontSize = 11.sp, fontWeight = FontWeight.Bold)
                    }
                }
                Text(row.preview, color = DokiColors.SecondaryText, fontSize = 13.sp, maxLines = 1, overflow = TextOverflow.Ellipsis)
            }
            Text(row.time, color = DokiColors.SecondaryText, fontSize = 11.sp)
        }
    }
}

@Composable
private fun RoomHeader(
    character: DokiCharacter,
    onBack: () -> Unit,
    onVideoCall: () -> Unit,
    onMenuAction: (String) -> Unit,
) {
    var showMenu by remember { mutableStateOf(false) }
    Row(
        Modifier
            .fillMaxWidth()
            .statusBarsPadding()
            .background(DokiColors.Surface)
            .padding(horizontal = 8.dp, vertical = 10.dp),
        verticalAlignment = Alignment.CenterVertically,
    ) {
        IconButton(onClick = onBack) { Icon(Icons.Default.ArrowBack, "뒤로", tint = DokiColors.PrimaryText) }
        Avatar(character, 38)
        Spacer(Modifier.width(10.dp))
        Column(Modifier.weight(1f)) {
            Text(character.name, color = DokiColors.PrimaryText, fontSize = 15.sp, fontWeight = FontWeight.Bold)
            Text(if (character.online) "온라인" else "오프라인", color = DokiColors.SecondaryText, fontSize = 11.sp)
        }
        Button(onClick = onVideoCall, shape = CircleShape, colors = ButtonDefaults.buttonColors(containerColor = DokiColors.CallGreen), modifier = Modifier.height(34.dp)) {
            Icon(Icons.Default.Videocam, null, modifier = Modifier.size(15.dp))
            Spacer(Modifier.width(5.dp))
            Text("통화", fontSize = 12.sp, fontWeight = FontWeight.Bold)
        }
        Box {
            IconButton(onClick = { showMenu = true }, modifier = Modifier.size(36.dp).clip(CircleShape).background(DokiColors.MutedFill)) {
                Icon(Icons.Default.MoreHoriz, "채팅방 메뉴", tint = DokiColors.SecondaryText, modifier = Modifier.size(18.dp))
            }
            DropdownMenu(expanded = showMenu, onDismissRequest = { showMenu = false }) {
                listOf("핀 고정하기", "알림 설정하기", "채팅방 나가기").forEach { action ->
                    DropdownMenuItem(
                        text = { Text(action, color = if (action == "채팅방 나가기") DokiColors.LikePink else DokiColors.PrimaryText, fontSize = 12.sp, fontWeight = FontWeight.SemiBold) },
                        onClick = { showMenu = false; onMenuAction(action) },
                    )
                }
            }
        }
    }
}

@Composable
private fun MessageBubble(message: ChatMessage, character: DokiCharacter) {
    if (message.kind == MessageKind.Divider) {
        Row(Modifier.fillMaxWidth().padding(vertical = 8.dp), verticalAlignment = Alignment.CenterVertically) {
            Box(Modifier.weight(1f).height(1.dp).background(DokiColors.Border))
            Text("  ${message.text}  ", color = DokiColors.SecondaryText, fontSize = 11.sp, fontWeight = FontWeight.SemiBold)
            Box(Modifier.weight(1f).height(1.dp).background(DokiColors.Border))
        }
        return
    }

    Row(
        Modifier.fillMaxWidth(),
        horizontalArrangement = if (message.fromMe) Arrangement.End else Arrangement.Start,
        verticalAlignment = Alignment.Bottom,
    ) {
        if (!message.fromMe) {
            Avatar(character, 32)
            Spacer(Modifier.width(8.dp))
        }
        Column(
            Modifier
                .widthIn(max = 270.dp)
                .clip(RoundedCornerShape(18.dp))
                .background(
                    when {
                        message.kind == MessageKind.Call && message.fromMe -> DokiColors.CallGreen
                        message.kind == MessageKind.Call -> DokiColors.CallGreen.copy(alpha = 0.14f)
                        message.fromMe -> DokiColors.AccentBlue
                        else -> DokiColors.Surface
                    },
                )
                .border(
                    1.dp,
                    if (!message.fromMe) {
                        if (message.kind == MessageKind.Call) DokiColors.CallGreen.copy(alpha = 0.35f) else DokiColors.Border
                    } else {
                        Color.Transparent
                    },
                    RoundedCornerShape(18.dp),
                )
                .padding(horizontal = 14.dp, vertical = 10.dp),
        ) {
            if (message.kind == MessageKind.Call) {
                Row(verticalAlignment = Alignment.CenterVertically) {
                    Icon(Icons.Default.Videocam, null, tint = if (message.fromMe) Color.White else DokiColors.CallGreen, modifier = Modifier.size(11.dp))
                    Spacer(Modifier.width(4.dp))
                    Text("영상통화", color = if (message.fromMe) Color.White else DokiColors.CallGreen, fontSize = 9.sp, fontWeight = FontWeight.Bold)
                }
                Spacer(Modifier.height(4.dp))
            }
            Text(message.text, color = if (message.fromMe) Color.White else DokiColors.PrimaryText, fontSize = 14.sp)
        }
    }
}

@Composable
private fun QuickRequestBar(enabled: Boolean, onRequest: (String) -> Unit) {
    LazyRow(
        modifier = Modifier.fillMaxWidth().background(DokiColors.Background).padding(vertical = 10.dp),
        contentPadding = androidx.compose.foundation.layout.PaddingValues(horizontal = 16.dp),
        horizontalArrangement = Arrangement.spacedBy(8.dp),
    ) {
        items(listOf("이미지", "영상")) { kind ->
            Row(
                Modifier
                    .height(36.dp)
                    .clip(CircleShape)
                    .clickable(enabled = enabled) { onRequest(kind) }
                    .background(DokiColors.Surface)
                    .border(1.dp, DokiColors.Border, CircleShape)
                    .padding(horizontal = 13.dp),
                verticalAlignment = Alignment.CenterVertically,
            ) {
                Icon(if (kind == "이미지") Icons.Default.PersonPin else Icons.Default.SmartDisplay, null, tint = DokiColors.AccentBlue, modifier = Modifier.size(14.dp))
                Spacer(Modifier.width(6.dp))
                Text("${kind} 요청", color = DokiColors.PrimaryText, fontSize = 12.sp, fontWeight = FontWeight.SemiBold)
            }
        }
    }
}

@Composable
private fun ChatInput(
    value: String,
    onValueChange: (String) -> Unit,
    enabled: Boolean,
    onSend: () -> Unit,
) {
    Row(
        Modifier
            .fillMaxWidth()
            .navigationBarsPadding()
            .background(DokiColors.Surface)
            .padding(12.dp),
        verticalAlignment = Alignment.CenterVertically,
    ) {
        TextField(
            value = value,
            onValueChange = onValueChange,
            enabled = enabled,
            placeholder = { Text("메시지 보내기", color = DokiColors.SecondaryText, fontSize = 13.sp) },
            singleLine = true,
            shape = CircleShape,
            colors = TextFieldDefaults.colors(
                focusedContainerColor = DokiColors.MutedFill,
                unfocusedContainerColor = DokiColors.MutedFill,
                disabledContainerColor = DokiColors.MutedFill,
                focusedIndicatorColor = Color.Transparent,
                unfocusedIndicatorColor = Color.Transparent,
            ),
            modifier = Modifier.weight(1f).height(52.dp),
        )
        IconButton(onClick = onSend, enabled = enabled && value.isNotBlank(), modifier = Modifier.padding(start = 8.dp).clip(CircleShape).background(if (enabled && value.isNotBlank()) DokiColors.AccentBlue else DokiColors.Border)) {
            if (enabled) Icon(Icons.Default.Send, "전송", tint = Color.White)
            else CircularProgressIndicator(color = Color.White, strokeWidth = 2.dp, modifier = Modifier.size(18.dp))
        }
    }
}

@Composable
private fun CharacterMiniCard(character: DokiCharacter, onClick: () -> Unit) {
    Column(
        modifier = Modifier.width(92.dp).clip(RoundedCornerShape(16.dp)).clickable(onClick = onClick).background(DokiColors.Surface).border(1.dp, DokiColors.Border, RoundedCornerShape(16.dp)).padding(10.dp),
        horizontalAlignment = Alignment.CenterHorizontally,
    ) {
        Avatar(character, 58)
        Text(character.name, color = DokiColors.PrimaryText, fontSize = 13.sp, fontWeight = FontWeight.Bold, maxLines = 1, overflow = TextOverflow.Ellipsis, modifier = Modifier.padding(top = 8.dp))
        Text(character.followers, color = DokiColors.SecondaryText, fontSize = 11.sp)
    }
}

@Composable
private fun ShortThumb(item: ShortItem) {
    Box(Modifier.width(92.dp).aspectRatio(9f / 16f).clip(RoundedCornerShape(12.dp)).background(Color.Black)) {
        DokiImage(item.thumbnailUrl, null, ContentScale.Crop, Modifier.fillMaxSize())
        Icon(Icons.Default.PlayArrow, null, tint = Color.White, modifier = Modifier.align(Alignment.Center).size(32.dp))
    }
}

@Composable
private fun LikedShortThumb(item: LikedShort, onClick: () -> Unit) {
    Box(Modifier.width(92.dp).aspectRatio(9f / 16f).clip(RoundedCornerShape(12.dp)).clickable(onClick = onClick).background(Color.Black)) {
        DokiImage(item.thumbnailUrl, null, ContentScale.Crop, Modifier.fillMaxSize())
        Icon(Icons.Default.PlayArrow, null, tint = Color.White, modifier = Modifier.align(Alignment.Center).size(32.dp))
    }
}

@Composable
private fun LikedGalleryThumb(item: LikedGalleryMedia) {
    Box(Modifier.width(92.dp).aspectRatio(1f).clip(RoundedCornerShape(12.dp)).background(Color.Black)) {
        DokiImage(item.thumbnailUrl ?: item.fullUrl, null, ContentScale.Crop, Modifier.fillMaxSize())
        if (item.isVideo) {
            Icon(Icons.Default.PlayArrow, null, tint = Color.White, modifier = Modifier.align(Alignment.Center).size(28.dp))
        }
    }
}

@Composable
private fun MembershipBanner(onClick: () -> Unit) {
    Row(
        Modifier
            .fillMaxWidth()
            .clip(RoundedCornerShape(18.dp))
            .clickable(onClick = onClick)
            .background(DokiColors.MembershipGradient)
            .padding(18.dp),
        verticalAlignment = Alignment.CenterVertically,
    ) {
        Icon(Icons.Default.Star, null, tint = Color.White, modifier = Modifier.size(30.dp))
        Spacer(Modifier.width(12.dp))
        Column(Modifier.weight(1f)) {
            Text("프리미엄 멤버십", color = Color.White, fontSize = 15.sp, fontWeight = FontWeight.Bold)
            Text("매일 100 크레딧 · 무제한 영상통화", color = Color.White.copy(alpha = 0.85f), fontSize = 12.sp, maxLines = 1)
        }
        Icon(Icons.Default.ChevronRight, null, tint = Color.White)
    }
}

@Composable
private fun SectionHeader(title: String, action: String, onClick: (() -> Unit)? = null) {
    Row(Modifier.fillMaxWidth().padding(top = 6.dp, bottom = 10.dp), verticalAlignment = Alignment.CenterVertically) {
        Text(title, color = DokiColors.PrimaryText, fontSize = 16.sp, fontWeight = FontWeight.Bold, modifier = Modifier.weight(1f))
        Text(
            action,
            color = DokiColors.SecondaryText,
            fontSize = 12.sp,
            fontWeight = FontWeight.SemiBold,
            modifier = if (onClick == null) Modifier else Modifier.clip(CircleShape).clickable(onClick = onClick).padding(horizontal = 8.dp, vertical = 4.dp),
        )
    }
}

@Composable
private fun SettingsRow(icon: ImageVector, title: String, subtitle: String?, onClick: () -> Unit) {
    Row(
        Modifier
            .fillMaxWidth()
            .clip(RoundedCornerShape(16.dp))
            .clickable(onClick = onClick)
            .background(DokiColors.Surface)
            .border(1.dp, DokiColors.Border, RoundedCornerShape(16.dp))
            .padding(14.dp),
        verticalAlignment = Alignment.CenterVertically,
    ) {
        Box(Modifier.size(40.dp).clip(CircleShape).background(DokiColors.MutedFill), contentAlignment = Alignment.Center) {
            Icon(icon, null, tint = DokiColors.PrimaryText, modifier = Modifier.size(20.dp))
        }
        Spacer(Modifier.width(12.dp))
        Column(Modifier.weight(1f)) {
            Text(title, color = DokiColors.PrimaryText, fontSize = 14.sp, fontWeight = FontWeight.SemiBold)
            subtitle?.let { Text(it, color = DokiColors.SecondaryText, fontSize = 12.sp, maxLines = 1, overflow = TextOverflow.Ellipsis) }
        }
        Icon(Icons.Default.ChevronRight, null, tint = DokiColors.SecondaryText)
    }
}

@Composable
private fun PlanCard(plan: SubscriptionPlan, selected: Boolean, onClick: () -> Unit) {
    val borderColor = if (selected) DokiColors.CallGreen else DokiColors.Border
    Card(
        onClick = onClick,
        shape = RoundedCornerShape(20.dp),
        colors = CardDefaults.cardColors(containerColor = DokiColors.Surface),
        border = BorderStroke(if (selected) 2.dp else 1.dp, borderColor),
    ) {
        Column(Modifier.padding(18.dp)) {
            Row(verticalAlignment = Alignment.CenterVertically) {
                Column(Modifier.weight(1f)) {
                    Row(verticalAlignment = Alignment.CenterVertically) {
                        Text(plan.name, color = DokiColors.PrimaryText, fontSize = 18.sp, fontWeight = FontWeight.Bold)
                        plan.badge?.let {
                            Text(it, color = Color.White, fontSize = 11.sp, fontWeight = FontWeight.Bold, modifier = Modifier.padding(start = 8.dp).clip(CircleShape).background(DokiColors.CallGreen).padding(horizontal = 8.dp, vertical = 4.dp))
                        }
                    }
                    Text(plan.tagline, color = DokiColors.SecondaryText, fontSize = 12.sp, modifier = Modifier.padding(top = 4.dp))
                }
                Box(Modifier.size(22.dp).clip(CircleShape).background(if (selected) DokiColors.CallGreen else DokiColors.MutedFill), contentAlignment = Alignment.Center) {
                    if (selected) Icon(Icons.Default.Check, null, tint = Color.White, modifier = Modifier.size(15.dp))
                }
            }
            Row(Modifier.padding(top = 14.dp), verticalAlignment = Alignment.Bottom) {
                Text(plan.priceLabel, color = DokiColors.PrimaryText, fontSize = 26.sp, fontWeight = FontWeight.Bold)
                plan.periodLabel?.let { Text(" / $it", color = DokiColors.SecondaryText, fontSize = 13.sp, modifier = Modifier.padding(bottom = 4.dp)) }
            }
            Text("매일 ${plan.dailyCredits} 크레딧", color = DokiColors.CallGreen, fontSize = 13.sp, fontWeight = FontWeight.Bold, modifier = Modifier.padding(top = 10.dp).clip(CircleShape).background(DokiColors.CallGreen.copy(alpha = 0.12f)).padding(horizontal = 10.dp, vertical = 6.dp))
            plan.features.forEach { feature ->
                Row(Modifier.padding(top = 10.dp), verticalAlignment = Alignment.CenterVertically) {
                    Icon(Icons.Default.Check, null, tint = DokiColors.CallGreen, modifier = Modifier.size(16.dp))
                    Spacer(Modifier.width(8.dp))
                    Text(feature, color = DokiColors.PrimaryText, fontSize = 13.sp)
                }
            }
        }
    }
}

@Composable
private fun StageCard(stage: CallStage, onClick: () -> Unit) {
    val alpha by animateFloatAsState(if (stage.locked) 0.52f else 1f, label = "stageAlpha")
    Card(
        onClick = onClick,
        enabled = !stage.locked,
        shape = RoundedCornerShape(18.dp),
        colors = CardDefaults.cardColors(containerColor = DokiColors.Surface),
        border = BorderStroke(1.dp, DokiColors.Border),
        modifier = Modifier.padding(bottom = 12.dp).alpha(alpha),
    ) {
        Row(Modifier.fillMaxWidth().padding(16.dp), verticalAlignment = Alignment.CenterVertically) {
            Box(Modifier.size(44.dp).clip(CircleShape).background(if (stage.locked) DokiColors.MutedFill else DokiColors.CallGreen.copy(alpha = 0.14f)), contentAlignment = Alignment.Center) {
                Icon(if (stage.locked) Icons.Default.Lock else Icons.Default.Videocam, null, tint = if (stage.locked) DokiColors.SecondaryText else DokiColors.CallGreen)
            }
            Spacer(Modifier.width(12.dp))
            Column(Modifier.weight(1f)) {
                Text(stage.title, color = DokiColors.PrimaryText, fontSize = 16.sp, fontWeight = FontWeight.Bold)
                Text(stage.subtitle, color = DokiColors.SecondaryText, fontSize = 12.sp, lineHeight = 17.sp)
            }
            Icon(Icons.Default.ChevronRight, null, tint = DokiColors.SecondaryText)
        }
    }
}

@Composable
private fun IconButtonSurface(icon: ImageVector, contentDescription: String, onClick: () -> Unit) {
    IconButton(
        onClick = onClick,
        modifier = Modifier.size(46.dp).clip(CircleShape).background(DokiColors.Surface).border(1.dp, DokiColors.Border, CircleShape),
    ) {
        Icon(icon, contentDescription, tint = DokiColors.PrimaryText)
    }
}

@Composable
private fun TopBar(title: String, onBack: () -> Unit) {
    Row(Modifier.fillMaxWidth().padding(vertical = 10.dp), verticalAlignment = Alignment.CenterVertically) {
        IconButton(onClick = onBack) { Icon(Icons.Default.ArrowBack, "뒤로", tint = DokiColors.PrimaryText) }
        Text(title, color = DokiColors.PrimaryText, fontSize = 18.sp, fontWeight = FontWeight.Bold, modifier = Modifier.weight(1f), textAlign = TextAlign.Center)
        Spacer(Modifier.size(48.dp))
    }
}
