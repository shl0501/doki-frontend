package com.dokilabs.android

import kotlinx.coroutines.withContext
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.semantics.selected
import androidx.compose.foundation.ExperimentalFoundationApi
import androidx.compose.foundation.combinedClickable
import androidx.compose.foundation.horizontalScroll
import androidx.compose.foundation.lazy.staggeredgrid.items
import androidx.compose.material.icons.filled.Fullscreen
import com.dokilabs.android.data.ShortsHints
import com.dokilabs.android.data.ShortsSeen
import androidx.compose.material.icons.filled.Image
import androidx.compose.ui.graphics.asImageBitmap
import androidx.compose.foundation.Image
import androidx.compose.material.icons.filled.Verified
import androidx.compose.material.icons.filled.WbSunny
import androidx.compose.material.icons.filled.DarkMode
import androidx.compose.material.icons.filled.ArrowForward
import android.app.Activity
import android.content.Context
import android.content.Intent
import com.dokilabs.android.push.MorningCallInbox
import com.dokilabs.android.push.MorningCallNotifications
import com.dokilabs.android.push.MorningCallIncomingDialog
import com.dokilabs.android.push.PushRegistration
import androidx.compose.runtime.collectAsState
import androidx.compose.runtime.key
import android.net.Uri
import android.os.Bundle
import android.view.LayoutInflater
import java.util.Locale
import androidx.activity.ComponentActivity
import androidx.activity.compose.BackHandler
import androidx.activity.compose.rememberLauncherForActivityResult
import androidx.activity.compose.setContent
import androidx.activity.enableEdgeToEdge
import androidx.compose.animation.AnimatedVisibility
import androidx.compose.foundation.layout.isImeVisible
import androidx.compose.animation.fadeOut
import androidx.compose.animation.shrinkHorizontally
import androidx.compose.animation.expandHorizontally
import androidx.compose.animation.core.MutableTransitionState
import androidx.compose.animation.fadeIn
import androidx.compose.animation.scaleIn
import androidx.compose.animation.slideInVertically
import androidx.compose.animation.core.Animatable
import androidx.compose.animation.core.FastOutSlowInEasing
import androidx.compose.animation.core.LinearOutSlowInEasing
import androidx.compose.animation.core.LinearEasing
import androidx.compose.animation.core.CubicBezierEasing
import androidx.compose.animation.core.Spring
import androidx.compose.animation.core.animateFloatAsState
import androidx.compose.animation.core.spring
import androidx.compose.animation.core.tween
import androidx.compose.animation.animateColorAsState
import androidx.compose.foundation.BorderStroke
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.interaction.MutableInteractionSource
import androidx.compose.foundation.interaction.collectIsPressedAsState
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.BoxWithConstraints
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.FlowRow
import androidx.compose.foundation.layout.ExperimentalLayoutApi
import androidx.compose.foundation.layout.RowScope
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.WindowInsets
import androidx.compose.foundation.layout.aspectRatio
import androidx.compose.foundation.layout.fillMaxHeight
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.navigationBarsPadding
import androidx.compose.foundation.layout.imePadding
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.statusBarsPadding
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.offset
import androidx.compose.foundation.layout.widthIn
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.LazyRow
import com.dokilabs.android.call.CallSubtitlePresenter
import com.dokilabs.android.call.DictationAction
import com.dokilabs.android.call.MicLevel
import com.dokilabs.android.call.CallVoice
import com.dokilabs.android.call.CallVoices
import com.dokilabs.android.call.StreamTextPacer
import com.dokilabs.android.call.VoiceGate
import com.dokilabs.android.call.decideDictation
import com.dokilabs.android.call.pollTurnAffinity
import android.util.Log
import kotlinx.coroutines.withTimeoutOrNull
import androidx.compose.foundation.text.BasicTextField
import androidx.compose.runtime.mutableStateListOf
import androidx.compose.foundation.lazy.rememberLazyListState
import androidx.compose.material.icons.filled.KeyboardArrowDown
import androidx.compose.material.icons.filled.KeyboardArrowLeft
import androidx.compose.material.icons.filled.KeyboardArrowUp
import androidx.compose.material3.ModalBottomSheet
import androidx.compose.material3.ExperimentalMaterial3Api
import androidx.compose.foundation.layout.PaddingValues
import androidx.compose.foundation.layout.wrapContentWidth
import com.dokilabs.android.data.CallActionItem
import com.dokilabs.android.data.CallActionCategory
import androidx.compose.material.icons.filled.Report
import androidx.compose.material.icons.filled.HeartBroken
import com.dokilabs.android.data.CallOutcome
import com.dokilabs.android.data.Partner
import com.dokilabs.android.data.PartnerLabels
import com.dokilabs.android.data.LocaleStore
import com.dokilabs.android.data.StorePolicy
import com.dokilabs.android.data.ContentLock
import com.dokilabs.android.data.ContentLockPrompt
import com.dokilabs.android.data.LockSheetMode
import com.dokilabs.android.data.LockSubject
import androidx.compose.material.icons.filled.Schedule
import androidx.compose.material.icons.filled.Refresh
import androidx.compose.material.icons.filled.FastForward
import androidx.compose.material.icons.filled.GpsFixed
import androidx.compose.material.icons.filled.TouchApp
import androidx.compose.material.icons.filled.Forum
import androidx.compose.material.icons.filled.Search
import androidx.compose.material.icons.filled.Cancel
import androidx.compose.material.icons.filled.TrendingUp
import androidx.compose.material.icons.filled.Lightbulb
import androidx.compose.material.icons.filled.Place
import androidx.compose.material3.rememberModalBottomSheetState
import androidx.compose.material3.DatePicker
import androidx.compose.material3.DatePickerDialog
import androidx.compose.material3.rememberDatePickerState
import androidx.compose.ui.focus.onFocusChanged
import androidx.compose.material.icons.filled.Checkroom
import androidx.compose.material.icons.filled.ArrowCircleDown
import androidx.compose.material.icons.filled.HelpOutline
import androidx.compose.material.icons.filled.Warning
import com.dokilabs.android.data.withParticle
import com.dokilabs.android.data.formatCurrency
import androidx.compose.ui.graphics.CompositingStrategy
import androidx.compose.ui.graphics.BlendMode
import androidx.compose.ui.draw.drawWithContent
import androidx.compose.ui.input.nestedscroll.NestedScrollConnection
import androidx.compose.ui.input.nestedscroll.NestedScrollSource
import androidx.compose.ui.input.nestedscroll.nestedScroll
import androidx.compose.ui.unit.Velocity
import androidx.compose.runtime.derivedStateOf
import androidx.compose.foundation.text.KeyboardOptions
import androidx.compose.ui.text.input.KeyboardType
import androidx.compose.material.icons.filled.Alarm
import com.dokilabs.android.data.MorningCallStore
import androidx.compose.material3.OutlinedTextField
import androidx.compose.material.icons.filled.CheckCircle
import androidx.compose.material.icons.filled.RadioButtonUnchecked
import androidx.compose.material3.HorizontalDivider
import androidx.compose.foundation.layout.sizeIn
import androidx.compose.foundation.layout.wrapContentSize
import com.dokilabs.android.data.ConsentItem
import com.dokilabs.android.data.ConsentStore
import androidx.compose.runtime.mutableStateMapOf
import kotlinx.coroutines.async
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.CancellationException
import androidx.compose.foundation.lazy.grid.GridCells
import androidx.compose.foundation.lazy.grid.GridItemSpan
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
import androidx.compose.foundation.pager.VerticalPager
import androidx.compose.foundation.pager.rememberPagerState
import androidx.compose.ui.window.Dialog
import androidx.compose.ui.window.DialogProperties
import androidx.compose.foundation.verticalScroll
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.outlined.Explore
import androidx.compose.material.icons.outlined.Home
import androidx.compose.material.icons.filled.Home
import androidx.compose.material.icons.outlined.Person
import androidx.compose.material.icons.outlined.SmartDisplay
import androidx.compose.material.icons.outlined.Videocam
import androidx.compose.material.icons.filled.ArrowBack
import androidx.compose.material.icons.filled.AddCircle
import androidx.compose.material.icons.filled.RemoveCircle
import androidx.compose.material.icons.filled.WbTwilight
import androidx.compose.material.icons.filled.AutoAwesome
import androidx.compose.material.icons.filled.ArrowUpward
import androidx.compose.material.icons.filled.Bolt
import androidx.compose.material.icons.filled.AccountBox
import androidx.compose.material.icons.filled.Badge
import androidx.compose.material.icons.filled.Block
import androidx.compose.material.icons.filled.CallEnd
import androidx.compose.material.icons.filled.ChatBubble
import androidx.compose.material.icons.filled.Check
import androidx.compose.material.icons.filled.ChevronRight
import androidx.compose.material.icons.filled.ChevronLeft
import androidx.compose.material.icons.filled.Close
import androidx.compose.material.icons.filled.ClosedCaption
import androidx.compose.material.icons.filled.Explore
import androidx.compose.material.icons.filled.ExpandLess
import androidx.compose.material.icons.filled.ExpandMore
import androidx.compose.material.icons.filled.Favorite
import androidx.compose.material.icons.filled.Flag
import androidx.compose.material.icons.filled.GridView
import androidx.compose.material.icons.filled.FavoriteBorder
import androidx.compose.material.icons.filled.LocalFireDepartment
import androidx.compose.material.icons.filled.Lock
import androidx.compose.material.icons.filled.LockOpen
import androidx.compose.material.icons.filled.Language
import androidx.compose.material.icons.filled.DateRange
import androidx.compose.material.icons.filled.Notifications
import androidx.compose.material.icons.filled.Mic
import androidx.compose.material.icons.filled.MicOff
import androidx.compose.material.icons.filled.GraphicEq
import androidx.compose.material.icons.filled.MoreHoriz
import androidx.compose.material.icons.filled.Person
import androidx.compose.material.icons.filled.Photo
import androidx.compose.material.icons.filled.PersonPin
import androidx.compose.material.icons.filled.PhoneIphone
import androidx.compose.material.icons.filled.Pause
import androidx.compose.material.icons.filled.Policy
import androidx.compose.material.icons.filled.PlayArrow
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
import com.dokilabs.android.network.AffinityUpdate
import androidx.compose.material3.Switch
import androidx.compose.material3.SwitchDefaults
import androidx.compose.material3.Text
import androidx.compose.material3.LocalTextStyle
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
import androidx.compose.runtime.rememberUpdatedState
import androidx.compose.runtime.snapshotFlow
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.alpha
import androidx.compose.ui.draw.blur
import androidx.compose.ui.draw.clip
import androidx.compose.ui.draw.shadow
import androidx.compose.ui.geometry.CornerRadius
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.draw.drawBehind
import androidx.compose.ui.graphics.PathEffect
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.text.font.FontStyle
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.SolidColor
import androidx.compose.ui.semantics.clearAndSetSemantics
import androidx.compose.ui.graphics.graphicsLayer
import androidx.compose.ui.graphics.vector.ImageVector
import androidx.compose.ui.layout.ContentScale
import androidx.compose.ui.layout.onSizeChanged
import kotlin.math.roundToInt
import androidx.compose.ui.layout.boundsInParent
import androidx.compose.ui.layout.onGloballyPositioned
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.text.style.TextDecoration
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.graphics.Shadow
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.lifecycle.LifecycleEventObserver
import androidx.lifecycle.Lifecycle
import androidx.lifecycle.repeatOnLifecycle
import androidx.lifecycle.compose.LocalLifecycleOwner
import androidx.compose.ui.input.pointer.pointerInput
import androidx.compose.ui.platform.LocalConfiguration
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.platform.LocalView
import androidx.compose.ui.viewinterop.AndroidView
import androidx.compose.ui.zIndex
import androidx.core.app.NotificationManagerCompat
import androidx.core.content.ContextCompat
import androidx.core.view.WindowCompat
import androidx.media3.common.MediaItem
import androidx.media3.common.Player
import androidx.media3.exoplayer.ExoPlayer
import androidx.media3.exoplayer.source.DefaultMediaSourceFactory
import androidx.media3.ui.PlayerView
import androidx.media3.ui.AspectRatioFrameLayout
import coil.compose.AsyncImage
import coil.compose.AsyncImagePainter
import coil.imageLoader
import coil.request.ImageRequest
import com.dokilabs.android.data.CallStage
import com.dokilabs.android.data.CreditHistoryDisplay
import com.dokilabs.android.data.CreditHistoryItem
import com.dokilabs.android.data.BlockedCharacter
import com.dokilabs.android.data.ChatMessage
import com.dokilabs.android.data.ChatPhoto
import com.dokilabs.android.data.ChatPhotoUnlockPolicy
import com.dokilabs.android.data.ChatPhotoUnlockRequest
import com.dokilabs.android.data.ChatPhotoUnlockStep
import com.dokilabs.android.data.ConfirmBeforeUnlock
import com.dokilabs.android.data.PurchaseFailure
import com.dokilabs.android.data.purchaseFailureOf
import com.dokilabs.android.data.ChatRow
import com.dokilabs.android.data.DokiCharacter
import com.dokilabs.android.data.DokiPost
import com.dokilabs.android.data.IdentityStatus
import com.dokilabs.android.data.PostMedia
import com.dokilabs.android.data.LikedGalleryMedia
import com.dokilabs.android.data.LikedShort
import com.dokilabs.android.data.MemberProfile
import com.dokilabs.android.data.MessageKind
import com.dokilabs.android.data.NoticeItem
import com.dokilabs.android.data.ShortItem
import com.dokilabs.android.data.StaticData
import com.dokilabs.android.data.SubscriptionPlan
import com.dokilabs.android.data.TermsDocument
import com.dokilabs.android.data.RemoteConfig
import com.dokilabs.android.data.StageLabels
import com.dokilabs.android.data.applyPreferredOrder
import com.dokilabs.android.network.DokiHomeData
import com.dokilabs.android.network.DokiRepository
import com.dokilabs.android.network.RoomPreferences
import com.dokilabs.android.network.DokiSession
import com.dokilabs.android.network.CallStartResult
import com.dokilabs.android.network.callLanguageBlockOf
import com.dokilabs.android.network.CreditShortfall
import com.dokilabs.android.network.ResumableCall
import com.dokilabs.android.network.CallClipSet
import com.dokilabs.android.network.ReplySuggestionItem
import com.dokilabs.android.auth.GoogleLogin
import com.dokilabs.android.auth.KakaoLogin
import com.dokilabs.android.media.CallMediaPrefetcher
import com.dokilabs.android.media.ShortsMediaCache
import com.dokilabs.android.ui.DokiColors
import com.dokilabs.android.ui.DokiConfig
import com.dokilabs.android.ui.DokiMetrics
import com.dokilabs.android.ui.DokiTheme
import com.dokilabs.android.ui.ThemeMode
import com.dokilabs.android.ui.ThemeStore
import kotlinx.coroutines.delay
import kotlinx.coroutines.isActive
import kotlinx.coroutines.launch

/**
 * 여자친구인가. 캐릭터 객체가 들고 온 단계만 보면 낡을 수 있어서(받은 뒤에 단계가 오른 경우)
 * 전역 캐시([RelationshipStages])와 큰 쪽을 본다 — iOS `RelationshipStage.isGirlfriend(id)` 와 같다.
 */
private fun isGirlfriend(character: DokiCharacter): Boolean =
    isGirlfriendStage(com.dokilabs.android.data.RelationshipStages.effective(character))

private data class StageUnlockTransition(
    val completedStageIndex: Int,
    val unlockedStageIndex: Int,
)

private enum class StageUnlockPhase { Idle, Preparing, Clearing, Sliding, Unlocking, Revealed }

class MainActivity : ComponentActivity() {
    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        setIntent(intent)
        MorningCallNotifications.openIntent(this, intent)
    }

    override fun onResume() {
        super.onResume()
        PushRegistration.refresh()
        // 진행 중인 IMMEDIATE 업데이트를 이어 띄우고, 다 받은 유연 업데이트를 배너로 알린다.
        com.dokilabs.android.update.InAppUpdates.onResume(forceRequired = isUpdateRequired())
    }

    override fun onDestroy() {
        com.dokilabs.android.update.InAppUpdates.detach()
        super.onDestroy()
    }
    override fun attachBaseContext(newBase: Context) {
        super.attachBaseContext(LocaleStore.wrap(newBase))
    }

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        com.dokilabs.android.update.InAppUpdates.attach(this)
        MorningCallNotifications.openIntent(this, intent)
        enableEdgeToEdge()
        setContent {
            DokiTheme {
                val preview = if (BuildConfig.DEBUG) intent.getStringExtra("qa_success_preview") else null
                // 사진 채팅 인트로 미리보기(디버그 전용): --es qa_stage_intro <stage-photo-chat-all.json 의 키, 예: gyuri-1>
                //   [--ez qa_stage_intro_locked true] [--ez qa_stage_intro_autoplay true] [--es qa_stage_intro_photo <무대 사진 URL>]
                val storyPreview = if (BuildConfig.DEBUG) intent.getStringExtra("qa_stage_intro") else null
                if (preview in setOf("success", "clear", "unlock", "final")) DebugSuccessVisualPreview(preview!!)
                else if (storyPreview != null) DebugStageIntroPreview(storyPreview, intent.getBooleanExtra("qa_stage_intro_locked", false),
                    intent.getBooleanExtra("qa_stage_intro_autoplay", false), intent.getStringExtra("qa_stage_intro_photo"))
                else DokiApp()
            }
        }
    }
}

private sealed interface AppScreen {
    data object Login : AppScreen
    /** 신규 가입·재동의. 로그인과 앱 사이에 선다. */
    data object TermsConsent : AppScreen
    /** 가입 직후 프로필 입력(닉네임·생년월일·성별). 동의 다음, 앱 진입 전에 선다. iOS `ProfileSetupView`. */
    data object ProfileSetup : AppScreen
    /** 로그인 화면에서 연 약관. `documentKey` 를 주면 그 문서를 바로 펼친다. */
    data class LoginPolicies(val documentKey: String? = null) : AppScreen
    data object Explore : AppScreen
    /** 홈 탭(`android.home_enabled`). 꺼져 있으면 어디서도 이 화면으로 오지 않는다. */
    data object Home : AppScreen
    data object Shorts : AppScreen
    data object Chat : AppScreen
    data object Settings : AppScreen
    data object PaymentHistory : AppScreen
    /** 무료 크레딧 충전소(오퍼월). MY 입구 카드에서 읽어 온 목록을 그대로 들고 연다. */
    data class Offerwall(val providers: List<com.dokilabs.android.data.OfferwallProvider>) : AppScreen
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
    data class CallStagePicker(
        val character: DokiCharacter,
        val transition: StageUnlockTransition? = null,
    ) : AppScreen
    /**
     * @param stagePhotoUrl 고른 단계의 그림. 연결 화면과 통화 첫 프레임 전 포스터로 쓴다 —
     *   프로필 사진을 깔면 단계 옷·배경과 다른 얼굴이 잠깐 번쩍인다. 모르면 화면이 직접 찾는다.
     */
    data class CallConnecting(val character: DokiCharacter, val stage: CallStage, val stagePhotoUrl: String? = null) : AppScreen
    data class VideoCall(
        val character: DokiCharacter,
        val stage: CallStage?,
        val initialCallId: Int? = null,
        val stagePhotoUrl: String? = null,
    ) : AppScreen
}

/** `icon` 은 고른 탭(채움), `outlinedIcon` 은 안 고른 탭(선). 하단 바가 채움과 분홍으로 현재 위치를 말한다. */
private enum class NavTab(val title: String, val icon: ImageVector, val outlinedIcon: ImageVector) {
    /** 원격 스위치 `android.home_enabled` 가 켜졌을 때만 바에 선다. 그때는 [Explore] 가 바에서 빠진다. */
    Home("홈", Icons.Filled.Home, Icons.Outlined.Home),
    Explore("탐색", Icons.Filled.Explore, Icons.Outlined.Explore),
    Shorts("숏츠", Icons.Filled.SmartDisplay, Icons.Outlined.SmartDisplay),
    Chat("통화", Icons.Filled.Videocam, Icons.Outlined.Videocam),
    Profile("MY", Icons.Filled.Person, Icons.Outlined.Person),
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
    /*
     * 홈 데이터를 받는 중인가. 첫 응답 전에는 목록이 비어 있어도 "없다"가 아니라 "아직"이다.
     * 이걸 구분하지 않으면 콜드 스타트마다 탐색·숏츠가 "캐릭터가 없습니다"를 잠깐 띄웠다가
     * 실제 화면으로 바뀐다. iOS 는 이 사이 탐색을 검은 화면, 숏츠를 로딩으로 둔다.
     */
    var homeLoading by remember { mutableStateOf(false) }
    var homeLoaded by remember { mutableStateOf(false) }
    /** 본인인증 뒤 새로 열려 앞에 세울 캐릭터. 불러올 때 한 번 정한다 — 열어 볼 때마다 순서가 튀지 않게. */
    var frontNewIds by remember { mutableStateOf(ContentLock.newCharacterIds) }
    suspend fun reloadHome() {
        homeLoading = true
        try {
            homeData = repository.loadHome()
            homeLoaded = true
            frontNewIds = ContentLock.newCharacterIds
        } finally {
            homeLoading = false
        }
    }
    // 앱 언어를 바꾸면 캐릭터 이름·소개·쇼츠 글이 달라진다. 받아 둔 것은 옛 언어라 다시 받는다.
    val appLanguage = LocaleStore.language()
    var loadedLanguage by remember { mutableStateOf(appLanguage) }
    LaunchedEffect(appLanguage) {
        if (appLanguage != loadedLanguage) {
            loadedLanguage = appLanguage
            if (homeLoaded) reloadHome()
        }
    }
    /** 비어 있는 이유가 "아직 못 받아서"인가. 받기를 마친 뒤에 비면 그때 빈 안내를 띄운다. */
    val homePending = !homeLoaded || homeLoading
    // 본인인증을 마치면 성인 잠금이 걸려 있던 숏츠·캐릭터를 다시 받는다 — 막이 바로 걷힌다.
    // 잠겨 있던 캐릭터가 열렸으면 몇 명인지 알리고 NEW 를 달아 맨 앞에 세운다(처음 열어 볼 때까지).
    val identityCompletions = IdentityVerificationFlow.completions
    LaunchedEffect(identityCompletions) {
        if (identityCompletions > 0 && homeLoaded) runCatching {
            val before = homeData.characters
            reloadHome()
            val opened = ContentLock.newlyUnlocked(before, homeData.characters)
            if (opened.isNotEmpty()) {
                ContentLock.markNew(opened)
                frontNewIds = ContentLock.newCharacterIds
                android.widget.Toast.makeText(
                    context,
                    LocaleStore.text("새 캐릭터 {n}명이 열렸어요", "{n} new characters unlocked").replace("{n}", opened.size.toString()),
                    android.widget.Toast.LENGTH_LONG,
                ).show()
            }
        }
    }
    /*
     * 홈 탭 스위치(`android.home_enabled`, 기본 꺼짐). 꺼져 있으면 오늘과 똑같다 — 첫 탭은 탐색이고
     * 홈은 어디에도 없다. 켜지면 첫 탭이 홈이 되고, 탐색은 홈의 '넘겨보며 찾기'로만 연다(바 없이 전체 화면).
     * 지난번에 받아 둔 설정으로 시작하므로, 켠 뒤 처음 여는 실행부터 홈으로 뜬다.
     */
    val homeEnabled = RemoteConfig.current.androidHomeEnabled
    /** 앱에 들어올 때 서는 첫 화면·첫 탭. */
    val firstScreen: AppScreen = if (homeEnabled) AppScreen.Home else AppScreen.Explore
    val firstTab = if (homeEnabled) NavTab.Home else NavTab.Explore
    val homeFeed = remember { HomeFeedState() }
    var screen by remember {
        mutableStateOf<AppScreen>(
            // 게스트로 둘러보던 사람도, 로그인해 둔 사람도 로그인 화면을 다시 볼 이유가 없다.
            // 회원 세션이 살아 있으면(앱을 다시 켰거나, 이 프로세스에서 로그인한 뒤 액티비티만
            // 다시 만들어졌거나) 로그인 완료 경로로 약관·프로필을 재확인하고 들어간다.
            // 액티비티 재생성은 언어 적용·카카오톡 본인인증 복귀 등에서 흔하다. 그때 `signedIn`
            // 기록만 보고 Explore 로 보내면 프로필 입력·약관 동의 중이던 신규 가입자가 동의 없이
            // 앱에 들어간다(2026-10-21 구글 가입자 동의 누락).
            if (DokiSession.restored || DokiSession.isMember) {
                AppScreen.Login
            } else if (sessionPreferences.getBoolean("guest", false) ||
                sessionPreferences.getBoolean("signedIn", false)
            ) {
                firstScreen
            } else {
                AppScreen.Login
            },
        )
    }
    var previousScreen by remember { mutableStateOf<AppScreen>(AppScreen.Explore) }
    var policyDocumentKey by remember { mutableStateOf<String?>(null) }
    var activeTab by remember { mutableStateOf(firstTab) }
    /** 공지 목록에서 뒤로 갈 곳. 설정에서도, 홈의 종 버튼에서도 연다. */
    var noticesReturn by remember { mutableStateOf<AppScreen>(AppScreen.SettingsDetail) }
    /**
     * 단계 선택 화면에서 뒤로 가면 돌아갈 자리. 예전에는 `previousScreen` 을 덮어써서,
     * 프로필·채팅방에서 통화로 들어갔다 나오면 그 화면의 '뒤로'가 자기 자신을 가리켰다.
     */
    var callStageReturn by remember { mutableStateOf<AppScreen>(AppScreen.Chat) }

    // 기기 뒤로가기.
    //
    // 없으면 어느 화면에서 눌러도 앱이 그대로 닫힌다 — 화면마다 뒤로 버튼을 그려 놓고
    // 정작 안드로이드가 기대하는 동작은 없는 셈이라, 실수로 한 번 누르면 보던 것을 잃는다.
    // 탭 화면(탐색·숏츠·통화·MY)과 로그인에서는 시스템에 넘겨 앱을 닫게 둔다.
    fun parentOf(current: AppScreen): AppScreen? = when (current) {
        AppScreen.TermsConsent, AppScreen.ProfileSetup -> null
        AppScreen.Login, AppScreen.Home, AppScreen.Shorts, AppScreen.Chat, AppScreen.Settings -> null
        // 홈이 켜져 있으면 탐색은 홈에서 연 전체 화면이라 뒤로가기로 홈에 돌아간다. 꺼져 있으면 탭이다.
        AppScreen.Explore -> if (homeEnabled) AppScreen.Home else null
        is AppScreen.LoginPolicies -> AppScreen.Login
        AppScreen.Following, AppScreen.Plans, AppScreen.MorningCall, AppScreen.SettingsDetail,
        AppScreen.PaymentHistory, is AppScreen.Offerwall -> AppScreen.Settings
        AppScreen.AccountSettings, AppScreen.NotificationSettings, AppScreen.BlockedList,
        AppScreen.AppInfo, AppScreen.TermsPolicies, AppScreen.Support,
        -> AppScreen.SettingsDetail
        AppScreen.Notices -> noticesReturn
        is AppScreen.NoticeDetail -> AppScreen.Notices
        // 아래는 어디서 들어왔는지에 따라 돌아갈 곳이 달라서, 탭 기준으로 되돌린다.
        is AppScreen.ShortsPlayer -> AppScreen.Shorts
        is AppScreen.Profile -> previousScreen.takeUnless { it is AppScreen.Profile } ?: firstScreen
        // 단계 선택은 통화를 걸었던 자리로 돌아간다(화면의 뒤로 버튼과 같다).
        is AppScreen.CallStagePicker -> callStageReturn
        is AppScreen.ChatRoom,
        is AppScreen.CallConnecting, is AppScreen.VideoCall,
        -> when (activeTab) {
            NavTab.Home -> AppScreen.Home
            NavTab.Explore -> AppScreen.Explore
            NavTab.Shorts -> AppScreen.Shorts
            NavTab.Chat -> AppScreen.Chat
            NavTab.Profile -> AppScreen.Settings
        }
    }

    BackHandler(enabled = parentOf(screen) != null) {
        parentOf(screen)?.let { screen = it }
    }

    var videoCallReturn by remember { mutableStateOf<AppScreen>(AppScreen.Chat) }
    var shortsGridIndex by remember { mutableIntStateOf(0) }
    /*
     * 탐색에서 보던 카드 자리. iOS `@SceneStorage("explore.cardIndex")` 와 같은 몫이다.
     *
     * 탐색 화면은 프로필로 가면 컴포지션에서 빠지므로 그 안의 상태는 함께 사라진다 — 돌아오면
     * 첫 카드부터 다시 넘겨야 했다. 그래서 화면 밖(여기)에 두고, 회전·프로세스 재생성에도
     * 남도록 rememberSaveable 로 든다.
     */
    var exploreIndex by rememberSaveable { mutableIntStateOf(0) }
    var shortsGridOffset by remember { mutableIntStateOf(0) }
    /** 쇼츠 목록에서 고른 캐릭터 id. 재생 화면도 이 캐릭터 편 안에서만 넘긴다. */
    var shortsCharacter by rememberSaveable { mutableStateOf<String?>(null) }
    /** 숏츠 탭을 다시 누른 횟수. 목록이 이 값이 바뀔 때 맨 위로 올라간다. */
    var shortsScrollTop by remember { mutableIntStateOf(0) }
    /**
     * 새 쇼츠 화면(`android.shorts_v2_enabled`, 테스터는 서버가 켜서 준다). 꺼져 있으면 쇼츠 목록·재생·하단 바가
     * 예전 그대로다. 지난번에 받아 둔 설정으로 시작하므로 켠 뒤 다음 실행부터 바뀐다.
     */
    val shortsV2 = RemoteConfig.current.androidShortsV2Enabled
    val shortsPlayFirst = RemoteConfig.current.androidShortsPlayFirstEnabled
    /** 목록에서 고른 칩. null 이면 전체. 재생 화면도 이 범위 안에서 넘긴다. */
    var shortsCategory by rememberSaveable { mutableStateOf<String?>(null) }
    /** 칩으로 받은 쇼츠. null 이면 아직 없다(전체 목록을 쓴다). */
    var shortsCategoryItems by remember { mutableStateOf<List<ShortItem>?>(null) }
    /** 마지막으로 재생한 편. 목록에서 "재생 중"으로 표시한다. */
    var shortsLastPlayed by remember { mutableStateOf<Int?>(null) }
    var shortsReturn by remember { mutableStateOf<AppScreen>(AppScreen.Shorts) }
    val view = LocalView.current

    // 다크 모드면 밝은 화면도 어두운 바탕이라 상태 바 아이콘을 흰색으로 둔다.
    val usesDarkSystemBars = ThemeStore.isDark || when (screen) {
        AppScreen.Explore -> homePending || homeData.characters.isNotEmpty()
        AppScreen.Login,
        is AppScreen.Profile,
        is AppScreen.ShortsPlayer,
        is AppScreen.CallConnecting,
        is AppScreen.VideoCall -> true
        // 새 쇼츠 목록은 검은 바탕이다.
        // 바로 재생의 목록은 화면 모드를 따른다(라이트면 밝은 바탕).
        AppScreen.Shorts -> shortsV2 && !(shortsPlayFirst && !ThemeStore.isDark)
        else -> false
    }
    SideEffect {
        val activity = view.context as? Activity ?: return@SideEffect
        WindowCompat.getInsetsController(activity.window, view).apply {
            isAppearanceLightStatusBars = !usesDarkSystemBars
            isAppearanceLightNavigationBars = !usesDarkSystemBars
        }
    }

    LaunchedEffect(screen) {
        if ((screen == AppScreen.Explore || screen == AppScreen.Home) && homeData.characters.isEmpty() ||
            screen == AppScreen.Settings || screen == AppScreen.Chat || screen == AppScreen.Following ||
            screen == AppScreen.Shorts) {
            if (homeData.characters.isEmpty()) {
                reloadHome()
            } else {
                val refreshed = repository.refreshMemberData(homeData)
                val likedIds = refreshed.likedShorts.map { it.id }.toSet()
                // 회원 정보 갱신을 기다리는 동안 받은 다음 페이지를 과거 목록으로 덮지 않는다.
                homeData = refreshed.copy(shorts = homeData.shorts.map { it.copy(liked = it.id in likedIds) })
            }
        }
    }

    /**
     * 잠긴 캐릭터(본인인증 전)면 프로필·채팅·통화로 가지 않고 안내 시트를 띄운다. 열린 캐릭터를
     * 처음 열면 NEW 를 뗀다. 막았으면 true.
     */
    fun interceptLocked(character: DokiCharacter): Boolean {
        if (character.locked) {
            ContentLock.prompt(
                ContentLockPrompt(LockSubject.Character, character.lockReason ?: ContentLock.IDENTITY, character.id),
            )
            return true
        }
        ContentLock.markSeen(character.id)
        return false
    }

    fun openProfile(character: DokiCharacter) {
        if (interceptLocked(character)) return
        previousScreen = screen
        screen = AppScreen.Profile(character)
    }

    fun openChat(character: DokiCharacter) {
        if (interceptLocked(character)) return
        previousScreen = screen
        screen = AppScreen.ChatRoom(character)
    }

    /*
     * 통화 한 번의 음성 회선.
     *
     * 연결 화면에서 열고 통화 화면이 이어받는다. 통화마다 새로 만드는 이유는 clientId 때문이다 —
     * 서버는 그 값으로 어느 회선에 목소리를 흘릴지 정하므로, 통화를 나갔다 다시 들어오면
     * 새 이름이어야 이전 통화의 음성이 섞이지 않는다.
     */
    val consentStore = remember { ConsentStore(context) }
    var consentDocuments by remember { mutableStateOf<List<TermsDocument>>(emptyList()) }
    var consentLoadFailed by remember { mutableStateOf(false) }
    var pendingConsentMemberId by remember { mutableIntStateOf(0) }
    var pendingConsentVersion by remember { mutableIntStateOf(0) }
    var consentSaving by remember { mutableStateOf(false) }
    var consentSaveFailed by remember { mutableStateOf(false) }
    /** 동의를 마친 뒤 프로필 입력이 남아 있는가. 신규 가입이면서 닉네임이 빈 계정만 true 다. */
    var pendingProfileSetup by remember { mutableStateOf(false) }
    /** 동의 여부를 서버에서 확인하지 못했는가. 그러면 들여보내지 않고 게이트에 세운다. */
    var consentCheckFailed by remember { mutableStateOf(false) }
    var consentChecking by remember { mutableStateOf(false) }

    /*
     * 로그인 직후 어디로 보낼지 정한다 — 프로필 입력, 약관 동의, 아니면 앱.
     *
     * 프로필·약관 버전·동의 기록 중 하나라도 못 받았으면 **들여보내지 않는다**.
     * 못 받은 걸 "동의 불필요"로 읽으면 동의 없이 앱에 들어가게 된다. 서버가 동의를
     * 확인해 줬을 때만 게이트를 건너뛴다(iOS `TermsConsentView` 와 같다).
     */
    suspend fun routeAfterSignIn() {
        consentChecking = true
        val me = repository.loadMemberProfile()
        val version = repository.loadConsentVersion()
        val memberId = me?.id
        val serverConsented = if (memberId != null && version != null) {
            repository.hasCurrentConsent(version)
        } else null
        consentChecking = false
        if (memberId == null || version == null || serverConsented == null) {
            pendingProfileSetup = false
            pendingConsentMemberId = 0
            pendingConsentVersion = 0
            consentCheckFailed = true
            screen = AppScreen.TermsConsent
            return
        }
        consentCheckFailed = false
        val needed = !serverConsented
        // 소셜 닉네임이 있는 신규 계정과 생년월일이 없는 기존 계정도
        // 연령 확인을 건너뛰지 않도록 서버 프로필 완성 여부를 본다.
        pendingProfileSetup = me.nickname.isNullOrBlank() || me.birthDate.isNullOrBlank()
        pendingConsentMemberId = if (needed) memberId else 0
        pendingConsentVersion = if (needed) version else 0
        if (pendingProfileSetup) {
            screen = AppScreen.ProfileSetup
        } else if (needed) {
            screen = AppScreen.TermsConsent
        } else {
            screen = firstScreen
            activeTab = firstTab
            // 시작할 때 받아 둔 건 게스트 몫이다(숏츠 3편, 빈 팔로잉).
            // 회원이 됐으면 다시 받아야 그 사람의 화면이 된다.
            reloadHome()
        }
    }

    /**
     * 회원 세션이 선 뒤의 마무리. 로그인 화면(onSignedIn)과 카카오 복귀 감시(ON_RESUME)가 함께 쓴다.
     *
     * 동의 기록이 없거나 약관 버전이 올라갔으면 **앱에 들어가기 전에** 받는다. 들어간 뒤에 받으면
     * 이미 쓰고 있는 사람에게 뒤늦게 묻는 꼴이 되고, 거절할 자리도 없어진다.
     */
    suspend fun completeMemberSignIn() {
        // 회원 세션이 섰으므로 게스트 표시를 지운다.
        sessionPreferences.edit()
            .putBoolean("signedIn", true)
            .putBoolean("guest", false)
            .apply()
        val localeVersion = repository.preferenceIntentVersion()
        val localeToken = DokiSession.accessToken
        repository.restorePreferredLocale(LocaleStore.get(context), localChoice = LocaleStore.saved(context))?.let {
            if (repository.isPreferenceIntentCurrent(localeVersion, localeToken)) LocaleStore.set(context, it)
        }
        routeAfterSignIn()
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
                // 곧장 Explore 로 보내면 프로필 입력·약관 동의를 건너뛴다(신규 가입자가 동의 없이
                // 들어오던 원인). 로그인 화면의 onSignedIn 과 같은 길로 마무리한다.
                if (repository.signInWithKakao(token)) completeMemberSignIn()
            }
        }
        lifecycleOwner.lifecycle.addObserver(observer)
        onDispose { lifecycleOwner.lifecycle.removeObserver(observer) }
    }
    LaunchedEffect(screen) {
        if (screen == AppScreen.TermsConsent && consentDocuments.isEmpty()) {
            consentDocuments = repository.loadTerms()
            consentLoadFailed = consentDocuments.isEmpty()
        }
    }

    // 통화 음성 회선. 원격 설정 call.voice_transport 로 WebSocket(기본)·WebRTC 중 고른다.
    var voiceSession by remember { mutableStateOf<CallVoice>(CallVoices.create(context, appScope)) }
    /** 여자친구 바로 걸기가 진행 중인 요청. 다시 누르면 앞 요청을 버린다(iOS `callEntryTask`). */
    var callEntryJob by remember { mutableStateOf<kotlinx.coroutines.Job?>(null) }
    /** 진입에 실패한 상대. 있으면 '다시 시도'를 묻는다(iOS `showCallEntryError`). */
    var callEntryFailed by remember { mutableStateOf<DokiCharacter?>(null) }
    /**
     * 여자친구 바로 걸기가 언어 때문에 멈췄다(상세 `call_locales`). 단계 목록을 거치지 않는 길이라
     * 온 화면 위에 안내를 띄우고, 언어를 바꾸면 [CallLanguageEntry.connect] 로 고른 단계에 그대로 건다.
     */
    var callEntryLanguageBlock by remember { mutableStateOf<CallLanguageEntry?>(null) }
    // 정산된 통화 결과를 닫은 뒤 앱 안 피드백(FeedbackPrompt.kt). 서버가 2회 이상과 재표시 간격을 판단한다.
    var feedbackAsk by remember { mutableStateOf<com.dokilabs.android.data.FeedbackStatus?>(null) }
    var feedbackSending by remember { mutableStateOf(false) }
    var feedbackDeferred by remember { mutableStateOf(false) }
    var feedbackChecking by remember { mutableStateOf(false) }
    // 인도 첫 실행에 힌디어·영어를 한 번 묻는다(LocaleStore.asksIndiaLanguage).
    var askIndiaLanguage by remember { mutableStateOf(LocaleStore.asksIndiaLanguage(context)) }
    fun askFeedbackAfterSettledCall() {
        if (feedbackDeferred || feedbackAsk != null || feedbackChecking || !DokiSession.isMember) return
        feedbackChecking = true
        appScope.launch {
            try {
                // 결과를 닫고 돌아가는 전환이 먼저 끝나게 잠깐 둔다.
                kotlinx.coroutines.delay(2500)
                val status = repository.loadFeedbackStatus() ?: return@launch
                if (status.shouldAsk && !feedbackDeferred) feedbackAsk = status
            } finally {
                feedbackChecking = false
            }
        }
    }

    /*
     * 통화를 걸기 직전에 마이크를 묻는다(iOS `ContentView.beginConnecting`).
     *
     * 통화 화면에 들어간 뒤 물으면 캐릭터가 첫 마디를 하는 도중에 시스템 팝업이 얼굴을 덮는다.
     * 연결 화면으로 넘어가기 **전에** 물어야 회선도 처음부터 마이크를 싣고 열린다 — 회선을 연
     * 뒤에 권한을 받으면 재협상 없이는 마이크를 붙일 수 없다.
     *
     * 거절해도 통화는 막지 않는다. '마이크 없이 시작'으로 글만 쓰는 통화로 들어간다.
     */
    /** 첫 실행 권한 안내를 이 기기에서 이미 봤는가. 봤으면 통화를 걸 때만 마이크를 묻는다. */
    var permissionNoticeShown by remember { mutableStateOf(PermissionNotice.wasShown(context)) }
    var pendingMicrophoneCall by remember { mutableStateOf<(() -> Unit)?>(null) }
    var showMicrophoneEntry by remember { mutableStateOf(false) }
    val microphonePermission = rememberLauncherForActivityResult(
        androidx.activity.result.contract.ActivityResultContracts.RequestPermission(),
    ) { granted ->
        val pending = pendingMicrophoneCall ?: return@rememberLauncherForActivityResult
        if (granted) {
            pendingMicrophoneCall = null
            pending()
        } else {
            // 한 번 거절했거나 '다시 묻지 않음'이면 시스템이 팝업 없이 바로 거절을 준다.
            // iOS 의 .denied 와 같은 자리 — 설정으로 갈지, 글로만 할지 묻는다.
            showMicrophoneEntry = true
        }
    }
    // 다른 화면으로 넘어가면 묻던 것을 버린다. 엉뚱한 화면에서 통화가 열리면 안 된다(iOS onChange(of: screen)).
    LaunchedEffect(screen) {
        pendingMicrophoneCall = null
        showMicrophoneEntry = false
        callEntryLanguageBlock = null
    }

    fun beginConnecting(connect: () -> Unit) {
        if (pendingMicrophoneCall != null) return
        if (ContextCompat.checkSelfPermission(context, android.Manifest.permission.RECORD_AUDIO) ==
            android.content.pm.PackageManager.PERMISSION_GRANTED) {
            connect()
            return
        }
        pendingMicrophoneCall = connect
        appScope.launch {
            // 권한 확인 중에도 이야기 화면을 유지한다. 먼저 닫으면 카드 사진이 드러난다.
            val pending = pendingMicrophoneCall ?: return@launch
            val granted = ContextCompat.checkSelfPermission(context, android.Manifest.permission.RECORD_AUDIO) ==
                android.content.pm.PackageManager.PERMISSION_GRANTED
            if (granted) {
                pendingMicrophoneCall = null
                pending()
            } else {
                microphonePermission.launch(android.Manifest.permission.RECORD_AUDIO)
            }
        }
    }

    /*
     * 통화 진입. 도전 중이면 만날 단계를 고르고, 여자친구면 최근과 다른 단계로 바로 건다
     * (iOS `ContentView.openVideoCall`).
     *
     * 단계는 원래 '넘어야 할 관문'이라 고르는 행위 자체가 도전 선언이었다. 다 넘고 나면
     * 그 의미가 사라지고 '오늘 어디서 만날까'만 남는데, 그걸 매번 통화 전에 묻는 건 사귀는
     * 사이에 어울리지 않는다. 마음이 바뀌면 통화하다 바꾼다(통화 화면의 갈아입기).
     */
    fun openVideoCall(character: DokiCharacter) {
        if (interceptLocked(character)) return
        val source = screen
        callEntryJob?.cancel()
        callEntryJob = null
        callEntryFailed = null
        callEntryLanguageBlock = null
        // 이전 통화의 회선이 남아 있으면 접고 새로 만든다.
        voiceSession.close()
        voiceSession = CallVoices.create(context, appScope)
        // 앞 통화에서 곧장 이어 거는 경우(통화·연결 화면)에는 앞 통화가 기억해 둔 자리를 유지한다.
        if (source !is AppScreen.VideoCall && source !is AppScreen.CallConnecting && source !is AppScreen.CallStagePicker) {
            callStageReturn = source
        }
        // 들고 있는 관계 단계가 여자친구 아래로 분명하면 묻지 않고 고르기로 간다.
        // 모르면(null) 서버에 물어서 정한다(iOS `CallEntryPolicy.route`).
        val cached = com.dokilabs.android.data.RelationshipStages.effective(character)
        if (cached != null && !isGirlfriendStage(cached)) {
            screen = AppScreen.CallStagePicker(character)
            return
        }
        callEntryJob = appScope.launch {
            val catalog = repository.fetchStageCatalog(character.id)
            // 기다리는 사이 다른 화면으로 갔으면 이 결과는 버린다. 엉뚱한 화면에서 통화가 뜨면 안 된다.
            if (screen != source) return@launch
            if (catalog == null) {
                callEntryFailed = character
                return@launch
            }
            val stage = maxOf(cached ?: 0, catalog.relationshipStage)
            if (!isGirlfriendStage(stage)) {
                screen = AppScreen.CallStagePicker(character.copy(stage = stage.takeIf { it > 0 } ?: cached))
                return@launch
            }
            val unlocked = catalog.stages.filter { !it.locked }.map { it.index }
            val picked = LastCallStage.pick(context, character.id, unlocked)
                ?.let { index -> catalog.stages.firstOrNull { it.index == index && !it.locked } }
            if (picked == null) {
                callEntryFailed = character
                return@launch
            }
            // 여자친구는 단계 목록을 거쳐 오지 않는다. 통화를 나왔더니 고른 적도 없는 단계 목록이
            // 서 있으면 어디서 굴러온 화면인지 알 수 없다 — 온 자리로 돌려보낸다(iOS 와 같다).
            val connect = {
                beginConnecting {
                    if (source !is AppScreen.VideoCall && source !is AppScreen.CallConnecting) videoCallReturn = source
                    screen = AppScreen.CallConnecting(character.copy(stage = stage), picked, catalog.artwork[picked.index]?.photoUrl)
                }
            }
            // 지금 언어로 통화할 수 없으면 회선을 열지 않는다. 온 화면에서 언어를 바꾸게 하고, 바꾸면 이 단계로 건다.
            val block = callLanguageBlockOf(catalog.callLocales, LocaleStore.get(context))
            if (block != null) {
                callEntryLanguageBlock = CallLanguageEntry(character, block, source, connect)
                return@launch
            }
            connect()
        }
    }

    /** 게스트 세션을 접고 로그인 화면으로 간다. 앱 곳곳의 '로그인' 버튼이 같은 길을 탄다. */
    fun leaveToLogin() {
        DokiSession.update(null)
        sessionPreferences.edit().clear().apply()
        appScope.launch { KakaoLogin.clearSession() }
        screen = AppScreen.Login
    }

    fun openShortsPlayer(shortId: Int?) {
        shortsReturn = screen
        screen = AppScreen.ShortsPlayer(shortId)
    }

    val showsBottomBar = when (screen) {
        AppScreen.Login,
        AppScreen.TermsConsent,
        AppScreen.ProfileSetup,
        is AppScreen.LoginPolicies,
        // 검색은 바를 단다 — iOS 와 같다. 여기서 바가 사라지면 다른 탭으로 가는 길이
        // 뒤로가기 하나뿐이 된다.
        AppScreen.Plans,
        // 충전소는 WebView 를 꽉 채운다(웹 미션 페이지 아래 버튼이 바에 가리지 않게).
        is AppScreen.Offerwall,
        is AppScreen.Profile,
        is AppScreen.ChatRoom,
        AppScreen.Following,
        is AppScreen.CallStagePicker,
        is AppScreen.CallConnecting,
        is AppScreen.VideoCall -> false
        // 홈에서 연 넘겨보기는 바 없이 전체 화면이다(닫기로 홈에 돌아간다).
        AppScreen.Explore -> !homeEnabled
        // 새 쇼츠 재생은 바를 검은 판으로 겹쳐 둔다. 예전 화면은 바 없이 전체 화면이다.
        is AppScreen.ShortsPlayer -> shortsV2
        else -> true
    }
    // 쇼츠 재생도 바를 겹쳐 그린다(검은 판). 재생 화면은 이미 바 높이만큼 바닥을 비워 두고 있다.
    val overlaysBottomBar = (screen == AppScreen.Explore && (homePending || homeData.characters.isNotEmpty())) ||
        (shortsV2 && screen is AppScreen.ShortsPlayer)

    // 홈 배너 `subscription` 을 누르면 MY 로 가서 구독 시트를 연다. MY 가 열린 뒤 한 번 쓰고 지운다.
    var openSubscriptionOnSettings by remember { mutableStateOf(false) }

    fun selectTab(tab: NavTab) {
        // 쇼츠 탭에서 쇼츠 탭을 다시 누르면 맨 위로.
        if (tab == NavTab.Shorts && screen == AppScreen.Shorts) shortsScrollTop += 1
        // 바로 재생: 숏츠 탭은 곧장 재생으로, 재생 중에 한 번 더 누르면 목록으로.
        if (tab == NavTab.Shorts && shortsPlayFirst) {
            shortsReturn = AppScreen.Shorts
            activeTab = NavTab.Shorts
            screen = if (screen is AppScreen.ShortsPlayer || screen == AppScreen.Shorts) AppScreen.Shorts else AppScreen.ShortsPlayer(null)
            return
        }
        // 홈이 켜져 있으면 '탐색하러 가기'(빈 목록 안내 등)는 홈으로 보낸다 — 탐색 탭이 바에 없다.
        val target = if (homeEnabled && tab == NavTab.Explore) NavTab.Home else tab
        activeTab = target
        screen = when (target) {
            NavTab.Home -> AppScreen.Home
            NavTab.Explore -> AppScreen.Explore
            NavTab.Shorts -> AppScreen.Shorts
            NavTab.Chat -> AppScreen.Chat
            NavTab.Profile -> AppScreen.Settings
        }
    }

    /**
     * 홈 배너를 눌렀을 때. 갈 곳은 서버가 정한다(`link.type`). 모르는 종류는 아무것도 하지 않는다 —
     * 서버가 앱보다 먼저 새 종류를 보낼 수 있고, 엉뚱한 화면으로 보내는 것보다 가만히 있는 게 낫다.
     */
    fun openHomeBanner(link: com.dokilabs.android.data.HomeBannerLink) {
        when (link.type) {
            "character" -> {
                val id = link.value ?: return
                val known = homeData.characters.firstOrNull { it.id == id }
                    ?: homeFeed.rows.values.flatten().firstOrNull { it.character.id == id }?.character
                if (known != null) {
                    openProfile(known)
                    return
                }
                val source = screen
                appScope.launch {
                    val loaded = repository.loadCharacter(id) ?: return@launch
                    // 기다리는 사이 다른 화면으로 갔으면 끌고 오지 않는다.
                    if (screen == source) openProfile(loaded)
                }
            }
            "shorts" -> selectTab(NavTab.Shorts)
            "explore" -> screen = AppScreen.Explore
            "subscription" -> {
                // 게스트는 MY 가 로그인 안내라 시트를 열 자리가 없다 — 나중에 엉뚱하게 열리지 않게 표시하지 않는다.
                openSubscriptionOnSettings = DokiSession.isMember
                selectTab(NavTab.Profile)
            }
            "url" -> {
                // 앱 밖 브라우저로 연다. http(s) 만 — 서버 값이라도 intent:// 같은 걸 그대로 열지 않는다.
                val uri = link.value?.let { runCatching { Uri.parse(it) }.getOrNull() } ?: return
                if (uri.scheme?.lowercase() !in setOf("http", "https")) return
                runCatching { context.startActivity(Intent(Intent.ACTION_VIEW, uri)) }
            }
            else -> Unit
        }
    }

    /** 바에 세울 탭. 홈이 켜지면 탐색 자리에 홈이 선다(탐색은 홈의 넘겨보기 버튼으로 연다). */
    val visibleTabs = if (homeEnabled) {
        listOf(NavTab.Home, NavTab.Shorts, NavTab.Chat, NavTab.Profile)
    } else {
        listOf(NavTab.Explore, NavTab.Shorts, NavTab.Chat, NavTab.Profile)
    }
    /*
     * 실행 중에 스위치가 바뀐 경우(앱이 뜰 때 받은 설정이 지난번 값과 다를 때). 탭 자리만 맞춘다 —
     * 프로필·통화 같은 안쪽 화면에 있으면 그대로 두고, 돌아갈 탭만 바뀐다.
     */
    LaunchedEffect(homeEnabled) {
        if (homeEnabled && activeTab == NavTab.Explore) {
            activeTab = NavTab.Home
            if (screen == AppScreen.Explore) screen = AppScreen.Home
        } else if (!homeEnabled && activeTab == NavTab.Home) {
            activeTab = NavTab.Explore
        }
        if (!homeEnabled && screen == AppScreen.Home) screen = AppScreen.Explore
        if (!homeEnabled && noticesReturn == AppScreen.Home) noticesReturn = AppScreen.SettingsDetail
    }

    // 유료 콘텐츠를 사려다 크레딧이 모자랄 때 여는 충전 시트. 예전에는 MY 탭으로 보내기만 해서
    // 거기서 충전 버튼을 다시 찾아야 했고, 보던 숏츠·프로필도 잃었다. 지금 화면 위에 바로 띄운다.
    var showRootTopUp by remember { mutableStateOf(false) }
    if (showRootTopUp && StorePolicy.canTopUp) {
        var topUpMemberId by remember { mutableStateOf<Int?>(null) }
        LaunchedEffect(Unit) { topUpMemberId = repository.loadMemberProfile()?.id }
        com.dokilabs.android.billing.CreditTopUpSheet(
            repository = repository,
            memberId = topUpMemberId,
            onGranted = {},
            onDismiss = { showRootTopUp = false },
        )
    }

    /*
     * 강제 업데이트 게이트 (iOS `ForceUpdateView`). 서버 설정(app.min_version)보다
     * 낮은 버전은 여기서 막는다. 닫기가 없다 — 구버전이 서버와 어긋난 채 돌아다니는 걸
     * 끊는 게 목적이다. 평소에는 min_version 을 낮게 두어 아무도 안 걸린다.
     */
    // 서버 설정은 앱이 뜰 때 한 번 받는다(RemoteConfig). 그 전까지는 지난번에 받아 둔 값이다.
    var remoteConfigReady by remember { mutableStateOf(false) }
    LaunchedEffect(Unit) {
        RemoteConfig.refresh(repository::loadAppConfig)
        remoteConfigReady = true
    }
    val updateRequired = isUpdateRequired()
    if (updateRequired) {
        // Play 에서 설치한 빌드면 전체 화면 업데이트(IMMEDIATE)를 위에 띄운다. 못 띄우거나 닫으면
        // 이 강제 화면이 그대로 남아 Play 스토어로 보낸다.
        LaunchedEffect(Unit) {
            com.dokilabs.android.update.InAppUpdates.check(forceRequired = true, flexibleEnabled = false)
        }
        ForceUpdateScreen()
        return
    }
    // 유연 업데이트 안내는 설정을 받은 뒤, 통화·로그인 흐름이 아닌 조용한 화면에서 한 번만 묻는다.
    val calmForUpdatePrompt = screen !is AppScreen.VideoCall && screen !is AppScreen.CallConnecting &&
        screen !is AppScreen.CallStagePicker && screen != AppScreen.Login && screen != AppScreen.TermsConsent &&
        screen != AppScreen.ProfileSetup && screen !is AppScreen.LoginPolicies
    LaunchedEffect(remoteConfigReady, calmForUpdatePrompt) {
        if (remoteConfigReady && calmForUpdatePrompt) {
            com.dokilabs.android.update.InAppUpdates.check(
                forceRequired = false,
                flexibleEnabled = RemoteConfig.current.inAppUpdateEnabled,
            )
        }
    }

    val morningCall by MorningCallInbox.pending.collectAsState()
    val sessionGeneration by DokiSession.changes.collectAsState()
    LaunchedEffect(morningCall, sessionGeneration) {
        if (morningCall != null && !DokiSession.isMember) screen = AppScreen.Login
    }
    // 결제만 되고 지급·소비가 안 된 Play 구매를 앱 시작·로그인 때 서버에 다시 보낸다.
    LaunchedEffect(sessionGeneration) {
        if (!DokiSession.isMember && DokiSession.accessToken != null) {
            repository.restorePreferredLocale(LocaleStore.get(context), isGuest = true)
        }
        if (DokiConfig.PAYMENTS_ENABLED && DokiSession.isMember) {
            com.dokilabs.android.billing.PlayBillingManager.init(context)
            com.dokilabs.android.billing.PlayBillingManager.recoverUnconsumed()
            try { com.dokilabs.android.billing.PlayBillingManager.recoverSubscriptions() }
            catch (cancelled: kotlinx.coroutines.CancellationException) { throw cancelled }
            catch (_: Exception) { /* 다음 앱 실행 또는 구매 복원에서 재시도한다. */ }
        }
    }
    // 해외 성인 잠금 — 본인인증 대신 "18세 이상" 확인만 묻는다(IdentityVerificationFlow.open).
    if (IdentityVerificationFlow.selfDeclarePending) {
        var declaring by remember { mutableStateOf(false) }
        fun close() { IdentityVerificationFlow.selfDeclarePending = false }
        AlertDialog(
            onDismissRequest = { if (!declaring) close() },
            title = { Text(LocaleStore.text("18세 이상인가요?", "Are you 18 or older?")) },
            text = { Text(LocaleStore.text("이 콘텐츠는 18세 이상만 볼 수 있어요.", "This content is only for ages 18 and up.")) },
            confirmButton = {
                TextButton(enabled = !declaring, onClick = {
                    declaring = true
                    appScope.launch {
                        val result = repository.selfDeclareAdult()
                        declaring = false
                        close()
                        val failure = result.exceptionOrNull()?.message.orEmpty()
                        when {
                            result.isSuccess && result.getOrNull() == null -> {
                                IdentityVerificationFlow.markVerified()
                                android.widget.Toast.makeText(context, LocaleStore.text("이제 볼 수 있어요", "You're all set"), android.widget.Toast.LENGTH_SHORT).show()
                            }
                            // 국내 접속이면 서버가 본인인증으로 돌려보낸다.
                            "IDENTITY_VERIFICATION_REQUIRED" in failure -> IdentityVerificationFlow.startIdentityVerification(context)
                            "ADULT_REQUIRED" in failure -> android.widget.Toast.makeText(
                                context,
                                LocaleStore.text("18세 미만은 볼 수 없어요. 프로필의 생년월일을 확인해 주세요.", "You must be 18 or older. Please check the birth date in your profile."),
                                android.widget.Toast.LENGTH_LONG,
                            ).show()
                            "REGION_RESTRICTED" in failure -> android.widget.Toast.makeText(
                                context,
                                LocaleStore.text("이 지역에서는 이용할 수 없어요.", "This isn't available in your region."),
                                android.widget.Toast.LENGTH_SHORT,
                            ).show()
                            else -> android.widget.Toast.makeText(
                                context,
                                LocaleStore.text("확인하지 못했어요. 잠시 후 다시 시도해 주세요.", "Couldn't confirm. Please try again shortly."),
                                android.widget.Toast.LENGTH_SHORT,
                            ).show()
                        }
                    }
                }) { Text(LocaleStore.text("네, 18세 이상이에요", "Yes, I'm 18+")) }
            },
            dismissButton = {
                TextButton(enabled = !declaring, onClick = { close() }) { Text(LocaleStore.text("아니요", "No")) }
            },
        )
    }
    // 본인인증 잠금 안내(잠긴 캐릭터·숏츠·게시글을 눌렀거나 서버가 403 으로 막았을 때).
    ContentLock.pending?.let { prompt ->
        ContentLockSheet(
            prompt = prompt,
            onVerify = {
                ContentLock.dismiss()
                openIdentityVerification(context)
            },
            onDismiss = { ContentLock.dismiss() },
        )
    }
    val morningBearer = DokiSession.accessToken.takeIf { DokiSession.isMember }
    morningCall?.takeIf {
        morningBearer != null && screen !in setOf(AppScreen.Login, AppScreen.TermsConsent, AppScreen.ProfileSetup) &&
            screen !is AppScreen.LoginPolicies && screen !is AppScreen.VideoCall && screen !is AppScreen.CallConnecting
    }?.let { incoming ->
        key(incoming.occurrenceId, sessionGeneration) {
            MorningCallIncomingDialog(incoming, morningBearer!!,
                onAccepted = { character, callId ->
                    voiceSession.close()
                    val session = CallVoices.create(context, appScope)
                    voiceSession = session
                    try {
                        check(session.connect())
                        check(DokiSession.isMember && DokiSession.accessToken == morningBearer)
                        videoCallReturn = AppScreen.Chat
                        screen = AppScreen.VideoCall(character, null, callId)
                        MorningCallInbox.finish(incoming.occurrenceId)
                    } catch (failure: Exception) { session.close(); throw failure }
                },
                onClose = { MorningCallInbox.finish(incoming.occurrenceId) },
                autoAccept = remember { MorningCallInbox.takeAnswer(incoming.occurrenceId) },
            )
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
                AppScreen.TermsConsent -> TermsConsentScreen(
                    documents = consentDocuments,
                    loadFailed = consentLoadFailed,
                    isSaving = consentSaving,
                    saveFailed = consentSaveFailed,
                    checking = consentChecking,
                    checkFailed = consentCheckFailed,
                    onRetry = {
                        consentLoadFailed = false
                        appScope.launch {
                            consentDocuments = repository.loadTerms()
                            consentLoadFailed = consentDocuments.isEmpty()
                        }
                    },
                    onRetryCheck = {
                        if (!consentChecking) appScope.launch {
                            consentCheckFailed = false
                            if (consentDocuments.isEmpty()) {
                                consentLoadFailed = false
                                consentDocuments = repository.loadTerms()
                                consentLoadFailed = consentDocuments.isEmpty()
                            }
                            // 프로필·버전·동의 기록을 처음부터 다시 본다.
                            routeAfterSignIn()
                        }
                    },
                    onAgree = { marketing ->
                        if (!consentSaving) appScope.launch {
                            consentSaving = true
                            consentSaveFailed = false
                            val saved = repository.acceptConsent(pendingConsentVersion, marketing)
                            consentSaving = false
                            if (!saved) {
                                consentSaveFailed = true
                                return@launch
                            }
                            consentStore.save(pendingConsentMemberId, pendingConsentVersion, marketing)
                            if (pendingProfileSetup) {
                                // 동의는 끝났지만 닉네임이 없다 — 프로필을 받고서 들여보낸다(iOS 와 같은 순서).
                                screen = AppScreen.ProfileSetup
                            } else {
                                screen = firstScreen
                                activeTab = firstTab
                                // 동의를 거쳐 들어오는 길도 같다 — 여기가 첫 로그인의 주된 경로다.
                                reloadHome()
                            }
                        }
                    },
                )

                AppScreen.ProfileSetup -> ProfileSetupScreen(
                    repository = repository,
                    onDone = {
                        pendingProfileSetup = false
                        if (pendingConsentMemberId > 0 && pendingConsentVersion > 0) {
                            screen = AppScreen.TermsConsent
                        } else {
                            screen = firstScreen
                            activeTab = firstTab
                            appScope.launch { reloadHome() }
                        }
                    },
                )

                AppScreen.Login -> LoginScreen(
                    repository = repository,
                    onSignedIn = { appScope.launch { completeMemberSignIn() } },
                    onGuest = {
                        sessionPreferences.edit().putBoolean("guest", true).apply()
                        screen = firstScreen
                        activeTab = firstTab
                    },
                    onPolicies = { key -> screen = AppScreen.LoginPolicies(key) },
                )
                is AppScreen.LoginPolicies -> TermsPoliciesScreen(
                    repository = repository,
                    onBack = { screen = AppScreen.Login },
                    initialDocumentKey = current.documentKey,
                )

                AppScreen.Home -> HomeScreen(
                    state = homeFeed,
                    repository = repository,
                    knownCharacters = homeData.characters,
                    // MY 탭 잔액 칩과 같은 조건 — 크레딧을 팔지 않는 빌드(Play 심사)에는 잔액을 보이지 않는다.
                    showsCredits = StorePolicy.sellsDigitalGoods && DokiSession.isMember,
                    onCredits = if (StorePolicy.canTopUp) ({ showRootTopUp = true }) else null,
                    onNotices = {
                        noticesReturn = AppScreen.Home
                        screen = AppScreen.Notices
                    },
                    onCharacter = ::openProfile,
                    onBanner = ::openHomeBanner,
                    onSwipe = { screen = AppScreen.Explore },
                )

                AppScreen.Explore -> Box(Modifier.fillMaxSize()) { ExploreScreen(
                    repository = repository,
                    // 앞에 세울 캐릭터는 서버 설정(`explore.preferred_order`)이 정한다. 나머지는 서버 순서.
                    // 본인인증 뒤 새로 열린 캐릭터는 그보다도 앞에 선다(NEW, 처음 열어 볼 때까지).
                    characters = remember(homeData.characters, RemoteConfig.current, frontNewIds) {
                        ContentLock.frontNew(
                            applyPreferredOrder(homeData.characters, RemoteConfig.current.explorePreferredOrder) { it.id },
                            frontNewIds,
                        )
                    },
                    posts = homeData.posts,
                    loading = homePending,
                    loadFailed = homeData.exploreLoadFailed,
                    onRetry = { appScope.launch { reloadHome() } },
                    index = exploreIndex,
                    onIndexChange = { exploreIndex = it },
                    onProfile = ::openProfile,
                    onChat = ::openChat,
                    onVideoCall = ::openVideoCall,
                    // 홈에서 연 전체 화면에는 바가 없으니 아래 글자를 바 높이만큼 띄우지 않는다.
                    bottomInset = if (homeEnabled) 24.dp else 88.dp,
                )
                    if (homeEnabled) {
                        // 홈에서 연 넘겨보기. 바가 없으니 닫기로 홈에 돌아간다(시안 E5).
                        IconButton(
                            onClick = { screen = AppScreen.Home },
                            modifier = Modifier
                                .align(Alignment.TopStart)
                                .statusBarsPadding()
                                .padding(start = 10.dp, top = 8.dp)
                                .size(40.dp)
                                .clip(CircleShape)
                                .background(Color.Black.copy(alpha = 0.4f)),
                        ) {
                            Icon(Icons.Default.Close, LocaleStore.text("닫기", "Close"), tint = Color.White, modifier = Modifier.size(24.dp))
                        }
                    }
                }


                AppScreen.Shorts -> ShortsGridScreen(
                    restoreIndex = shortsGridIndex,
                    restoreOffset = shortsGridOffset,
                    onLoadMore = { appScope.async { runCatching {
                        val more = repository.loadMoreShorts(homeData.characters)
                        if (more.isNotEmpty()) {
                            // 같은 편이 두 번 들어오지 않게 id 로 거른다.
                            val known = homeData.shorts.map { it.id }.toSet()
                            homeData = homeData.copy(
                                shorts = homeData.shorts + more.filterNot { it.id in known },
                            )
                        }
                        // 받은 편 수가 아니라 서버의 다음 장 유무로 끝을 판단한다(iOS hasMore).
                        more.isNotEmpty() || repository.hasMoreShorts()
                    } }.await().getOrThrow() },
                    shorts = homeData.shorts,
                    loading = homePending,
                    onPlayShort = { id, index, offset ->
                        shortsGridIndex = index
                        shortsGridOffset = offset
                        openShortsPlayer(id)
                    },
                    guestLimited = homeData.shortsGuestLimited && !DokiSession.isMember,
                    onLogin = {
                        DokiSession.update(null)
                        sessionPreferences.edit().clear().apply()
                        appScope.launch { KakaoLogin.clearSession() }
                        screen = AppScreen.Login
                    },
                    selectedCharacterId = shortsCharacter,
                    onSelectCharacter = { shortsCharacter = it },
                    playFirst = shortsPlayFirst,
                    selectedCategory = shortsCategory,
                    categoryItems = shortsCategoryItems,
                    onSelectCategory = { key ->
                        shortsCategory = key
                        shortsCategoryItems = null
                        if (key != null) appScope.launch {
                            val loaded = repository.loadShortsInCategory(key, homeData.characters)
                            if (shortsCategory == key) shortsCategoryItems = loaded ?: emptyList()
                        }
                    },
                    playingId = shortsLastPlayed,
                    onRefresh = { reloadHome() },
                    onVideoCall = ::openVideoCall,
                    onProfile = ::openProfile,
                    onLikeChanged = { id, liked ->
                        homeData = homeData.copy(shorts = homeData.shorts.map { if (it.id == id) it.copy(liked = liked) else it })
                    },
                    repository = repository,
                    scrollToTop = shortsScrollTop,
                )

                is AppScreen.ShortsPlayer -> ShortsPlayerScreen(
                    repository = repository,
                    // 목록은 격자 순서 그대로 넘기고 누른 편의 자리에서 시작한다(iOS `startItemID`).
                    // 예전에는 누른 편을 맨 앞으로 끌어와서, 다음으로 넘기면 격자의 다음 칸이
                    // 아니라 0번 편이 나왔다. 목록에서 캐릭터를 골랐으면 그 캐릭터 편 안에서만 넘긴다.
                    shorts = (shortsCategoryItems?.takeIf { shortsPlayFirst && shortsCategory != null }
                        ?: homeData.shorts.filter { shortsCharacter == null || it.character.id == shortsCharacter })
                        .ifEmpty { homeData.shorts },
                    startId = current.startId,
                    loading = homePending,
                    playFirst = shortsPlayFirst,
                    onPlaying = { shortsLastPlayed = it },
                    // 세로로 넘겨 볼 때도 격자와 같은 커서 페이지네이션으로 다음 장을 이어 붙인다.
                    // (iOS ShortsView.loadMore 와 같은 규칙 — 게스트는 서버가 이미 잘라 줬으니 부르지 않는다.)
                    onLoadMore = { appScope.async { runCatching {
                        val more = repository.loadMoreShorts(homeData.characters)
                        if (more.isNotEmpty()) {
                            val known = homeData.shorts.map { it.id }.toSet()
                            homeData = homeData.copy(
                                shorts = homeData.shorts + more.filterNot { it.id in known },
                            )
                        }
                        // 받은 편 수가 아니라 서버의 다음 장 유무로 끝을 판단한다(iOS hasMore).
                        more.isNotEmpty() || repository.hasMoreShorts()
                    } }.await().getOrThrow() },
                    guestLimited = homeData.shortsGuestLimited && !DokiSession.isMember,
                    // 산 편을 다시 받은 값. 격자와 다음 재생에도 원본이 열리도록 홈 목록에 적는다.
                    onItemUpdated = { fresh ->
                        homeData = homeData.copy(shorts = homeData.shorts.map { if (it.id == fresh.id) fresh.copy(character = it.character) else it })
                    },
                    onRecharge = { showRootTopUp = true },
                    onBack = { screen = shortsReturn },
                    onProfile = ::openProfile,
                    onVideoCall = ::openVideoCall,
                    onSignOut = {
                        DokiSession.update(null)
                        sessionPreferences.edit().clear().apply()
                        appScope.launch { KakaoLogin.clearSession() }
                        screen = AppScreen.Login
                    },
                )

                AppScreen.Chat -> ChatListScreen(
                    repository = repository,
                    characters = homeData.characters,
                    cachedRows = homeData.chatRows,
                    // 탭이 새로 받은 목록을 홈에도 적어 둔다. 다른 화면이 낡은 단계를 보지 않게.
                    onRowsLoaded = { loaded -> homeData = homeData.copy(chatRows = loaded) },
                    onExplore = { selectTab(NavTab.Explore) },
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
                    onExplore = { selectTab(NavTab.Explore) },
                    onViewAllFollowing = { screen = AppScreen.Following },
                    onViewAllShorts = {
                        activeTab = NavTab.Shorts
                        screen = AppScreen.Shorts
                    },
                    onPlayShort = ::openShortsPlayer,
                    onOpenPlans = { Track.openPlans("settings"); screen = AppScreen.Plans },
                    onOpenMorningCall = { screen = AppScreen.MorningCall },
                    onOpenSupport = { screen = AppScreen.Support },
                    onOpenSettings = { screen = AppScreen.SettingsDetail },
                    onOpenPaymentHistory = { screen = AppScreen.PaymentHistory },
                    onOpenOfferwall = { providers -> screen = AppScreen.Offerwall(providers) },
                    openSubscriptionOnStart = openSubscriptionOnSettings,
                    onSubscriptionOpened = { openSubscriptionOnSettings = false },
                    isGuest = sessionPreferences.getBoolean("guest", false),
                    onLogin = {
                        DokiSession.update(null)
                        sessionPreferences.edit().clear().apply()
                        appScope.launch { KakaoLogin.clearSession() }
                        screen = AppScreen.Login
                    },
                )

                AppScreen.PaymentHistory -> PaymentHistoryScreen(
                    repository = repository,
                    onBack = { screen = AppScreen.Settings },
                )

                is AppScreen.Offerwall -> OfferwallScreen(
                    repository = repository,
                    providers = current.providers,
                    onClose = { lastBalance ->
                        screen = AppScreen.Settings
                        // 떠나는 순간 화면의 코루틴은 취소된다. 잔액은 앱 범위에서 한 번 더 읽고, 늘었으면 알린다.
                        // MY 는 다시 그려지며 /members/me 를 스스로 읽으므로 칩은 따로 고칠 것이 없다.
                        appScope.launch {
                            val balance = repository.loadMemberProfile()?.creditBalance
                            showOfferwallEarned(context, com.dokilabs.android.data.Offerwall.earnedCredits(lastBalance, balance))
                        }
                    },
                )

                AppScreen.Following -> FollowingScreen(
                    onExplore = { selectTab(NavTab.Explore) },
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
                    onOpenNotices = { noticesReturn = AppScreen.SettingsDetail; screen = AppScreen.Notices },
                    onOpenAppInfo = { screen = AppScreen.AppInfo },
                    onOpenPolicies = { policyDocumentKey = null; screen = AppScreen.TermsPolicies },
                    onOpenPrivacy = { policyDocumentKey = "privacy_policy"; screen = AppScreen.TermsPolicies },
                    onOpenSupport = { screen = AppScreen.Support },
                    isGuest = sessionPreferences.getBoolean("guest", false),
                    onSignOut = {
                        DokiSession.update(null)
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
                        DokiSession.update(null)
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
                    onBack = { screen = noticesReturn },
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
                    initialDocumentKey = policyDocumentKey,
                    onBack = { screen = AppScreen.SettingsDetail },
                )
                AppScreen.Plans -> PlansScreen(onBack = { screen = AppScreen.Settings })
                AppScreen.MorningCall -> MorningCallScreen(repository = repository, characters = homeData.characters, onBack = { screen = AppScreen.Settings }, onExplore = { selectTab(NavTab.Explore) })
                is AppScreen.Profile -> ProfileScreen(
                    repository = repository,
                    character = current.character,
                    posts = homeData.posts.filter { it.characterId == current.character.id },
                    onBack = { screen = previousScreen },
                    onChat = { openChat(current.character) },
                    onVideoCall = { openVideoCall(current.character) },
                    onPlayShort = ::openShortsPlayer,
                    onLogin = ::leaveToLogin,
                    onRecharge = { showRootTopUp = true },
                )

                is AppScreen.ChatRoom -> ChatRoomScreen(
                    character = current.character,
                    repository = repository,
                    onBack = { screen = previousScreen },
                    onVideoCall = { openVideoCall(current.character) },
                )

                is AppScreen.CallStagePicker -> CallStagePickerScreen(
                    character = current.character,
                    repository = repository,
                    transition = current.transition,
                    startRequestPending = pendingMicrophoneCall != null,
                    onCancelStart = { pendingMicrophoneCall = null; showMicrophoneEntry = false },
                    onBack = { screen = callStageReturn },
                    onTransitionFinished = {
                        if (screen == current) screen = AppScreen.CallStagePicker(current.character)
                    },
                    onStart = { stage, stagePhoto ->
                        beginConnecting {
                            videoCallReturn = AppScreen.CallStagePicker(current.character)
                            // 통화를 나오며 회선을 접었으면(onBack) 새로 연다. 닫힌 회선을 그대로 넘기면
                            // 다시 들어온 통화부터 소리가 나지 않는다.
                            if (voiceSession.isClosed) voiceSession = CallVoices.create(context, appScope)
                            screen = AppScreen.CallConnecting(current.character, stage, stagePhoto)
                        }
                    },
                    onSwitchCallLanguage = { code -> switchCallLanguage(context, repository, appScope, code) },
                )

                is AppScreen.CallConnecting -> CallConnectingScreen(
                    character = current.character,
                    stage = current.stage,
                    stagePhotoUrl = current.stagePhotoUrl,
                    voice = voiceSession,
                    repository = repository,
                    onConnected = { photo -> screen = AppScreen.VideoCall(current.character, current.stage, stagePhotoUrl = photo) },
                    // 연결을 취소하면 통화를 나온 것과 같은 자리로 간다(iOS 와 같다). 예전에는 무조건
                    // 단계 선택으로 보냈는데, 그 화면을 거치지 않고 들어온 경우(여자친구 바로 걸기)에는
                    // 고른 적 없는 목록이 서 있었다.
                    onCancel = {
                        voiceSession.close()
                        screen = videoCallReturn
                    },
                )

                is AppScreen.VideoCall -> VideoCallScreen(
                    character = current.character,
                    stage = current.stage,
                    initialCallId = current.initialCallId,
                    stagePhotoUrl = current.stagePhotoUrl,
                    repository = repository,
                    voice = voiceSession,
                    onBack = {
                        // 통화를 나가면 회선을 접는다. 안 접으면 게이트웨이 인스턴스가
                        // 유예 시간(1분) 동안 잡혀 있어서, 연달아 걸면 자리가 없다.
                        voiceSession.close()
                        screen = videoCallReturn
                    },
                    onProfile = {
                        voiceSession.close()
                        // 통화를 끝내고 가는 길이라, 프로필에서 뒤로 가면 통화가 아니라 원래 화면으로
                        // 돌아간다. 프로필에서 바로 걸었던 통화면 그 프로필의 원래 부모를 그대로 쓴다 —
                        // 자기 자신을 뒤로 두면 뒤로가기가 멈춘다(iOS `openProfileAfterCall`).
                        val profileParent = previousScreen.takeUnless { it is AppScreen.Profile } ?: firstScreen
                        if (callStageReturn is AppScreen.Profile) callStageReturn = profileParent
                        previousScreen = if (videoCallReturn is AppScreen.Profile) profileParent else videoCallReturn
                        screen = AppScreen.Profile(current.character)
                    },
                    onLogin = {
                        voiceSession.close()
                        leaveToLogin()
                    },
                    onRetryStage = { next ->
                        // 새 판이니 회선도 새로 연다 — clientId 가 같으면 이전 통화의
                        // 음성이 섞인다.
                        voiceSession.close() // 앞 판의 회선이 열린 채 남지 않게 접는다
                        voiceSession = CallVoices.create(context, appScope)
                        screen = AppScreen.CallConnecting(current.character, next)
                    },
                    onStageCleared = { completed, next, relationshipStage ->
                        voiceSession.close()
                        screen = AppScreen.CallStagePicker(
                            current.character.copy(stage = relationshipStage),
                            StageUnlockTransition(completed, next.index),
                        )
                        askFeedbackAfterSettledCall()
                    },
                    onResultClose = { relationshipStage ->
                        // 클리어하고 판정이 끝난 결과에서만 불린다.
                        voiceSession.close()
                        screen = AppScreen.CallStagePicker(current.character.copy(stage = relationshipStage))
                        askFeedbackAfterSettledCall()
                    },
                    onFailedResultClose = {
                        voiceSession.close()
                        screen = videoCallReturn
                        askFeedbackAfterSettledCall()
                    },
                )
            }
        }

        if (!overlaysBottomBar) {
            CustomBottomBar(
                activeTab,
                showsBottomBar,
                onSelect = ::selectTab,
                tabs = visibleTabs,
                // 홈은 어두운 바탕이라 바도 검은 판으로 잇는다(시안 G1).
                dark = screen == AppScreen.Home && ThemeStore.isDark,
                // 쇼츠 목록은 검은 바탕이라 바도 검은 판.
                darkPlate = shortsV2 && screen == AppScreen.Shorts && !(shortsPlayFirst && !ThemeStore.isDark),
            )
        }
        if (askIndiaLanguage) {
            fun pick(code: String?) {
                LocaleStore.markIndiaLanguageAsked(context)
                askIndiaLanguage = false
                if (code == null) return
                val intentVersion = repository.recordLocaleSelection(code)
                LocaleStore.set(context, code)
                val guest = sessionPreferences.getBoolean("guest", false)
                appScope.launch { repository.updatePreferredLocale(code, guest, intentVersion) }
            }
            AlertDialog(
                onDismissRequest = { pick(null) },
                title = { Text("भाषा चुनें · Choose your language") },
                text = {
                    Column {
                        listOf("hi-IN" to "हिन्दी", "en-US" to "English").forEach { (code, label) ->
                            Text(label, modifier = Modifier.fillMaxWidth().clickable { pick(code) }.padding(vertical = 14.dp))
                        }
                    }
                },
                confirmButton = {},
            )
        }
        feedbackAsk?.let { status ->
            FeedbackDialog(
                status = status,
                sending = feedbackSending,
                onSend = { rating, comment ->
                    feedbackSending = true
                    appScope.launch {
                        val claim = repository.submitFeedback(rating, comment)
                        feedbackSending = false
                        feedbackAsk = null
                        if (claim == null) {
                            android.widget.Toast.makeText(
                                context,
                                LocaleStore.text("의견을 보내지 못했어요. 잠시 후 다시 시도해 주세요.", "Couldn't send your feedback. Please try again shortly."),
                                android.widget.Toast.LENGTH_SHORT,
                            ).show()
                            return@launch
                        }
                        android.widget.Toast.makeText(
                            context,
                            if (claim.granted > 0) {
                                LocaleStore.text("고마워요! +{n} 크레딧", "Thank you! +{n} credits").replace("{n}", claim.granted.toString())
                            } else {
                                LocaleStore.text("의견 고마워요!", "Thanks for your feedback!")
                            },
                            android.widget.Toast.LENGTH_SHORT,
                        ).show()
                        // 보상과 무관하게, 만족한 사람에게만 Play 공식 리뷰 창을 띄운다.
                        if (com.dokilabs.android.data.FeedbackClaim.asksStoreReview(rating)) StoreReview.request(context)
                    }
                },
                onLater = {
                    // 이번 실행에서는 다시 안 묻고, 서버는 며칠 뒤·최대 세 번까지만 다시 묻는다.
                    feedbackDeferred = true
                    feedbackAsk = null
                    appScope.launch { repository.dismissFeedback() }
                },
            )
        }
        callEntryLanguageBlock?.let { entry ->
            CallLanguageDialog(
                characterName = entry.character.name,
                block = entry.block,
                onSwitch = { code ->
                    callEntryLanguageBlock = null
                    // 안내를 띄운 사이 다른 화면으로 갔으면 걸지 않는다. 엉뚱한 화면에서 통화가 뜨면 안 된다.
                    if (screen == entry.source) {
                        switchCallLanguage(context, repository, appScope, code)
                        entry.connect()
                    }
                },
                onLeave = { callEntryLanguageBlock = null },
                onDismissRequest = { callEntryLanguageBlock = null },
            )
        }
        callEntryFailed?.let { failed ->
            AlertDialog(
                onDismissRequest = { callEntryFailed = null },
                title = { Text(LocaleStore.text("통화를 준비하지 못했어요", "Couldn't prepare the call")) },
                text = { Text(LocaleStore.text("서버에서 스테이지 정보를 다시 불러와 주세요.", "Please reload the stage info from the server.")) },
                confirmButton = {
                    Button(onClick = {
                        callEntryFailed = null
                        openVideoCall(failed)
                    }) { Text(LocaleStore.text("다시 시도", "Retry")) }
                },
                dismissButton = {
                    OutlinedButton(onClick = { callEntryFailed = null }) { Text(LocaleStore.text("닫기", "Close")) }
                },
            )
        }
        // 마이크를 거절한 채 통화를 걸었다(iOS "마이크를 사용할까요?"). 설정으로 가거나, 글로만 통화한다.
        if (showMicrophoneEntry) {
            AlertDialog(
                onDismissRequest = {
                    showMicrophoneEntry = false
                    pendingMicrophoneCall = null
                },
                title = { Text(LocaleStore.text("마이크를 사용할까요?", "Use your microphone?")) },
                text = {
                    Text(LocaleStore.text(
                        "음성으로 대화하려면 설정에서 마이크 접근을 허용해 주세요. 마이크 없이 텍스트로도 통화할 수 있어요.",
                        "Allow microphone access in Settings to speak. You can also start with text.",
                    ))
                },
                confirmButton = {
                    Column(horizontalAlignment = Alignment.End) {
                        TextButton(onClick = {
                            showMicrophoneEntry = false
                            pendingMicrophoneCall = null
                            openAppSettings(context)
                        }) { Text(LocaleStore.text("설정으로 이동", "Open Settings")) }
                        TextButton(onClick = {
                            showMicrophoneEntry = false
                            val pending = pendingMicrophoneCall
                            pendingMicrophoneCall = null
                            pending?.invoke()
                        }) { Text(LocaleStore.text("마이크 없이 시작", "Start without microphone")) }
                        TextButton(onClick = {
                            showMicrophoneEntry = false
                            pendingMicrophoneCall = null
                        }) { Text(LocaleStore.text("취소", "Cancel")) }
                    }
                },
            )
        }
        }
        if (overlaysBottomBar) {
            CustomBottomBar(
                activeTab = activeTab,
                isVisible = showsBottomBar,
                onSelect = ::selectTab,
                tabs = visibleTabs,
                floating = true,
                darkPlate = shortsV2 && screen is AppScreen.ShortsPlayer,
                modifier = Modifier.align(Alignment.BottomCenter),
            )
        }
        // 유연 업데이트를 다 받았다 — 통화 중이 아닐 때 위쪽에 작게 알리고, 누르면 설치·재시작한다.
        if (com.dokilabs.android.update.InAppUpdates.downloaded && calmForUpdatePrompt) {
            UpdateReadyBanner(
                onRestart = { com.dokilabs.android.update.InAppUpdates.completeUpdate() },
                modifier = Modifier.align(Alignment.TopCenter),
            )
        }
        // 앱을 처음 연 순간(로그인 전 포함) 하단 시트로 용도만 안내한다.
        // 모닝콜로 바로 통화에 들어온 경우엔 통화를 가리지 않고, 끝난 뒤에 띄운다.
        if (!permissionNoticeShown && permissionNoticeAllowed(screen)) {
            PermissionNoticeScreen(onFinish = {
                PermissionNotice.markShown(context)
                permissionNoticeShown = true
            })
        }
    }
}

@OptIn(ExperimentalLayoutApi::class)
@Composable
private fun LoginScreen(
    repository: DokiRepository,
    onGuest: () -> Unit,
    onPolicies: (String?) -> Unit,
    onSignedIn: () -> Unit,
) {
    val context = LocalContext.current
    fun t(ko: String, en: String) = LocaleStore.text(ko, en)
    var loginError by remember { mutableStateOf<String?>(null) }
    var signingIn by remember { mutableStateOf(false) }
    /** 게스트로 들어가기 전 연령 확인. 아니요면 막는다. */
    var guestAgeAsk by remember { mutableStateOf(false) }
    var guestAgeBlocked by remember { mutableStateOf(false) }
    val scope = rememberCoroutineScope()
    LaunchedEffect(Unit) {
        if (DokiSession.isMember) {
            DokiSession.restored = false
            signingIn = true
            onSignedIn()
        }
    }
    loginError?.let { message ->
        AlertDialog(
            onDismissRequest = { loginError = null },
            title = { Text(t("로그인하지 못했어요", "Sign-in failed")) },
            text = { Text(message) },
            confirmButton = { Button(onClick = { loginError = null }) { Text(t("확인", "OK")) } },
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
        BoxWithConstraints(Modifier.fillMaxSize().statusBarsPadding().navigationBarsPadding()) {
        Column(
            modifier = Modifier.fillMaxWidth().verticalScroll(rememberScrollState())
                .heightIn(min = maxHeight).padding(horizontal = 24.dp),
            verticalArrangement = Arrangement.Bottom,
            horizontalAlignment = Alignment.CenterHorizontally,
        ) {
            // 스토어 등록명은 "핑 PING". 런처 이름(AndroidManifest label)과 여기가 같아야
            // 설치한 앱을 열었을 때 다른 앱처럼 보이지 않는다. 패키지명(com.dokilabs.android)은
            // 바꿀 수 없다 — 이미 Play 에 올라간 앱의 신원이다.
            Text("PING", color = Color.White, fontSize = 40.sp, fontWeight = FontWeight.Bold)
            Text(
                t("AI 캐릭터와 나누는\n오늘의 특별한 순간", "A special moment today\nwith an AI character"),
                color = Color.White.copy(alpha = 0.9f),
                fontSize = 16.sp,
                lineHeight = 21.sp,
                textAlign = TextAlign.Center,
                modifier = Modifier.padding(top = 10.dp, bottom = 36.dp),
            )
            Column(verticalArrangement = Arrangement.spacedBy(12.dp)) {
                SocialButton(t("카카오로 계속하기", "Continue with Kakao"), R.drawable.ic_auth_kakao, DokiColors.KakaoYellow, Color.Black.copy(alpha = 0.85f)) {
                    if (signingIn) return@SocialButton
                    signingIn = true
                    scope.launch {
                        when (val result = KakaoLogin.login(context)) {
                            is KakaoLogin.Result.Success ->
                                if (repository.signInWithKakao(result.accessToken)) {
                                    onSignedIn()
                                } else {
                                    loginError = LocaleStore.text("로그인에 실패했습니다. 잠시 후 다시 시도해 주세요.", "Sign-in failed. Please try again shortly.")
                                }
                            // 사용자가 그만둔 것이라 알림을 띄우지 않는다. 취소했는데 오류가
                            // 뜨면 자기가 뭘 잘못한 줄 안다.
                            KakaoLogin.Result.Cancelled -> Unit
                            is KakaoLogin.Result.Failed -> loginError = result.message
                        }
                        signingIn = false
                    }
                }
                SocialButton(t("Google로 계속하기", "Continue with Google"), R.drawable.ic_auth_google, Color.White, Color.Black.copy(alpha = 0.82f)) {
                    if (signingIn) return@SocialButton
                    signingIn = true
                    scope.launch {
                        when (val result = GoogleLogin.login(context)) {
                            is GoogleLogin.Result.Success ->
                                if (repository.signInWithGoogle(result.idToken)) {
                                    onSignedIn()
                                } else {
                                    loginError = LocaleStore.text("로그인에 실패했습니다. 잠시 후 다시 시도해 주세요.", "Sign-in failed. Please try again shortly.")
                                }
                            GoogleLogin.Result.Cancelled -> Unit
                            is GoogleLogin.Result.Failed -> loginError = result.message
                        }
                        signingIn = false
                    }
                }
                // Apple 로그인은 뺐다.
                //
                // Sign in with Apple 은 **App Store** 요구사항이지 Play 요구사항이 아니다.
                // 안드로이드에는 구현이 없어서 누르면 "키가 연결되면 됩니다"라는 개발자용
                // 안내만 떴는데, 심사자가 보면 그냥 동작하지 않는 버튼이다.
                // 실제로 붙이는 날 iOS 처럼 되살린다.
            }
            Text(
                t("로그인 없이 둘러보기", "Browse without signing in"),
                color = Color.White.copy(alpha = 0.75f),
                fontSize = 14.sp,
                fontWeight = FontWeight.SemiBold,
                textAlign = TextAlign.Center,
                // 게스트도 연령을 먼저 묻는다. 회원 가입의 "만 16세 이상" 동의와 같은 기준이다(Play 연령 제한).
                modifier = Modifier.fillMaxWidth().heightIn(min = 50.dp).clickable { guestAgeAsk = true }.padding(vertical = 12.dp),
            )
            if (guestAgeAsk) {
                AlertDialog(
                    onDismissRequest = { guestAgeAsk = false },
                    title = { Text(t("만 16세 이상인가요?", "Are you 16 or older?")) },
                    text = { Text(t("PING 은 만 16세 이상만 이용할 수 있어요.", "PING is only for people aged 16 and over.")) },
                    confirmButton = {
                        Button(onClick = { guestAgeAsk = false; onGuest() }) { Text(t("예, 만 16세 이상이에요", "Yes, I'm 16 or older")) }
                    },
                    dismissButton = {
                        OutlinedButton(onClick = { guestAgeAsk = false; guestAgeBlocked = true }) { Text(t("아니요", "No")) }
                    },
                )
            }
            if (guestAgeBlocked) {
                AlertDialog(
                    onDismissRequest = { guestAgeBlocked = false },
                    text = { Text(t("만 16세 미만은 PING 을 이용할 수 없어요.", "You must be 16 or older to use PING.")) },
                    confirmButton = { Button(onClick = { guestAgeBlocked = false }) { Text(t("확인", "OK")) } },
                )
            }
            // 문장 전체를 누르게 두면 어디를 눌러야 무엇이 열리는지 알 수 없다. 문장과
            // 링크를 나누고, 링크는 44dp 높이를 확보한다(작은 글씨는 손끝보다 좁다).
            Text(
                t("계속 진행하면 아래 약관에 동의하게 됩니다", "By continuing, you agree to the terms below"),
                color = Color.White.copy(alpha = 0.55f),
                fontSize = 12.sp,
                lineHeight = 16.sp,
                textAlign = TextAlign.Center,
                modifier = Modifier.padding(horizontal = 20.dp).padding(top = 14.dp),
            )
            FlowRow(
                modifier = Modifier.fillMaxWidth(),
                horizontalArrangement = Arrangement.spacedBy(12.dp, Alignment.CenterHorizontally),
            ) {
                LoginTermsLink(t("이용약관", "Terms of Service")) { onPolicies("terms_of_service") }
                LoginTermsLink(t("개인정보처리방침", "Privacy Policy")) { onPolicies("privacy_policy") }
            }
            Spacer(Modifier.height(20.dp))
        }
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
            fontSize = 12.sp,
            fontWeight = FontWeight.SemiBold,
            textDecoration = TextDecoration.Underline,
        )
    }
}

@Composable
private fun SocialButton(
    label: String,
    icon: Int,
    background: Color,
    content: Color,
    border: Color? = null,
    onClick: () -> Unit,
) {
    Button(
        onClick = onClick,
        modifier = Modifier
            .fillMaxWidth()
            .heightIn(min = 54.dp),
        shape = CircleShape,
        border = border?.let { BorderStroke(1.dp, it) },
        colors = ButtonDefaults.buttonColors(containerColor = background, contentColor = content),
    ) {
        androidx.compose.foundation.Image(
            painter = androidx.compose.ui.res.painterResource(icon),
            contentDescription = null, modifier = Modifier.size(20.dp),
        )
        Spacer(Modifier.width(10.dp))
        Text(label, fontSize = 15.sp, fontWeight = FontWeight.SemiBold, textAlign = TextAlign.Center)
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

/** [dark] 는 어두운 바탕(홈 탭) 위에 그릴 때. 글자색만 뒤집는다. */
@Composable
internal fun EmptyStateContent(title: String, message: String, modifier: Modifier = Modifier, dark: Boolean = false) {
    Column(modifier, horizontalAlignment = Alignment.CenterHorizontally) {
        Text(title, color = if (dark) Color.White else DokiColors.PrimaryText, fontSize = 18.sp, fontWeight = FontWeight.Bold, textAlign = TextAlign.Center)
        Text(
            message,
            color = if (dark) Color(0xFF9AA0A8) else DokiColors.SecondaryText,
            fontSize = 13.sp,
            lineHeight = 19.sp,
            textAlign = TextAlign.Center,
            modifier = Modifier.padding(top = 8.dp),
        )
    }
}

@Composable
private fun FollowingScreen(
    onExplore: () -> Unit,
    characters: List<DokiCharacter>,
    onBack: () -> Unit,
    onProfile: (DokiCharacter) -> Unit,
) {
    Column(Modifier.fillMaxSize().statusBarsPadding().background(DokiColors.Background)) {
        TopBar(LocaleStore.text("관심있는 캐릭터", "Following"), onBack)
        if (characters.isEmpty()) {
            EmptyStateContent(LocaleStore.text("아직 관심있는 캐릭터가 없어요", "No followed characters yet"), LocaleStore.text("탐색에서 하트를 누른 캐릭터가 여기에 모입니다.", "Characters you heart in Explore will show up here."), Modifier.fillMaxWidth().padding(top = 72.dp, start = 24.dp, end = 24.dp))
            TextButton(onClick = onExplore, modifier = Modifier.align(Alignment.CenterHorizontally)) { Text(LocaleStore.text("캐릭터 둘러보기", "Explore characters")) }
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
        // 잠긴 캐릭터는 자물쇠만 단다(글자·나이 숫자 없이). 누르면 본인인증 안내 시트.
        Icon(if (character.locked) Icons.Default.Lock else Icons.Default.ChevronRight, null, tint = DokiColors.SecondaryText)
    }
}

private const val EXPLORE_COACH_PREFS = "explore_coach"
private const val EXPLORE_COACH_SEEN = "swipe_seen"

@OptIn(ExperimentalLayoutApi::class)
@Composable
private fun ExploreScreen(
    repository: DokiRepository,
    characters: List<DokiCharacter>,
    posts: List<DokiPost>,
    /** 홈 데이터를 아직 받는 중인가. 그동안은 빈 안내 대신 검은 화면을 둔다. */
    loading: Boolean,
    loadFailed: Boolean,
    onRetry: () -> Unit,
    /** 지금 보는 카드 자리. 프로필을 다녀와도 이어지도록 화면 밖에서 든다. */
    index: Int,
    onIndexChange: (Int) -> Unit,
    onProfile: (DokiCharacter) -> Unit,
    onChat: (DokiCharacter) -> Unit,
    onVideoCall: (DokiCharacter) -> Unit,
    /** 아래 글자를 띄울 높이. 바가 사진 위에 떠 있으면 바 높이(88), 홈에서 연 전체 화면이면 작게. */
    bottomInset: androidx.compose.ui.unit.Dp = 88.dp,
) {
    fun t(ko: String, en: String) = LocaleStore.text(ko, en)
    val isKorean = LocaleStore.get(LocalContext.current) == "ko-KR"
    if (characters.isEmpty() && loading) {
        // iOS `SwipeView` 와 같다 — 아직 못 받았으면 비워 둔다. 빈 안내를 깔면 실제 인물로
        // 바뀔 때 화면이 튀고, 잠깐이라도 "캐릭터가 없다"는 거짓말을 하게 된다.
        Box(Modifier.fillMaxSize().background(Color.Black))
        return
    }
    if (characters.isEmpty()) {
        BoxWithConstraints(
            Modifier.fillMaxSize().background(DokiColors.Background)
                .statusBarsPadding().navigationBarsPadding(),
        ) {
        Column(
            Modifier.fillMaxWidth().verticalScroll(rememberScrollState())
                .heightIn(min = maxHeight).padding(24.dp),
            verticalArrangement = Arrangement.Center,
            horizontalAlignment = Alignment.CenterHorizontally,
        ) {
            EmptyStateContent(
                if (loadFailed) t("캐릭터를 불러오지 못했어요", "Couldn't load characters")
                else t("탐색할 캐릭터가 없습니다", "No characters to explore"),
                if (loadFailed) t("연결 상태를 확인하고 다시 시도해 주세요.", "Check your connection and try again.")
                else t("API 응답에 캐릭터가 없습니다.", "No characters were returned."),
            )
            Button(onClick = onRetry, modifier = Modifier.padding(top = 20.dp)) {
                Text(t("다시 시도", "Retry"))
            }
        }
        }
        return
    }

    val scope = rememberCoroutineScope()
    var drag by remember { mutableStateOf(Offset.Zero) }
    var likedIds by remember(characters) {
        mutableStateOf(characters.filter { it.isFollowing }.map { it.id }.toSet())
    }
    var likeBurst by remember { mutableIntStateOf(0) }
    var chatLockedToast by remember { mutableStateOf(false) }
    /** 카드가 날아가는 중인가. 그동안 드래그를 받으면 교체 프레임이 엉킨다. */
    var flying by remember { mutableStateOf(false) }
    /** 시각 기준 폭(px). 드래그 비율과 날아가는 목표 지점이 이 값을 기준으로 정해진다. */
    var cardWidthPx by remember { mutableStateOf(1080f) }
    val coachPrefs = LocalContext.current.getSharedPreferences(EXPLORE_COACH_PREFS, android.content.Context.MODE_PRIVATE)
    var showSwipeCoach by remember { mutableStateOf(!coachPrefs.getBoolean(EXPLORE_COACH_SEEN, false)) }
    fun dismissSwipeCoach() {
        if (!showSwipeCoach) return
        showSwipeCoach = false
        coachPrefs.edit().putBoolean(EXPLORE_COACH_SEEN, true).apply()
    }
    val character = characters[index % characters.size]
    // 스와이프는 순서 넘김이다 — 왼쪽으로 밀면 다음, 오른쪽으로 밀면 이전. 그래서 뒤 카드는
    // 손이 가는 방향의 이웃이고, 손을 대기 전에는 다음 사람을 깔아 둔다(앞으로가 훨씬 잦다).
    val count = characters.size
    val backIndex = if (drag.x > 0) (index - 1 + count) % count else (index + 1) % count
    val nextCharacter = characters[backIndex]
    // 대표 사진은 캐릭터 id 로 찾는다. 목록 순서(앞에 세울 캐릭터)가 바뀌어도 남의 사진이 깔리지 않게.
    val post = posts.firstOrNull { it.characterId == character.id }
    val nextPost = posts.firstOrNull { it.characterId == nextCharacter.id }
    val isGirlfriend = isGirlfriend(character)
    val isLiked = likedIds.contains(character.id)

    /*
     * 넘김 확정. iOS `advance` 와 같은 연출이다 — 즉시 교체하지 않고 임계값 너머로
     * **끝까지 밀어내** 지수 축소를 완성한 뒤 바꾼다. 예전에는 손을 떼는 순간 바꿔서,
     * 반쯤 밀린 카드가 그 자리에서 사라지고 다음 인물이 툭 나타났다.
     */
    fun advance(step: Int) {
        if (flying) return
        flying = true
        dismissSwipeCoach()
        scope.launch {
            val start = drag
            val targetX = if (start.x < 0) -cardWidthPx * 1.2f else cardWidthPx * 1.2f
            val targetY = -cardWidthPx * 0.35f
            // 날아가는 속도 상한. 이동 거리에 비례해 시간을 정해 최대 속도를 넘지 않게 (iOS 800pt/s).
            val distance = kotlin.math.hypot(targetX - start.x, targetY - start.y)
            val durationMs = kotlin.math.max(350, (distance / 2400f * 1000f).toInt())
            androidx.compose.animation.core.animate(
                initialValue = 0f,
                targetValue = 1f,
                animationSpec = tween(durationMs, easing = androidx.compose.animation.core.EaseOut),
            ) { t, _ ->
                drag = Offset(start.x + (targetX - start.x) * t, start.y + (targetY - start.y) * t)
            }
            // 교체 + 리셋은 애니메이션 없이 즉시 — 뒤 카드가 이미 1.0 으로 올라와 있어 그대로 이어진다.
            // 왼쪽은 다음(+1), 오른쪽은 이전(-1). 예전에는 어느 쪽이든 다음이라 방금 지나친
            // 사람에게 돌아갈 길이 없었다.
            onIndexChange((index + step + characters.size) % characters.size)
            drag = Offset.Zero
            flying = false
        }
    }

    fun toggleLike() {
        // 잠긴 캐릭터는 팔로우도 서버가 막는다(403). 누르면 안내 시트로 보낸다.
        if (character.locked) {
            onProfile(character)
            return
        }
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
                cardWidthPx = size.width.toFloat()
                // 넘김 판정 기준은 화면 폭의 22% (iOS commitThreshold 와 같다).
                val commit = size.width * 0.22f
                detectDragGestures(
                    onDrag = { change, delta ->
                        if (flying) return@detectDragGestures
                        change.consume()
                        drag += delta
                    },
                    onDragEnd = {
                        when {
                            flying -> Unit
                            drag.x < -commit -> advance(+1)
                            drag.x > commit -> advance(-1)
                            // 기준에 못 미치면 스프링으로 제자리에 돌아온다 (iOS 와 같다).
                            else -> scope.launch {
                                val start = drag
                                androidx.compose.animation.core.animate(
                                    initialValue = 1f,
                                    targetValue = 0f,
                                    animationSpec = spring(dampingRatio = 0.8f),
                                ) { t, _ -> drag = Offset(start.x * t, start.y * t) }
                            }
                        }
                    },
                    onDragCancel = { drag = Offset.Zero },
                )
            }
    ) {
        // Stable identity lets the prepared back card become the front card without
        // releasing its decoder. Read drag state only in the render layer.
        listOf(nextCharacter to nextPost, character to post).distinctBy { it.first.id }.forEach { (card, cardPost) ->
            androidx.compose.runtime.key(card.id) {
                val foreground = card.id == character.id
                ExploreCardMedia(
                    character = card,
                    imageUrl = cardPost?.imageUrl ?: card.imageUrl,
                    isPlaying = foreground,
                    modifier = Modifier.fillMaxSize().graphicsLayer {
                        val swipeRatio = (kotlin.math.abs(drag.x) / cardWidthPx).coerceIn(0f, 1f)
                        if (foreground) {
                            translationX = drag.x
                            translationY = drag.y * 0.15f
                            val ratio = swipeRatio.coerceIn(0f, 0.95f)
                            scaleX = 1f - 0.95f * ratio * ratio
                            scaleY = scaleX
                            alpha = 1f - ratio * ratio * ratio
                        } else {
                            translationX = 0f
                            translationY = 0f
                            scaleX = 0.9f + 0.1f * swipeRatio
                            scaleY = scaleX
                            alpha = 0.55f + 0.45f * swipeRatio
                        }
                    },
                )
            }
        }

        Column(
            Modifier
                .align(Alignment.BottomStart)
                .fillMaxWidth()
                .navigationBarsPadding()
                .padding(start = 20.dp, end = 20.dp, top = 16.dp, bottom = bottomInset),
        ) {
            // 본인인증 뒤 새로 열린 캐릭터. 처음 열어 볼 때까지 단다.
            if (character.id in ContentLock.newCharacterIds && !character.locked) {
                Text(
                    "NEW",
                    color = Color.White,
                    fontSize = 11.sp,
                    fontWeight = FontWeight.ExtraBold,
                    modifier = Modifier
                        .padding(bottom = 6.dp)
                        .clip(CircleShape)
                        .background(DokiColors.AccentBlue)
                        .padding(horizontal = 9.dp, vertical = 4.dp),
                )
            }
            if (isGirlfriend) {
                Text(
                    PartnerLabels.title(character.partner),
                    color = Color.White,
                    fontSize = 12.sp,
                    fontWeight = FontWeight.Bold,
                    modifier = Modifier
                        .padding(bottom = 6.dp)
                        .clip(CircleShape)
                        .background(DokiColors.RomancePink)
                        .padding(horizontal = 9.dp, vertical = 4.dp),
                )
            }
            // 보통 글자 크기에서는 한 줄, 큰 글자에서는 자연스럽게 다음 줄로 보낸다.
            Row(verticalAlignment = Alignment.CenterVertically) {
                FlowRow(
                    Modifier.weight(1f),
                    horizontalArrangement = Arrangement.spacedBy(8.dp),
                    verticalArrangement = Arrangement.spacedBy(2.dp),
                ) {
                    // 판이 없으니 밝은 장면에서는 글자가 배경에 먹힌다. 그림자로 받친다 (iOS 와 같다).
                    val textShadow = androidx.compose.ui.graphics.Shadow(
                        color = Color.Black.copy(alpha = 0.55f),
                        offset = Offset(0f, 2f),
                        blurRadius = 12f,
                    )
                    Text(
                        character.name, color = Color.White, fontSize = 26.sp, fontWeight = FontWeight.Bold,
                        style = LocalTextStyle.current.copy(shadow = textShadow),
                    )
                    val meta = listOfNotNull(
                        character.age?.takeIf { it.isNotBlank() }?.let { LocaleStore.text("{n}세", "Age {n}").replace("{n}", it) },
                        character.job?.takeIf { it.isNotBlank() },
                    ).joinToString(" · ")
                    if (meta.isNotBlank()) {
                        Text(
                            meta,
                            color = Color.White.copy(alpha = 0.85f),
                            fontSize = 13.sp,
                            fontWeight = FontWeight.SemiBold,
                            style = LocalTextStyle.current.copy(shadow = textShadow),
                            modifier = Modifier.padding(bottom = 2.dp),
                        )
                    }
                }
                IconButton(
                    onClick = { toggleLike() },
                    modifier = Modifier.size(44.dp).clip(CircleShape).background(Color.Black.copy(alpha = 0.3f)).border(1.5.dp, Color.White.copy(alpha = 0.35f), CircleShape),
                ) {
                    // 좋아요 전에는 윤곽 하트다 (iOS heart / heart.fill). 늘 채워져 있으면
                    // 이미 좋아요한 것처럼 읽힌다. 색은 관심 표시라 로맨스 핑크.
                    Icon(
                        if (isLiked) Icons.Default.Favorite else Icons.Default.FavoriteBorder,
                        null,
                        tint = if (isLiked) DokiColors.RomancePink else Color.White,
                    )
                }
            }
            if (character.tags.isNotEmpty()) {
                LazyRow(Modifier.padding(top = 7.dp), horizontalArrangement = Arrangement.spacedBy(6.dp)) {
                    items(character.tags.take(4)) { tag ->
                        Text(
                            "#$tag",
                            color = Color.White,
                            fontSize = 12.sp,
                            fontWeight = FontWeight.SemiBold,
                            modifier = Modifier
                                .clip(CircleShape)
                                .background(Color.Black.copy(alpha = 0.58f))
                                .border(1.dp, Color.White.copy(alpha = 0.24f), CircleShape)
                                .padding(horizontal = 9.dp, vertical = 4.dp),
                        )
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
                // 잠긴 캐릭터는 통화 대신 본인인증 안내로 간다(openVideoCall 이 시트를 띄운다).
                val locked = character.locked
                val callEnabled = character.callEnabled || locked
                val callInteraction = remember { MutableInteractionSource() }
                val callPressed by callInteraction.collectIsPressedAsState()
                val callScale by animateFloatAsState(
                    targetValue = if (callPressed) 0.97f else 1f,
                    animationSpec = spring(dampingRatio = 0.72f, stiffness = Spring.StiffnessMedium),
                    label = "exploreCallPress",
                )
                Box(
                    Modifier
                        .weight(1f)
                        .height(46.dp)
                        .graphicsLayer { scaleX = callScale; scaleY = callScale }
                        .clip(CircleShape)
                        .background(if (callEnabled) DokiColors.RomancePink else Color.White.copy(alpha = 0.1f))
                        .clickable(
                            interactionSource = callInteraction,
                            indication = null,
                            enabled = callEnabled,
                        ) { onVideoCall(character) },
                    contentAlignment = Alignment.Center,
                ) {
                    Row(verticalAlignment = Alignment.CenterVertically) {
                        Icon(
                            when {
                                locked -> Icons.Default.Lock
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
                                locked -> t("본인인증하고 만나기", "Verify to meet")
                                !callEnabled -> t("통화 준비 중", "Call coming soon")
                                isGirlfriend -> t("통화하기", "Call")
                                else -> PartnerLabels.makeCouple(character.partner)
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
                    Text(t("프로필", "Profile"), color = Color.White, fontSize = 13.sp, fontWeight = FontWeight.SemiBold)
                }
            }
        }

        // 넘길 수 있다는 걸 손대기 전에도 보이게 양옆에 화살표를 둔다. 누르면 같은 방향으로
        // 민 것과 똑같이 날아간다 — advance 가 drag 부호로 방향과 뒤 카드를 정하므로 1px 만 밀어 둔다.
        if (characters.size > 1) {
            listOf(
                Triple(Alignment.CenterStart, Icons.Default.ChevronLeft, -1),
                Triple(Alignment.CenterEnd, Icons.Default.ChevronRight, +1),
            ).forEach { (alignment, icon, step) ->
                Box(
                    Modifier
                        .align(alignment)
                        .padding(horizontal = 8.dp)
                        .size(40.dp)
                        .clip(CircleShape)
                        .background(Color.Black.copy(alpha = 0.3f))
                        .border(1.dp, Color.White.copy(alpha = 0.3f), CircleShape)
                        .clickable(enabled = !flying) {
                            drag = Offset(if (step > 0) -1f else 1f, 0f)
                            advance(step)
                        },
                    contentAlignment = Alignment.Center,
                ) {
                    Icon(icon, contentDescription = null, tint = Color.White, modifier = Modifier.size(28.dp))
                }
            }
        }

        // 처음 들어온 사람에게 한 번만 손가락이 옆으로 미는 모습을 보여 준다. 누르거나 한 번
        // 넘기면 닫히고 다시 뜨지 않는다.
        if (showSwipeCoach && characters.size > 1) {
            val hand = remember { Animatable(0f) }
            LaunchedEffect(Unit) {
                while (true) {
                    hand.animateTo(-1f, tween(700, easing = FastOutSlowInEasing))
                    hand.animateTo(1f, tween(1000, easing = FastOutSlowInEasing))
                    hand.animateTo(0f, tween(500, easing = FastOutSlowInEasing))
                    kotlinx.coroutines.delay(300)
                }
            }
            Box(
                Modifier
                    .fillMaxSize()
                    .background(Color.Black.copy(alpha = 0.55f))
                    .clickable(interactionSource = remember { MutableInteractionSource() }, indication = null) {
                        dismissSwipeCoach()
                    },
                contentAlignment = Alignment.Center,
            ) {
                Column(horizontalAlignment = Alignment.CenterHorizontally) {
                    Icon(
                        Icons.Default.TouchApp,
                        contentDescription = null,
                        tint = Color.White,
                        modifier = Modifier
                            .size(64.dp)
                            .graphicsLayer {
                                translationX = hand.value * 48.dp.toPx()
                                rotationZ = hand.value * -12f
                            },
                    )
                    Spacer(Modifier.height(20.dp))
                    Text(
                        t("옆으로 넘겨서\n다양한 캐릭터를 만나보세요", "Swipe sideways\nto meet more characters"),
                        color = Color.White,
                        fontSize = 20.sp,
                        fontWeight = FontWeight.Bold,
                        textAlign = TextAlign.Center,
                        lineHeight = 28.sp,
                    )
                    Spacer(Modifier.height(10.dp))
                    Text(
                        t("화면을 누르면 시작해요", "Tap anywhere to start"),
                        color = Color.White.copy(alpha = 0.7f),
                        fontSize = 13.sp,
                    )
                }
            }
        }

        if (chatLockedToast) {
            Text(
                PartnerLabels.chatLocked(character.partner),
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
        DokiImage(imageUrl, null, ContentScale.Crop, Modifier.fillMaxSize())
        // 잠긴 캐릭터는 서버가 영상을 주지 않는다(얼굴 축소본만). 혹시 남은 주소가 있어도 틀지 않는다.
        if (!character.locked && !character.videoUrl.isNullOrBlank()) {
            ResourceVideo(uri = character.videoUrl, isPlaying = isPlaying,
                hideUntilFirstFrame = true, modifier = Modifier.fillMaxSize())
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
        // 잠긴 캐릭터 표시는 자물쇠 하나뿐이다 — 글자·나이 숫자를 달지 않는다(대표 지시).
        if (character.locked) {
            Box(
                Modifier
                    .align(Alignment.TopEnd)
                    .statusBarsPadding()
                    .padding(top = 64.dp, end = 18.dp)
                    .size(40.dp)
                    .clip(CircleShape)
                    .background(Color.Black.copy(alpha = 0.5f))
                    .border(1.dp, Color.White.copy(alpha = 0.35f), CircleShape),
                contentAlignment = Alignment.Center,
            ) {
                Icon(Icons.Default.Lock, null, tint = Color.White, modifier = Modifier.size(20.dp))
            }
        }
    }
}

/*
 * 예전 쇼츠 목록·재생 화면. 서버 스위치 `android.shorts_v2_enabled` 가 꺼져 있으면(테스터 목록에도 없으면)
 * 이쪽이 뜬다 — 새 화면을 켜기 전까지 지금 쓰는 사람의 쇼츠는 그대로다. 새 화면을 모두에게 연 뒤
 * 다음 빌드에서 지운다.
 */
@Composable
private fun ShortsGridScreenLegacy(
    restoreIndex: Int,
    restoreOffset: Int,
    shorts: List<ShortItem>,
    /** 홈 데이터를 아직 받는 중인가. 그동안은 빈 안내 대신 로딩 표시를 둔다. */
    loading: Boolean,
    onPlayShort: (Int, Int, Int) -> Unit,
    /** 다음 장을 받아 붙인다. 더 받았으면 true. */
    onLoadMore: suspend () -> Boolean,
    /** 서버가 게스트라 목록을 잘라 준 경우(`guest_limited`). 격자 끝에 안내를 세운다. */
    guestLimited: Boolean = false,
    onLogin: () -> Unit = {},
) {
    fun t(ko: String, en: String) = LocaleStore.text(ko, en)
    val isKorean = LocaleStore.get(LocalContext.current) == "ko-KR"
    if (shorts.isEmpty() && loading) {
        // iOS `ShortsView` 첫 로딩과 같다 — 어두운 바탕에 아래쪽 "쇼츠를 불러오는 중" 알약.
        Box(
            Modifier.fillMaxSize().background(
                Brush.verticalGradient(listOf(Color(0xFF0E0E12), Color(0xFF040406))),
            ),
        ) {
            Box(Modifier.align(Alignment.BottomCenter).padding(bottom = 16.dp)) {
                ShortsFeedStatus(loading = true, failed = false, onRetry = {})
            }
        }
        return
    }
    if (shorts.isEmpty()) {
        EmptyState(t("표시할 숏츠가 없습니다", "No shorts to show"), t("API 응답에 숏츠가 없습니다.", "No shorts were returned."))
        return
    }

    val gridState = rememberLazyGridState(
        initialFirstVisibleItemIndex = restoreIndex.coerceAtMost(shorts.lastIndex),
        initialFirstVisibleItemScrollOffset = restoreOffset,
    )

    var loadFailed by remember { mutableStateOf(false) }
    var retryVersion by remember { mutableIntStateOf(0) }
    var loading by remember { mutableStateOf(false) }
    var exhausted by remember { mutableStateOf(false) }
    // 서버 목록을 다 받으면 처음부터 다시 이어 붙여 끝없이 내려가게 한다(iOS ShortsView `cycles`).
    // 예전에는 끝에서 그냥 멈춰 iOS 와 달랐다.
    var cycles by remember { mutableIntStateOf(1) }
    val tiles = remember(shorts, cycles) {
        (0 until cycles).flatMap { cycle -> shorts.map { cycle to it } }
    }

    // 끝에서 여섯 칸 남았을 때 미리 부른다. 바닥에 닿고서야 부르면 스크롤이 한 번 멈춘다.
    LaunchedEffect(gridState, shorts.size, exhausted, guestLimited, retryVersion, cycles) {
        // 게스트는 서버가 이미 잘라 줬다. 더 달라고 해 봐야 같은 세 편이 다시 올 뿐이다.
        if (guestLimited) return@LaunchedEffect
        snapshotFlow {
            Pair(gridState.layoutInfo.visibleItemsInfo.lastOrNull()?.index ?: 0, loading)
        }.collect { (lastVisible, _) ->
            if (loading || loadFailed) return@collect
            if (lastVisible < tiles.size - 6) return@collect
            if (exhausted) {
                // 더 받을 것이 없으면 한 바퀴를 더 붙인다.
                cycles += 1
                return@collect
            }
            loading = true
            try {
                if (!onLoadMore()) exhausted = true
            } catch (error: CancellationException) {
                throw error
            } catch (_: Exception) {
                loadFailed = true
            } finally {
                loading = false
            }
        }
    }

    Box(Modifier.fillMaxSize()) {
    LazyVerticalGrid(
        state = gridState,
        columns = GridCells.Fixed(3),
        modifier = Modifier
            .fillMaxSize()
            .statusBarsPadding()
            // 칸 사이 틈 색. 라이트에서는 흰색 그대로, 다크에서는 어두운 판이 된다.
            .background(DokiColors.Surface),
        horizontalArrangement = Arrangement.spacedBy(1.5.dp),
        verticalArrangement = Arrangement.spacedBy(1.5.dp),
    ) {
        items(tiles, key = { (cycle, item) -> "$cycle-${item.id}" }) { (_, item) ->
            val interaction = remember { MutableInteractionSource() }
            val pressed by interaction.collectIsPressedAsState()
            val scale by animateFloatAsState(if (pressed) 0.96f else 1f, spring(dampingRatio = 0.7f), label = "shortTile")
            Box(
                Modifier
                    .fillMaxWidth()
                    .aspectRatio(9f / 16f)
                    .graphicsLayer { scaleX = scale; scaleY = scale }
                    .clickable(interactionSource = interaction, indication = null) { onPlayShort(item.id, gridState.firstVisibleItemIndex, gridState.firstVisibleItemScrollOffset) }
                    .background(Color.Black)
            ) {
                ShortThumbnail(item, Modifier.fillMaxSize())
                Box(
                    Modifier
                        .fillMaxSize()
                        .background(Brush.verticalGradient(listOf(Color.Transparent, Color.Black.copy(alpha = 0.32f)))),
                )
                // 아직 안 산 유료 편. 서버가 흐린 사본을 썸네일로 주고, 칸에는 자물쇠와 가격을 단다.
                item.paidOffer?.takeIf { StorePolicy.sellsDigitalGoods }?.let { offer ->
                    PaidLockChip(offer.price, Modifier.align(Alignment.BottomStart).padding(6.dp))
                }
                // 본인인증 전이라 못 보는 편. 흐린 사본 위에 자물쇠만 단다.
                if (item.adultLocked) ContentLockBadge(Modifier.align(Alignment.BottomStart).padding(6.dp))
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

        // 게스트 벽. 웹 ShortsPlayerPage 의 GuestGate 와 같은 문구를 쓴다 —
        // 세 편 뒤에 흰 여백만 남으면 목록이 고장 난 것처럼 보인다.
        if (guestLimited) {
            item(span = { GridItemSpan(maxLineSpan) }) {
                Column(
                    Modifier
                        .fillMaxWidth()
                        .padding(horizontal = 20.dp, vertical = 36.dp),
                    horizontalAlignment = Alignment.CenterHorizontally,
                ) {
                    Text(
                        t("여기까지가 미리보기예요", "That's the end of the preview"),
                        color = DokiColors.PrimaryText,
                        fontSize = 16.sp,
                        fontWeight = FontWeight.Bold,
                    )
                    Text(
                        LocaleStore.text("게스트는 목록의 {n}편 중 {limit}편까지 재생할 수 있어요.\n로그인하면 전부 볼 수 있어요.", "Guests can play {limit} of the {n} shorts shown.\nSign in to watch them all.")
                            .replace("{n}", shorts.size.toString())
                            .replace("{limit}", RemoteConfig.current.guestShortsLimit.toString()),
                        color = DokiColors.SecondaryText,
                        fontSize = 13.sp,
                        textAlign = TextAlign.Center,
                        modifier = Modifier.padding(top = 8.dp),
                    )
                    Button(
                        onClick = onLogin,
                        colors = ButtonDefaults.buttonColors(containerColor = DokiColors.RomancePink),
                        shape = CircleShape,
                        modifier = Modifier.padding(top = 18.dp).height(46.dp),
                    ) {
                        Text(t("로그인하고 전부 보기", "Sign in to see all"), color = Color.White, fontWeight = FontWeight.Bold, fontSize = 14.sp)
                    }
                }
            }
        }
    }
    if (loading || loadFailed) {
        Box(Modifier.align(Alignment.BottomCenter)) {
            ShortsFeedStatus(loading, loadFailed, onRetry = {
                loadFailed = false
                retryVersion += 1
            })
        }
    }
    }

}

@androidx.annotation.OptIn(markerClass = [androidx.media3.common.util.UnstableApi::class])
@Composable
private fun ShortsPlayerScreenLegacy(
    repository: DokiRepository,
    shorts: List<ShortItem>,
    /** 처음 띄울 편의 id. 목록에 없으면 첫 편부터. */
    startId: Int?,
    onBack: () -> Unit,
    onProfile: (DokiCharacter) -> Unit,
    onVideoCall: (DokiCharacter) -> Unit,
    onSignOut: () -> Unit,
    /** 다음 장을 받아 붙인다. 더 받았으면 true. */
    onLoadMore: suspend () -> Boolean = { false },
    /** 서버가 게스트라 목록을 잘라 준 경우. 더 달라고 해 봐야 같은 편이 다시 온다. */
    guestLimited: Boolean = false,
    /** 유료 편을 산 뒤 다시 받은 값. */
    onItemUpdated: (ShortItem) -> Unit = {},
    /** 크레딧 충전으로. 결제가 붙은 뒤에만 불린다. */
    onRecharge: () -> Unit = {},
) {
    if (shorts.isEmpty()) {
        EmptyState(LocaleStore.text("표시할 숏츠가 없습니다", "No shorts to show"), LocaleStore.text("API 응답에 숏츠가 없습니다.", "No shorts were returned."))
        return
    }

    var index by remember { mutableIntStateOf(shortsStartIndex(shorts.map { it.id }, startId)) }
    var profilePreview by remember { mutableStateOf<DokiCharacter?>(null) }
    var previewChat by remember { mutableStateOf(false) }
    profilePreview?.let { target ->
        Dialog(onDismissRequest = { profilePreview = null }, properties = DialogProperties(usePlatformDefaultWidth = false, decorFitsSystemWindows = false)) {
            if (previewChat) {
                ChatRoomScreen(target, repository, onBack = { previewChat = false }, onVideoCall = { profilePreview = null; onVideoCall(target) })
            } else ProfileScreen(repository, target, emptyList(),
                onLogin = { profilePreview = null; onSignOut() },
                onRecharge = { profilePreview = null; onRecharge() },
                onBack = { profilePreview = null },
                onChat = { previewChat = true },
                onVideoCall = { profilePreview = null; onVideoCall(target) },
                onPlayShort = { id ->
                    val targetIndex = shorts.indexOfFirst { it.id == id }
                    if (targetIndex >= 0) index = targetIndex
                    profilePreview = null
                })
        }
    }
    val context = LocalContext.current
    val scope = rememberCoroutineScope()
    var likedIds by remember(shorts) { mutableStateOf(shorts.filter { it.liked }.map { it.id }.toSet()) }
    // 산 뒤 다시 받은 편. 부모 목록이 갱신되기 전에도 이 화면에서 바로 열린다.
    var unlocked by remember { mutableStateOf<Map<Int, ShortItem>>(emptyMap()) }
    /** 구매 시트를 띄운 편. */
    var purchaseTarget by remember { mutableStateOf<ShortItem?>(null) }
    // iOS 재생기에는 필터가 없다 — 상단에는 뒤로가기 하나뿐이다.
    val visibleShorts = shorts.map { unlocked[it.id] ?: it }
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
        // 서버 피드 순서(안 본 편 먼저)용 시청 기록. 잠겨서 못 본 편은 보내지 않는다.
        if (item.paidOffer == null && !item.adultLocked) repository.recordShortsView(item.id)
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

    // 이 영상에 소리가 들어 있는가. 없으면 음소거 버튼이 할 일이 없다 (iOS soundless).
    var hasAudio by remember(item.id) { mutableStateOf(true) }
    DisposableEffect(player) {
        val listener = object : Player.Listener {
            override fun onTracksChanged(tracks: androidx.media3.common.Tracks) {
                hasAudio = tracks.groups.any { it.type == androidx.media3.common.C.TRACK_TYPE_AUDIO }
            }
        }
        player.addListener(listener)
        onDispose { player.removeListener(listener) }
    }
    val hasVideo = !item.isPhoto && !item.videoUrl.isNullOrBlank()
    val soundless = !hasVideo || !hasAudio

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

    // 끝에서 네 편 남았을 때 다음 장을 붙인다. 목록이 늘어나는 동안에는 moveBy 의 되감기가
    // 닿지 않으므로, 서버에 더 있는 한 처음으로 돌아가지 않고 계속 이어진다
    // (iOS ShortsView 와 같은 규칙 — 서버가 빈 장을 주면 그때부터 반복한다).
    var feedExhausted by remember { mutableStateOf(false) }
    var loadingMore by remember { mutableStateOf(false) }
    var loadFailed by remember { mutableStateOf(false) }
    var retryVersion by remember { mutableIntStateOf(0) }
    LaunchedEffect(index, visibleShorts.size, feedExhausted, guestLimited, retryVersion) {
        if (guestLimited || feedExhausted || loadingMore || loadFailed) return@LaunchedEffect
        if (index < visibleShorts.size - 4) return@LaunchedEffect
        loadingMore = true
        try {
            if (!onLoadMore()) feedExhausted = true
        } catch (error: CancellationException) {
            throw error
        } catch (_: Exception) {
            loadFailed = true
        } finally {
            loadingMore = false
        }
    }
    LaunchedEffect(paused, muted, guestWall, profilePreview) {
        // 벽이 서면 뒤에서 영상이 계속 도는 것도 멈춘다.
        player.playWhenReady = !paused && !guestWall && profilePreview == null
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
        // 다음 서버 페이지가 남은 동안에는 마지막 편에서 첫 편으로 감지 않는다.
        if (delta > 0 && index == size - 1 && !feedExhausted && !guestLimited) {
            drag = Offset.Zero
            return
        }
        index = (index + delta + size) % size
        drag = Offset.Zero
    }

    Box(
        Modifier
            .fillMaxSize()
            .background(Color.Black)
            .pointerInput(item.id, liked, hasVideo) {
                detectTapGestures(
                    // 사진은 멈출 것이 없다 — 일시정지 표시가 뜨면 고장으로 읽힌다 (iOS 와 같다).
                    onTap = { if (hasVideo) paused = !paused },
                    onDoubleTap = {
                        if (!liked) {
                            likedIds = likedIds + item.id
                            scope.launch { repository.setShortLiked(item.id, true) }
                        }
                        burst += 1
                    },
                )
            }
            .pointerInput(item.id, visibleShorts.size, feedExhausted, guestLimited) {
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
        // 모든 편을 **같은 크기의 9:16 판**에 올린다. 판을 화면에 맞춰 늘리지 않는 이유는
        // 비율이 제각각이기 때문이다 — 예전에는 화면 전체에 비율대로 맞췄더니 세로 영상은
        // 꽉 차고 가로 영상은 손바닥만 하게 떠서, 넘길 때마다 크기가 널뛰었다.
        // 판 안에서 비율이 안 맞는 자리는 검은색으로 남는다(letterbox).
        //
        // 하단 바가 있던 높이는 비워 둔다. 그래야 프로필·재생바가 화면 맨 끝까지
        // 내려가지 않고 다른 화면과 같은 눈높이에 선다.
        val mediaModifier = Modifier
            .fillMaxSize()
            .padding(bottom = DokiMetrics.BottomBarOverlayHeight)
            .navigationBarsPadding()
            .wrapContentSize(Alignment.Center)
            .aspectRatio(SHORTS_ASPECT_RATIO)
            .background(Color.Black)
        if (item.paidOffer != null || item.adultLocked) {
            // 못 보는 편(안 산 유료·성인 인증 전). 재생 주소가 없고 서버가 흐린 사본만 준다.
            DokiImage(
                imageUrl = item.thumbnailUrl,
                contentDescription = null,
                contentScale = ContentScale.Crop,
                modifier = mediaModifier,
            )
        } else if (item.isPhoto) {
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
                // iOS 와 같은 그라데이션 — 위는 건드리지 않고 아래만 어둡게 받친다.
                .background(Brush.verticalGradient(listOf(Color.Transparent, Color.Transparent, Color.Black.copy(alpha = 0.55f)))),
        )

        item.paidOffer?.takeIf { StorePolicy.sellsDigitalGoods }?.let { offer ->
            PaidLockOverlay(
                price = offer.price,
                onBuy = { purchaseTarget = item },
                modifier = Modifier.align(Alignment.Center).padding(horizontal = 40.dp),
            )
        }
        if (item.adultLocked && StorePolicy.adultContentEnabled) {
            AdultLockOverlay(
                reason = item.lockReason,
                onVerify = { openIdentityVerification(context) },
                modifier = Modifier.align(Alignment.Center).padding(horizontal = 40.dp),
            )
        }

        AnimatedVisibility(visible = paused && hasVideo, modifier = Modifier.align(Alignment.Center)) {
            Box(Modifier.size(56.dp).clip(CircleShape).background(Color.Black.copy(alpha = 0.45f)), contentAlignment = Alignment.Center) {
                Icon(Icons.Default.PlayArrow, LocaleStore.text("재생", "Play"), tint = Color.White, modifier = Modifier.size(34.dp))
            }
        }

        // 상단에는 뒤로가기 하나뿐이다 (iOS topBar).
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
                    .background(Color.Black.copy(alpha = 0.35f))
                    .border(1.dp, Color.White.copy(alpha = 0.2f), CircleShape),
            ) {
                Icon(Icons.Default.ArrowBack, LocaleStore.text("뒤로", "Back"), tint = Color.White)
            }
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
                    Modifier.weight(1f).clickable { profilePreview = item.character },
                    verticalAlignment = Alignment.CenterVertically,
                ) {
                    Avatar(item.character, 40)
                    Spacer(Modifier.width(10.dp))
                    Text(item.character.name, color = Color.White, fontSize = 15.sp, fontWeight = FontWeight.Bold)
                }
                /*
                 * 우측 버튼 열은 프로필과 같은 줄 오른쪽 끝에 앉는다 (iOS bottomControls).
                 * 원 배경을 두지 않고 그림자만 받친다 — 판이 늘어서면 얼굴을 가린다.
                 */
                Column(horizontalAlignment = Alignment.CenterHorizontally, verticalArrangement = Arrangement.spacedBy(20.dp)) {
                    Icon(
                        if (liked) Icons.Default.Favorite else Icons.Default.FavoriteBorder,
                        LocaleStore.text("좋아요", "Like"),
                        tint = if (liked) DokiColors.LikePink else Color.White,
                        modifier = Modifier
                            .size(46.dp)
                            .clickable(indication = null, interactionSource = remember { MutableInteractionSource() }) {
                                val willLike = !liked
                                likedIds = if (willLike) likedIds + item.id else likedIds - item.id
                                if (willLike) burst += 1
                                scope.launch {
                                    val ok = repository.setShortLiked(item.id, willLike)
                                    if (!ok) likedIds = if (willLike) likedIds - item.id else likedIds + item.id
                                }
                            }
                            .padding(8.dp),
                    )
                    // 소리가 없는 영상과 사진은 음소거할 것이 없다. 숨기지 않고 눕힌다 —
                    // 버튼이 사라지면 줄이 흔들리고, 어디 갔나 찾게 된다.
                    Icon(
                        if (soundless || muted) Icons.Default.VolumeOff else Icons.Default.VolumeUp,
                        LocaleStore.text("소리", "Sound"),
                        tint = if (soundless) Color.White.copy(alpha = 0.35f) else Color.White,
                        modifier = Modifier
                            .size(46.dp)
                            .clickable(enabled = !soundless, indication = null, interactionSource = remember { MutableInteractionSource() }) { muted = !muted }
                            .padding(10.dp),
                    )
                    // 신고·차단. 부적절 콘텐츠에 대한 조치 수단이라 재생기에도 둔다.
                    Icon(
                        Icons.Default.MoreHoriz,
                        LocaleStore.text("더보기", "More"),
                        tint = Color.White,
                        modifier = Modifier
                            .size(46.dp)
                            .clickable(indication = null, interactionSource = remember { MutableInteractionSource() }) { showMenu = true }
                            .padding(10.dp),
                    )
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

        if (loadingMore || loadFailed) {
            Box(Modifier.align(Alignment.BottomCenter).padding(bottom = 150.dp)) {
                ShortsFeedStatus(loadingMore, loadFailed, onRetry = {
                    loadFailed = false
                    retryVersion += 1
                })
            }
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

    purchaseTarget?.let { target ->
        val offer = target.paidOffer?.takeIf { StorePolicy.sellsDigitalGoods }
        // 상품이 없으면(이미 열렸거나 무료로 바뀜) 시트를 세우지 않는다.
        if (offer != null) {
            /** 서버에서 이 편을 다시 받아 이 화면과 부모 목록에 적는다. */
            suspend fun reload(): ShortItem? = repository.refetchShort(target)?.also { fresh ->
                unlocked = unlocked + (fresh.id to fresh)
                onItemUpdated(fresh)
            }
            PaidContentSheet(
                offer = offer,
                previewUrl = target.thumbnailUrl,
                characterName = target.character.name,
                characterPhotoUrl = target.character.imageUrl,
                isVideo = !target.isPhoto,
                repository = repository,
                onDismiss = { purchaseTarget = null },
                onPurchased = {
                    scope.launch {
                        // 산 뒤 원본 주소를 다시 받는다. 받은 편이 지금 자리라 바로 재생된다.
                        reload()
                        purchaseTarget = null
                        paused = false
                    }
                },
                onLogin = onSignOut,
                onVerifyIdentity = { openIdentityVerification(context) },
                onRecharge = onRecharge,
                onPriceChanged = { scope.launch { reload()?.let { fresh -> purchaseTarget = fresh } } },
            )
        }
    }

    if (showMenu) {
        AlertDialog(
            onDismissRequest = { showMenu = false },
            title = { Text(LocaleStore.text("{name} 관리", "Manage {name}").replace("{name}", item.character.name)) },
            text = { Text(LocaleStore.text("불편한 콘텐츠를 신고하거나 캐릭터를 차단할 수 있어요.", "You can report inappropriate content or block this character.")) },
            confirmButton = {
                Button(onClick = { showMenu = false; showReport = true }) { Text(LocaleStore.text("신고하기", "Report")) }
            },
            dismissButton = {
                OutlinedButton(onClick = { showMenu = false; showBlockConfirm = true }) {
                    Text(LocaleStore.text("이 캐릭터 차단", "Block this character"), color = DokiColors.UrgentRed)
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
                notice = LocaleStore.text("신고가 접수되었습니다", "Your report was submitted")
            },
        )
    }
    if (showBlockConfirm) {
        AlertDialog(
            onDismissRequest = { showBlockConfirm = false },
            title = { Text(LocaleStore.text("{name}을 차단할까요?", "Block {name}?").replace("{name}", item.character.name)) },
            text = { Text(LocaleStore.text("차단하면 이 캐릭터의 콘텐츠가 더 이상 표시되지 않습니다. 설정 > 차단 목록에서 해제할 수 있습니다.", "This character's content will no longer appear. You can unblock them in Settings > Blocked accounts.")) },
            confirmButton = {
                Button(onClick = {
                    showBlockConfirm = false
                    item.character.id.toIntOrNull()?.let { id ->
                        scope.launch {
                            if (repository.blockCharacter(id)) onBack()
                            else notice = LocaleStore.text("차단하지 못했습니다. 다시 시도해 주세요.", "Couldn't block. Please try again.")
                        }
                    }
                }) { Text(LocaleStore.text("차단하기", "Block")) }
            },
            dismissButton = { OutlinedButton(onClick = { showBlockConfirm = false }) { Text(LocaleStore.text("취소", "Cancel")) } },
        )
    }
    notice?.let { message ->
        AlertDialog(
            onDismissRequest = { notice = null },
            title = { Text(message) },
            confirmButton = { Button(onClick = { notice = null }) { Text(LocaleStore.text("확인", "OK")) } },
        )
    }
}

/** 숏츠 목록의 어두운 바탕. 재생 화면·하단 바와 이어진다. */
private val ShortsListBackground = Color(0xFF0B0B0E)
private val ShortsCardBackground = Color(0xFF17181D)

/**
 * 바로 재생의 목록은 화면 모드를 따른다(시안 L1). 재생 화면은 영상에 집중하게 늘 어둡다(L4).
 * 라이트는 홈 라이트와 같은 바탕·글자에 흰 카드와 옅은 그림자.
 */
private class ShortsListColors(
    val background: Color,
    val card: Color,
    val text: Color,
    val muted: Color,
    val chip: Color,
    val chipActive: Color,
    val chipActiveText: Color,
    val light: Boolean,
)

private fun shortsListColors(light: Boolean) = if (light) {
    ShortsListColors(Color(0xFFF8F9FB), Color.White, Color(0xFF07080A), Color(0xFF7C8590), Color(0xFFECEEF2), Color(0xFF07080A), Color(0xFFF8F9FB), true)
} else {
    ShortsListColors(ShortsListBackground, ShortsCardBackground, Color.White, Color(0xFF9AA0A8), ShortsCardBackground, Color.White, Color(0xFF07080A), false)
}
private val ShortsUnseenRing = Brush.linearGradient(listOf(Color(0xFFFF578A), Color(0xFFFFB36B)))
private val ShortsSeenRing = Brush.linearGradient(listOf(Color(0xFF2A2B31), Color(0xFF2A2B31)))

@OptIn(ExperimentalFoundationApi::class, androidx.compose.material3.ExperimentalMaterial3Api::class)
@Composable
private fun ShortsGridScreen(
    restoreIndex: Int,
    restoreOffset: Int,
    shorts: List<ShortItem>,
    /** 홈 데이터를 아직 받는 중인가. 그동안은 빈 안내 대신 로딩 표시를 둔다. */
    loading: Boolean,
    onPlayShort: (Int, Int, Int) -> Unit,
    /** 다음 장을 받아 붙인다. 더 받았으면 true. */
    onLoadMore: suspend () -> Boolean,
    /** 서버가 게스트라 목록을 잘라 준 경우(`guest_limited`). 격자 끝에 안내를 세운다. */
    guestLimited: Boolean = false,
    onLogin: () -> Unit = {},
    /** 고른 캐릭터 id. null 이면 전체. 재생 화면도 이 범위 안에서 넘긴다. */
    selectedCharacterId: String? = null,
    onSelectCharacter: (String?) -> Unit = {},
    /** 당겨서 새로고침. 첫 장부터 다시 받는다. */
    onRefresh: suspend () -> Unit = {},
    onVideoCall: (DokiCharacter) -> Unit = {},
    onProfile: (DokiCharacter) -> Unit = {},
    /** 미리보기에서 좋아요를 바꿨다. 부모 목록에도 적어 재생 화면과 어긋나지 않게 한다. */
    onLikeChanged: (Int, Boolean) -> Unit = { _, _ -> },
    repository: DokiRepository? = null,
    /** 숏츠 탭을 다시 누를 때마다 늘어난다. 늘면 맨 위로 올린다. */
    scrollToTop: Int = 0,
    /** 바로 재생 화면의 목록. 캐릭터 동그라미 대신 칩을, 사진+글 카드를 쓴다. */
    playFirst: Boolean = false,
    selectedCategory: String? = null,
    /** 고른 칩의 쇼츠. 받는 중이면 null. */
    categoryItems: List<ShortItem>? = null,
    onSelectCategory: (String?) -> Unit = {},
    /** 마지막으로 재생한 편. "재생 중"으로 표시한다. */
    playingId: Int? = null,
) {
    if (!RemoteConfig.current.androidShortsV2Enabled) {
        ShortsGridScreenLegacy(
            restoreIndex = restoreIndex, restoreOffset = restoreOffset, onLoadMore = onLoadMore, shorts = shorts,
            loading = loading, onPlayShort = onPlayShort, guestLimited = guestLimited, onLogin = onLogin,
        )
        return
    }
    fun t(ko: String, en: String) = LocaleStore.text(ko, en)
    val context = LocalContext.current
    val scope = rememberCoroutineScope()
    if (shorts.isEmpty() && loading) {
        // iOS `ShortsView` 첫 로딩과 같다 — 어두운 바탕에 아래쪽 "쇼츠를 불러오는 중" 알약.
        Box(
            Modifier.fillMaxSize().background(
                Brush.verticalGradient(listOf(Color(0xFF0E0E12), Color(0xFF040406))),
            ),
        ) {
            Box(Modifier.align(Alignment.BottomCenter).padding(bottom = 16.dp)) {
                ShortsFeedStatus(loading = true, failed = false, onRetry = {})
            }
        }
        return
    }
    if (shorts.isEmpty()) {
        EmptyState(t("표시할 숏츠가 없습니다", "No shorts to show"), t("API 응답에 숏츠가 없습니다.", "No shorts were returned."))
        return
    }

    LaunchedEffect(Unit) { ShortsSeen.load(context) }
    val seen = remember(ShortsSeen.ids) { ShortsSeen.ids.toSet() }
    // 동그라미 줄은 목록에 나온 순서대로. 새 캐릭터가 늘면 그대로 뒤에 붙는다.
    val people = remember(shorts) { shorts.map { it.character }.distinctBy { it.id } }
    val picked = people.firstOrNull { it.id == selectedCharacterId }?.takeUnless { playFirst }
    val filtering = playFirst && selectedCategory != null
    val visible = remember(shorts, picked, filtering, categoryItems) {
        when {
            filtering -> categoryItems.orEmpty()
            picked == null -> shorts
            else -> shorts.filter { it.character.id == picked.id }
        }
    }
    var categories by remember { mutableStateOf<com.dokilabs.android.data.CharacterCategories?>(null) }
    LaunchedEffect(playFirst) { if (playFirst) categories = repository?.loadCharacterCategories() }
    // 목록을 처음 열면 한 번만 길게 누르기를 알려 준다. 해 본 사람에게는 띄우지 않는다.
    var previewHint by remember { mutableStateOf(false) }
    LaunchedEffect(playFirst) {
        if (!playFirst || ShortsHints.shown(context, ShortsHints.PREVIEW)) return@LaunchedEffect
        delay(1_000)
        if (ShortsHints.shown(context, ShortsHints.PREVIEW)) return@LaunchedEffect
        ShortsHints.markShown(context, ShortsHints.PREVIEW)
        previewHint = true
        delay(3_000)
        previewHint = false
    }
    fun unseen(characterId: String?) = shorts.count { (characterId == null || it.character.id == characterId) && it.id !in seen }

    val gridState = androidx.compose.foundation.lazy.staggeredgrid.rememberLazyStaggeredGridState(
        initialFirstVisibleItemIndex = restoreIndex,
        initialFirstVisibleItemScrollOffset = restoreOffset,
    )

    var loadFailed by remember { mutableStateOf(false) }
    var retryVersion by remember { mutableIntStateOf(0) }
    var loadingMore by remember { mutableStateOf(false) }
    var exhausted by remember { mutableStateOf(false) }
    var refreshing by remember { mutableStateOf(false) }
    var preview by remember { mutableStateOf<ShortItem?>(null) }
    val likedOverride = remember { mutableStateMapOf<Int, Boolean>() }
    fun isLiked(item: ShortItem) = likedOverride[item.id] ?: item.liked
    // 서버 목록을 다 받으면 처음부터 다시 이어 붙여 끝없이 내려가게 한다(iOS ShortsView `cycles`).
    // 캐릭터를 골랐을 때는 반복하지 않는다 — 같은 몇 편이 되풀이되면 고장으로 읽힌다.
    var cycles by remember { mutableIntStateOf(1) }
    val tiles = remember(visible, cycles, picked, filtering) {
        val rounds = if (picked == null && !filtering) cycles else 1
        (0 until rounds).flatMap { cycle -> visible.map { cycle to it } }
    }

    suspend fun loadOnce() {
        loadingMore = true
        try {
            if (!onLoadMore()) exhausted = true
        } catch (error: CancellationException) {
            throw error
        } catch (_: Exception) {
            loadFailed = true
        } finally {
            loadingMore = false
        }
    }

    // 끝에서 여섯 칸 남았을 때 미리 부른다. 바닥에 닿고서야 부르면 스크롤이 한 번 멈춘다.
    LaunchedEffect(gridState, shorts.size, exhausted, guestLimited, retryVersion, cycles, picked, filtering) {
        // 게스트는 서버가 이미 잘라 줬다. 더 달라고 해 봐야 같은 세 편이 다시 올 뿐이다.
        // 칩은 한 번에 다 받아 온다.
        if (guestLimited || filtering) return@LaunchedEffect
        snapshotFlow {
            val info = gridState.layoutInfo
            Pair(info.visibleItemsInfo.lastOrNull()?.index ?: 0, info.totalItemsCount)
        }.collect { (lastVisible, total) ->
            if (loadingMore || loadFailed) return@collect
            if (lastVisible < total - 6) return@collect
            if (exhausted) {
                if (picked == null) cycles += 1
                return@collect
            }
            loadOnce()
        }
    }
    // 캐릭터를 고르면 그 캐릭터 편이 다 모이도록 남은 장을 마저 받는다(편수가 맞게).
    LaunchedEffect(picked?.id) {
        if (picked == null || guestLimited) return@LaunchedEffect
        repeat(5) { if (exhausted || loadFailed) return@LaunchedEffect; loadOnce() }
    }
    LaunchedEffect(scrollToTop) { if (scrollToTop > 0) gridState.animateScrollToItem(0) }

    fun play(item: ShortItem) = onPlayShort(item.id, gridState.firstVisibleItemIndex, gridState.firstVisibleItemScrollOffset)
    fun pick(id: String?) {
        onSelectCharacter(if (id == selectedCharacterId) null else id)
        scope.launch { gridState.scrollToItem(0) }
    }

    val colors = shortsListColors(light = playFirst && !ThemeStore.isDark)
    Box(Modifier.fillMaxSize().background(colors.background).statusBarsPadding()) {
        androidx.compose.material3.pulltorefresh.PullToRefreshBox(
            isRefreshing = refreshing,
            onRefresh = {
                scope.launch {
                    refreshing = true
                    try {
                        onRefresh()
                        exhausted = false
                        loadFailed = false
                        cycles = 1
                    } finally {
                        refreshing = false
                    }
                }
            },
            modifier = Modifier.fillMaxSize(),
        ) {
            androidx.compose.foundation.lazy.staggeredgrid.LazyVerticalStaggeredGrid(
                columns = androidx.compose.foundation.lazy.staggeredgrid.StaggeredGridCells.Fixed(2),
                state = gridState,
                modifier = Modifier.fillMaxSize(),
                contentPadding = PaddingValues(start = 8.dp, end = 8.dp, bottom = 24.dp),
                horizontalArrangement = Arrangement.spacedBy(6.dp),
                verticalItemSpacing = 6.dp,
            ) {
                item(key = "title", span = androidx.compose.foundation.lazy.staggeredgrid.StaggeredGridItemSpan.FullLine) {
                    Text(
                        t("숏츠", "Shorts"),
                        color = colors.text,
                        fontSize = 22.sp,
                        fontWeight = FontWeight.Black,
                        modifier = Modifier.padding(start = 8.dp, top = 16.dp, bottom = 4.dp),
                    )
                }
                if (playFirst) {
                    categories?.let { chips ->
                        item(key = "chips", span = androidx.compose.foundation.lazy.staggeredgrid.StaggeredGridItemSpan.FullLine) {
                            ShortsCategoryChips(chips, selectedCategory, colors) { key ->
                                onSelectCategory(key)
                                scope.launch { gridState.scrollToItem(0) }
                            }
                        }
                    }
                    if (filtering && categoryItems?.isEmpty() == true) {
                        item(key = "empty", span = androidx.compose.foundation.lazy.staggeredgrid.StaggeredGridItemSpan.FullLine) {
                            Text(
                                t("아직 영상이 없어요", "No videos yet"),
                                color = colors.muted,
                                fontSize = 14.sp,
                                textAlign = TextAlign.Center,
                                modifier = Modifier.fillMaxWidth().padding(vertical = 48.dp),
                            )
                        }
                    }
                } else item(key = "people", span = androidx.compose.foundation.lazy.staggeredgrid.StaggeredGridItemSpan.FullLine) {
                    Row(
                        Modifier.horizontalScroll(rememberScrollState()).padding(horizontal = 4.dp, vertical = 6.dp),
                        horizontalArrangement = Arrangement.spacedBy(12.dp),
                    ) {
                        val all = unseen(null)
                        ShortsPersonChip(
                            label = t("전체", "All"),
                            character = null,
                            selected = picked == null,
                            sub = "",
                            unseen = all > 0,
                            onClick = { pick(null) },
                        )
                        people.forEach { person ->
                            val n = unseen(person.id)
                            ShortsPersonChip(
                                label = person.name,
                                character = person,
                                selected = picked?.id == person.id,
                                sub = if (n > 0) t("안 본 {n}편", "{n} new").replace("{n}", n.toString()) else t("다 봤어요", "All watched"),
                                unseen = n > 0,
                                onClick = { pick(person.id) },
                            )
                        }
                    }
                }
                if (picked != null) {
                    item(key = "picked", span = androidx.compose.foundation.lazy.staggeredgrid.StaggeredGridItemSpan.FullLine) {
                        ShortsPickedCard(
                            character = picked,
                            total = visible.size,
                            unseen = unseen(picked.id),
                            onClose = { pick(null) },
                            onVideoCall = { onVideoCall(picked) },
                            onProfile = { onProfile(picked) },
                        )
                    }
                }
                items(tiles, key = { (cycle, item) -> "$cycle-${item.id}" }) { (_, item) ->
                    if (playFirst) {
                        ShortsCard(
                            colors = colors,
                            item = item,
                            seen = item.id in seen,
                            playing = item.id == playingId,
                            onClick = { play(item) },
                            onLongClick = {
                                ShortsHints.markShown(context, ShortsHints.PREVIEW)
                                previewHint = false
                                preview = item
                            },
                        )
                    } else {
                        ShortsTile(
                            item = item,
                            seen = item.id in seen,
                            onClick = { play(item) },
                            onLongClick = { preview = item },
                        )
                    }
                }
                // 게스트 벽. 웹 ShortsPlayerPage 의 GuestGate 와 같은 문구를 쓴다 —
                // 세 편 뒤에 빈 여백만 남으면 목록이 고장 난 것처럼 보인다.
                if (guestLimited) {
                    item(key = "guest", span = androidx.compose.foundation.lazy.staggeredgrid.StaggeredGridItemSpan.FullLine) {
                        Column(
                            Modifier.fillMaxWidth().padding(horizontal = 20.dp, vertical = 36.dp),
                            horizontalAlignment = Alignment.CenterHorizontally,
                        ) {
                            Text(t("여기까지가 미리보기예요", "That's the end of the preview"), color = Color.White, fontSize = 16.sp, fontWeight = FontWeight.Bold)
                            Text(
                                LocaleStore.text("게스트는 목록의 {n}편 중 {limit}편까지 재생할 수 있어요.\n로그인하면 전부 볼 수 있어요.", "Guests can play {limit} of the {n} shorts shown.\nSign in to watch them all.")
                                    .replace("{n}", shorts.size.toString())
                                    .replace("{limit}", RemoteConfig.current.guestShortsLimit.toString()),
                                color = Color(0xFFB8BEC6),
                                fontSize = 13.sp,
                                textAlign = TextAlign.Center,
                                modifier = Modifier.padding(top = 8.dp),
                            )
                            Button(
                                onClick = onLogin,
                                colors = ButtonDefaults.buttonColors(containerColor = DokiColors.RomancePinkAction),
                                shape = CircleShape,
                                modifier = Modifier.padding(top = 18.dp).height(46.dp),
                            ) {
                                Text(t("로그인하고 전부 보기", "Sign in to see all"), color = Color.White, fontWeight = FontWeight.Bold, fontSize = 14.sp)
                            }
                        }
                    }
                }
            }
        }
        if (loadingMore || loadFailed || (filtering && categoryItems == null)) {
            Box(Modifier.align(Alignment.BottomCenter)) {
                ShortsFeedStatus(loadingMore || (filtering && categoryItems == null), loadFailed, onRetry = {
                    loadFailed = false
                    retryVersion += 1
                })
            }
        }
        if (previewHint) {
            ShortsHintBubble(
                LocaleStore.text("꾹 누르면 미리 볼 수 있어요", "Press and hold to preview"),
                // 첫 줄 카드의 "재생 중" 표시를 가리지 않게 화면 가운데에 띄운다.
                Modifier.align(Alignment.Center),
            )
        }
    }

    preview?.let { item ->
        ShortsPreviewDialog(
            item = item,
            liked = isLiked(item),
            onDismiss = { preview = null },
            onOpen = { preview = null; play(item) },
            onVideoCall = { preview = null; onVideoCall(item.character) },
            onToggleLike = {
                val willLike = !isLiked(item)
                likedOverride[item.id] = willLike
                onLikeChanged(item.id, willLike)
                scope.launch {
                    val ok = repository?.setShortLiked(item.id, willLike) ?: true
                    if (!ok) {
                        likedOverride[item.id] = !willLike
                        onLikeChanged(item.id, !willLike)
                    }
                }
            },
        )
    }
}

/** 캐릭터 동그라미. 안 본 편이 있으면 분홍 고리, 고르면 흰 고리. */
@Composable
private fun ShortsPersonChip(
    label: String,
    character: DokiCharacter?,
    selected: Boolean,
    sub: String,
    unseen: Boolean,
    onClick: () -> Unit,
) {
    val ring = when {
        selected -> Brush.linearGradient(listOf(Color.White, Color.White))
        unseen -> ShortsUnseenRing
        else -> ShortsSeenRing
    }
    Column(
        Modifier
            .width(64.dp)
            .clip(RoundedCornerShape(12.dp))
            .clickable(onClick = onClick)
            .semantics { this.selected = selected },
        horizontalAlignment = Alignment.CenterHorizontally,
    ) {
        Box(
            Modifier.size(60.dp).clip(CircleShape).background(ring).padding(2.5.dp)
                .clip(CircleShape).background(ShortsListBackground).padding(2.5.dp),
            contentAlignment = Alignment.Center,
        ) {
            if (character != null) {
                DokiImage(character.imageUrl, character.name, ContentScale.Crop, Modifier.fillMaxSize().clip(CircleShape))
            } else {
                Box(Modifier.fillMaxSize().clip(CircleShape).background(Color(0xFF1E1F24)), contentAlignment = Alignment.Center) {
                    Icon(Icons.Default.GridView, null, tint = Color.White, modifier = Modifier.size(22.dp))
                }
            }
        }
        Text(
            label,
            color = if (selected) Color.White else Color(0xFFC4C9D0),
            fontSize = 12.sp,
            fontWeight = if (selected) FontWeight.Bold else FontWeight.Medium,
            maxLines = 1,
            overflow = TextOverflow.Ellipsis,
            modifier = Modifier.padding(top = 4.dp),
        )
        Text(
            sub,
            color = if (unseen) Color(0xFFFF8FB0) else Color(0xFF7C8590),
            fontSize = 10.sp,
            maxLines = 1,
        )
    }
}

/** 캐릭터를 고르면 목록 위에 뜨는 소개 카드. 영상통화로 바로 이어진다. */
@Composable
private fun ShortsPickedCard(
    character: DokiCharacter,
    total: Int,
    unseen: Int,
    onClose: () -> Unit,
    onVideoCall: () -> Unit,
    onProfile: () -> Unit,
) {
    Column(
        Modifier
            .fillMaxWidth()
            .padding(horizontal = 4.dp, vertical = 6.dp)
            .clip(RoundedCornerShape(16.dp))
            .background(ShortsCardBackground)
            .padding(14.dp),
        verticalArrangement = Arrangement.spacedBy(12.dp),
    ) {
        Row(verticalAlignment = Alignment.CenterVertically) {
            DokiImage(character.imageUrl, character.name, ContentScale.Crop, Modifier.size(52.dp).clip(CircleShape))
            Column(Modifier.weight(1f).padding(start = 12.dp)) {
                Text(character.name, color = Color.White, fontSize = 17.sp, fontWeight = FontWeight.Black)
                Text(
                    LocaleStore.text("숏츠 {n}편 · 안 본 {m}편", "{n} shorts · {m} new")
                        .replace("{n}", total.toString())
                        .replace("{m}", unseen.toString()),
                    color = Color(0xFF9AA0A8),
                    fontSize = 12.sp,
                )
            }
            IconButton(onClick = onClose) {
                Icon(Icons.Default.Close, LocaleStore.text("전체 보기로", "Show all"), tint = Color(0xFF9AA0A8))
            }
        }
        Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
            Button(
                onClick = onVideoCall,
                colors = ButtonDefaults.buttonColors(containerColor = DokiColors.RomancePinkAction),
                shape = CircleShape,
                modifier = Modifier.weight(1f).height(44.dp),
            ) {
                Icon(Icons.Default.Videocam, null, tint = Color.White, modifier = Modifier.size(18.dp))
                Spacer(Modifier.width(6.dp))
                Text(LocaleStore.text("영상통화", "Video call"), color = Color.White, fontWeight = FontWeight.Bold, fontSize = 14.sp)
            }
            OutlinedButton(
                onClick = onProfile,
                shape = CircleShape,
                border = androidx.compose.foundation.BorderStroke(1.dp, Color(0xFF3A3B42)),
                modifier = Modifier.weight(1f).height(44.dp),
            ) {
                Text(LocaleStore.text("프로필 보기", "View profile"), color = Color.White, fontWeight = FontWeight.Bold, fontSize = 14.sp)
            }
        }
    }
}

/**
 * 목록 한 칸. 높이는 원본 비율을 따르되 9:16 보다 길거나 정사각보다 납작해지지 않게 막는다.
 * 크기를 모르는 편(서버에 값이 없을 때)은 4:3 세로로 둔다.
 */
@OptIn(ExperimentalFoundationApi::class)
@Composable
private fun ShortsTile(
    item: ShortItem,
    seen: Boolean,
    onClick: () -> Unit,
    onLongClick: () -> Unit,
) {
    val haptic = androidx.compose.ui.platform.LocalHapticFeedback.current
    val interaction = remember { MutableInteractionSource() }
    val pressed by interaction.collectIsPressedAsState()
    val scale by animateFloatAsState(if (pressed) 0.96f else 1f, spring(dampingRatio = 0.7f), label = "shortTile")
    val ratio = (item.aspect ?: 0.75f).coerceIn(9f / 16f, 1f)
    Box(
        Modifier
            .fillMaxWidth()
            .aspectRatio(ratio)
            .graphicsLayer { scaleX = scale; scaleY = scale }
            .clip(RoundedCornerShape(10.dp))
            .background(Color.Black)
            .combinedClickable(
                interactionSource = interaction,
                indication = null,
                onClick = onClick,
                onLongClick = {
                    haptic.performHapticFeedback(androidx.compose.ui.hapticfeedback.HapticFeedbackType.LongPress)
                    onLongClick()
                },
                onLongClickLabel = LocaleStore.text("미리보기", "Preview"),
            ),
    ) {
        ShortThumbnail(item, Modifier.fillMaxSize().alpha(if (seen) 0.45f else 1f), contentScale = ContentScale.Crop)
        Box(
            Modifier
                .fillMaxSize()
                .background(Brush.verticalGradient(0.45f to Color.Transparent, 1f to Color.Black.copy(alpha = 0.8f))),
        )
        // 아직 안 산 유료 편. 서버가 흐린 사본을 썸네일로 주고, 칸에는 자물쇠와 가격을 단다.
        item.paidOffer?.takeIf { StorePolicy.sellsDigitalGoods }?.let { offer ->
            PaidLockChip(offer.price, Modifier.align(Alignment.TopStart).padding(8.dp))
        }
        // 본인인증 전이라 못 보는 편. 흐린 사본 위에 자물쇠만 단다.
        if (item.adultLocked) ContentLockBadge(Modifier.align(Alignment.TopStart).padding(8.dp))
        if (seen) {
            Text(
                LocaleStore.text("봤어요", "Watched"),
                color = Color(0xFFD1D5DB),
                fontSize = 11.sp,
                modifier = Modifier
                    .align(Alignment.TopEnd)
                    .padding(8.dp)
                    .clip(RoundedCornerShape(10.dp))
                    .background(Color.Black.copy(alpha = 0.55f))
                    .padding(horizontal = 8.dp, vertical = 3.dp),
            )
        }
        Column(
            Modifier.align(Alignment.BottomStart).fillMaxWidth().padding(10.dp),
            verticalArrangement = Arrangement.spacedBy(6.dp),
        ) {
            if (item.caption.isNotBlank()) {
                Text(
                    item.caption,
                    color = Color.White,
                    fontSize = 14.sp,
                    lineHeight = 19.sp,
                    fontWeight = FontWeight.Bold,
                    maxLines = 2,
                    overflow = TextOverflow.Ellipsis,
                )
            }
            Row(verticalAlignment = Alignment.CenterVertically) {
                DokiImage(item.character.imageUrl, null, ContentScale.Crop, Modifier.size(18.dp).clip(CircleShape))
                Text(
                    item.character.name,
                    color = Color.White.copy(alpha = 0.85f),
                    fontSize = 12.sp,
                    maxLines = 1,
                    modifier = Modifier.padding(start = 6.dp),
                )
            }
        }
    }
}

/** 숏츠 목록의 사진+글 카드(바로 재생). 눌러서 재생, 길게 눌러 미리보기는 격자 칸과 같다. */
@OptIn(ExperimentalFoundationApi::class)
@Composable
private fun ShortsCard(
    colors: ShortsListColors,
    item: ShortItem,
    seen: Boolean,
    playing: Boolean,
    onClick: () -> Unit,
    onLongClick: () -> Unit,
) {
    val haptic = androidx.compose.ui.platform.LocalHapticFeedback.current
    val ratio = (item.aspect ?: 0.75f).coerceIn(9f / 16f, 1f)
    Column(
        Modifier
            .fillMaxWidth()
            .then(if (colors.light) Modifier.shadow(3.dp, RoundedCornerShape(14.dp), ambientColor = Color(0x22000000), spotColor = Color(0x22000000)) else Modifier)
            .clip(RoundedCornerShape(14.dp))
            .background(colors.card)
            .then(if (playing) Modifier.border(2.dp, DokiColors.RomancePink, RoundedCornerShape(14.dp)) else Modifier)
            .combinedClickable(
                onClick = onClick,
                onLongClick = {
                    haptic.performHapticFeedback(androidx.compose.ui.hapticfeedback.HapticFeedbackType.LongPress)
                    onLongClick()
                },
                onLongClickLabel = LocaleStore.text("미리보기", "Preview"),
            ),
    ) {
        Box(Modifier.fillMaxWidth().aspectRatio(ratio).background(Color.Black)) {
            ShortThumbnail(item, Modifier.fillMaxSize().alpha(if (seen && !playing) 0.45f else 1f), contentScale = ContentScale.Crop)
            item.paidOffer?.takeIf { StorePolicy.sellsDigitalGoods }?.let { offer ->
                PaidLockChip(offer.price, Modifier.align(Alignment.TopStart).padding(8.dp))
            }
            if (item.adultLocked) ContentLockBadge(Modifier.align(Alignment.TopStart).padding(8.dp))
            val label = when {
                playing -> LocaleStore.text("재생 중", "Playing")
                seen -> LocaleStore.text("봤어요", "Watched")
                else -> null
            }
            label?.let {
                Text(
                    it,
                    color = Color(0xFFD1D5DB),
                    fontSize = 11.sp,
                    modifier = Modifier
                        .align(Alignment.TopEnd)
                        .padding(8.dp)
                        .clip(RoundedCornerShape(10.dp))
                        .background(Color.Black.copy(alpha = 0.55f))
                        .padding(horizontal = 8.dp, vertical = 3.dp),
                )
            }
        }
        Column(Modifier.padding(start = 10.dp, end = 10.dp, top = 9.dp, bottom = 10.dp)) {
            if (item.caption.isNotBlank()) {
                Text(
                    item.caption,
                    color = colors.text,
                    fontSize = 13.sp,
                    lineHeight = 18.sp,
                    fontWeight = FontWeight.Medium,
                    maxLines = 2,
                    overflow = TextOverflow.Ellipsis,
                    modifier = Modifier.padding(bottom = 8.dp),
                )
            }
            Row(verticalAlignment = Alignment.CenterVertically) {
                DokiImage(item.character.imageUrl, null, ContentScale.Crop, Modifier.size(18.dp).clip(CircleShape))
                Text(
                    item.character.name,
                    color = colors.muted,
                    fontSize = 11.sp,
                    maxLines = 1,
                    overflow = TextOverflow.Ellipsis,
                    modifier = Modifier.padding(start = 6.dp),
                )
            }
        }
    }
}

/** 숏츠 목록의 칩. 홈 칩과 같은 서버 목록을 쓴다. */
@Composable
private fun ShortsCategoryChips(
    categories: com.dokilabs.android.data.CharacterCategories,
    selected: String?,
    colors: ShortsListColors,
    onSelect: (String?) -> Unit,
) {
    val chips = listOf<Pair<String?, String>>(null to categories.allLabel) + categories.categories.map { it.key to it.label }
    Row(
        Modifier.horizontalScroll(rememberScrollState()).padding(horizontal = 8.dp, vertical = 8.dp),
        horizontalArrangement = Arrangement.spacedBy(6.dp),
    ) {
        chips.forEach { (key, label) ->
            val active = key == selected
            Box(
                Modifier
                    .height(32.dp)
                    .clip(RoundedCornerShape(16.dp))
                    .background(if (active) colors.chipActive else colors.chip)
                    .clickable { onSelect(key) }
                    .padding(horizontal = 14.dp),
                contentAlignment = Alignment.Center,
            ) {
                Text(
                    label,
                    color = if (active) colors.chipActiveText else colors.text.copy(alpha = 0.8f),
                    fontSize = 13.sp,
                    fontWeight = if (active) FontWeight.Bold else FontWeight.SemiBold,
                    maxLines = 1,
                )
            }
        }
    }
}

/** 숏츠 화면의 한 번짜리 안내 말풍선. */
@Composable
private fun ShortsHintBubble(text: String, modifier: Modifier = Modifier) {
    Text(
        text,
        color = Color(0xFF07080A),
        fontSize = 13.sp,
        fontWeight = FontWeight.Bold,
        modifier = modifier
            .clip(RoundedCornerShape(10.dp))
            .background(Color.White)
            .padding(horizontal = 12.dp, vertical = 8.dp),
    )
}

/**
 * 길게 누른 쇼츠의 미리보기. 소리 없이 크게 재생하고 아래에 바로 할 일(전체 화면·영상통화·좋아요)을 둔다.
 * 바깥을 누르거나 뒤로가기로 닫는다.
 */
@androidx.annotation.OptIn(markerClass = [androidx.media3.common.util.UnstableApi::class])
@Composable
private fun ShortsPreviewDialog(
    item: ShortItem,
    liked: Boolean,
    onDismiss: () -> Unit,
    onOpen: () -> Unit,
    onVideoCall: () -> Unit,
    onToggleLike: () -> Unit,
) {
    val context = LocalContext.current
    val ratio = (item.aspect ?: 0.75f).coerceIn(9f / 16f, 1f)
    val playable = !item.isPhoto && item.paidOffer == null && !item.adultLocked && !item.videoUrl.isNullOrBlank()
    Dialog(onDismissRequest = onDismiss, properties = DialogProperties(usePlatformDefaultWidth = false, decorFitsSystemWindows = false)) {
        Box(
            Modifier
                .fillMaxSize()
                .background(Color.Black.copy(alpha = 0.6f))
                .clickable(interactionSource = remember { MutableInteractionSource() }, indication = null, onClick = onDismiss),
            contentAlignment = Alignment.Center,
        ) {
            Column(
                Modifier
                    .widthIn(max = 300.dp)
                    .fillMaxWidth(0.78f)
                    // 카드 안을 눌러도 닫히지 않게 바깥 클릭을 막는다.
                    .clickable(interactionSource = remember { MutableInteractionSource() }, indication = null, onClick = {}),
                verticalArrangement = Arrangement.spacedBy(12.dp),
            ) {
                Box(
                    Modifier
                        .fillMaxWidth()
                        .aspectRatio(ratio)
                        .clip(RoundedCornerShape(18.dp))
                        .background(Color.Black),
                ) {
                    ShortThumbnail(item, Modifier.fillMaxSize(), contentScale = ContentScale.Crop)
                    if (playable) {
                        val player = remember(item.id) {
                            ExoPlayer.Builder(context)
                                .setMediaSourceFactory(DefaultMediaSourceFactory(ShortsMediaCache.dataSourceFactory(context)))
                                .build()
                                .apply {
                                    volume = 0f
                                    repeatMode = Player.REPEAT_MODE_ONE
                                    setMediaItem(MediaItem.fromUri(item.videoUrl!!))
                                    prepare()
                                    playWhenReady = true
                                }
                        }
                        DisposableEffect(player) { onDispose { player.release() } }
                        AndroidView(
                            modifier = Modifier.fillMaxSize(),
                            factory = { viewContext ->
                                (LayoutInflater.from(viewContext).inflate(R.layout.view_player_texture, null) as PlayerView).apply {
                                    resizeMode = AspectRatioFrameLayout.RESIZE_MODE_FIT
                                    this.player = player
                                }
                            },
                        )
                        Text(
                            LocaleStore.text("소리 없이 미리보기", "Muted preview"),
                            color = Color.White,
                            fontSize = 11.sp,
                            modifier = Modifier
                                .align(Alignment.TopEnd)
                                .padding(12.dp)
                                .clip(RoundedCornerShape(12.dp))
                                .background(Color.Black.copy(alpha = 0.5f))
                                .padding(horizontal = 10.dp, vertical = 4.dp),
                        )
                    }
                    Box(
                        Modifier
                            .fillMaxSize()
                            .background(Brush.verticalGradient(0.55f to Color.Transparent, 1f to Color.Black.copy(alpha = 0.85f))),
                    )
                    Column(
                        Modifier.align(Alignment.BottomStart).fillMaxWidth().padding(14.dp),
                        verticalArrangement = Arrangement.spacedBy(8.dp),
                    ) {
                        Row(verticalAlignment = Alignment.CenterVertically) {
                            DokiImage(item.character.imageUrl, null, ContentScale.Crop, Modifier.size(28.dp).clip(CircleShape))
                            Text(item.character.name, color = Color.White, fontSize = 14.sp, fontWeight = FontWeight.Bold, modifier = Modifier.padding(start = 8.dp))
                        }
                        if (item.caption.isNotBlank()) {
                            Text(item.caption, color = Color.White, fontSize = 16.sp, lineHeight = 22.sp, fontWeight = FontWeight.Bold, maxLines = 3, overflow = TextOverflow.Ellipsis)
                        }
                    }
                }
                Column(Modifier.fillMaxWidth().clip(RoundedCornerShape(14.dp)).background(Color(0xFF1E1F24))) {
                    ShortsPreviewMenuRow(LocaleStore.text("전체 화면으로 보기", "Watch full screen"), Icons.Default.Fullscreen, Color.White, onOpen)
                    HorizontalDivider(color = Color(0xFF2E2F36))
                    ShortsPreviewMenuRow(
                        LocaleStore.text("{name}과 영상통화", "Video call {name}").replace("{name}", item.character.name),
                        Icons.Default.Videocam,
                        Color(0xFFFF8FB0),
                        onVideoCall,
                        bold = true,
                    )
                    HorizontalDivider(color = Color(0xFF2E2F36))
                    ShortsPreviewMenuRow(
                        if (liked) LocaleStore.text("좋아요 취소", "Unlike") else LocaleStore.text("좋아요", "Like"),
                        if (liked) Icons.Default.Favorite else Icons.Default.FavoriteBorder,
                        if (liked) DokiColors.LikePink else Color.White,
                        onToggleLike,
                    )
                }
            }
        }
    }
}

@Composable
private fun ShortsPreviewMenuRow(label: String, icon: ImageVector, tint: Color, onClick: () -> Unit, bold: Boolean = false) {
    Row(
        Modifier.fillMaxWidth().height(50.dp).clickable(onClick = onClick).padding(horizontal = 16.dp),
        verticalAlignment = Alignment.CenterVertically,
    ) {
        Text(
            label,
            color = if (bold) tint else Color.White,
            fontSize = 15.sp,
            fontWeight = if (bold) FontWeight.Bold else FontWeight.Normal,
            modifier = Modifier.weight(1f),
        )
        Icon(icon, null, tint = tint, modifier = Modifier.size(20.dp))
    }
}

@androidx.annotation.OptIn(markerClass = [androidx.media3.common.util.UnstableApi::class])
@Composable
private fun ShortsPlayerScreen(
    repository: DokiRepository,
    shorts: List<ShortItem>,
    /** 처음 띄울 편의 id. 목록에 없으면 첫 편부터. */
    startId: Int?,
    onBack: () -> Unit,
    onProfile: (DokiCharacter) -> Unit,
    onVideoCall: (DokiCharacter) -> Unit,
    onSignOut: () -> Unit,
    /** 다음 장을 받아 붙인다. 더 받았으면 true. */
    onLoadMore: suspend () -> Boolean = { false },
    /** 서버가 게스트라 목록을 잘라 준 경우. 더 달라고 해 봐야 같은 편이 다시 온다. */
    guestLimited: Boolean = false,
    /** 유료 편을 산 뒤 다시 받은 값. */
    onItemUpdated: (ShortItem) -> Unit = {},
    /** 크레딧 충전으로. 결제가 붙은 뒤에만 불린다. */
    onRecharge: () -> Unit = {},
    /** 홈 데이터를 아직 받는 중인가. 바로 재생으로 들어오면 첫 편이 올 때까지 기다린다. */
    loading: Boolean = false,
    /** 숏츠 탭에서 바로 재생으로 들어왔는가. 뒤로 버튼이 '목록'이 된다. */
    playFirst: Boolean = false,
    /** 지금 재생 중인 편. 목록이 표시한다. */
    onPlaying: (Int) -> Unit = {},
) {
    if (!RemoteConfig.current.androidShortsV2Enabled) {
        ShortsPlayerScreenLegacy(
            repository = repository, shorts = shorts, startId = startId, onBack = onBack, onProfile = onProfile,
            onVideoCall = onVideoCall, onSignOut = onSignOut, onLoadMore = onLoadMore, guestLimited = guestLimited,
            onItemUpdated = onItemUpdated, onRecharge = onRecharge,
        )
        return
    }
    if (shorts.isEmpty() && loading) {
        Box(Modifier.fillMaxSize().background(ShortsListBackground)) {
            Box(Modifier.align(Alignment.BottomCenter).padding(bottom = DokiMetrics.BottomBarOverlayHeight + 16.dp)) {
                ShortsFeedStatus(loading = true, failed = false, onRetry = {})
            }
        }
        return
    }
    if (shorts.isEmpty()) {
        EmptyState(LocaleStore.text("표시할 숏츠가 없습니다", "No shorts to show"), LocaleStore.text("API 응답에 숏츠가 없습니다.", "No shorts were returned."))
        return
    }

    var index by remember { mutableIntStateOf(shortsStartIndex(shorts.map { it.id }, startId)) }
    var profilePreview by remember { mutableStateOf<DokiCharacter?>(null) }
    var previewChat by remember { mutableStateOf(false) }
    profilePreview?.let { target ->
        Dialog(onDismissRequest = { profilePreview = null }, properties = DialogProperties(usePlatformDefaultWidth = false, decorFitsSystemWindows = false)) {
            if (previewChat) {
                ChatRoomScreen(target, repository, onBack = { previewChat = false }, onVideoCall = { profilePreview = null; onVideoCall(target) })
            } else ProfileScreen(repository, target, emptyList(),
                onLogin = { profilePreview = null; onSignOut() },
                onRecharge = { profilePreview = null; onRecharge() },
                onBack = { profilePreview = null },
                onChat = { previewChat = true },
                onVideoCall = { profilePreview = null; onVideoCall(target) },
                onPlayShort = { id ->
                    val targetIndex = shorts.indexOfFirst { it.id == id }
                    if (targetIndex >= 0) index = targetIndex
                    profilePreview = null
                })
        }
    }
    val context = LocalContext.current
    val scope = rememberCoroutineScope()
    var likedIds by remember(shorts) { mutableStateOf(shorts.filter { it.liked }.map { it.id }.toSet()) }
    // 산 뒤 다시 받은 편. 부모 목록이 갱신되기 전에도 이 화면에서 바로 열린다.
    var unlocked by remember { mutableStateOf<Map<Int, ShortItem>>(emptyMap()) }
    /** 구매 시트를 띄운 편. */
    var purchaseTarget by remember { mutableStateOf<ShortItem?>(null) }
    // iOS 재생기에는 필터가 없다 — 상단에는 뒤로가기 하나뿐이다.
    val visibleShorts = shorts.map { unlocked[it.id] ?: it }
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
        // 목록의 "안 본 N편"·"봤어요". 잠겨서 못 본 편은 본 것으로 치지 않는다.
        if (item.paidOffer == null && !item.adultLocked) {
            ShortsSeen.mark(context, item.id)
            // 서버 피드 순서(안 본 편 먼저)용. 실패해도 재생과 상관없다.
            repository.recordShortsView(item.id)
        }
    }
    // 처음 다음 영상으로 넘겼을 때 한 번만 목록 버튼을 알려 준다. 영상은 멈추지 않는다.
    val firstShortId = remember { item.id }
    var listHint by remember { mutableStateOf(false) }
    LaunchedEffect(item.id) {
        onPlaying(item.id)
        if (!playFirst || item.id == firstShortId || ShortsHints.shown(context, ShortsHints.LIST)) return@LaunchedEffect
        ShortsHints.markShown(context, ShortsHints.LIST)
        listHint = true
        try {
            delay(3_000)
        } finally {
            listHint = false
        }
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

    // 이 영상에 소리가 들어 있는가. 없으면 음소거 버튼이 할 일이 없다 (iOS soundless).
    var hasAudio by remember(item.id) { mutableStateOf(true) }
    DisposableEffect(player) {
        val listener = object : Player.Listener {
            override fun onTracksChanged(tracks: androidx.media3.common.Tracks) {
                hasAudio = tracks.groups.any { it.type == androidx.media3.common.C.TRACK_TYPE_AUDIO }
            }
        }
        player.addListener(listener)
        onDispose { player.removeListener(listener) }
    }
    val hasVideo = !item.isPhoto && !item.videoUrl.isNullOrBlank()
    val soundless = !hasVideo || !hasAudio

    // 이 편의 가로÷세로. 영상은 재생기가, 그림은 불러온 크기가 알려 준다. 서버 목록에는
    // 크기가 빠진 편이 있어 거기에 기대지 않는다.
    var mediaRatio by remember(item.id) { mutableStateOf<Float?>(null) }
    DisposableEffect(player, item.id) {
        val listener = object : Player.Listener {
            override fun onVideoSizeChanged(videoSize: androidx.media3.common.VideoSize) {
                if (videoSize.width > 0 && videoSize.height > 0) {
                    mediaRatio = videoSize.width * videoSize.pixelWidthHeightRatio / videoSize.height
                }
            }
        }
        player.addListener(listener)
        onDispose { player.removeListener(listener) }
    }
    // 폰 비율(9:16 언저리) 세로 영상만 화면을 꽉 채운다. 나머지를 꽉 채우면 정사각은 좌우가
    // 절반 넘게 잘린다 — 그런 편은 판 안에 다 보이게 넣고 남는 자리는 같은 그림을 흐려 덮는다.
    val fillsScreen = mediaRatio?.let { it <= PHONE_SHORT_MAX_RATIO } == true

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

    // 끝에서 네 편 남았을 때 다음 장을 붙인다. 목록이 늘어나는 동안에는 moveBy 의 되감기가
    // 닿지 않으므로, 서버에 더 있는 한 처음으로 돌아가지 않고 계속 이어진다
    // (iOS ShortsView 와 같은 규칙 — 서버가 빈 장을 주면 그때부터 반복한다).
    var feedExhausted by remember { mutableStateOf(false) }
    var loadingMore by remember { mutableStateOf(false) }
    var loadFailed by remember { mutableStateOf(false) }
    var retryVersion by remember { mutableIntStateOf(0) }
    LaunchedEffect(index, visibleShorts.size, feedExhausted, guestLimited, retryVersion) {
        if (guestLimited || feedExhausted || loadingMore || loadFailed) return@LaunchedEffect
        if (index < visibleShorts.size - 4) return@LaunchedEffect
        loadingMore = true
        try {
            if (!onLoadMore()) feedExhausted = true
        } catch (error: CancellationException) {
            throw error
        } catch (_: Exception) {
            loadFailed = true
        } finally {
            loadingMore = false
        }
    }
    LaunchedEffect(paused, muted, guestWall, profilePreview) {
        // 벽이 서면 뒤에서 영상이 계속 도는 것도 멈춘다.
        player.playWhenReady = !paused && !guestWall && profilePreview == null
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
        // 다음 서버 페이지가 남은 동안에는 마지막 편에서 첫 편으로 감지 않는다.
        if (delta > 0 && index == size - 1 && !feedExhausted && !guestLimited) {
            drag = Offset.Zero
            return
        }
        index = (index + delta + size) % size
        drag = Offset.Zero
    }

    Box(
        Modifier
            .fillMaxSize()
            .background(Color.Black)
            .pointerInput(item.id, liked, hasVideo) {
                detectTapGestures(
                    // 사진은 멈출 것이 없다 — 일시정지 표시가 뜨면 고장으로 읽힌다 (iOS 와 같다).
                    onTap = { if (hasVideo) paused = !paused },
                    onDoubleTap = {
                        if (!liked) {
                            likedIds = likedIds + item.id
                            scope.launch { repository.setShortLiked(item.id, true) }
                        }
                        burst += 1
                    },
                )
            }
            .pointerInput(item.id, visibleShorts.size, feedExhausted, guestLimited) {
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
        // 폰 비율 세로 영상은 하단 바 위 공간에 **자르지 않고** 맞춘다. 폰이 9:16 보다 길어
        // 위아래에 남는 자리는 아래의 흐린 배경이 덮어 검은 띠로 보이지 않는다.
        // 그 밖의 편은 **같은 크기의 9:16 판**에 다 보이게 넣는다. 정사각·가로 영상을 화면에
        // 비율대로 맞추면 손바닥만 하게 떠서 넘길 때마다 크기가 널뛴다.
        // 판은 하단 바 높이를 비워 두고 서서, 프로필·재생바와 같은 눈높이에 놓인다.
        val mediaModifier = if (fillsScreen) {
            // 하단 바 위까지만 쓴다 — 바에 가리지 않는다. 좌우는 자르지 않는다(사용자 지시).
            Modifier
                .fillMaxSize()
                .padding(bottom = DokiMetrics.BottomBarOverlayHeight)
                .navigationBarsPadding()
        } else {
            Modifier
                .fillMaxSize()
                .padding(bottom = DokiMetrics.BottomBarOverlayHeight)
                .navigationBarsPadding()
                .wrapContentSize(Alignment.Center)
                .aspectRatio(SHORTS_ASPECT_RATIO)
        }
        // 판 밖과 판 안 빈자리를 덮는 흐린 배경. 작게 받아 늘리면 안드로이드 12 미만에서도
        // 흐려 보이고, 12 이상은 blur 가 한 번 더 뭉갠다.
        val backdropUrl = item.thumbnailUrl ?: item.videoUrl.takeIf { item.isPhoto }
        if (backdropUrl != null) {
            AsyncImage(
                model = ImageRequest.Builder(context).data(backdropUrl).size(36).build(),
                contentDescription = null,
                contentScale = ContentScale.Crop,
                modifier = Modifier.fillMaxSize().blur(24.dp).alpha(0.5f),
            )
        }
        val onImageLoaded: (AsyncImagePainter.State.Success) -> Unit = { state ->
            val size = state.painter.intrinsicSize
            if (size.width > 0f && size.height > 0f) mediaRatio = size.width / size.height
        }
        if (item.paidOffer != null || item.adultLocked) {
            // 못 보는 편(안 산 유료·성인 인증 전). 재생 주소가 없고 서버가 흐린 사본만 준다.
            AsyncImage(
                model = item.thumbnailUrl,
                contentDescription = null,
                contentScale = ContentScale.Fit,
                onSuccess = onImageLoaded,
                modifier = mediaModifier,
            )
        } else if (item.isPhoto) {
            // 사진 게시물도 쇼츠로 온다. 재생기에 넣으면 검은 화면만 뜨므로 그림 한 장을
            // 그린다. 세로가 아닌 사진도 잘리지 않게 전부 보여 준다.
            AsyncImage(
                model = item.thumbnailUrl ?: item.videoUrl,
                contentDescription = null,
                contentScale = ContentScale.Fit,
                onSuccess = onImageLoaded,
                modifier = mediaModifier,
            )
        } else {
            AndroidView(
                modifier = mediaModifier,
                factory = { viewContext ->
                    (LayoutInflater.from(viewContext).inflate(R.layout.view_player_texture, null) as PlayerView).apply {
                        this.player = player
                    }
                },
                update = { view ->
                    if (view.player !== player) view.player = player
                    view.resizeMode = AspectRatioFrameLayout.RESIZE_MODE_FIT
                },
            )
        }
        Box(
            Modifier
                .fillMaxSize()
                // iOS 와 같은 그라데이션 — 위는 건드리지 않고 아래만 어둡게 받친다.
                .background(Brush.verticalGradient(listOf(Color.Transparent, Color.Transparent, Color.Black.copy(alpha = 0.55f)))),
        )

        item.paidOffer?.takeIf { StorePolicy.sellsDigitalGoods }?.let { offer ->
            PaidLockOverlay(
                price = offer.price,
                onBuy = { purchaseTarget = item },
                modifier = Modifier.align(Alignment.Center).padding(horizontal = 40.dp),
            )
        }
        if (item.adultLocked && StorePolicy.adultContentEnabled) {
            AdultLockOverlay(
                reason = item.lockReason,
                onVerify = { openIdentityVerification(context) },
                modifier = Modifier.align(Alignment.Center).padding(horizontal = 40.dp),
            )
        }

        AnimatedVisibility(visible = paused && hasVideo, modifier = Modifier.align(Alignment.Center)) {
            Box(Modifier.size(56.dp).clip(CircleShape).background(Color.Black.copy(alpha = 0.45f)), contentAlignment = Alignment.Center) {
                Icon(Icons.Default.PlayArrow, LocaleStore.text("재생", "Play"), tint = Color.White, modifier = Modifier.size(34.dp))
            }
        }

        // 상단에는 뒤로가기 하나뿐이다 (iOS topBar).
        Box(
            Modifier
                .align(Alignment.TopCenter)
                .fillMaxWidth()
                .statusBarsPadding()
                .padding(horizontal = 20.dp, vertical = 14.dp),
        ) {
            if (playFirst) {
                Column {
                    Row(
                        Modifier
                            .height(38.dp)
                            .clip(CircleShape)
                            .background(Color.Black.copy(alpha = 0.45f))
                            .clickable(onClick = onBack)
                            .padding(start = 6.dp, end = 14.dp),
                        verticalAlignment = Alignment.CenterVertically,
                    ) {
                        Icon(Icons.Default.KeyboardArrowLeft, null, tint = Color.White)
                        Text(LocaleStore.text("목록", "List"), color = Color.White, fontSize = 13.sp, fontWeight = FontWeight.Bold)
                    }
                    if (listHint) ShortsHintBubble(LocaleStore.text("여기서 전체 영상을 볼 수 있어요", "See all videos here"), Modifier.padding(top = 8.dp))
                }
            } else {
                IconButton(
                    onClick = onBack,
                    modifier = Modifier
                        .align(Alignment.CenterStart)
                        .size(38.dp)
                        .clip(CircleShape)
                        .background(Color.Black.copy(alpha = 0.35f))
                        .border(1.dp, Color.White.copy(alpha = 0.2f), CircleShape),
                ) {
                    Icon(Icons.Default.ArrowBack, LocaleStore.text("뒤로", "Back"), tint = Color.White)
                }
            }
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
                Column(Modifier.weight(1f)) {
                    Row(
                        Modifier.clickable { profilePreview = item.character },
                        verticalAlignment = Alignment.CenterVertically,
                    ) {
                        Avatar(item.character, 40)
                        Spacer(Modifier.width(10.dp))
                        Text(item.character.name, color = Color.White, fontSize = 15.sp, fontWeight = FontWeight.Bold)
                    }
                    // 제목(서버 caption). 비어 있는 편이 많아 없으면 줄을 두지 않는다.
                    if (item.caption.isNotBlank()) {
                        Text(
                            item.caption,
                            color = Color.White,
                            fontSize = 15.sp,
                            lineHeight = 21.sp,
                            fontWeight = FontWeight.Medium,
                            maxLines = 2,
                            overflow = TextOverflow.Ellipsis,
                            style = LocalTextStyle.current.copy(shadow = Shadow(Color.Black.copy(alpha = 0.5f), blurRadius = 6f)),
                            modifier = Modifier.padding(top = 8.dp, end = 12.dp),
                        )
                    }
                }
                /*
                 * 우측 버튼 열은 프로필과 같은 줄 오른쪽 끝에 앉는다 (iOS bottomControls).
                 * 원 배경을 두지 않고 그림자만 받친다 — 판이 늘어서면 얼굴을 가린다.
                 */
                Column(horizontalAlignment = Alignment.CenterHorizontally, verticalArrangement = Arrangement.spacedBy(20.dp)) {
                    Icon(
                        if (liked) Icons.Default.Favorite else Icons.Default.FavoriteBorder,
                        LocaleStore.text("좋아요", "Like"),
                        tint = if (liked) DokiColors.LikePink else Color.White,
                        modifier = Modifier
                            .size(46.dp)
                            .clickable(indication = null, interactionSource = remember { MutableInteractionSource() }) {
                                val willLike = !liked
                                likedIds = if (willLike) likedIds + item.id else likedIds - item.id
                                if (willLike) burst += 1
                                scope.launch {
                                    val ok = repository.setShortLiked(item.id, willLike)
                                    if (!ok) likedIds = if (willLike) likedIds - item.id else likedIds + item.id
                                }
                            }
                            .padding(8.dp),
                    )
                    // 소리가 없는 영상과 사진은 음소거할 것이 없다. 숨기지 않고 눕힌다 —
                    // 버튼이 사라지면 줄이 흔들리고, 어디 갔나 찾게 된다.
                    Icon(
                        if (soundless || muted) Icons.Default.VolumeOff else Icons.Default.VolumeUp,
                        LocaleStore.text("소리", "Sound"),
                        tint = if (soundless) Color.White.copy(alpha = 0.35f) else Color.White,
                        modifier = Modifier
                            .size(46.dp)
                            .clickable(enabled = !soundless, indication = null, interactionSource = remember { MutableInteractionSource() }) { muted = !muted }
                            .padding(10.dp),
                    )
                    // 신고·차단. 부적절 콘텐츠에 대한 조치 수단이라 재생기에도 둔다.
                    Icon(
                        Icons.Default.MoreHoriz,
                        LocaleStore.text("더보기", "More"),
                        tint = Color.White,
                        modifier = Modifier
                            .size(46.dp)
                            .clickable(indication = null, interactionSource = remember { MutableInteractionSource() }) { showMenu = true }
                            .padding(10.dp),
                    )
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

        if (loadingMore || loadFailed) {
            Box(Modifier.align(Alignment.BottomCenter).padding(bottom = 150.dp)) {
                ShortsFeedStatus(loadingMore, loadFailed, onRetry = {
                    loadFailed = false
                    retryVersion += 1
                })
            }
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

    purchaseTarget?.let { target ->
        val offer = target.paidOffer?.takeIf { StorePolicy.sellsDigitalGoods }
        // 상품이 없으면(이미 열렸거나 무료로 바뀜) 시트를 세우지 않는다.
        if (offer != null) {
            /** 서버에서 이 편을 다시 받아 이 화면과 부모 목록에 적는다. */
            suspend fun reload(): ShortItem? = repository.refetchShort(target)?.also { fresh ->
                unlocked = unlocked + (fresh.id to fresh)
                onItemUpdated(fresh)
            }
            PaidContentSheet(
                offer = offer,
                previewUrl = target.thumbnailUrl,
                characterName = target.character.name,
                characterPhotoUrl = target.character.imageUrl,
                isVideo = !target.isPhoto,
                repository = repository,
                onDismiss = { purchaseTarget = null },
                onPurchased = {
                    scope.launch {
                        // 산 뒤 원본 주소를 다시 받는다. 받은 편이 지금 자리라 바로 재생된다.
                        reload()
                        purchaseTarget = null
                        paused = false
                    }
                },
                onLogin = onSignOut,
                onVerifyIdentity = { openIdentityVerification(context) },
                onRecharge = onRecharge,
                onPriceChanged = { scope.launch { reload()?.let { fresh -> purchaseTarget = fresh } } },
            )
        }
    }

    if (showMenu) {
        AlertDialog(
            onDismissRequest = { showMenu = false },
            title = { Text(LocaleStore.text("{name} 관리", "Manage {name}").replace("{name}", item.character.name)) },
            text = { Text(LocaleStore.text("불편한 콘텐츠를 신고하거나 캐릭터를 차단할 수 있어요.", "You can report inappropriate content or block this character.")) },
            confirmButton = {
                Button(onClick = { showMenu = false; showReport = true }) { Text(LocaleStore.text("신고하기", "Report")) }
            },
            dismissButton = {
                OutlinedButton(onClick = { showMenu = false; showBlockConfirm = true }) {
                    Text(LocaleStore.text("이 캐릭터 차단", "Block this character"), color = DokiColors.UrgentRed)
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
                notice = LocaleStore.text("신고가 접수되었습니다", "Your report was submitted")
            },
        )
    }
    if (showBlockConfirm) {
        AlertDialog(
            onDismissRequest = { showBlockConfirm = false },
            title = { Text(LocaleStore.text("{name}을 차단할까요?", "Block {name}?").replace("{name}", item.character.name)) },
            text = { Text(LocaleStore.text("차단하면 이 캐릭터의 콘텐츠가 더 이상 표시되지 않습니다. 설정 > 차단 목록에서 해제할 수 있습니다.", "This character's content will no longer appear. You can unblock them in Settings > Blocked accounts.")) },
            confirmButton = {
                Button(onClick = {
                    showBlockConfirm = false
                    item.character.id.toIntOrNull()?.let { id ->
                        scope.launch {
                            if (repository.blockCharacter(id)) onBack()
                            else notice = LocaleStore.text("차단하지 못했습니다. 다시 시도해 주세요.", "Couldn't block. Please try again.")
                        }
                    }
                }) { Text(LocaleStore.text("차단하기", "Block")) }
            },
            dismissButton = { OutlinedButton(onClick = { showBlockConfirm = false }) { Text(LocaleStore.text("취소", "Cancel")) } },
        )
    }
    notice?.let { message ->
        AlertDialog(
            onDismissRequest = { notice = null },
            title = { Text(message) },
            confirmButton = { Button(onClick = { notice = null }) { Text(LocaleStore.text("확인", "OK")) } },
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
            Text(LocaleStore.text("여기까지가 미리보기예요", "That's the end of the preview"), color = Color.White, fontSize = 20.sp, fontWeight = FontWeight.Bold)
            Text(
                LocaleStore.text("게스트는 {n}편까지 펼쳐 볼 수 있어요.\n로그인하면 전부 이어서 볼 수 있어요.", "Guests can open up to {n} shorts.\nSign in to keep watching all of them.").replace("{n}", RemoteConfig.current.guestShortsLimit.toString()),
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
                Text(LocaleStore.text("로그인", "Sign in"), color = Color.White, fontSize = 15.sp, fontWeight = FontWeight.Bold)
            }
            // 목록으로는 돌아갈 수 있다. 훑는 것까지 막으면 무엇을 놓치는지 볼 길이
            // 없어져서, 가입할 이유도 같이 사라진다.
            TextButton(onClick = onList) {
                Text(LocaleStore.text("목록으로", "Back to list"), color = Color.White.copy(alpha = 0.5f), fontSize = 15.sp, fontWeight = FontWeight.SemiBold)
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

/**
 * 쇼츠 판의 가로/세로 비(9:16). 올라온 영상 비율이 제각각이라 판을 고정하지 않으면
 * 편마다 크기가 널뛴다. 판 안에서 남는 자리는 검은색이다 (iOS `shortsAspectRatio` 와 같은 값).
 */
private const val SHORTS_ASPECT_RATIO = 9f / 16f

/** 이 값 이하(가로÷세로)면 폰 비율 세로 영상으로 보고 화면을 꽉 채운다. 9:16 은 0.5625, 2:3 은 0.667. */
private const val PHONE_SHORT_MAX_RATIO = 0.6f

private object GuestShortsGate {
    /** 한도는 서버 설정(`guest.shorts_limit`), 없으면 3. */
    private val limit: Int get() = RemoteConfig.current.guestShortsLimit
    private const val PREFS = "dokilabs_session"
    private const val KEY = "guest.shorts.opened"

    /** 이 편을 본 것으로 적고, 한도를 넘었는지 알려 준다. */
    fun record(context: android.content.Context, id: Int): Boolean {
        val prefs = context.getSharedPreferences(PREFS, android.content.Context.MODE_PRIVATE)
        if (!prefs.getBoolean("guest", false)) return false
        val seen = prefs.getStringSet(KEY, emptySet())?.toMutableSet() ?: mutableSetOf()
        if (seen.add(id.toString())) prefs.edit().putStringSet(KEY, seen).apply()
        return seen.size > limit
    }
}

/** 게스트 체험이 막힌 이유. iOS `VideoCallView.GuestBlock`. */
private sealed interface GuestCallBlock {
    /** 체험 통화 횟수를 다 썼다(서버가 판 열기를 거절했다). */
    data class Calls(val limit: Int) : GuestCallBlock
    /** 체험으로 나눌 수 있는 말을 다 썼다(앱이 센다). */
    data class Turns(val limit: Int) : GuestCallBlock
}

/**
 * 게스트가 앱 전체에서 나눌 수 있는 말을 센다. iOS `GuestCallGate` 와 같은 규칙·같은 값이다.
 *
 * **캐릭터별도 통화별도 아니다.** 앱을 통틀어 세 마디다 — 통화마다 세 마디씩 주면 캐릭터를
 * 갈아타며 얼마든지 이어 할 수 있어서 한도가 한도가 아니게 된다.
 *
 * 세션 설정 파일에 둔다. 로그인 화면으로 갈 때 그 파일을 통째로 지우므로, 계정을 만들고
 * 들어와도 벽이 그대로 서는 일이 없다(iOS 는 로그인할 때 `reset()` 한다).
 */
private object GuestCallGate {
    /** 한도는 서버 설정(`game.guest_call_turn_limit`), 없으면 3. */
    val limit: Int get() = RemoteConfig.current.guestCallTurnLimit
    private const val PREFS = "dokilabs_session"
    private const val KEY = "guest.call.turnsSpent"

    private fun prefs(context: android.content.Context) =
        context.getSharedPreferences(PREFS, android.content.Context.MODE_PRIVATE)

    fun exhausted(context: android.content.Context): Boolean = prefs(context).getInt(KEY, 0) >= limit

    fun spend(context: android.content.Context) {
        val p = prefs(context)
        p.edit().putInt(KEY, p.getInt(KEY, 0) + 1).apply()
    }

    fun refund(context: android.content.Context) {
        val p = prefs(context)
        p.edit().putInt(KEY, (p.getInt(KEY, 0) - 1).coerceAtLeast(0)).apply()
    }
}

/**
 * 캐릭터마다 마지막으로 통화한 단계. iOS `LastCallStage` 와 같은 키 모양이다.
 *
 * 여자친구는 단계를 고르지 않고 들어가므로 앱이 대신 뽑는다 — 고르는 규칙은 [pickCallStage].
 * 로그아웃해도 남긴다(iOS 도 UserDefaults 에 그대로 둔다). 다음에 누가 들어오든
 * '직전과 다른 세트'라는 뜻밖에 없어서 지울 이유가 없다.
 */
private object LastCallStage {
    private const val PREFS = "dokilabs_call"
    private fun key(characterId: String) = "lastCallStage.$characterId"

    private fun prefs(context: android.content.Context) =
        context.getSharedPreferences(PREFS, android.content.Context.MODE_PRIVATE)

    fun get(context: android.content.Context, characterId: String): Int? =
        prefs(context).getInt(key(characterId), 0).takeIf { it != 0 }

    /** 직전 것을 뺀 나머지에서 하나를 뽑고, 뽑은 것을 적어 둔다. */
    fun pick(context: android.content.Context, characterId: String, unlocked: List<Int>): Int? =
        pickCallStage(unlocked, get(context, characterId))?.also {
            prefs(context).edit().putInt(key(characterId), it).apply()
        }
}

/*
 * 통화 탭. iOS `ChatListView`(연락처 목록 디자인, PR #45)를 옮겼다.
 *
 * 제목 → 이름 검색 → 거르개(전체·여자친구·도전 중, 각자 수) → 한 목록을 '여자친구'와 '도전 중'
 * 두 묶음으로 나눠 세운다. 예전 안드로이드는 두 칸짜리 탭으로 갈라 큰 카드를 늘어놓아서,
 * 한쪽 탭에 있는 상대는 탭을 바꾸기 전까지 보이지 않았다.
 *
 * 목록은 이 탭이 직접 받는다(iOS `ConversationAPI.list()`). 홈을 받을 때 같이 받은 목록은
 * 들어온 시점에 이미 낡았을 수 있어서다 — 방금 단계를 올렸거나 새로 통화했다.
 */
@OptIn(ExperimentalMaterial3Api::class)
@Composable
private fun ChatListScreen(
    repository: DokiRepository,
    characters: List<DokiCharacter>,
    /** 홈이 이미 들고 있는 목록. 첫 응답 전까지 빈 화면 대신 이걸 세운다. */
    cachedRows: List<ChatRow>,
    onRowsLoaded: (List<ChatRow>) -> Unit,
    onExplore: () -> Unit,
    onRoom: (DokiCharacter) -> Unit,
    onProfile: (DokiCharacter) -> Unit,
    onVideoCall: (DokiCharacter) -> Unit,
) {
    fun t(ko: String, en: String) = LocaleStore.text(ko, en)
    val locale = LocaleStore.get(LocalContext.current)
    var rows by remember { mutableStateOf(cachedRows) }
    var isLoading by remember { mutableStateOf(true) }
    var loadFailed by remember { mutableStateOf(false) }
    var filter by rememberSaveable { mutableStateOf(CallsFilter.All) }
    var searchText by rememberSaveable { mutableStateOf("") }
    var reloadKey by remember { mutableIntStateOf(0) }
    val scope = rememberCoroutineScope()
    val focusManager = androidx.compose.ui.platform.LocalFocusManager.current

    suspend fun load() {
        isLoading = true
        val loaded = repository.loadConversations(characters)
        if (loaded != null) {
            rows = loaded
            loadFailed = false
            onRowsLoaded(loaded)
        } else {
            loadFailed = true
        }
        isLoading = false
    }
    LaunchedEffect(reloadKey) { load() }

    val gf: (ChatRow) -> Boolean = { isGirlfriend(it.character) }
    val sections = callsTabSections(rows, searchText, filter, { it.character.name }, { it.character.handle }, gf)

    Column(
        Modifier
            .fillMaxSize()
            .background(DokiColors.Background)
            .statusBarsPadding(),
    ) {
        Column(
            Modifier.fillMaxWidth().padding(start = 20.dp, end = 20.dp, top = 20.dp, bottom = 14.dp),
            verticalArrangement = Arrangement.spacedBy(16.dp),
        ) {
            Text(t("통화", "Calls"), color = DokiColors.PrimaryText, fontSize = 28.sp, fontWeight = FontWeight.Bold)

            Row(
                Modifier
                    .fillMaxWidth()
                    .height(46.dp)
                    .clip(RoundedCornerShape(14.dp))
                    .background(DokiColors.Surface)
                    .border(1.dp, DokiColors.Border, RoundedCornerShape(14.dp))
                    .padding(horizontal = 14.dp),
                verticalAlignment = Alignment.CenterVertically,
                horizontalArrangement = Arrangement.spacedBy(10.dp),
            ) {
                Icon(Icons.Default.Search, null, tint = DokiColors.SecondaryText, modifier = Modifier.size(18.dp))
                BasicTextField(
                    value = searchText,
                    onValueChange = { searchText = it },
                    singleLine = true,
                    textStyle = LocalTextStyle.current.copy(color = DokiColors.PrimaryText, fontSize = 15.sp),
                    cursorBrush = SolidColor(DokiColors.RomancePinkAction),
                    keyboardOptions = androidx.compose.foundation.text.KeyboardOptions(imeAction = androidx.compose.ui.text.input.ImeAction.Search),
                    keyboardActions = androidx.compose.foundation.text.KeyboardActions(onSearch = { focusManager.clearFocus() }),
                    modifier = Modifier.weight(1f),
                    decorationBox = { inner ->
                        if (searchText.isEmpty()) {
                            Text(t("이름으로 찾기", "Search by name"), color = DokiColors.SecondaryText, fontSize = 15.sp, maxLines = 1)
                        }
                        inner()
                    },
                )
                if (searchText.isNotEmpty()) {
                    Icon(
                        Icons.Default.Cancel,
                        t("검색어 지우기", "Clear search"),
                        tint = DokiColors.SecondaryText,
                        modifier = Modifier.size(18.dp).clip(CircleShape).clickable { searchText = "" },
                    )
                }
            }

            // 거르개는 목록이 있을 때만 — 아무도 없는데 '여자친구 0'을 보여 줄 이유가 없다(iOS 와 같다).
            if (rows.isNotEmpty()) {
                Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                    CallsFilter.entries.forEach { item ->
                        val selected = filter == item
                        val label = when (item) {
                            CallsFilter.All -> t("전체", "All")
                            CallsFilter.Girlfriend -> PartnerLabels.groupTitle(rows.map { it.character.partner })
                            CallsFilter.Challenging -> t("도전 중", "Challenging")
                        }
                        Row(
                            Modifier
                                .height(36.dp)
                                .clip(CircleShape)
                                .background(if (selected) DokiColors.RomancePinkAction else DokiColors.Surface)
                                .border(1.dp, if (selected) Color.Transparent else DokiColors.Border, CircleShape)
                                .clickable { filter = item }
                                .padding(horizontal = 14.dp),
                            verticalAlignment = Alignment.CenterVertically,
                            horizontalArrangement = Arrangement.spacedBy(5.dp),
                        ) {
                            val tint = if (selected) Color.White else DokiColors.SecondaryText
                            Text(label, color = tint, fontSize = 13.sp, fontWeight = FontWeight.SemiBold)
                            Text(
                                "${callsFilterCount(rows, item, gf)}",
                                color = tint.copy(alpha = if (selected) 0.8f else 0.65f),
                                fontSize = 13.sp,
                                fontWeight = FontWeight.SemiBold,
                            )
                        }
                    }
                }
            }
        }

        // 당겨서 새로 고침(iOS `.refreshable`).
        androidx.compose.material3.pulltorefresh.PullToRefreshBox(
            isRefreshing = isLoading && rows.isNotEmpty(),
            onRefresh = { scope.launch { load() } },
            modifier = Modifier.fillMaxSize(),
        ) {
            LazyColumn(
                modifier = Modifier.fillMaxSize(),
                contentPadding = androidx.compose.foundation.layout.PaddingValues(bottom = 20.dp),
            ) {
                when {
                    isLoading && rows.isEmpty() -> item {
                        Box(Modifier.fillMaxWidth().padding(vertical = 40.dp), contentAlignment = Alignment.Center) {
                            CircularProgressIndicator(color = DokiColors.RomancePink, modifier = Modifier.size(28.dp), strokeWidth = 2.5.dp)
                        }
                    }
                    rows.isEmpty() -> item {
                        Column(
                            Modifier.fillMaxWidth().padding(horizontal = 32.dp, vertical = 40.dp),
                            horizontalAlignment = Alignment.CenterHorizontally,
                            verticalArrangement = Arrangement.spacedBy(8.dp),
                        ) {
                            Icon(Icons.Default.Forum, null, tint = DokiColors.SecondaryText.copy(alpha = 0.5f), modifier = Modifier.size(30.dp))
                            Text(
                                if (loadFailed) t("목록을 불러오지 못했어요", "Couldn't load the list")
                                else t("아직 통화한 캐릭터가 없어요", "No calls yet"),
                                color = DokiColors.SecondaryText,
                                fontSize = 13.sp,
                                fontWeight = FontWeight.SemiBold,
                                textAlign = TextAlign.Center,
                            )
                            if (loadFailed) {
                                TextButton(onClick = { reloadKey += 1 }) { Text(t("다시 시도", "Retry"), color = DokiColors.AccentBlue) }
                            } else {
                                TextButton(onClick = onExplore) { Text(t("캐릭터 둘러보기", "Explore characters"), color = DokiColors.AccentBlue) }
                            }
                        }
                    }
                    sections.isEmpty -> item {
                        Column(
                            Modifier.fillMaxWidth().padding(vertical = 56.dp),
                            horizontalAlignment = Alignment.CenterHorizontally,
                            verticalArrangement = Arrangement.spacedBy(12.dp),
                        ) {
                            Icon(Icons.Default.Search, null, tint = DokiColors.SecondaryText.copy(alpha = 0.6f), modifier = Modifier.size(26.dp))
                            Text(
                                if (searchText.isBlank()) t("이 관계에 해당하는 상대가 없어요", "No one in this relationship yet")
                                else t("검색 결과가 없어요", "No results"),
                                color = DokiColors.SecondaryText,
                                fontSize = 14.sp,
                                fontWeight = FontWeight.SemiBold,
                            )
                            if (searchText.isBlank()) {
                                TextButton(onClick = onExplore) { Text(t("캐릭터 둘러보기", "Explore characters"), color = DokiColors.AccentBlue) }
                            } else {
                                TextButton(onClick = { searchText = "" }) { Text(t("검색어 지우기", "Clear search"), color = DokiColors.AccentBlue) }
                            }
                        }
                    }
                    else -> {
                        if (sections.girlfriends.isNotEmpty()) item(key = "section-girlfriend") {
                            CallsContactSection(
                                title = PartnerLabels.groupTitle(sections.girlfriends.map { it.character.partner }),
                                rows = sections.girlfriends,
                                isGirlfriend = true,
                                locale = locale,
                                onRoom = onRoom,
                                onProfile = onProfile,
                                onVideoCall = onVideoCall,
                            )
                        }
                        if (sections.challenges.isNotEmpty()) item(key = "section-challenging") {
                            CallsContactSection(
                                title = t("도전 중", "Challenging"),
                                rows = sections.challenges,
                                isGirlfriend = false,
                                locale = locale,
                                onRoom = onRoom,
                                onProfile = onProfile,
                                onVideoCall = onVideoCall,
                            )
                        }
                    }
                }
            }
        }
    }
}

/** 통화 탭의 한 묶음. 머리말 + 둥근 판 하나에 행을 잇고, 사이에 얇은 줄을 긋는다(iOS `contactSection`). */
@Composable
private fun CallsContactSection(
    title: String,
    rows: List<ChatRow>,
    isGirlfriend: Boolean,
    locale: String,
    onRoom: (DokiCharacter) -> Unit,
    onProfile: (DokiCharacter) -> Unit,
    onVideoCall: (DokiCharacter) -> Unit,
) {
    Column(
        Modifier.fillMaxWidth().padding(start = 20.dp, end = 20.dp, bottom = 22.dp),
        verticalArrangement = Arrangement.spacedBy(8.dp),
    ) {
        Row(
            Modifier.padding(horizontal = 4.dp),
            verticalAlignment = Alignment.CenterVertically,
            horizontalArrangement = Arrangement.spacedBy(6.dp),
        ) {
            Icon(
                // 불꽃이다(iOS flame.fill). 번개는 크레딧에 쓰는 기호라 뜻이 겹친다.
                if (isGirlfriend) Icons.Default.Favorite else Icons.Default.LocalFireDepartment,
                null,
                tint = if (isGirlfriend) DokiColors.RomancePinkAction else DokiColors.ChallengeOrange,
                modifier = Modifier.size(12.dp),
            )
            Text(title, color = DokiColors.SecondaryText, fontSize = 13.sp, fontWeight = FontWeight.Bold)
        }
        Column(
            Modifier
                .fillMaxWidth()
                .clip(RoundedCornerShape(18.dp))
                .background(DokiColors.Surface)
                .border(1.dp, DokiColors.Border, RoundedCornerShape(18.dp)),
        ) {
            rows.forEachIndexed { index, row ->
                CallsContactRow(row, isGirlfriend, locale, onRoom, onProfile, onVideoCall)
                if (index < rows.size - 1) {
                    Box(Modifier.padding(start = 72.dp).fillMaxWidth().height(1.dp).background(DokiColors.Border))
                }
            }
        }
    }
}

/**
 * 통화 탭 한 줄(iOS `contactRow`). 48 동그라미 얼굴 + 이름 + 한 줄 설명, 오른쪽에 42 둥근 버튼.
 *
 * 여자친구는 채팅이 열려 있어 줄을 누르면 채팅방으로, 도전 중 상대는 채팅이 잠겨 있으므로
 * 프로필로 보낸다. 채팅 버튼도 여자친구에게만 단다.
 */
@Composable
private fun CallsContactRow(
    row: ChatRow,
    isGirlfriend: Boolean,
    locale: String,
    onRoom: (DokiCharacter) -> Unit,
    onProfile: (DokiCharacter) -> Unit,
    onVideoCall: (DokiCharacter) -> Unit,
) {
    val character = row.character
    Row(
        Modifier
            .fillMaxWidth()
            .heightIn(min = 76.dp)
            .padding(start = 14.dp, end = 10.dp),
        verticalAlignment = Alignment.CenterVertically,
        horizontalArrangement = Arrangement.spacedBy(8.dp),
    ) {
        Row(
            Modifier
                .weight(1f)
                .heightIn(min = 76.dp)
                .clickable(
                    interactionSource = remember { MutableInteractionSource() },
                    indication = null,
                ) { if (isGirlfriend) onRoom(character) else onProfile(character) },
            verticalAlignment = Alignment.CenterVertically,
            horizontalArrangement = Arrangement.spacedBy(12.dp),
        ) {
            DokiImage(
                imageUrl = character.imageUrl,
                contentDescription = character.name,
                contentScale = ContentScale.Crop,
                modifier = Modifier
                    .size(48.dp)
                    .clip(CircleShape)
                    .background(DokiColors.MutedFill)
                    .border(
                        1.5.dp,
                        if (isGirlfriend) DokiColors.RomancePink.copy(alpha = 0.55f) else DokiColors.ChallengeOrange.copy(alpha = 0.4f),
                        CircleShape,
                    ),
            )
            Column(Modifier.weight(1f), verticalArrangement = Arrangement.spacedBy(4.dp)) {
                Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(6.dp)) {
                    Text(
                        character.name,
                        color = DokiColors.PrimaryText,
                        fontSize = 15.sp,
                        fontWeight = FontWeight.Bold,
                        maxLines = 1,
                        overflow = TextOverflow.Ellipsis,
                    )
                    if (isGirlfriend) {
                        Icon(Icons.Default.Favorite, null, tint = DokiColors.RomancePinkAction, modifier = Modifier.size(10.dp))
                    }
                }
                Text(
                    if (isGirlfriend) row.preview.ifBlank { LocaleStore.text("영상통화와 채팅을 시작해보세요", "Start a video call or chat") }
                    else callsRowStageLabel(locale, character),
                    color = DokiColors.SecondaryText,
                    fontSize = 12.sp,
                    maxLines = 1,
                    overflow = TextOverflow.Ellipsis,
                )
            }
        }
        if (isGirlfriend) {
            CallsRowIcon(
                icon = Icons.Default.ChatBubble,
                label = LocaleStore.text(locale, "채팅: {name}", "Chat: {name}").replace("{name}", character.name),
                filled = false,
            ) { onRoom(character) }
        }
        CallsRowIcon(
            icon = Icons.Default.Videocam,
            label = if (isGirlfriend) LocaleStore.text(locale, "영상통화: {name}", "Video call: {name}").replace("{name}", character.name) else LocaleStore.text(locale, "통화 도전: {name}", "Call challenge: {name}").replace("{name}", character.name),
            filled = true,
        ) { onVideoCall(character) }
    }
}

/**
 * 도전 중 행의 상태말. 서버 단계 이름([StageLabels])이 있으면 그것을 쓴다.
 *
 * 서버 이름은 한 언어로만 온다. 한국어가 아닌 화면에 한글 이름이 섞이면 읽을 수 없으므로,
 * 그때만 앱에 박힌 번역으로 떨어진다(단계 고르기 화면은 서버 이름을 그대로 쓴다).
 */
@Composable
private fun callsRowStageLabel(locale: String, character: DokiCharacter): String {
    val serverLabels = StageLabels.of(character.id)
    val korean = relationshipShortLabel(character.stage, serverLabels, character.partner)
    val fromServer = serverLabels.isNotEmpty() && (character.stage ?: 0) > 0
    if (locale == "ko-KR" && fromServer) return korean
    val hasHangul = korean.any { it in '\uAC00'..'\uD7A3' }
    if (fromServer && !hasHangul) return korean
    // 앱에 박힌 이름은 서버 문구표(`ui.copy`)가 한국어 원문으로 덮을 수 있게 LocaleStore 를 지난다.
    return LocaleStore.text(
        locale,
        relationshipShortLabel(character.stage, partner = character.partner),
        relationshipShortLabelEnglish(character.stage, character.partner),
    )
}

/** 관계 단계 짧은 말의 영어. 일본어는 [JapaneseTranslations] 가 한국어 원문으로 찾는다. */
private fun relationshipShortLabelEnglish(stage: Int?, partner: Partner = Partner.Girlfriend): String = when (stage?.takeIf { it > 0 }) {
    null -> "Before first chat"
    1 -> "Getting to know"
    2 -> "Something's there"
    else -> if (partner == Partner.Boyfriend) "Boyfriend" else "Girlfriend"
}

/** 행 오른쪽의 42 둥근 버튼. 채움(영상)과 연한 분홍(채팅) 두 가지다(iOS `actionIcon`). */
@Composable
private fun CallsRowIcon(icon: ImageVector, label: String, filled: Boolean, onClick: () -> Unit) {
    val interaction = remember { MutableInteractionSource() }
    val pressed by interaction.collectIsPressedAsState()
    val scale by animateFloatAsState(
        targetValue = if (pressed) 0.94f else 1f,
        animationSpec = spring(dampingRatio = 0.72f, stiffness = Spring.StiffnessMedium),
        label = "callsRowIconPress",
    )
    Box(
        Modifier
            .size(42.dp)
            .graphicsLayer { scaleX = scale; scaleY = scale }
            .clip(CircleShape)
            .background(if (filled) DokiColors.RomancePinkAction else DokiColors.RomancePinkSoft)
            .clickable(interactionSource = interaction, indication = null, onClick = onClick),
        contentAlignment = Alignment.Center,
    ) {
        Icon(icon, label, tint = if (filled) Color.White else DokiColors.RomancePinkAction, modifier = Modifier.size(19.dp))
    }
}

@Composable
private fun ChatRoomScreen(
    character: DokiCharacter,
    repository: DokiRepository,
    onBack: () -> Unit,
    onVideoCall: () -> Unit,
    /** 잠긴 사진을 눌렀을 때의 방식. [UnlockImmediately] 로 바꾸면 확인 창 없이 바로 연다. */
    unlockPolicy: ChatPhotoUnlockPolicy = ConfirmBeforeUnlock,
) {
    val scope = rememberCoroutineScope()
    var messages by remember(character.id) { mutableStateOf(emptyList<ChatMessage>()) }
    var historyLoading by remember(character.id) { mutableStateOf(true) }
    var historyFailed by remember(character.id) { mutableStateOf(false) }
    var historyRetry by remember(character.id) { mutableIntStateOf(0) }
    var openingGeneration by remember(character.id) { mutableIntStateOf(0) }
    var sendError by remember(character.id) { mutableStateOf<String?>(null) }
    var failedTurnId by remember(character.id) { mutableStateOf<String?>(null) }
    var draft by remember { mutableStateOf("") }
    var isSending by remember { mutableStateOf(false) }
    var roomStatus by remember { mutableStateOf<String?>(null) }
    var roomPreferences by remember(character.id) { mutableStateOf<RoomPreferences?>(null) }
    var roomBusy by remember(character.id) { mutableStateOf(false) }
    var confirmLeave by remember { mutableStateOf(false) }
    var reportingMessage by remember { mutableStateOf<ChatMessage?>(null) }
    var reportDone by remember { mutableStateOf(false) }
    // 메시지 값이 모자라 서버가 받지 않았다(402). 보내려던 글은 입력창에 그대로 두고 충전을 권한다.
    var creditShort by remember(character.id) { mutableStateOf<CreditShortfall?>(null) }
    var showChatTopUp by remember { mutableStateOf(false) }
    // 확인 창에 띄운 사진 해제 요청, 그리고 지금 서버에 보낸 사진(두 번 눌러도 한 번만 보낸다).
    var pendingPhotoUnlock by remember(character.id) { mutableStateOf<ChatPhotoUnlockRequest?>(null) }
    var unlockingPhotoId by remember(character.id) { mutableStateOf<Int?>(null) }

    /** 사진 한 장을 연다. 확인 창을 거쳤든 바로 왔든 여기로 온다. 열리면 그 말풍선만 원본으로 바꾼다. */
    fun runPhotoUnlock(request: ChatPhotoUnlockRequest) {
        if (unlockingPhotoId != null) return
        unlockingPhotoId = request.photoId
        scope.launch {
            try {
                val url = repository.unlockChatPhoto(character.id, request)
                messages = messages.map { message ->
                    val photo = message.photo
                    if (photo?.photoId != request.photoId) message
                    else message.copy(photo = photo.copy(url = url ?: photo.url, locked = false))
                }
            } catch (cancelled: kotlinx.coroutines.CancellationException) { throw cancelled }
            catch (error: Exception) {
                when (purchaseFailureOf(error.message)) {
                    is PurchaseFailure.Insufficient ->
                        if (StorePolicy.canTopUp) showChatTopUp = true
                        else roomStatus = LocaleStore.text("크레딧이 부족해요.", "Not enough credits.")
                    // 화면이 옛 가격을 보여 줬다. 기록을 다시 받아 새 가격을 띄운다.
                    PurchaseFailure.PriceChanged -> {
                        runCatching { repository.fetchMessages(character.id) }.onSuccess { messages = it }
                        roomStatus = LocaleStore.text("사진 가격이 바뀌었어요. 다시 확인해 주세요.", "The photo's price changed. Please check again.")
                    }
                    PurchaseFailure.Login -> roomStatus = LocaleStore.text("로그인이 필요해요.", "Please sign in.")
                    else -> roomStatus = LocaleStore.text("사진을 열지 못했어요. 잠시 후 다시 시도해 주세요.", "Couldn't open the photo. Please try again shortly.")
                }
            } finally { unlockingPhotoId = null }
        }
    }

    fun onPhotoLockTap(photo: ChatPhoto) {
        if (unlockingPhotoId != null) return
        when (val step = unlockPolicy.onLockTap(photo)) {
            is ChatPhotoUnlockStep.Confirm -> pendingPhotoUnlock = step.request
            is ChatPhotoUnlockStep.Unlock -> runPhotoUnlock(step.request)
            ChatPhotoUnlockStep.Unavailable -> Unit
        }
    }

    fun submitMessage(raw: String) {
        val text = raw.trim()
        if (text.isEmpty() || isSending || historyLoading || historyFailed || failedTurnId != null) return
        openingGeneration += 1
        draft = ""
        isSending = true
        sendError = null
        creditShort = null
        val pendingMessage = ChatMessage(System.nanoTime().toInt(), true, text)
        messages = messages + pendingMessage

        // 크레딧 부족(402)은 서버가 메시지를 받지 않은 것이다 — 말풍선을 거두고 글을 입력창에 되돌린다.
        fun rejectForCredit(shortfall: CreditShortfall) {
            messages = messages.filterNot { it.id == pendingMessage.id }
            if (draft.isBlank()) draft = text
            creditShort = shortfall
        }
        scope.launch {
            try {
                val replyMessageIds = mutableSetOf<Int>()
                val streamed = repository.streamChatTurn(character.id, text, onReplyReady = { reply ->
                    messages = messages.filterNot { it.id in replyMessageIds } +
                        ChatMessage(System.nanoTime().toInt(), false, reply)
                }) { sentence ->
                    val reply = ChatMessage(System.nanoTime().toInt(), false, sentence)
                    replyMessageIds += reply.id
                    messages = messages + reply
                }
                if (streamed.committed) {
                    // 끝까지 받았다. 글 채팅방은 추천 답변을 띄우지 않는다 — 통화 화면에만 있다.
                } else if (streamed.creditShort) {
                    rejectForCredit(
                        streamed.creditShortfall ?: CreditShortfall(required = null, available = null),
                    )
                } else {
                    if (!streamed.opened || streamed.terminalFailure) {
                        messages = messages.filterNot { it.id == pendingMessage.id || it.id in replyMessageIds }
                        if (draft.isBlank()) draft = text
                    }
                    failedTurnId = streamed.turnId.takeUnless { streamed.terminalFailure }
                    sendError = if (streamed.terminalFailure || !streamed.opened) {
                        LocaleStore.text("응답을 받지 못했어요. 연결을 확인하고 다시 시도해 주세요.",
                            "Couldn't get a response. Check your connection and try again.")
                    } else LocaleStore.text("응답을 완료하지 못했어요. 같은 대화의 상태를 다시 확인해 주세요.",
                        "Couldn't finish the response. Check this conversation's status again.")
                }
            } catch (cancelled: kotlinx.coroutines.CancellationException) { throw cancelled }
            catch (_: Exception) {
                sendError = LocaleStore.text("응답을 받지 못했어요. 연결을 확인하고 다시 시도해 주세요.",
                    "Couldn't get a response. Check your connection and try again.")
            } finally { isSending = false }
        }
    }

    LaunchedEffect(character.id, historyRetry) {
        historyLoading = true
        historyFailed = false
        try {
            val history = repository.fetchMessages(character.id)
            messages = history
            historyLoading = false
            if (history.isEmpty()) {
                val opening = openingGeneration
                repository.streamOpening(character.id, ttsClientId = null) { sentence ->
                    if (opening == openingGeneration && !isSending) {
                        messages = messages + ChatMessage(System.nanoTime().toInt(), false, sentence)
                    }
                }
            }
        } catch (cancelled: kotlinx.coroutines.CancellationException) {
            throw cancelled
        } catch (_: Exception) {
            historyLoading = false
            historyFailed = true
        }
    }
    LaunchedEffect(roomStatus) {
        if (roomStatus != null) {
            delay(1800)
            roomStatus = null
        }
    }
    LaunchedEffect(character.id) {
        try {
            roomPreferences = repository.roomPreferences(character.id)
        } catch (_: Exception) {
            roomStatus = LocaleStore.text("설정을 불러오지 못했어요", "Could not load chat settings")
        }
    }

    if (confirmLeave) {
        AlertDialog(
            onDismissRequest = { confirmLeave = false },
            title = { Text(LocaleStore.text("채팅방을 나갈까요?", "Leave this chat?")) },
            text = { Text(LocaleStore.text("대화 목록에서 이 채팅방이 사라집니다. 대화 기록은 남습니다.", "This chat will disappear from your conversation list. Your history will remain.")) },
            confirmButton = { Button(onClick = {
                confirmLeave = false
                if (!roomBusy) scope.launch {
                    roomBusy = true
                    try {
                        repository.leaveRoom(character.id)
                        onBack()
                    } catch (_: Exception) {
                        roomStatus = LocaleStore.text("채팅방을 나가지 못했어요", "Could not leave the chat")
                    } finally { roomBusy = false }
                }
            }) { Text(LocaleStore.text("나가기", "Leave")) } },
            dismissButton = { OutlinedButton(onClick = { confirmLeave = false }) { Text(LocaleStore.text("취소", "Cancel")) } },
        )
    }
    reportingMessage?.let { target ->
        MessageReportDialog(
            messageId = target.id,
            repository = repository,
            onDismiss = { reportingMessage = null },
            onComplete = { reportingMessage = null; reportDone = true },
        )
    }
    if (reportDone) {
        LaunchedEffect(Unit) {
            delay(2200)
            reportDone = false
        }
    }

    /*
     * 목록이 맨 아래를 따라간다. 예전에는 목록에 스크롤 상태가 없어서 보낸 말·답장·추천 답변이
     * 붙어도 화면이 그대로였고, 새 말풍선은 화면 밖 아래에 쌓였다.
     *
     * - 처음 기록을 받으면 맨 아래에서 시작한다.
     * - 내가 보내면 늘 맨 아래로 간다.
     * - 답장이 오면 이미 맨 아래 근처를 보고 있을 때만 따라간다 — 위의 옛 대화를 읽는 중이면 끌어내리지 않는다.
     */
    val chatListState = rememberLazyListState()
    val chatNearBottom by remember {
        derivedStateOf {
            val info = chatListState.layoutInfo
            val last = info.visibleItemsInfo.lastOrNull()?.index ?: -1
            info.totalItemsCount == 0 || last >= info.totalItemsCount - 2
        }
    }
    var chatScrolledOnce by remember(character.id) { mutableStateOf(false) }
    LaunchedEffect(messages.size, historyLoading) {
        if (historyLoading || messages.isEmpty()) return@LaunchedEffect
        when {
            !chatScrolledOnce -> {
                chatScrolledOnce = true
                chatListState.scrollToItem(messages.lastIndex)
            }
            messages.last().fromMe || chatNearBottom -> chatListState.animateScrollToItem(messages.lastIndex)
        }
    }

    Column(Modifier.fillMaxSize().background(DokiColors.Background)) {
        RoomHeader(character, onBack, onVideoCall, roomPreferences, roomBusy) { action ->
            when (action) {
                "leave" -> confirmLeave = true
                "pin", "notifications" -> if (roomPreferences != null && !roomBusy) scope.launch {
                    roomBusy = true
                    try {
                        roomPreferences = if (action == "pin") {
                            repository.updateRoomPreferences(character.id, isPinned = !roomPreferences!!.isPinned)
                        } else {
                            repository.updateRoomPreferences(character.id, notificationsMuted = !roomPreferences!!.notificationsMuted)
                        }
                    } catch (_: Exception) {
                        roomStatus = LocaleStore.text("설정을 저장하지 못했어요", "Could not save chat settings")
                    } finally { roomBusy = false }
                }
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
        if (historyLoading) {
            CircularProgressIndicator(Modifier.align(Alignment.CenterHorizontally).padding(12.dp))
        }
        if (historyFailed) {
            Text(LocaleStore.text("대화 이력을 불러오지 못했어요. 연결을 확인하고 다시 시도해 주세요.",
                "Couldn't load conversation history. Check your connection and try again."),
                modifier = Modifier.padding(16.dp), color = DokiColors.SecondaryText)
            TextButton(onClick = { historyRetry += 1 }, modifier = Modifier.align(Alignment.CenterHorizontally)) {
                Text(LocaleStore.text("다시 시도", "Try again"))
            }
        }
        sendError?.let { error ->
            Text(error, modifier = Modifier.padding(horizontal = 16.dp, vertical = 8.dp), color = DokiColors.SecondaryText)
        }
        failedTurnId?.let { turn ->
            TextButton(enabled = !isSending, onClick = {
                isSending = true
                scope.launch {
                    try {
                        val recovered = repository.recoverChatTurn(character.id, turn)
                        if (recovered.terminalFailure) {
                            failedTurnId = null
                        } else if (recovered.committed) {
                            messages = repository.fetchMessages(character.id)
                            failedTurnId = null
                            sendError = null
                        }
                    } catch (cancelled: kotlinx.coroutines.CancellationException) { throw cancelled }
                    catch (_: Exception) {
                        sendError = LocaleStore.text("응답을 완료하지 못했어요. 같은 대화의 상태를 다시 확인해 주세요.",
                            "Couldn't finish the response. Check this conversation's status again.")
                    } finally { isSending = false }
                }
            }) { Text(LocaleStore.text("대화 상태 확인", "Check conversation status")) }
        }
        LazyColumn(
            state = chatListState,
            modifier = Modifier
                .weight(1f)
                .padding(horizontal = 16.dp),
            verticalArrangement = Arrangement.spacedBy(10.dp),
            reverseLayout = false,
        ) {
            if (messages.isEmpty() && !historyLoading && !historyFailed) {
                item {
                    EmptyStateContent(LocaleStore.text("메시지가 없습니다", "No messages"), LocaleStore.text("서버에 저장된 대화 이력이 없습니다.", "There's no saved conversation history."), Modifier.fillMaxWidth().padding(top = 48.dp))
                }
            }
            items(messages) { message ->
                MessageBubble(
                    message = message,
                    character = character,
                    // AI 발화만 신고 대상이다 — 내가 쓴 말을 신고할 일은 없다.
                    onReport = if (message.fromMe) null else ({ reportingMessage = message }),
                    unlockingPhoto = message.photo?.photoId?.let { it == unlockingPhotoId } == true,
                    onUnlockPhoto = { onPhotoLockTap(it) },
                )
            }
        }
        // 이미지/영상 요청 버튼은 두지 않는다 — iOS 채팅방에 없다.
        if (creditShort != null) {
            ChatCreditShortBanner(onTopUp = if (StorePolicy.canTopUp) ({ showChatTopUp = true }) else null)
        }
        ChatInput(
            value = draft,
            onValueChange = { draft = it },
            enabled = !isSending && !historyLoading && !historyFailed && failedTurnId == null,
            onSend = { submitMessage(draft) },
        )
    }
    if (showChatTopUp && StorePolicy.canTopUp) {
        var topUpMemberId by remember { mutableStateOf<Int?>(null) }
        LaunchedEffect(Unit) { topUpMemberId = repository.loadMemberProfile()?.id }
        com.dokilabs.android.billing.CreditTopUpSheet(
            repository = repository,
            memberId = topUpMemberId,
            onGranted = {
                showChatTopUp = false
                // 충전됐다. 글은 입력창에 남아 있으니 사용자가 다시 보내면 된다.
                creditShort = null
            },
            onDismiss = { showChatTopUp = false },
        )
    }
    pendingPhotoUnlock?.let { pending ->
        AlertDialog(
            onDismissRequest = { pendingPhotoUnlock = null },
            title = { Text(LocaleStore.text("사진 보기", "View photo")) },
            text = { Text(LocaleStore.text("{n} 크레딧을 사용해요. 한 번 해금하면 다시 차감되지 않아요.", "Uses {n} credits. Once unlocked, you won't be charged again.").replace("{n}", pending.price.toString())) },
            confirmButton = {
                Button(onClick = {
                    pendingPhotoUnlock = null
                    runPhotoUnlock(pending)
                }) { Text(LocaleStore.text("보기", "View")) }
            },
            dismissButton = {
                OutlinedButton(onClick = { pendingPhotoUnlock = null }) { Text(LocaleStore.text("취소", "Cancel")) }
            },
        )
    }
}

@Composable
private fun ProfileScreen(
    repository: DokiRepository,
    character: DokiCharacter,
    posts: List<DokiPost>,
    onBack: () -> Unit,
    onChat: () -> Unit,
    onVideoCall: () -> Unit,
    onPlayShort: (Int) -> Unit,
    /** 게스트가 유료 글을 사려 할 때 로그인으로. */
    onLogin: () -> Unit = {},
    /** 크레딧 충전으로. 결제가 붙은 뒤에만 불린다. */
    onRecharge: () -> Unit = {},
) {
    fun t(ko: String, en: String) = LocaleStore.text(ko, en)
    val profileContext = LocalContext.current
    val isKorean = LocaleStore.get(profileContext) == "ko-KR"
    var profileCharacter by remember(character.id) { mutableStateOf(character) }
    /** 구매 시트를 띄운 "너에게만" 글. */
    var purchasePost by remember(character.id) { mutableStateOf<DokiPost?>(null) }
    var profilePosts by remember(character.id) { mutableStateOf(posts) }
    /** 열린 게시글 뷰어 — 눌렀던 격자의 목록과 그 안의 자리. */
    var viewer by remember(character.id) { mutableStateOf<Pair<List<DokiPost>, Int>?>(null) }
    viewer?.let { (list, index) ->
        GalleryPostViewer(list, index, repository, onClose = { viewer = null }, onLiked = { postId, liked ->
            profilePosts = profilePosts.map { if (it.id == postId) it.copy(liked = liked) else it }
        })
    }
    var isLoadingProfile by remember(character.id) { mutableStateOf(true) }
    var feedTab by remember(character.id) { mutableStateOf(ProfileFeedTab.Posts) }
    /** 프로필을 다시 받는다. 처음 열 때와 유료 글을 산 뒤에 부른다. */
    suspend fun reloadProfile() {
        runCatching { repository.loadProfile(character) }
            .onSuccess { data ->
                profileCharacter = data.character
                profilePosts = data.posts
            }
    }
    LaunchedEffect(character.id) {
        isLoadingProfile = true
        reloadProfile()
        isLoadingProfile = false
    }
    // 본인인증을 마치면 성인 잠금이던 글을 다시 받는다.
    val identityCompletions = IdentityVerificationFlow.completions
    LaunchedEffect(identityCompletions) {
        if (identityCompletions > 0) reloadProfile()
    }

    val currentCharacter = profileCharacter
    /*
     * 격자에는 갤러리 게시글만, 최신 먼저 세운다(iOS `ProfileView.feedTiles`).
     *
     * 숏츠는 넣지 않는다. 한 영상을 게시글과 숏츠로 함께 올리면 둘이 같은 파일을 가리켜서,
     * 합쳐 놓으면 프로필에 같은 영상이 두 번 뜬다. 숏츠는 숏츠 탭에서 본다.
     * "너에게만" 탭도 같은 순서 규칙을 따른다 — 공개 범위만 다르다.
     */
    val feedTiles = profileGridPosts(profilePosts, girlfriendOnly = false).map(ProfileFeedTile::Post)
    val girlfriendOnlyTiles = profileGridPosts(profilePosts, girlfriendOnly = true).map(ProfileFeedTile::Post)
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

    /*
     * 표지 사진의 당김·패럴랙스. iOS `ParallaxCoverHeader` 이식.
     *
     *   - 맨 위에서 더 내리면 표지가 **늘어난다**(당긴 만큼, 감쇠 0.5)
     *   - 위로 스크롤하면 표지가 **절반 속도**로 따라 올라가고 점점 어두워진다
     *
     * Compose 는 LazyColumn 의 오버스크롤 양을 값으로 주지 않는다. 그래서 소비되지 않은
     * 아래 방향 드래그를 nested scroll 로 직접 받아 쌓는다. 놓으면 0 으로 되돌아간다.
     */
    val listState = rememberLazyListState()
    val pull = remember { Animatable(0f) }
    val maxPull = with(LocalDensity.current) { 260.dp.toPx() }
    val atTop by remember {
        derivedStateOf {
            listState.firstVisibleItemIndex == 0 && listState.firstVisibleItemScrollOffset == 0
        }
    }
    val coverNestedScroll = remember(maxPull) {
        object : NestedScrollConnection {
            override fun onPreScroll(available: Offset, source: NestedScrollSource): Offset {
                // 늘어나 있는 상태에서 위로 밀면 목록보다 **먼저** 되감는다.
                // 안 그러면 표지가 늘어난 채로 목록만 움직여 두 겹이 어긋난다.
                val stretched = pull.value
                if (stretched > 0f && available.y < 0f) {
                    val used = minOf(stretched, -available.y)
                    scope.launch { pull.snapTo(stretched - used) }
                    return Offset(0f, -used)
                }
                return Offset.Zero
            }

            override fun onPostScroll(
                consumed: Offset,
                available: Offset,
                source: NestedScrollSource,
            ): Offset {
                // 목록이 맨 위인데 더 내리려 한다 — 남은 만큼 표지를 늘인다.
                // 0.5 를 곱하는 건 손가락보다 덜 따라오게 해서 고무줄처럼 느끼게 하는 것.
                if (available.y > 0f && atTop) {
                    scope.launch {
                        pull.snapTo((pull.value + available.y * 0.5f).coerceAtMost(maxPull))
                    }
                    return Offset(0f, available.y)
                }
                return Offset.Zero
            }

            override suspend fun onPreFling(available: Velocity): Velocity {
                if (pull.value <= 0f) return Velocity.Zero
                // 놓으면 제자리로. 튕기는 스프링이라야 고무줄로 읽힌다.
                pull.animateTo(0f, spring(dampingRatio = 0.55f, stiffness = 380f))
                return available
            }
        }
    }

    if (chatLockedToast) {
        LaunchedEffect(currentCharacter.id, chatLockedToast) {
            delay(2200)
            chatLockedToast = false
        }
    }

    Box(Modifier.fillMaxSize().background(Color.Black)) {
        LazyColumn(
            state = listState,
            modifier = Modifier.fillMaxSize().nestedScroll(coverNestedScroll),
        ) {
            item {
                val pullDp = with(LocalDensity.current) { pull.value.toDp() }
                // 위로 스크롤한 양. 표지가 화면 밖으로 나가면 더 볼 것이 없다.
                val scrolled =
                    if (listState.firstVisibleItemIndex == 0) {
                        listState.firstVisibleItemScrollOffset.toFloat()
                    } else {
                        Float.MAX_VALUE
                    }
                Box(
                    Modifier.fillMaxWidth().height(heroHeight + pullDp).pointerInput(currentCharacter.id, isFollowing) {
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
                        // 80dp 를 더 그려 둔다. 절반 속도로 따라 올라갈 때 아래쪽이
                        // 비지 않게 하는 여유다(iOS 와 같은 값).
                        modifier = Modifier
                            .fillMaxWidth()
                            .height(heroHeight + pullDp + 80.dp)
                            .graphicsLayer {
                                translationY = if (scrolled == Float.MAX_VALUE) 0f else -scrolled * 0.5f
                            },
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
                    // 올라갈수록 어두워진다 — 아래 내용으로 눈이 넘어가게 (iOS overlayOpacity).
                    if (scrolled != Float.MAX_VALUE) {
                        val fade = (scrolled / with(LocalDensity.current) { 300.dp.toPx() })
                            .coerceIn(0f, 0.8f)
                        Box(Modifier.fillMaxSize().background(Color.Black.copy(alpha = fade)))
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
                                            Text(PartnerLabels.title(currentCharacter.partner), color = Color.White, fontSize = 12.sp, fontWeight = FontWeight.Bold)
                                        }
                                    }
                                }
                                val subtitle = listOfNotNull(
                                    currentCharacter.age?.takeIf { it.isNotBlank() }?.let { LocaleStore.text("{n}세", "Age {n}").replace("{n}", it) },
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
                        emptyTitle = t("아직 올라온 게시물이 없어요", "No posts yet"),
                        onPlayShort = onPlayShort,
                        onOpenPost = { post ->
                            if (post.adultLocked) {
                                // 본인인증 전이라 원본이 없다. 뷰어 대신 인증 안내 시트.
                                ContentLock.prompt(ContentLockPrompt(LockSubject.Content, post.lockReason ?: ContentLock.IDENTITY, post.characterId))
                            } else if (post.paidOffer != null) {
                                purchasePost = post
                            } else {
                                val list = feedTiles.mapNotNull { (it as? ProfileFeedTile.Post)?.post }
                                    .filter { it.paidOffer == null && !it.adultLocked }
                                viewer = list to list.indexOfFirst { it.id == post.id }.coerceAtLeast(0)
                            }
                        },
                    )
                    ProfileFeedTab.OnlyYou -> {
                        if (!isGirlfriend) {
                            ProfileGirlfriendOnlyLocked(count = girlfriendOnlyTiles.size, partner = currentCharacter.partner)
                        } else {
                            ProfileFeedContent(
                                tiles = girlfriendOnlyTiles,
                                isLoading = isLoadingProfile,
                                emptyTitle = t("아직 너에게만 보여준 게 없어요", "No exclusive posts yet"),
                                onPlayShort = onPlayShort,
                                onOpenPost = { post ->
                                    if (post.adultLocked) {
                                        ContentLock.prompt(ContentLockPrompt(LockSubject.Content, post.lockReason ?: ContentLock.IDENTITY, post.characterId))
                                    } else if (post.paidOffer != null) {
                                        // 아직 안 산 글은 뷰어 대신 구매 시트. 원본 주소가 없어 뷰어가 빈다.
                                        purchasePost = post
                                    } else {
                                        val list = girlfriendOnlyTiles.mapNotNull { (it as? ProfileFeedTile.Post)?.post }
                                            .filter { it.paidOffer == null && !it.adultLocked }
                                        viewer = list to list.indexOfFirst { it.id == post.id }.coerceAtLeast(0)
                                    }
                                },
                            )
                        }
                    }
                }
            }
            item { Spacer(Modifier.height(56.dp)) }
        }

        // 뒤로가기·점세개는 **떠 있는다.** 히어로 안에 두면 스크롤과 함께 올라가 버려서,
        // 게시물을 보다가 나가려면 맨 위까지 되감아야 했다.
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
            Box {
                IconButton(
                    onClick = { showManageDialog = true },
                    modifier = Modifier.size(36.dp).clip(CircleShape).background(Color.Black.copy(alpha = 0.4f)),
                ) {
                    Icon(Icons.Default.MoreHoriz, t("캐릭터 관리", "Manage character"), tint = Color.White, modifier = Modifier.size(20.dp))
                }
                // 신고·차단. iOS 는 점세개에 붙는 **드롭다운 메뉴**다 (App Store 1.2 진입점).
                // 메뉴는 부모(이 Box) 자리에 펴지므로 버튼 옆에 둔다.
                DropdownMenu(
                    expanded = showManageDialog,
                    onDismissRequest = { showManageDialog = false },
                ) {
                    DropdownMenuItem(
                        text = { Text(t("신고하기", "Report"), color = DokiColors.UrgentRed) },
                        leadingIcon = { Icon(Icons.Default.Report, null, tint = DokiColors.UrgentRed) },
                        onClick = { showManageDialog = false; showReportDialog = true },
                    )
                    DropdownMenuItem(
                        text = { Text(t("이 캐릭터 차단", "Block this character"), color = DokiColors.UrgentRed) },
                        leadingIcon = { Icon(Icons.Default.Block, null, tint = DokiColors.UrgentRed) },
                        onClick = { showManageDialog = false; showBlockConfirm = true },
                    )
                }
            }
        }

        if (chatLockedToast) {
            Text(
                PartnerLabels.chatLocked(currentCharacter.partner),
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

        if (showReportDialog) {
            CharacterReportDialog(
                character = currentCharacter,
                repository = repository,
                onDismiss = { showReportDialog = false },
                onComplete = {
                    showReportDialog = false
                    moderationMessage = LocaleStore.text("신고가 접수되었습니다", "Your report was submitted")
                },
            )
        }
        if (showBlockConfirm) {
            AlertDialog(
                onDismissRequest = { showBlockConfirm = false },
                title = { Text(LocaleStore.text("{name}을 차단할까요?", "Block {name}?").replace("{name}", currentCharacter.name)) },
                text = { Text(t("탐색과 대화 목록에서 더 이상 표시되지 않습니다.", "This character will no longer appear in Explore or your conversations.")) },
                confirmButton = {
                    Button(onClick = {
                        showBlockConfirm = false
                        currentCharacter.id.toIntOrNull()?.let { id ->
                            scope.launch {
                                if (repository.blockCharacter(id)) onBack()
                                else moderationMessage = LocaleStore.text("차단하지 못했습니다. 다시 시도해 주세요.", "Couldn't block. Please try again.")
                            }
                        }
                    }) { Text(t("차단", "Block")) }
                },
                dismissButton = { OutlinedButton(onClick = { showBlockConfirm = false }) { Text(t("취소", "Cancel")) } },
            )
        }
        moderationMessage?.let { message ->
            AlertDialog(
                onDismissRequest = { moderationMessage = null },
                title = { Text(message) },
                confirmButton = { Button(onClick = { moderationMessage = null }) { Text(t("확인", "OK")) } },
            )
        }
        HeartBurstEffect(trigger = followBurst)
    }

    purchasePost?.let { post ->
        val offer = post.paidOffer?.takeIf { StorePolicy.sellsDigitalGoods }
        // 상품이 없으면(이미 열렸거나 무료로 바뀜) 시트를 세우지 않는다.
        if (offer != null) {
            PaidContentSheet(
                offer = offer,
                previewUrl = post.imageUrl,
                characterName = currentCharacter.name,
                characterPhotoUrl = currentCharacter.imageUrl,
                isVideo = post.isVideo,
                repository = repository,
                onDismiss = { purchasePost = null },
                onPurchased = {
                    scope.launch {
                        // 산 글은 다시 받아야 원본 주소가 온다. 받은 뒤 그 글을 바로 펼친다.
                        reloadProfile()
                        purchasePost = null
                        val list = profileGridPosts(profilePosts, girlfriendOnly = post.isGirlfriendOnly)
                            .filter { it.paidOffer == null }
                        val index = list.indexOfFirst { it.id == post.id }
                        if (index >= 0) viewer = list to index
                    }
                },
                onLogin = onLogin,
                onVerifyIdentity = { openIdentityVerification(profileContext) },
                onRecharge = onRecharge,
                onPriceChanged = {
                    scope.launch {
                        reloadProfile()
                        purchasePost = profilePosts.firstOrNull { it.id == post.id }
                    }
                },
            )
        }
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
private fun MessageReportDialog(
    messageId: Int,
    repository: DokiRepository,
    onDismiss: () -> Unit,
    onComplete: () -> Unit,
) {
    ReportDialog(
        onDismiss = onDismiss,
        onComplete = onComplete,
        submit = { reason, detail -> repository.reportMessage(messageId, reason, detail) },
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
        "sexual" to LocaleStore.text("음란성 또는 선정적인 내용", "Sexual or suggestive content"),
        "violence" to LocaleStore.text("폭력적이거나 혐오스러운 내용", "Violent or hateful content"),
        "illegal" to LocaleStore.text("불법 정보 또는 위험한 내용", "Illegal or dangerous content"),
        "privacy" to LocaleStore.text("개인정보 또는 권리 침해", "Privacy or rights violation"),
        "other" to LocaleStore.text("기타", "Other"),
    )
    var selected by remember { mutableStateOf<String?>(null) }
    var detail by remember { mutableStateOf("") }
    var submitting by remember { mutableStateOf(false) }
    var failed by remember { mutableStateOf(false) }
    val scope = rememberCoroutineScope()
    AlertDialog(
        onDismissRequest = { if (!submitting) onDismiss() },
        title = { Text(LocaleStore.text("신고하기", "Report")) },
        text = {
            Column(Modifier.verticalScroll(rememberScrollState()), verticalArrangement = Arrangement.spacedBy(8.dp)) {
                Text(LocaleStore.text("신고 사유를 선택해 주세요", "Choose a reason for reporting"), color = DokiColors.SecondaryText, fontSize = 13.sp)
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
                    placeholder = { Text(LocaleStore.text("상세 내용 (선택)", "Details (optional)")) },
                    modifier = Modifier.fillMaxWidth(),
                    minLines = 2,
                    maxLines = 4,
                )
                if (failed) Text(LocaleStore.text("신고 접수에 실패했습니다.", "Couldn't submit the report."), color = DokiColors.UrgentRed, fontSize = 12.sp)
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
            ) { Text(if (submitting) LocaleStore.text("제출 중", "Submitting") else LocaleStore.text("제출", "Submit")) }
        },
        dismissButton = { OutlinedButton(onClick = onDismiss, enabled = !submitting) { Text(LocaleStore.text("닫기", "Close")) } },
    )
}

@Composable
private fun HeartBurstEffect(trigger: Int) {
    /*
     * 좋아요 연출. iOS `HeartBurstEffect`(SharedComponents.swift) 를 값 그대로 옮긴 것이다.
     *
     * 중앙 하트의 **타이밍이 핵심**이다. 0.34초 동안은 제자리에서 팝인만 하고(0.2 → 1.25 →
     * 1.0), 그 뒤에 우상단으로 날아간다. 처음부터 움직이면 가운데에 머무는 순간이 없어서
     * '어디서 나온 건지 모를 하트가 비스듬히 지나간' 것처럼 보인다.
     *
     * 작은 하트는 **순차로** 뜬다(i * 0.05). 랜덤 지연으로 하면 뭉쳐서 한 덩어리로 오른다.
     *
     * 이동량은 dp 로 적고 px 로 바꿔 쓴다 — graphicsLayer 의 translation 은 픽셀이라
     * 220f 를 그대로 넣으면 밀도만큼 작아진다.
     */
    if (trigger <= 0) return

    val density = LocalDensity.current
    fun px(dp: Float) = with(density) { dp.dp.toPx() }

    val flyers = remember(trigger) {
        val random = java.util.Random(trigger.toLong() * 31)
        List(8 + random.nextInt(4)) { i ->
            HeartFlyer(
                startX = -16f + random.nextFloat() * 32f,
                driftX = -170f + random.nextFloat() * 260f,   // -170 ~ +90
                rise = 340f + random.nextFloat() * 220f,      // 340 ~ 560
                size = 20f + random.nextFloat() * 28f,        // 20 ~ 48
                rotate = -60f + random.nextFloat() * 120f,    // -60 ~ +60
                delay = i * 0.05f,                            // 순차
                duration = 0.9f + random.nextFloat() * 0.6f,
            )
        }
    }

    val span = maxOf(1.05f, flyers.maxOf { it.delay + it.duration })
    val clock = remember { Animatable(0f) }
    LaunchedEffect(trigger) {
        clock.snapTo(0f)
        clock.animateTo(1f, tween((span * 1000).toInt(), easing = LinearEasing))
    }
    val now = clock.value * span

    // iOS 의 하트 그라데이션 두 벌.
    val centerBrush = Brush.verticalGradient(listOf(Color(0xFFFF73A3), Color(0xFFF32160)))
    val flyerBrush = Brush.verticalGradient(listOf(Color(0xFFFF6B9E), Color(0xFFF32160)))

    Box(Modifier.fillMaxSize().zIndex(10f)) {
        // ── 중앙 하트 (0.96초) ──
        if (now < 0.96f) {
            // scale: 0.2 →(0.20s) 1.25 →(0.14s) 1.0 →(0.62s) 0.35
            val scale = when {
                now < 0.20f -> 0.2f + (now / 0.20f) * 1.05f
                now < 0.34f -> 1.25f - ((now - 0.20f) / 0.14f) * 0.25f
                else -> 1.0f - ((now - 0.34f) / 0.62f) * 0.65f
            }
            // opacity: 0 →(0.10s) 1 → 유지(0.34s) →(0.52s) 0
            val alpha = when {
                now < 0.10f -> now / 0.10f
                now < 0.44f -> 1f
                else -> (1f - (now - 0.44f) / 0.52f).coerceAtLeast(0f)
            }
            // 0.34초까지는 **제자리**. 그 뒤 0.62초 동안 (220, -380) 으로.
            val move = if (now < 0.34f) 0f else ((now - 0.34f) / 0.62f).coerceIn(0f, 1f)
            val eased = MOVE_EASING.transform(move)
            HeartGlyph(
                brush = centerBrush,
                sizeDp = 150f,
                modifier = Modifier.align(Alignment.Center).graphicsLayer {
                    scaleX = scale
                    scaleY = scale
                    translationX = px(220f) * eased
                    translationY = -px(380f) * eased
                    this.alpha = alpha
                },
            )
        }

        // ── 작은 하트들 — 우하단(trailing 34, bottom 250)에서 오른다 ──
        Box(
            Modifier
                .align(Alignment.BottomEnd)
                .padding(end = 34.dp, bottom = 250.dp),
        ) {
            flyers.forEach { flyer ->
                val t = ((now - flyer.delay) / flyer.duration).coerceIn(0f, 1f)
                if (t <= 0f || t >= 1f) return@forEach
                val eased = EASE_OUT.transform(t)
                HeartGlyph(
                    brush = flyerBrush,
                    sizeDp = flyer.size,
                    modifier = Modifier.graphicsLayer {
                        translationX = px(flyer.startX) + px(flyer.driftX) * eased
                        translationY = -px(flyer.rise) * eased
                        rotationZ = flyer.rotate * eased
                        // iOS: 0.4 + min(t*6, 1) * 0.8 — 튀어나오듯 커진다.
                        val sc = 0.4f + minOf(eased * 6f, 1f) * 0.8f
                        scaleX = sc
                        scaleY = sc
                        // iOS: 1 - max(0, (t - 0.55) / 0.45)
                        alpha = (1f - maxOf(0f, (eased - 0.55f) / 0.45f))
                    },
                )
            }
        }
    }
}

/** 그라데이션이 칠해진 하트 하나. Icon 은 단색만 받아서 마스크로 그린다. */
@Composable
private fun HeartGlyph(brush: Brush, sizeDp: Float, modifier: Modifier = Modifier) {
    Box(
        modifier
            .size(sizeDp.dp)
            .graphicsLayer(compositingStrategy = CompositingStrategy.Offscreen)
            .drawWithContent {
                drawContent()
                drawRect(brush, blendMode = BlendMode.SrcIn)
            },
    ) {
        Icon(
            Icons.Default.Favorite,
            contentDescription = null,
            tint = Color.White,
            modifier = Modifier.fillMaxSize(),
        )
    }
}

/** 흩날리는 하트 하나. 값은 터질 때마다 새로 뽑는다. */
private data class HeartFlyer(
    val startX: Float,
    val driftX: Float,
    val rise: Float,
    val size: Float,
    val rotate: Float,
    val delay: Float,
    val duration: Float,
)

/** iOS CubicKeyframe / easeOut 에 대응. */
private val MOVE_EASING = CubicBezierEasing(0.4f, 0f, 0.2f, 1f)
private val EASE_OUT = CubicBezierEasing(0f, 0f, 0.58f, 1f)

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
        Text(LocaleStore.text("프로필 소개", "About"), color = Color.White, fontSize = 14.sp, fontWeight = FontWeight.Bold)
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
                    Text(LocaleStore.text("탭하여 소개 보기", "Tap to view profile"), color = Color.White.copy(alpha = 0.8f), fontSize = 12.sp, fontWeight = FontWeight.Medium)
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
                    Icon(Icons.Default.Star, null, tint = DokiColors.RomancePink, modifier = Modifier.size(16.dp))
                    Spacer(Modifier.width(7.dp))
                    Text(LocaleStore.text("프로필 소개", "About"), color = DokiColors.RomancePink, fontSize = 13.sp, fontWeight = FontWeight.Bold)
                }
                Column(
                    Modifier.weight(1f).verticalScroll(rememberScrollState()),
                    verticalArrangement = Arrangement.spacedBy(20.dp),
                ) {
                    Text(
                        character.description,
                        color = Color.White.copy(alpha = 0.92f),
                        fontSize = 16.sp,
                        lineHeight = 24.sp,
                    )
                    ProfileCardDetails(character)
                }
                Row(verticalAlignment = Alignment.CenterVertically) {
                    Icon(Icons.Default.Sync, null, tint = Color.White.copy(alpha = 0.5f), modifier = Modifier.size(15.dp))
                    Spacer(Modifier.width(6.dp))
                    Text(LocaleStore.text("탭하면 카드가 뒤집혀요", "Tap to flip the card"), color = Color.White.copy(alpha = 0.5f), fontSize = 12.sp)
                }
            }
        }
    }
}

/**
 * 프로필 카드 뒷면의 상세 정보. 값이 있는 줄만 그리고, 아무것도 없으면 아무것도 그리지 않는다
 * (구버전 서버에서는 카드가 예전과 똑같이 보여야 한다).
 */
@Composable
private fun ProfileCardDetails(character: DokiCharacter) {
    val card = character.profileCard
    val infoRows = listOf(
        "MBTI" to card.mbti,
        LocaleStore.text("키", "Height") to card.displayHeight,
        LocaleStore.text("직업", "Job") to character.job,
        LocaleStore.text("취미", "Hobbies") to card.hobby,
        LocaleStore.text("좋아하는 것", "Likes") to card.likes,
        LocaleStore.text("좋아하는 음식", "Favorite foods") to card.favoriteFoods,
        LocaleStore.text("좋아하는 음료", "Favorite drink") to card.favoriteDrink,
        LocaleStore.text("싫어하는 것", "Dislikes") to card.dislikes,
        LocaleStore.text("데이트 취향", "Ideal date") to card.idealDate,
        LocaleStore.text("생활 습관", "Everyday habit") to card.everydayHabit,
    ).mapNotNull { (label, value) -> value?.trim()?.takeIf { it.isNotEmpty() }?.let { label to it } }
    val tmiItems = card.displayTmiItems

    if (infoRows.isNotEmpty()) {
        Column(verticalArrangement = Arrangement.spacedBy(10.dp)) {
            ProfileCardSectionTitle(LocaleStore.text("기본 정보", "Basics"))
            infoRows.forEach { (label, value) ->
                Row(verticalAlignment = Alignment.Top) {
                    Text(
                        label,
                        color = Color.White.copy(alpha = 0.5f),
                        fontSize = 13.sp,
                        lineHeight = 20.sp,
                        modifier = Modifier.width(92.dp),
                    )
                    Spacer(Modifier.width(10.dp))
                    Text(
                        value,
                        color = Color.White.copy(alpha = 0.92f),
                        fontSize = 14.sp,
                        lineHeight = 20.sp,
                        modifier = Modifier.weight(1f),
                    )
                }
            }
        }
    }
    if (tmiItems.isNotEmpty()) {
        Column(verticalArrangement = Arrangement.spacedBy(8.dp)) {
            ProfileCardSectionTitle(LocaleStore.text("가까워지면 알게 되는 이야기", "Things you learn as you get closer"))
            tmiItems.forEach { item ->
                Row(
                    Modifier
                        .fillMaxWidth()
                        .clip(RoundedCornerShape(14.dp))
                        .background(Color.White.copy(alpha = if (item.locked) 0.06f else 0.14f))
                        .padding(horizontal = 14.dp, vertical = 11.dp),
                    verticalAlignment = Alignment.CenterVertically,
                ) {
                    if (item.locked) {
                        Icon(Icons.Default.Lock, null, tint = Color.White.copy(alpha = 0.5f), modifier = Modifier.size(14.dp))
                        Spacer(Modifier.width(8.dp))
                        Text(
                            LocaleStore.text("스테이지 %d 완료 시 공개", "Unlocks after Stage %d").format(item.revealStage),
                            color = Color.White.copy(alpha = 0.5f),
                            fontSize = 13.sp,
                            lineHeight = 19.sp,
                        )
                    } else {
                        Text(
                            item.text.orEmpty(),
                            color = Color.White.copy(alpha = 0.92f),
                            fontSize = 14.sp,
                            lineHeight = 20.sp,
                        )
                    }
                }
            }
        }
    }
}

@Composable
private fun ProfileCardSectionTitle(title: String) {
    Text(title, color = Color.White.copy(alpha = 0.7f), fontSize = 12.sp, fontWeight = FontWeight.Bold)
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
    onOpenPost: (DokiPost) -> Unit,
) {
    if (isLoading && tiles.isEmpty()) {
        ProfileDarkEmptyState(Icons.Default.SmartDisplay, LocaleStore.text("불러오는 중", "Loading"))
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
                ProfileFeedTileView(tile = tile, onPlayShort = onPlayShort, onOpenPost = onOpenPost)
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
private fun ProfileGirlfriendOnlyLocked(count: Int, partner: Partner) {
    val isKorean = LocaleStore.text("ko", "en") == "ko"
    ProfileDarkEmptyState(
        icon = Icons.Default.Lock,
        text = PartnerLabels.onlyYouLocked(partner),
        subtext = if (count > 0) LocaleStore.text("{n}개가 기다리고 있어요", "{n} posts are waiting").replace("{n}", count.toString()) else LocaleStore.text("통화로 관계를 올려보세요", "Build your relationship through calls"),
    )
}

@Composable
private fun ProfileFeedTileView(tile: ProfileFeedTile, onPlayShort: (Int) -> Unit, onOpenPost: (DokiPost) -> Unit) {
    val modifier = Modifier
        .fillMaxWidth()
        .aspectRatio(1f)
        .clip(RoundedCornerShape(10.dp))
        .background(Color.Black)
    when (tile) {
        is ProfileFeedTile.Post -> {
            Box(modifier.clickable { onOpenPost(tile.post) }) {
                DokiImage(
                    imageUrl = tile.post.imageUrl ?: tile.post.fullUrl,
                    contentDescription = null,
                    contentScale = ContentScale.Crop,
                    modifier = Modifier.fillMaxSize(),
                )
                if (tile.post.isVideo) {
                    Icon(Icons.Default.PlayArrow, null, tint = Color.White, modifier = Modifier.align(Alignment.Center).size(28.dp))
                }
                tile.post.paidOffer?.takeIf { StorePolicy.sellsDigitalGoods }?.let { offer ->
                    PaidLockChip(offer.price, Modifier.align(Alignment.BottomStart).padding(6.dp))
                }
                if (tile.post.adultLocked) ContentLockBadge(Modifier.align(Alignment.TopEnd).padding(6.dp))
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
                if (tile.short.adultLocked) ContentLockBadge(Modifier.align(Alignment.TopEnd).padding(6.dp))
            }
        }
    }
}

/** 본인인증 잠금 표시 — 자물쇠 하나. 글자·나이 숫자를 달지 않는다(대표 지시). */
@Composable
private fun ContentLockBadge(modifier: Modifier = Modifier) {
    Box(
        modifier.size(24.dp).clip(CircleShape).background(Color.Black.copy(alpha = 0.55f)),
        contentAlignment = Alignment.Center,
    ) {
        Icon(Icons.Default.Lock, null, tint = Color.White, modifier = Modifier.size(13.dp))
    }
}

@Composable
private fun ProfileCallCard(
    character: DokiCharacter,
    isGirlfriend: Boolean,
    onVideoCall: () -> Unit,
) {
    val stage = (character.stage ?: 0).coerceIn(0, 3)
    val callEnabled = character.callEnabled
    // 아직 여자친구가 아니면 이 통화는 그냥 통화가 아니라 미션이다. '영상통화 도전하기'는
    // 무슨 일이 벌어지는지만 말하고 무엇을 걸고 하는지는 말하지 않는다. 바로 위 사다리가
    // '알아가는 중 → 썸타는 중 → 여자친구'라고 적어 두었으니 버튼은 그 끝을 가리킨다.
    val title = when {
        isGirlfriend -> PartnerLabels.callPartner(character.partner)
        !callEnabled -> LocaleStore.text("통화 준비 중", "Call coming soon")
        else -> PartnerLabels.makeCouple(character.partner)
    }
    val callInteraction = remember { MutableInteractionSource() }
    val callPressed by callInteraction.collectIsPressedAsState()
    val callScale by animateFloatAsState(
        targetValue = if (callPressed) 0.97f else 1f,
        animationSpec = spring(dampingRatio = 0.72f, stiffness = Spring.StiffnessMedium),
        label = "profileCallPress",
    )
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
            ProfileStageLadder(current = stage, partner = character.partner)
        } else {
            // 스테이지를 다 올랐으면 사다리는 의미가 없다. 대신 도달한 관계를 못박아 보여준다 (iOS girlfriendBadge).
            Row(
                Modifier.fillMaxWidth().height(34.dp).clip(CircleShape)
                    .background(DokiColors.RomancePink.copy(alpha = 0.18f))
                    .border(1.dp, DokiColors.RomancePink.copy(alpha = 0.5f), CircleShape),
                horizontalArrangement = Arrangement.Center,
                verticalAlignment = Alignment.CenterVertically,
            ) {
                Icon(Icons.Default.Favorite, null, tint = DokiColors.RomancePink, modifier = Modifier.size(13.dp))
                Spacer(Modifier.width(8.dp))
                Text(PartnerLabels.title(character.partner), color = Color.White, fontSize = 15.sp, fontWeight = FontWeight.Bold)
                Spacer(Modifier.width(8.dp))
                Text(LocaleStore.text("특별한 사이", "A special relationship"), color = Color.White.copy(alpha = 0.6f), fontSize = 12.sp, fontWeight = FontWeight.Medium)
            }
        }
        Row(
            Modifier
                .fillMaxWidth()
                .heightIn(min = 44.dp)
                .graphicsLayer { scaleX = callScale; scaleY = callScale }
                .clip(CircleShape)
                .clickable(
                    interactionSource = callInteraction,
                    indication = null,
                    enabled = callEnabled,
                    onClick = onVideoCall,
                )
                // 관계를 한 칸 올리려는 시도라 탐색 카드와 같은 장미빛을 쓴다.
                // 초록은 통화라는 기능의 색이고, 여기서 누르는 건 기능이 아니라 관계다.
                .background(if (callEnabled) DokiColors.RomancePink else Color.White.copy(alpha = 0.08f))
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
                modifier = Modifier.weight(1f),
            )
        }
    }
}

@Composable
private fun ProfileStageLadder(current: Int, partner: Partner) {
    val names = listOf(
        LocaleStore.text("알아가는 중", "Getting to know"),
        LocaleStore.text("썸타는 중", "Growing closer"),
        PartnerLabels.title(partner),
    )
    Box(Modifier.fillMaxWidth().heightIn(min = 52.dp)) {
        Row(
            Modifier
                .align(Alignment.TopCenter)
                .fillMaxWidth()
                .padding(horizontal = 48.dp)
                .padding(top = 13.dp),
        ) {
            repeat(2) { segment ->
                Row(
                    Modifier.weight(1f),
                    horizontalArrangement = Arrangement.SpaceEvenly,
                    verticalAlignment = Alignment.CenterVertically,
                ) {
                    repeat(5) {
                        Box(
                            Modifier
                                .size(3.dp)
                                .clip(CircleShape)
                                .background(if (segment + 1 < current) DokiColors.RomancePink else Color.White.copy(alpha = 0.18f)),
                        )
                    }
                }
            }
        }
        Row(Modifier.fillMaxWidth()) {
            names.forEachIndexed { index, name ->
                val step = index + 1
                val reached = step <= current
                val completed = step < current
                val isCurrent = step == current
                Column(Modifier.weight(1f), horizontalAlignment = Alignment.CenterHorizontally, verticalArrangement = Arrangement.spacedBy(6.dp)) {
                    Box(
                        Modifier
                            .size(28.dp)
                            .clip(CircleShape)
                            .background(if (reached) DokiColors.RomancePink else Color.White.copy(alpha = 0.16f))
                            .then(
                                if (isCurrent) Modifier.border(2.dp, Color.White, CircleShape)
                                else Modifier,
                            ),
                        contentAlignment = Alignment.Center,
                    ) {
                        if (completed) {
                            Icon(Icons.Default.Check, null, tint = Color.White, modifier = Modifier.size(11.dp))
                        } else {
                            Text("$step", color = Color.White.copy(alpha = if (reached) 1f else 0.62f), fontSize = 12.sp, fontWeight = FontWeight.Black)
                        }
                    }
                    Text(
                        name,
                        color = Color.White.copy(alpha = if (reached) 1f else 0.62f),
                        fontSize = 12.sp,
                        fontWeight = if (reached) FontWeight.Bold else FontWeight.SemiBold,
                        textAlign = TextAlign.Center,
                    )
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
            title = LocaleStore.text("게시물", "Posts"),
            // 격자다. 재생 아이콘을 쓰면 영상만 있는 탭처럼 읽히는데 사진도 함께 온다.
            icon = Icons.Default.GridView,
            count = postCount,
            selected = selected == ProfileFeedTab.Posts,
            onClick = { onSelect(ProfileFeedTab.Posts) },
        )
        ProfileFeedTabButton(
            title = LocaleStore.text("너에게만", "Just for you"),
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
            .heightIn(min = 42.dp)
            .clickable(onClick = onClick),
        horizontalAlignment = Alignment.CenterHorizontally,
        verticalArrangement = Arrangement.spacedBy(8.dp),
    ) {
        Row(Modifier.fillMaxWidth(), verticalAlignment = Alignment.CenterVertically) {
            Icon(icon, null, tint = Color.White.copy(alpha = if (selected) 1f else 0.45f), modifier = Modifier.size(14.dp))
            Spacer(Modifier.width(6.dp))
            Text(
                title,
                color = Color.White.copy(alpha = if (selected) 1f else 0.45f),
                fontSize = 15.sp,
                fontWeight = FontWeight.Bold,
                textAlign = TextAlign.Center,
                modifier = Modifier.weight(1f),
            )
            if (count > 0) {
                Spacer(Modifier.width(6.dp))
                Text(
                    "$count",
                    color = Color.White.copy(alpha = if (selected) 1f else 0.6f),
                    fontSize = 12.sp,
                    fontWeight = FontWeight.Bold,
                    modifier = Modifier.heightIn(min = 19.dp).clip(CircleShape).background(Color.White.copy(alpha = if (selected) 0.18f else 0.1f)).padding(horizontal = 7.dp),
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
    onExplore: () -> Unit,
    onViewAllFollowing: () -> Unit,
    onViewAllShorts: () -> Unit,
    onPlayShort: (Int) -> Unit,
    onOpenPlans: () -> Unit,
    onOpenMorningCall: () -> Unit,
    onOpenSupport: () -> Unit,
    onOpenSettings: () -> Unit,
    onOpenPaymentHistory: () -> Unit,
    onOpenOfferwall: (List<com.dokilabs.android.data.OfferwallProvider>) -> Unit,
    isGuest: Boolean,
    onLogin: () -> Unit,
    openSubscriptionOnStart: Boolean = false,
    onSubscriptionOpened: () -> Unit = {},
) {
    fun t(ko: String, en: String) = LocaleStore.text(ko, en)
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

    /*
     * 출석 체크(크레딧 계약 "추가 2"). 꺼져 있거나(enabled=false) 못 읽으면 카드를 숨긴다 — 게스트는
     * 위에서 이미 돌아갔다. 크레딧 잔액을 보이는 빌드(sellsDigitalGoods)에서만 세운다: 크레딧 영역이
     * 없는 Play 심사 빌드에 "N크레딧 받기"만 떠 있으면 쓸 곳 없는 화폐를 권하는 꼴이다.
     */
    var attendance by remember { mutableStateOf<com.dokilabs.android.data.AttendanceStatus?>(null) }
    var attendanceClaiming by remember { mutableStateOf(false) }
    LaunchedEffect(Unit) { attendance = repository.loadAttendance() }
    val attendanceContext = LocalContext.current

    /*
     * 무료 크레딧 충전소(오퍼월). 서버가 하나라도 내려줄 때만 입구를 세운다 — 빈 목록(꺼짐)·구버전 서버(404)·
     * 오류는 모두 빈 목록이라 기존 화면 그대로다. 출석 카드처럼 크레딧을 보이는 빌드(sellsDigitalGoods)에서만.
     * MY 를 열 때마다 다시 읽는다.
     */
    var offerwallProviders by remember { mutableStateOf<List<com.dokilabs.android.data.OfferwallProvider>>(emptyList()) }
    LaunchedEffect(Unit) { offerwallProviders = repository.loadOfferwallProviders() }

    // 크레딧 충전(Play 인앱결제). 지급이 끝나면 잔액은 기존 경로(/members/me)로 다시 읽는다.
    var showTopUp by remember { mutableStateOf(false) }
    val topUpScope = rememberCoroutineScope()
    if (showTopUp && StorePolicy.canTopUp) {
        com.dokilabs.android.billing.CreditTopUpSheet(
            repository = repository,
            memberId = memberProfile?.id,
            onGranted = { topUpScope.launch { repository.loadMemberProfile()?.let { memberProfile = it } } },
            onDismiss = { showTopUp = false },
        )
    }

    var showSubscription by remember { mutableStateOf(false) }
    // 홈 배너(구독)로 들어왔으면 구독 시트를 바로 연다.
    LaunchedEffect(openSubscriptionOnStart) {
        if (openSubscriptionOnStart) {
            showSubscription = true
            onSubscriptionOpened()
        }
    }
    var subscriptionVisible by remember { mutableStateOf(false) }
    // 구독 중이면 입구 배너 대신 "오늘의 무료" 카드를 세운다. 요금제 이름은 카탈로그에서 찾는다.
    var subscriptionStatus by remember { mutableStateOf<com.dokilabs.android.billing.SubscriptionStatus?>(null) }
    var subscriptionPlanTitle by remember { mutableStateOf<String?>(null) }
    var subscriptionReload by remember { mutableIntStateOf(0) }
    LaunchedEffect(subscriptionReload) {
        if (StorePolicy.canTopUp) {
            try {
                val catalog = repository.loadSubscriptionCatalog()
                val status = repository.loadSubscriptionStatus()
                subscriptionStatus = status
                subscriptionPlanTitle = catalog.plans.firstOrNull { it.productId == status.planCode }?.title
                subscriptionVisible = catalog.plans.isNotEmpty() || status.active
            } catch (cancelled: kotlinx.coroutines.CancellationException) { throw cancelled }
            catch (_: Exception) { subscriptionVisible = false }
        }
    }
    if (showSubscription && StorePolicy.canTopUp) {
        com.dokilabs.android.billing.CreditTopUpSheet(repository, memberProfile?.id, initialSubscription = true,
            onGranted = { topUpScope.launch { memberProfile = repository.loadMemberProfile() }; subscriptionReload++ },
            // 시트를 닫으면 남은 무료량·구독 여부를 다시 읽는다(방금 산 구독, 통화로 쓴 시간).
            onDismiss = { showSubscription = false; subscriptionReload++ })
    }

    // 본인인증 상태. null 은 아직 모름 — 모르는 동안은 카드를 그리지 않는다. 인증한 사람에게
    // "하세요"가 잠깐이라도 비치면 안 된다. 인증은 앱 안 본인인증 화면에서 하고 돌아오므로, 화면으로
    // 돌아올 때(ON_RESUME)와 인증이 끝났을 때(IdentityVerificationFlow.completions) 다시 읽는다.
    var identity by remember { mutableStateOf<IdentityStatus?>(null) }
    val identityScope = rememberCoroutineScope()
    val identityContext = LocalContext.current
    val identityLifecycleOwner = LocalLifecycleOwner.current
    DisposableEffect(identityLifecycleOwner) {
        val observer = LifecycleEventObserver { _, event ->
            if (event == Lifecycle.Event.ON_RESUME && (RemoteConfig.current.identityVerificationEnabled)) {
                identityScope.launch { repository.loadIdentityStatus()?.let { identity = it } }
            }
        }
        identityLifecycleOwner.lifecycle.addObserver(observer)
        onDispose { identityLifecycleOwner.lifecycle.removeObserver(observer) }
    }
    // 인증이 끝나면 카드와 잔액(사전신청 보너스)을 바로 다시 읽는다.
    val identityCompletions = IdentityVerificationFlow.completions
    LaunchedEffect(identityCompletions) {
        if (identityCompletions == 0) return@LaunchedEffect
        repository.loadIdentityStatus()?.let { identity = it }
        repository.loadMemberProfile()?.let { memberProfile = it }
    }

    /*
     * 좋아요한 것만 이어서 훑는 전체화면(iOS `LikedMediaViewer`). 숏츠와 게시물이
     * 같은 형태로 흐르므로 화면 하나로 합쳤다 — 둘 다 "내가 좋아한 것"이고,
     * 훑는 방식이 다를 이유가 없다.
     */
    var shortsViewerIndex by remember { mutableStateOf<Int?>(null) }
    var galleryViewerIndex by remember { mutableStateOf<Int?>(null) }
    shortsViewerIndex?.let { start ->
        LikedMediaViewer(
            items = likedShorts.map { LikedViewerItem(null, isVideo = true, title = it.characterName, short = it) },
            repository = repository,
            startIndex = start,
            onClose = { shortsViewerIndex = null },
        )
    }
    galleryViewerIndex?.let { start ->
        LikedMediaViewer(
            items = likedGallery.map { LikedViewerItem(it.fullUrl ?: it.thumbnailUrl, isVideo = it.isVideo, title = null) },
            startIndex = start,
            onClose = { galleryViewerIndex = null },
        )
    }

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
                onTopUp = if (StorePolicy.canTopUp) ({ showTopUp = true }) else null,
            )
        }
        if (subscriptionVisible) {
            val activeStatus = subscriptionStatus?.takeIf { it.active }
            item {
                if (activeStatus != null) {
                    com.dokilabs.android.billing.SubscriptionTodayCard(activeStatus, subscriptionPlanTitle, onClick = { showSubscription = true })
                } else {
                    com.dokilabs.android.billing.SubscriptionEntryBanner(onClick = { showSubscription = true })
                }
            }
        }
        attendance?.takeIf { it.enabled && StorePolicy.sellsDigitalGoods }?.let { status ->
            item {
                AttendanceCard(status = status, claiming = attendanceClaiming, onClaim = {
                    if (attendanceClaiming) return@AttendanceCard
                    attendanceClaiming = true
                    topUpScope.launch {
                        val claim = repository.claimAttendance()
                        if (claim == null) {
                            android.widget.Toast.makeText(
                                attendanceContext,
                                LocaleStore.text("출석 체크를 하지 못했어요. 잠시 후 다시 시도해 주세요.", "Couldn't check in. Please try again shortly."),
                                android.widget.Toast.LENGTH_SHORT,
                            ).show()
                        } else {
                            if (claim.granted > 0) {
                                android.widget.Toast.makeText(
                                    attendanceContext,
                                    LocaleStore.text("+{n} 크레딧", "+{n} credits").replace("{n}", claim.granted.toString()),
                                    android.widget.Toast.LENGTH_SHORT,
                                ).show()
                            }
                            // 받은 잔액을 바로 올리고, 칸·잔액은 서버 값으로 다시 읽는다.
                            claim.creditBalance?.let { balance -> memberProfile = memberProfile?.copy(creditBalance = balance) }
                            attendance = repository.loadAttendance()
                                ?: status.copy(checkedToday = true, todayDay = claim.day, streak = claim.streak)
                            repository.loadMemberProfile()?.let { memberProfile = it }
                        }
                        attendanceClaiming = false
                    }
                })
            }
        }
        if (offerwallProviders.isNotEmpty() && StorePolicy.sellsDigitalGoods) {
            item {
                OfferwallEntryCard(onClick = { onOpenOfferwall(offerwallProviders) })
            }
        }
        // 본인인증은 크레딧 결제와 성인 콘텐츠에만 쓰인다. 둘 다 없는 안드로이드(Play) 빌드에서는 카드를
        // 세우지 않는다 — 웹으로 내보내는 링크도, "결제·성인 콘텐츠에 필요" 문구도 두지 않는다.
        identity?.takeIf { RemoteConfig.current.identityVerificationEnabled }?.let { status ->
            item {
                IdentityCard(status = status, onVerify = { openIdentityVerification(identityContext) })
            }
        }
        // 플랜은 구독 결제가 붙어야 열린다(sellsPlans). 크레딧 충전과 별개다.
        if (StorePolicy.sellsPlans) {
            item {
                MembershipBanner(onClick = onOpenPlans)
            }
        }
        item {
            MorningCallTeaser(
                onClick = onOpenMorningCall,
                enabled = girlfriends.isNotEmpty(),
                // 연인이 있으면 그 사람들, 없으면 팔로우한 캐릭터들로 호칭을 고른다.
                partners = girlfriends.ifEmpty { following }.map { it.partner },
            )
        }
        if (girlfriends.isNotEmpty()) {
            item {
                MySectionHeader(PartnerLabels.myGroupTitle(girlfriends.map { it.partner }), Icons.Default.Favorite, DokiColors.RomancePink)
                CharacterCircleRow(girlfriends, DokiColors.RomancePink, onOpenCharacter)
            }
        }
        item {
            MySectionHeader(t("관심있는 캐릭터", "Following"), Icons.Default.AutoAwesome, DokiColors.PrimaryText, action = t("전체보기", "See all"), onClick = onViewAllFollowing)
            if (interested.isEmpty()) {
                Text(t("아직 관심있는 캐릭터가 없어요", "No followed characters yet"), color = DokiColors.SecondaryText.copy(alpha = 0.8f), fontSize = 12.sp, modifier = Modifier.padding(vertical = 10.dp))
                TextButton(onClick = onExplore) { Text(t("캐릭터 둘러보기", "Explore characters")) }
            } else {
                CharacterCircleRow(interested, DokiColors.SecondaryText, onOpenCharacter)
            }
        }
        item {
            // 누르면 그 칸부터 전체화면으로 이어 본다. 전체보기는 첫 칸부터다 (iOS 와 같다).
            MySectionHeader(t("좋아요한 숏츠", "Liked shorts"), Icons.Default.SmartDisplay, DokiColors.PrimaryText, action = if (likedShorts.isEmpty()) null else t("전체보기", "See all"), onClick = { shortsViewerIndex = 0 })
            if (likedShorts.isEmpty()) {
                Text(t("아직 좋아요한 숏츠가 없어요", "No liked shorts yet"), color = DokiColors.SecondaryText.copy(alpha = 0.8f), fontSize = 12.sp, modifier = Modifier.padding(vertical = 10.dp))
            } else {
                LazyRow(horizontalArrangement = Arrangement.spacedBy(10.dp)) {
                    itemsIndexed(likedShorts) { index, item -> LikedShortThumb(item) { shortsViewerIndex = index } }
                }
            }
        }
        item {
            MySectionHeader(t("좋아요한 게시물", "Liked posts"), Icons.Default.Favorite, DokiColors.PrimaryText, action = if (likedGallery.isEmpty()) null else t("전체보기", "See all"), onClick = { galleryViewerIndex = 0 })
            if (likedGallery.isEmpty()) {
                Text(t("아직 좋아요한 게시물이 없어요", "No liked posts yet"), color = DokiColors.SecondaryText.copy(alpha = 0.8f), fontSize = 12.sp, modifier = Modifier.padding(vertical = 10.dp))
            } else {
                LazyRow(horizontalArrangement = Arrangement.spacedBy(10.dp)) {
                    itemsIndexed(likedGallery) { index, item -> LikedGalleryThumb(item) { galleryViewerIndex = index } }
                }
            }
        }
        item {
            Column(verticalArrangement = Arrangement.spacedBy(10.dp)) {
                MySectionHeader(t("설정", "Settings"), Icons.Default.Settings, DokiColors.PrimaryText)
                // 눌러서 아무 데도 안 가는 줄은 넣지 않는다 — 심사자가 제일 먼저 누르는
                // 자리이고, 반응 없는 메뉴는 동작하지 않는 기능으로 읽힌다.
                if (StorePolicy.canTopUp) {
                    SettingsRow(Icons.Default.Bolt, t("크레딧 충전", "Top up credits"), null, onClick = { showTopUp = true })
                }
                // "무료 크레딧 받기 · 출석 체크" 줄은 눌러도 반응이 없었다. 위의 출석 체크 카드로 대체했다.
                // 크레딧으로 산 것의 기록. 판매가 켜져 있으면(서버 설정) 충전이 없어도 사용 내역을 볼 수 있어야 한다.
                if (StorePolicy.sellsDigitalGoods) {
                    SettingsRow(Icons.Default.Star, LocaleStore.text("결제 내역", "Payment history"), LocaleStore.text("크레딧 충전 및 사용 내역", "Credit top-ups and usage"), onClick = onOpenPaymentHistory)
                }
                // 설정 상세의 「고객센터」와 같은 화면. 두 자리가 같은 일을 하는데
                // 한쪽만 열리면 눌러 본 사람은 고장으로 읽는다 (iOS 와 같다).
                SettingsRow(Icons.Default.HelpOutline, LocaleStore.text("고객문의", "Customer support"), LocaleStore.text("문의하기 · 자주 묻는 질문", "Contact us · FAQ"), onClick = onOpenSupport)
            }
        }
    }
}

@Composable
private fun MyHeader(
    avatarCharacter: DokiCharacter?,
    profile: MemberProfile?,
    onOpenSettings: () -> Unit,
    onTopUp: (() -> Unit)? = null,
) {
    // 서버 값이 최신이다. 이름이 비어 있으면 이메일 앞부분으로 대신한다 — iOS 와 같은 규칙.
    val displayName = profile?.nickname?.takeIf { it.isNotBlank() }
        ?: profile?.email?.takeIf { it.isNotBlank() }?.substringBefore("@")
        ?: LocaleStore.text("사용자", "User")
    val displayHandle = profile?.email?.takeIf { it.isNotBlank() } ?: "@user"

    Column {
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
            Text(displayName, color = DokiColors.PrimaryText, fontSize = 18.sp, fontWeight = FontWeight.Bold,
                maxLines = 1, overflow = TextOverflow.Ellipsis)
            Text(displayHandle, color = DokiColors.SecondaryText, fontSize = 13.sp,
                maxLines = 1, overflow = TextOverflow.Ellipsis)
        }
        IconButton(
            onClick = onOpenSettings,
            modifier = Modifier.size(48.dp).clip(CircleShape).background(DokiColors.Surface).border(1.dp, DokiColors.Border, CircleShape),
        ) {
            Icon(Icons.Default.Settings, contentDescription = LocaleStore.text("설정", "Settings"), tint = DokiColors.PrimaryText, modifier = Modifier.size(18.dp))
        }
    }
    if (StorePolicy.sellsDigitalGoods) {
        Spacer(Modifier.height(12.dp))
        Box(Modifier.align(Alignment.End)) { CreditChip(profile?.creditBalance ?: 0, onClick = onTopUp) }
    }
    }
}

@Composable
private fun CreditChip(amount: Int, onClick: (() -> Unit)? = null) {
    Row(
        Modifier
            .heightIn(min = 34.dp)
            .clip(CircleShape)
            .then(if (onClick != null) Modifier.clickable(onClick = onClick) else Modifier)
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
    fun t(ko: String, en: String) = LocaleStore.text(ko, en)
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
        Text(t("로그인할까요?", "Would you like to sign in?"), color = DokiColors.PrimaryText, fontSize = 20.sp, fontWeight = FontWeight.Bold)
        Spacer(Modifier.height(8.dp))
        Text(
            t("좋아요와 관심 캐릭터, 대화 기록은\n계정에 저장돼요.", "Likes, followed characters, and conversations\nare saved to your account."),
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
            Text(t("로그인", "Sign in"), color = Color.White, fontSize = 15.sp, fontWeight = FontWeight.Bold)
        }
    }
}

@Composable
private fun MorningCallTeaser(onClick: () -> Unit, enabled: Boolean, partners: List<Partner> = emptyList()) {
    fun t(ko: String, en: String) = LocaleStore.text(ko, en)
    Column(verticalArrangement = Arrangement.spacedBy(14.dp)) {
        MySectionHeader(t("모닝콜", "Morning call"), Icons.Default.WbTwilight, DokiColors.MorningCallTint)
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
                Text(PartnerLabels.morningCallTeaser(partners), color = Color.White, fontSize = 14.sp, fontWeight = FontWeight.Bold)
                Text(if (enabled) t("캐릭터마다 따로 신청해요", "Set it separately for each character") else PartnerLabels.morningCallLocked(partners), color = Color.White.copy(alpha = 0.85f), fontSize = 12.sp)
            }
            // 결제가 붙기 전까지는 가격표 자리 자체를 비운다. "무료"라고 적는 것도
            // 값을 매기는 일이라, 유료가 어딘가 있다는 인상을 남긴다. 월 요금은 구독 결제가 붙어야 한다(sellsPlans).
            if (StorePolicy.sellsPlans) {
                Text(
                    LocaleStore.text("월 {price}", "{price}/month").replace("{price}", formatCurrency(4_900)),
                    color = Color.White,
                    fontSize = 12.sp,
                    fontWeight = FontWeight.Bold,
                    modifier = Modifier.clip(CircleShape).background(Color.White.copy(alpha = 0.22f)).padding(horizontal = 10.dp, vertical = 7.dp),
                )
            }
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
    fun t(ko: String, en: String) = LocaleStore.text(ko, en)
    var selected by remember { mutableStateOf("light") }
    Column(Modifier.fillMaxSize().statusBarsPadding().background(DokiColors.Background)) {
        TopBar(t("플랜", "Plans"), onBack)
        LazyColumn(
            modifier = Modifier.weight(1f).padding(horizontal = 20.dp),
            verticalArrangement = Arrangement.spacedBy(12.dp),
        ) {
            item {
                Text(t("나에게 맞는 통화 크레딧을 선택하세요.", "Choose the call credit plan that fits you."), color = DokiColors.SecondaryText, fontSize = 14.sp, modifier = Modifier.padding(bottom = 8.dp))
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
            Text(t("선택한 플랜으로 계속하기", "Continue with selected plan"), color = Color.White, fontWeight = FontWeight.Bold)
        }
    }
}

@Composable
private fun PaymentHistoryScreen(repository: DokiRepository, onBack: () -> Unit) {
    fun t(ko: String, en: String) = LocaleStore.text(ko, en)
    var items by remember { mutableStateOf<List<CreditHistoryItem>>(emptyList()) }
    var loading by remember { mutableStateOf(true) }
    var failed by remember { mutableStateOf(false) }
    LaunchedEffect(Unit) {
        runCatching { repository.loadCreditHistory() }
            .onSuccess { items = it }
            .onFailure { failed = true }
        loading = false
    }
    Column(Modifier.fillMaxSize().statusBarsPadding().background(DokiColors.Background)) {
        TopBar(t("결제 내역", "Payment history"), onBack)
        when {
            loading -> Box(Modifier.fillMaxSize(), contentAlignment = Alignment.Center) { CircularProgressIndicator() }
            failed -> Box(Modifier.fillMaxSize().padding(24.dp), contentAlignment = Alignment.Center) {
                Text(t("내역을 불러오지 못했어요. 잠시 후 다시 시도해 주세요.", "Could not load history. Please try again shortly."), color = DokiColors.SecondaryText, textAlign = TextAlign.Center)
            }
            items.isEmpty() -> Box(Modifier.fillMaxSize(), contentAlignment = Alignment.Center) {
                Text(t("결제 내역이 없어요", "No payment history yet"), color = DokiColors.SecondaryText)
            }
            else -> LazyColumn(
                modifier = Modifier.fillMaxSize().padding(horizontal = 20.dp),
                verticalArrangement = Arrangement.spacedBy(2.dp),
                contentPadding = PaddingValues(bottom = 24.dp),
            ) {
                items(items, key = { it.id }) { item ->
                    val amount = item.changeAmount ?: 0
                    val locale = LocaleStore.get(LocalContext.current)
                    val label = CreditHistoryDisplay.label(item.transactionType, amount, locale)
                    val created = CreditHistoryDisplay.dateTime(item.createdAt, locale)
                    val expiry = item.expiresAt?.let {
                        t("유효기간 {date}", "Expires {date}").replace("{date}", CreditHistoryDisplay.date(it, locale))
                    } ?: t("유효기간 없음", "No expiration")
                    Row(Modifier.fillMaxWidth().padding(vertical = 14.dp), verticalAlignment = Alignment.CenterVertically) {
                        Icon(if (amount >= 0) Icons.Default.AddCircle else Icons.Default.RemoveCircle, null,
                            tint = if (amount >= 0) Color(0xFF2CB990) else DokiColors.SecondaryText,
                            modifier = Modifier.size(26.dp))
                        Spacer(Modifier.width(12.dp))
                        Column(Modifier.weight(1f)) {
                            Text(label, color = DokiColors.PrimaryText, fontSize = 15.sp, fontWeight = FontWeight.SemiBold)
                            Text(created, color = DokiColors.SecondaryText, fontSize = 12.sp)
                            Text(expiry, color = DokiColors.SecondaryText, fontSize = 12.sp)
                        }
                        Text("${if (amount >= 0) "+" else ""}$amount", color = DokiColors.PrimaryText, fontSize = 15.sp, fontWeight = FontWeight.Bold)
                    }
                    HorizontalDivider(color = DokiColors.Border)
                }
            }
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
    onOpenPrivacy: () -> Unit,
    onOpenSupport: () -> Unit,
    onSignOut: () -> Unit,
    isGuest: Boolean,
) {
    val context = LocalContext.current
    val activity = context as? Activity
    val applicationScope = (context.applicationContext as DokiApplication).applicationScope
    fun t(korean: String, english: String) = LocaleStore.text(korean, english)
    var preferredLocale by remember { mutableStateOf(LocaleStore.get(context)) }
    var showLanguagePicker by remember { mutableStateOf(false) }
    var showThemePicker by remember { mutableStateOf(false) }
    var supportEmail by remember { mutableStateOf(RemoteConfig.current.supportEmail) }
    var confirmSignOut by remember { mutableStateOf(false) }
    LaunchedEffect(isGuest) {
        val localeVersion = repository.preferenceIntentVersion()
        val localeToken = DokiSession.accessToken
        supportEmail = RemoteConfig.ensureFresh(repository::loadAppConfig).supportEmail
        if (!repository.isPreferenceIntentCurrent(localeVersion, localeToken)) return@LaunchedEffect
        repository.restorePreferredLocale(preferredLocale, isGuest, localChoice = LocaleStore.saved(context))?.let { serverLocale ->
            if (repository.isPreferenceIntentCurrent(localeVersion, localeToken)) {
                LocaleStore.set(context, serverLocale)
                preferredLocale = LocaleStore.get(context)
            }
        }
    }

    if (confirmSignOut) {
        AlertDialog(
            onDismissRequest = { confirmSignOut = false },
            title = { Text(if (isGuest) t("로그인 화면으로 이동할까요?", "Go to sign in?") else t("로그아웃할까요?", "Sign out?")) },
            text = {
                Text(
                    if (isGuest) t("게스트로 만든 대화 기록은 다시 찾지 못할 수 있어요.", "Guest conversations may not be recoverable.")
                    else t("다시 로그인하면 이어서 쓸 수 있어요.", "Sign in again anytime to continue."),
                )
            },
            confirmButton = {
                Button(onClick = { confirmSignOut = false; onSignOut() }) {
                    Text(if (isGuest) t("이동", "Continue") else t("로그아웃", "Sign out"))
                }
            },
            dismissButton = {
                OutlinedButton(onClick = { confirmSignOut = false }) { Text(t("취소", "Cancel")) }
            },
        )
    }

    if (showLanguagePicker) {
        AlertDialog(
            onDismissRequest = { showLanguagePicker = false },
            title = { Text(t("언어", "Language")) },
            text = {
                Column {
                    LocaleStore.optionPairs().forEach { (code, label) ->
                        Text(label, modifier = Modifier.fillMaxWidth().clickable {
                            val intentVersion = repository.recordLocaleSelection(code)
                            preferredLocale = code
                            LocaleStore.set(context, code)
                            showLanguagePicker = false
                            applicationScope.launch { repository.updatePreferredLocale(code, isGuest, intentVersion) }
                            preferredLocale = LocaleStore.get(context)
                        }.padding(vertical = 14.dp))
                    }
                }
            },
            confirmButton = { TextButton(onClick = { showLanguagePicker = false }) { Text(t("닫기", "Close")) } },
        )
    }

    // 화면 모드. 기기에만 저장한다(서버 동기화 없음) — 폰마다 밝기 환경이 달라 기기별로 고르는 게 맞다.
    fun themeLabel(mode: ThemeMode) = when (mode) {
        ThemeMode.System -> t("시스템 설정 따르기", "Use system setting")
        // "라이트"는 이미 요금제 이름 번역 키라(스페인어 "Light") 모드는 따로 키를 둔다.
        ThemeMode.Light -> t("라이트 모드", "Light")
        ThemeMode.Dark -> t("다크 모드", "Dark")
    }
    if (showThemePicker) {
        AlertDialog(
            onDismissRequest = { showThemePicker = false },
            title = { Text(t("화면 모드", "Appearance")) },
            text = {
                Column {
                    listOf(ThemeMode.System, ThemeMode.Light, ThemeMode.Dark).forEach { mode ->
                        Row(
                            Modifier.fillMaxWidth().clickable {
                                ThemeStore.set(context, mode)
                                showThemePicker = false
                            }.padding(vertical = 14.dp),
                            verticalAlignment = Alignment.CenterVertically,
                        ) {
                            Text(themeLabel(mode), modifier = Modifier.weight(1f))
                            if (ThemeStore.mode == mode) Icon(Icons.Default.Check, null, tint = DokiColors.RomancePink, modifier = Modifier.size(18.dp))
                        }
                    }
                }
            },
            confirmButton = { TextButton(onClick = { showThemePicker = false }) { Text(t("닫기", "Close")) } },
        )
    }

    Column(Modifier.fillMaxSize().statusBarsPadding().background(DokiColors.Background)) {
    TopBar(t("설정", "Settings"), onBack)
    LazyColumn(
        Modifier.weight(1f),
        contentPadding = androidx.compose.foundation.layout.PaddingValues(horizontal = 20.dp, vertical = 8.dp),
        verticalArrangement = Arrangement.spacedBy(10.dp),
    ) {
        item { SettingsGroupTitle(t("알림 및 계정", "Notifications & account")) }
        item { SettingsRow(Icons.Default.Settings, t("언어", "Language"), LocaleStore.labelOf(preferredLocale), { showLanguagePicker = true }) }
        item { SettingsRow(Icons.Default.DarkMode, t("화면 모드", "Appearance"), themeLabel(ThemeStore.mode), { showThemePicker = true }) }
        item { SettingsRow(Icons.Default.Notifications, t("알림 설정", "Notification settings"), t("마케팅 수신, 푸시 알림 관리", "Marketing and push notifications"), onOpenNotifications) }
        item { SettingsRow(Icons.Default.Person, t("계정 설정", "Account settings"), t("프로필 수정, 로그아웃, 회원 탈퇴", "Profile, sign out, and delete account"), onOpenAccount) }
        item { SettingsRow(Icons.Default.Policy, t("개인정보 보호", "Privacy"), t("개인정보처리방침 확인", "View the privacy policy"), onOpenPrivacy) }
        item { SettingsRow(Icons.Default.Block, t("차단 목록", "Blocked accounts"), t("차단한 캐릭터 관리", "Manage blocked characters"), onOpenBlocked) }
        item { Spacer(Modifier.height(8.dp)); SettingsGroupTitle(t("지원", "Support")) }
        item { SettingsRow(Icons.Default.Star, t("공지사항", "Notices"), t("최신 업데이트 및 이벤트", "Updates and events"), onOpenNotices) }
        item {
            SettingsRow(Icons.Default.ChatBubble, t("고객센터", "Help center"), t("문의 및 지원", "Contact and support"), onOpenSupport)
        }
        item { Spacer(Modifier.height(8.dp)); SettingsGroupTitle(t("앱 정보", "App information")) }
        item { SettingsRow(Icons.Default.Settings, t("앱 정보", "App information"), null, onOpenAppInfo) }
        item { SettingsRow(Icons.Default.Policy, t("약관 및 정책", "Terms & policies"), null, onOpenPolicies) }
        item {
            // 게스트에게 '로그아웃'은 어색하다 — 로그인 화면으로 보내는 버튼이다.
            Text(
                if (isGuest) t("로그인하기", "Sign in") else t("로그아웃", "Sign out"),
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
    fun t(ko: String, en: String) = LocaleStore.text(ko, en)
    val isKorean = LocaleStore.text("ko", "en") == "ko"
    var profile by remember { mutableStateOf<MemberProfile?>(null) }
    var loading by remember { mutableStateOf(true) }
    var showEdit by remember { mutableStateOf(false) }
    var savingProfile by remember { mutableStateOf(false) }
    var profileSaveError by remember { mutableStateOf<String?>(null) }
    var confirmDelete by remember { mutableStateOf(false) }
    var deleting by remember { mutableStateOf(false) }
    var deleteError by remember { mutableStateOf<String?>(null) }
    val accountScope = rememberCoroutineScope()
    LaunchedEffect(Unit) {
        profile = repository.loadMemberProfile()
        loading = false
    }

    if (showEdit) {
        ProfileEditSheet(
            profile = profile,
            onDismiss = { if (!savingProfile) showEdit = false },
            saving = savingProfile,
            saveError = profileSaveError,
            onSave = { nickname, birthDate, gender ->
                accountScope.launch {
                    savingProfile = true
                    profileSaveError = null
                    val updated = runCatching {
                        repository.updateMemberProfile(nickname, birthDate, gender)
                    }.getOrNull()
                    savingProfile = false
                    if (updated != null) { profile = updated; showEdit = false }
                    else profileSaveError = t("저장하지 못했어요. 연결을 확인하고 다시 시도해 주세요.", "Could not save. Check your connection and try again.")
                }
            },
        )
    }

    // 되돌릴 수 없는 일이라 취소가 반드시 보여야 한다(iOS 도 alert 로 띄운다).
    if (confirmDelete) {
        AlertDialog(
            onDismissRequest = { if (!deleting) confirmDelete = false },
            title = { Text(t("정말 탈퇴하시겠어요?", "Delete your account?")) },
            text = { Text(t("계정과 대화 이력이 모두 삭제되며 되돌릴 수 없습니다.\n\nGoogle Play 구독은 탈퇴만으로 취소되지 않습니다. 구독 중이면 먼저 Google Play의 결제 및 정기 결제에서 취소해 주세요. 잔여 유료 이용분은 고객지원으로 문의할 수 있습니다.", "Your account and conversation history will be permanently deleted.\n\nDeleting your account does not cancel Google Play subscriptions. Cancel in Google Play Payments and subscriptions first to stop renewals. Contact support about unused paid benefits.")) },
            confirmButton = {
                Button(
                    enabled = !deleting,
                    onClick = {
                        deleting = true
                        accountScope.launch {
                            val ok = repository.deleteAccount()
                            deleting = false
                            confirmDelete = false
                            if (ok) onSignOut() else deleteError = t("탈퇴하지 못했습니다. 잠시 후 다시 시도해 주세요.", "Could not delete your account. Please try again shortly.")
                        }
                    },
                ) { Text(t(if (deleting) "처리 중…" else "탈퇴하기", if (deleting) "Processing…" else "Delete account"), color = DokiColors.UrgentRed) }
            },
            dismissButton = {
                OutlinedButton(enabled = !deleting, onClick = { confirmDelete = false }) { Text(t("취소", "Cancel")) }
            },
        )
    }
    deleteError?.let { message ->
        AlertDialog(
            onDismissRequest = { deleteError = null },
            title = { Text(t("탈퇴 실패", "Account deletion failed")) },
            text = { Text(message) },
            confirmButton = { Button(onClick = { deleteError = null }) { Text(t("확인", "OK")) } },
        )
    }

    Column(Modifier.fillMaxSize().statusBarsPadding().background(DokiColors.Background)) {
        TopBar(t("계정 설정", "Account settings"), onBack)
        Column(
            Modifier.weight(1f).verticalScroll(rememberScrollState()).padding(horizontal = 20.dp),
            verticalArrangement = Arrangement.spacedBy(10.dp),
        ) {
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
                            AccountInfoRow(t("이용 상태", "Account status"), t("게스트 (로그인 안 함)", "Guest (not signed in)"))
                            profile?.let {
                                if (StorePolicy.sellsDigitalGoods) {
                                    AccountInfoRow(t("보유 크레딧", "Credit balance"), "${it.creditBalance}")
                                }
                                AccountInfoRow(t("팔로잉", "Following"), LocaleStore.text("{n}명", "{n}").replace("{n}", it.followingCount.toString()))
                            }
                        } else {
                            AccountInfoRow(t("닉네임", "Nickname"), profile?.nickname?.takeIf { it.isNotBlank() } ?: "-")
                            AccountInfoRow(t("이메일", "Email"), profile?.email?.takeIf { it.isNotBlank() } ?: "-")
                            profile?.birthDate?.takeIf { it.isNotBlank() }?.let {
                                AccountInfoRow(t("생년월일", "Date of birth"), it)
                            }
                            profile?.gender?.takeIf { it.isNotBlank() && it != "none" }?.let {
                                AccountInfoRow(t("성별", "Gender"), if (it == "female") t("여성", "Female") else t("남성", "Male"))
                            }
                            profile?.let {
                                if (StorePolicy.sellsDigitalGoods) {
                                    AccountInfoRow(t("보유 크레딧", "Credit balance"), "${it.creditBalance}")
                                }
                                AccountInfoRow(t("팔로잉", "Following"), LocaleStore.text("{n}명", "{n}").replace("{n}", it.followingCount.toString()))
                                AccountInfoRow(t("회원번호", "Member ID"), "#${it.id}")
                            }
                        }
                    }
                }
            }
            if (isGuest) Text(
                t("소셜 계정으로 로그인하면 프로필 수정과 계정 관리 기능을 사용할 수 있어요.", "Sign in with a social account to edit your profile and manage your account."),
                color = DokiColors.SecondaryText,
                fontSize = 13.sp,
                lineHeight = 19.sp,
                modifier = Modifier.fillMaxWidth().clip(RoundedCornerShape(16.dp)).background(DokiColors.MutedFill).padding(16.dp),
            )
            // 게스트는 고칠 프로필도 지울 계정도 없다.
            if (!isGuest) {
                Button(
                    onClick = { showEdit = true },
                    modifier = Modifier.fillMaxWidth().height(52.dp),
                    shape = RoundedCornerShape(16.dp),
                    colors = ButtonDefaults.buttonColors(containerColor = DokiColors.Surface),
                    border = BorderStroke(1.dp, DokiColors.Border),
                ) {
                    Icon(Icons.Default.Person, null, tint = DokiColors.PrimaryText, modifier = Modifier.size(18.dp))
                    Spacer(Modifier.width(8.dp))
                    Text(t("프로필 수정", "Edit profile"), color = DokiColors.PrimaryText, fontWeight = FontWeight.SemiBold)
                }
            }
            OutlinedButton(
                onClick = onSignOut,
                modifier = Modifier.fillMaxWidth().height(52.dp),
                shape = RoundedCornerShape(16.dp),
                border = BorderStroke(1.dp, DokiColors.Border),
            ) {
                Text(
                    t(if (isGuest) "로그인하러 가기" else "로그아웃", if (isGuest) "Sign in" else "Sign out"),
                    color = if (isGuest) DokiColors.PrimaryText else DokiColors.UrgentRed,
                    fontWeight = FontWeight.SemiBold,
                )
            }
            // 회원 탈퇴. **Play 필수 요건**이라 앱 안에 반드시 길이 있어야 한다.
            if (!isGuest) {
                Text(
                    t("회원 탈퇴", "Delete account"),
                    color = DokiColors.SecondaryText,
                    fontSize = 13.sp,
                    fontWeight = FontWeight.SemiBold,
                    textAlign = TextAlign.Center,
                    modifier = Modifier
                        .fillMaxWidth()
                        .clickable { confirmDelete = true }
                        .padding(vertical = 14.dp),
                )
            }
        }
    }
}

/**
 * 프로필 수정. iOS `ProfileEditView` 이식.
 *
 * 서버가 세 값을 한 번에 받으므로(`PATCH /members/me`) 셋을 함께 보낸다 — 하나만
 * 고쳐도 나머지를 그대로 실어 보내야 지워지지 않는다.
 */
@OptIn(ExperimentalMaterial3Api::class)
@Composable
private fun ProfileEditSheet(
    profile: MemberProfile?,
    onDismiss: () -> Unit,
    onSave: (nickname: String, birthDate: String, gender: String) -> Unit,
    saving: Boolean = false,
    saveError: String? = null,
) {
    fun t(ko: String, en: String) = LocaleStore.text(ko, en)
    var nickname by remember { mutableStateOf(profile?.nickname.orEmpty()) }
    var birthDate by remember { mutableStateOf(profile?.birthDate.orEmpty()) }
    var gender by remember { mutableStateOf(profile?.gender ?: "none") }
    val context = LocalContext.current
    val validBirthday = birthDate.isBlank() || runCatching {
        val date = java.time.LocalDate.parse(birthDate)
        !date.isAfter(java.time.LocalDate.now().minusYears(16)) && date.year >= 1900
    }.getOrDefault(false)

    ModalBottomSheet(onDismissRequest = onDismiss, containerColor = DokiColors.Surface) {
        Column(
            Modifier.fillMaxWidth().verticalScroll(rememberScrollState()).padding(horizontal = 20.dp).padding(bottom = 28.dp),
            verticalArrangement = Arrangement.spacedBy(14.dp),
        ) {
            Text(
                t("프로필 수정", "Edit profile"),
                color = DokiColors.PrimaryText,
                fontSize = 17.sp,
                fontWeight = FontWeight.Bold,
            )
            OutlinedTextField(
                value = nickname,
                onValueChange = { nickname = it },
                label = { Text(t("닉네임", "Nickname")) },
                singleLine = true,
                modifier = Modifier.fillMaxWidth(),
            )
            OutlinedTextField(
                value = birthDate,
                onValueChange = {},
                readOnly = true,
                trailingIcon = {
                    IconButton(onClick = {
                        val date = runCatching { java.time.LocalDate.parse(birthDate) }.getOrNull() ?: java.time.LocalDate.of(2000, 1, 1)
                        android.app.DatePickerDialog(context, { _, y, m, d -> birthDate = java.time.LocalDate.of(y, m + 1, d).toString() }, date.year, date.monthValue - 1, date.dayOfMonth).apply {
                            datePicker.maxDate = java.time.LocalDate.now().minusYears(16)
                                .atStartOfDay(java.time.ZoneId.systemDefault()).toInstant().toEpochMilli()
                        }.show()
                    }) { Icon(Icons.Default.DateRange, t("날짜 선택", "Choose date")) }
                },
                label = { Text(t("생년월일", "Date of birth")) },
                placeholder = { Text("2000-01-01") },
                singleLine = true,
                modifier = Modifier.fillMaxWidth(),
            )
            Row(horizontalArrangement = Arrangement.spacedBy(10.dp)) {
                listOf("female" to t("여성", "Female"), "male" to t("남성", "Male"), "none" to t("선택 안 함", "Not specified")).forEach { (value, label) ->
                    val on = gender == value
                    Text(
                        label,
                        color = if (on) Color.White else DokiColors.PrimaryText,
                        fontSize = 14.sp,
                        fontWeight = FontWeight.SemiBold,
                        modifier = Modifier
                            .clip(CircleShape)
                            .background(if (on) DokiColors.RomancePink else DokiColors.MutedFill)
                            .clickable { gender = value }
                            .padding(horizontal = 12.dp, vertical = 10.dp),
                    )
                }
            }
            if (saveError != null) Text(saveError, color = DokiColors.UrgentRed, fontSize = 12.sp)
            Button(
                onClick = {
                    onSave(nickname.trim(), birthDate.trim(), gender)
                },
                enabled = !saving && nickname.isNotBlank() && validBirthday,
                shape = CircleShape,
                colors = ButtonDefaults.buttonColors(containerColor = DokiColors.RomancePink),
                modifier = Modifier.fillMaxWidth().height(50.dp),
            ) {
                Text(
                    t(if (saving) "저장 중…" else "저장", if (saving) "Saving…" else "Save"),
                    color = Color.White,
                    fontWeight = FontWeight.Bold,
                    fontSize = 15.sp,
                )
            }
        }
    }
}

/** 강제 업데이트 게이트 조건: 설치 버전이 서버 최소 지원 버전(app.min_version[.android])보다 낮다. */
private fun isUpdateRequired(): Boolean = RemoteConfig.current.minVersion
    ?.let { isVersionOlder(BuildConfig.VERSION_NAME, it) } == true

/** 지금 버전이 최소 지원 버전보다 낮은가. "1.2.3" 꼴을 자리별 숫자로 비교한다. */
private fun isVersionOlder(current: String, minimum: String): Boolean {
    if (minimum.isBlank()) return false
    val a = current.split(".").map { it.toIntOrNull() ?: 0 }
    val b = minimum.split(".").map { it.toIntOrNull() ?: 0 }
    for (index in 0 until maxOf(a.size, b.size)) {
        val lhs = a.getOrElse(index) { 0 }
        val rhs = b.getOrElse(index) { 0 }
        if (lhs != rhs) return lhs < rhs
    }
    return false
}

/** Play 유연 업데이트를 다 받았을 때 위쪽에 뜨는 작은 배너. "다시 시작"이 completeUpdate() 다. */
@Composable
private fun UpdateReadyBanner(onRestart: () -> Unit, modifier: Modifier = Modifier) {
    Row(
        modifier
            .statusBarsPadding()
            .padding(horizontal = 16.dp, vertical = 8.dp)
            .fillMaxWidth()
            .clip(RoundedCornerShape(14.dp))
            .background(Color(0xF0222222))
            .padding(start = 16.dp, end = 6.dp, top = 6.dp, bottom = 6.dp),
        verticalAlignment = Alignment.CenterVertically,
    ) {
        Icon(Icons.Default.ArrowCircleDown, null, tint = DokiColors.AccentBlue, modifier = Modifier.size(20.dp))
        Text(
            LocaleStore.text("업데이트가 준비됐어요", "An update is ready"),
            color = Color.White, fontSize = 14.sp, fontWeight = FontWeight.SemiBold,
            modifier = Modifier.weight(1f).padding(start = 10.dp),
        )
        TextButton(onClick = onRestart) {
            Text(LocaleStore.text("다시 시작", "Restart"), color = DokiColors.AccentBlue, fontWeight = FontWeight.Bold)
        }
    }
}

/**
 * 강제 업데이트. 서버 설정(app.min_version)보다 낮은 버전은 여기서 막는다.
 * iOS `ForceUpdateView` 이식 — 닫기가 없다.
 */
@Composable
private fun ForceUpdateScreen() {
    val context = LocalContext.current
    fun t(ko: String, en: String) = LocaleStore.text(ko, en)
    Column(
        Modifier.fillMaxSize().background(DokiColors.Background).padding(horizontal = 24.dp),
        horizontalAlignment = Alignment.CenterHorizontally,
    ) {
        Spacer(Modifier.weight(1f))
        Icon(Icons.Default.ArrowCircleDown, null, tint = DokiColors.AccentBlue, modifier = Modifier.size(56.dp))
        Text(t("새 버전이 필요해요", "A new version is required"), color = DokiColors.PrimaryText, fontSize = 22.sp, fontWeight = FontWeight.Bold, modifier = Modifier.padding(top = 16.dp))
        Text(
            t("지금 버전으로는 서비스를 이용할 수 없어요.\n최신 버전으로 업데이트해 주세요.", "This version can no longer access the service.\nPlease update to the latest version."),
            color = DokiColors.SecondaryText, fontSize = 14.sp, lineHeight = 20.sp,
            textAlign = TextAlign.Center, modifier = Modifier.padding(top = 16.dp),
        )
        Spacer(Modifier.weight(1f))
        Box(
            Modifier
                .fillMaxWidth()
                .height(54.dp)
                .clip(CircleShape)
                .background(DokiColors.AccentBlue)
                .clickable {
                    // 스토어 앱이 있으면 그리로, 없으면 웹 스토어로.
                    val pkg = context.packageName
                    val market = Intent(Intent.ACTION_VIEW, Uri.parse("market://details?id=$pkg"))
                    runCatching { context.startActivity(market) }.onFailure {
                        context.startActivity(Intent(Intent.ACTION_VIEW, Uri.parse("https://play.google.com/store/apps/details?id=$pkg")))
                    }
                },
            contentAlignment = Alignment.Center,
        ) {
            Text(t("Play 스토어에서 업데이트", "Update on Google Play"), color = Color.White, fontSize = 16.sp, fontWeight = FontWeight.Bold)
        }
        Spacer(Modifier.navigationBarsPadding().height(24.dp))
    }
}

/**
 * 가입 직후 프로필 입력 — 닉네임·생년월일·성별. 약관 동의 다음, 앱 진입 전에 뜬다.
 * iOS `ProfileSetupView` 이식.
 */
@OptIn(ExperimentalMaterial3Api::class)
@Composable
private fun ProfileSetupScreen(
    repository: DokiRepository,
    onDone: () -> Unit,
) {
    val context = LocalContext.current
    val activity = context as? Activity
    val focusManager = androidx.compose.ui.platform.LocalFocusManager.current
    val keyboardController = androidx.compose.ui.platform.LocalSoftwareKeyboardController.current
    var preferredLocale by remember { mutableStateOf(LocaleStore.get(context)) }
    fun t(ko: String, en: String) = LocaleStore.text(preferredLocale, ko, en)
    var nickname by remember { mutableStateOf("") }
    // 기본값을 스크롤이 적은 자리(2000년)에 둔다. 오늘 날짜에서 시작하면 다들 한참 돌린다.
    var birthDate by remember { mutableStateOf("2000-01-01") }
    var gender by remember { mutableStateOf("none") }
    var isSubmitting by remember { mutableStateOf(false) }
    var errorMessage by remember { mutableStateOf<String?>(null) }
    var showDatePicker by remember { mutableStateOf(false) }
    var nicknameFocused by remember { mutableStateOf(false) }
    val scope = rememberCoroutineScope()
    val canSubmit = nickname.trim().isNotEmpty() && !isSubmitting

    fun submit() {
        val name = nickname.trim()
        if (name.isEmpty() || isSubmitting) return
        focusManager.clearFocus()
        keyboardController?.hide()
        isSubmitting = true
        scope.launch {
            val ok = runCatching {
                repository.updateMemberProfile(name, birthDate, gender)
            }
            if (ok.isSuccess) {
                // 언어 설정 저장이 실패해도 가입 프로필과 약관 동의 단계는 진행할 수 있다.
                // 두 요청을 묶으면 언어 설정의 일시적인 인증 오류가 가입 전체를 막는다.
                if (!repository.updatePreferredLocale(preferredLocale)) {
                    Log.w("doki.onboarding", "language preference could not be saved after profile setup")
                }
                isSubmitting = false
                LocaleStore.set(context, preferredLocale)
                onDone()
                // Compose의 문자열과 OS locale 환경도 선택한 언어로 즉시 맞춘다.
                activity?.recreate()
            }
            // 서버 검증(만 16세 등)에 걸리면 그대로 띄운다. 메시지를 못 읽으면 일반 문구.
            else {
                isSubmitting = false
                errorMessage = ok.exceptionOrNull()?.message?.takeIf { it.isNotBlank() }
                    ?: t("잠시 후 다시 시도해 주세요.", "Please try again shortly.")
            }
        }
    }

    Column(
        Modifier.fillMaxSize().background(DokiColors.Background).statusBarsPadding()
            .navigationBarsPadding().imePadding().padding(horizontal = 24.dp),
    ) {
        Column(Modifier.weight(1f).verticalScroll(rememberScrollState())) {
        Column(Modifier.padding(top = 32.dp, bottom = 28.dp), verticalArrangement = Arrangement.spacedBy(8.dp)) {
            Text(
                t("거의 다 왔어요!\n프로필을 알려주세요", "Almost there!\nTell us about yourself"),
                color = DokiColors.PrimaryText, fontSize = 24.sp, fontWeight = FontWeight.Bold, lineHeight = 32.sp,
            )
            Text(t("대화에서 캐릭터가 이 이름으로 불러요", "Characters will call you by this name"), color = DokiColors.SecondaryText, fontSize = 14.sp)
        }

        Column(verticalArrangement = Arrangement.spacedBy(18.dp)) {
            Column(verticalArrangement = Arrangement.spacedBy(8.dp)) {
                Text(t("닉네임", "Nickname"), color = DokiColors.SecondaryText, fontSize = 13.sp, fontWeight = FontWeight.SemiBold)
                BasicTextField(
                    value = nickname,
                    onValueChange = { nickname = it },
                    singleLine = true,
                    keyboardOptions = KeyboardOptions(imeAction = androidx.compose.ui.text.input.ImeAction.Done),
                    keyboardActions = androidx.compose.foundation.text.KeyboardActions(onDone = {
                        focusManager.clearFocus()
                        keyboardController?.hide()
                    }),
                    textStyle = LocalTextStyle.current.copy(color = DokiColors.PrimaryText, fontSize = 15.sp, fontWeight = FontWeight.SemiBold),
                    // 기본 커서는 검정이라 다크 배경에서 사라진다.
                    cursorBrush = SolidColor(DokiColors.PrimaryText),
                    modifier = Modifier
                        .fillMaxWidth()
                        .height(52.dp)
                        .clip(RoundedCornerShape(16.dp))
                        .background(DokiColors.Surface)
                        .border(1.dp, if (nicknameFocused) DokiColors.AccentBlue else DokiColors.Border, RoundedCornerShape(16.dp))
                        .onFocusChanged { nicknameFocused = it.isFocused },
                    decorationBox = { inner ->
                        Box(Modifier.fillMaxSize().padding(horizontal = 16.dp), contentAlignment = Alignment.CenterStart) {
                            if (nickname.isEmpty()) Text(t("2~20자", "2–20 characters"), color = DokiColors.SecondaryText, fontSize = 15.sp)
                            inner()
                        }
                    },
                )
            }

            Column(verticalArrangement = Arrangement.spacedBy(8.dp)) {
                Text(t("생년월일", "Date of birth"), color = DokiColors.SecondaryText, fontSize = 13.sp, fontWeight = FontWeight.SemiBold)
                Text(
                    birthDate.replace("-", ". "),
                    color = DokiColors.PrimaryText, fontSize = 15.sp, fontWeight = FontWeight.SemiBold,
                    modifier = Modifier
                        .clip(RoundedCornerShape(10.dp))
                        .background(DokiColors.MutedFill)
                        .clickable { showDatePicker = true }
                        .padding(horizontal = 14.dp, vertical = 10.dp),
                )
            }

            Column(verticalArrangement = Arrangement.spacedBy(8.dp)) {
                Text(t("성별", "Gender"), color = DokiColors.SecondaryText, fontSize = 13.sp, fontWeight = FontWeight.SemiBold)
                Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                    listOf("female" to t("여성", "Female"), "male" to t("남성", "Male"), "none" to t("선택 안 함", "Prefer not to say")).forEach { (id, title) ->
                        val on = gender == id
                        Box(
                            Modifier
                                .weight(1f)
                                .height(44.dp)
                                .clip(CircleShape)
                                .background(if (on) DokiColors.AccentBlue else DokiColors.Surface)
                                .border(1.dp, if (on) Color.Transparent else DokiColors.Border, CircleShape)
                                .clickable { gender = id },
                            contentAlignment = Alignment.Center,
                        ) {
                            Text(title, color = if (on) Color.White else DokiColors.PrimaryText, fontSize = 14.sp, fontWeight = FontWeight.SemiBold)
                        }
                    }
                }
            }

            Column(verticalArrangement = Arrangement.spacedBy(8.dp)) {
                Text(t("사용 언어", "Language"), color = DokiColors.SecondaryText, fontSize = 13.sp, fontWeight = FontWeight.SemiBold)
                Text(t("앱에서 사용할 언어를 선택해 주세요", "Choose the language you want to use"), color = DokiColors.SecondaryText, fontSize = 12.sp)
                Column(verticalArrangement = Arrangement.spacedBy(8.dp)) {
                    LocaleStore.optionPairs().chunked(2).forEach { languages ->
                        Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                            languages.forEach { (code, label) ->
                                val selected = preferredLocale == code
                                Row(
                                    Modifier
                                        .weight(1f)
                                        .height(46.dp)
                                        .clip(RoundedCornerShape(14.dp))
                                        .background(if (selected) DokiColors.AccentBlue.copy(alpha = 0.1f) else DokiColors.Surface)
                                        .border(1.dp, if (selected) DokiColors.AccentBlue else DokiColors.Border, RoundedCornerShape(14.dp))
                                        .clickable(enabled = !isSubmitting) { preferredLocale = code }
                                        .padding(horizontal = 16.dp),
                                    verticalAlignment = Alignment.CenterVertically,
                                ) {
                                    Text(label, color = if (selected) DokiColors.AccentBlue else DokiColors.PrimaryText, fontSize = 14.sp, fontWeight = FontWeight.SemiBold)
                                    Spacer(Modifier.weight(1f))
                                    if (selected) Icon(Icons.Default.Check, null, tint = DokiColors.AccentBlue, modifier = Modifier.size(15.dp))
                                }
                            }
                        }
                    }
                }
            }
        }
        }

        Box(
            Modifier
                .fillMaxWidth()
                .height(54.dp)
                .clip(CircleShape)
                .background(if (canSubmit) DokiColors.AccentBlue else DokiColors.SecondaryText.copy(alpha = 0.4f))
                .clickable(enabled = canSubmit) { submit() },
            contentAlignment = Alignment.Center,
        ) {
            Text(t(if (isSubmitting) "저장 중..." else "시작하기", if (isSubmitting) "Saving..." else "Get started"), color = Color.White, fontSize = 16.sp, fontWeight = FontWeight.Bold)
        }
        Spacer(Modifier.height(12.dp))
    }

    if (showDatePicker) {
        val pickerState = rememberDatePickerState(
            initialSelectedDateMillis = remember(birthDate) {
                runCatching {
                    java.text.SimpleDateFormat("yyyy-MM-dd", java.util.Locale.US)
                        .apply { timeZone = java.util.TimeZone.getTimeZone("UTC") }
                        .parse(birthDate)?.time
                }.getOrNull() ?: 946684800000L // 2000-01-01
            },
        )
        DatePickerDialog(
            onDismissRequest = { showDatePicker = false },
            confirmButton = {
                TextButton(onClick = {
                    pickerState.selectedDateMillis?.let { millis ->
                        birthDate = java.text.SimpleDateFormat("yyyy-MM-dd", java.util.Locale.US)
                            .apply { timeZone = java.util.TimeZone.getTimeZone("UTC") }
                            .format(java.util.Date(millis))
                    }
                    showDatePicker = false
                }) { Text(t("확인", "OK")) }
            },
            dismissButton = { TextButton(onClick = { showDatePicker = false }) { Text(t("취소", "Cancel")) } },
        ) { DatePicker(state = pickerState) }
    }

    errorMessage?.let { message ->
        AlertDialog(
            onDismissRequest = { errorMessage = null },
            title = { Text(t("저장하지 못했어요", "Could not save")) },
            text = { Text(message) },
            confirmButton = { Button(onClick = { errorMessage = null }) { Text(t("확인", "OK")) } },
        )
    }
}

/**
 * 신규 가입(또는 동의 기록이 없는 계정) 직후 앱 진입 전에 서는 약관 동의 게이트.
 * iOS `TermsConsentView` 이식.
 *
 * **필수 항목을 다 체크해야 넘어간다.** 약관 본문은 서버에만 있으므로 못 받았으면
 * 동의를 받을 수 없다 — 그때는 넘기지 않고 다시 시도할 길을 준다.
 */
@Composable
private fun TermsConsentScreen(
    documents: List<TermsDocument>,
    loadFailed: Boolean,
    isSaving: Boolean,
    saveFailed: Boolean,
    checking: Boolean,
    checkFailed: Boolean,
    onRetry: () -> Unit,
    onRetryCheck: () -> Unit,
    onAgree: (marketing: Boolean) -> Unit,
) {
    fun t(ko: String, en: String) = LocaleStore.text(ko, en)
    var checked by remember { mutableStateOf(setOf<String>()) }
    var reading by remember { mutableStateOf<TermsDocument?>(null) }
    val items = ConsentItem.all
    val requiredOk = items.filter { it.isRequired }.all { it.id in checked }
    val documentsReady = documents.isNotEmpty()

    reading?.let { document ->
        AlertDialog(
            onDismissRequest = { reading = null },
            title = { Text(document.title) },
            text = {
                LazyColumn(Modifier.heightIn(max = 420.dp)) {
                    item { Text(document.body, fontSize = 13.sp, lineHeight = 20.sp) }
                }
            },
            confirmButton = { Button(onClick = { reading = null }) { Text(t("닫기", "Close")) } },
        )
    }

    Column(
        Modifier
            .fillMaxSize()
            .statusBarsPadding()
            .navigationBarsPadding()
            .background(DokiColors.Background)
            .padding(horizontal = 24.dp),
    ) {
        Column(Modifier.weight(1f).verticalScroll(rememberScrollState())) {
        Spacer(Modifier.height(32.dp))
        Text(
            t("서비스 이용을 위해\n약관에 동의해 주세요", "To use the service,\nplease agree to the terms"),
            color = DokiColors.PrimaryText,
            fontSize = 24.sp,
            fontWeight = FontWeight.Bold,
            lineHeight = 33.sp,
        )
        Text(
            t("필수 항목에 동의해야 서비스를 시작할 수 있어요", "Agree to the required items to get started"),
            color = DokiColors.SecondaryText,
            fontSize = 13.sp,
            modifier = Modifier.padding(top = 10.dp),
        )
        Text(
            t("AI 캐릭터의 대화·음성·이미지·영상은 생성형 AI로 만들어질 수 있어요", "AI character dialogue, voice, images, and videos may be generated by AI"),
            color = DokiColors.SecondaryText,
            fontSize = 12.sp,
            lineHeight = 18.sp,
            modifier = Modifier
                .padding(top = 14.dp)
                .clip(RoundedCornerShape(12.dp))
                .background(DokiColors.MutedFill)
                .padding(12.dp),
        )

        if (checkFailed || checking) {
            // 동의 여부를 모르면 동의를 받을 수도, 건너뛸 수도 없다 — 확인부터 다시 한다.
            Text(
                t(if (checking) "약관 동의 여부를 확인하는 중이에요" else "약관 동의 여부를 확인하지 못했어요", if (checking) "Checking your consent status" else "Could not check your consent status"),
                color = DokiColors.SecondaryText,
                fontSize = 13.sp,
                modifier = Modifier.padding(top = 20.dp),
            )
            if (checkFailed) {
                OutlinedButton(onClick = onRetryCheck, modifier = Modifier.padding(top = 10.dp)) {
                    Text(t("다시 시도", "Try again"))
                }
            }
        } else if (!documentsReady) {
            Text(
                t(if (loadFailed) "약관을 불러오지 못했어요" else "최신 약관을 불러오는 중이에요", if (loadFailed) "Could not load the terms" else "Loading the latest terms"),
                color = DokiColors.SecondaryText,
                fontSize = 13.sp,
                modifier = Modifier.padding(top = 20.dp),
            )
            if (loadFailed) {
                OutlinedButton(onClick = onRetry, modifier = Modifier.padding(top = 10.dp)) {
                    Text(t("다시 시도", "Try again"))
                }
            }
        }

        Spacer(Modifier.height(24.dp))
        // 전체 동의 — 선택 항목까지 한 번에 켜고 끈다.
        val allOn = checked.size == items.size
        ConsentRow(
            title = t("전체 동의", "Agree to all"),
            checked = allOn,
            bold = true,
            onToggle = { checked = if (allOn) emptySet() else items.map { it.id }.toSet() },
            onRead = null,
        )
        HorizontalDivider(color = DokiColors.Border, modifier = Modifier.padding(vertical = 10.dp))
        items.forEach { item ->
            ConsentRow(
                title = "${when (item.id) {
                    "age" -> t("만 16세 이상입니다", "I am at least 16 years old")
                    "tos" -> t("서비스 이용약관 동의", "Agree to the Terms of Service")
                    "privacy" -> t("개인정보 수집·이용 동의", "Consent to personal data collection and use")
                    "marketing" -> t("광고성 정보 앱 푸시 수신 동의", "Consent to promotional push notifications")
                    else -> item.title
                }} ${t(if (item.isRequired) "(필수)" else "(선택)", if (item.isRequired) "(Required)" else "(Optional)")}",
                checked = item.id in checked,
                bold = false,
                onToggle = {
                    checked = if (item.id in checked) checked - item.id else checked + item.id
                },
                onRead = item.documentTitle?.let { title ->
                    { reading = documents.firstOrNull { it.title == title } }
                },
            )
        }

        }
        if (saveFailed) {
            Text(
                t("동의를 저장하지 못했어요. 네트워크 연결을 확인하고 다시 시도해 주세요.", "Could not save your consent. Check your connection and try again."),
                color = DokiColors.UrgentRed,
                fontSize = 13.sp,
                modifier = Modifier.padding(bottom = 10.dp),
            )
        }
        Button(
            onClick = { onAgree("marketing" in checked) },
            enabled = requiredOk && documentsReady && !isSaving && !checking && !checkFailed,
            shape = RoundedCornerShape(16.dp),
            colors = ButtonDefaults.buttonColors(containerColor = DokiColors.RomancePink),
            modifier = Modifier.fillMaxWidth().height(54.dp),
        ) {
            Text(t(if (isSaving) "저장 중..." else "동의하고 시작하기", if (isSaving) "Saving..." else "Agree and continue"), color = Color.White, fontWeight = FontWeight.Bold, fontSize = 16.sp)
        }
        Spacer(Modifier.height(20.dp))
    }
}

/** 동의 한 줄. 글자는 작아도 누르는 자리는 넉넉히 둔다. */
@Composable
private fun ConsentRow(
    title: String,
    checked: Boolean,
    bold: Boolean,
    onToggle: () -> Unit,
    onRead: (() -> Unit)?,
) {
    Row(
        Modifier.fillMaxWidth().clickable(onClick = onToggle).padding(vertical = 10.dp),
        verticalAlignment = Alignment.CenterVertically,
    ) {
        Icon(
            if (checked) Icons.Default.CheckCircle else Icons.Default.RadioButtonUnchecked,
            contentDescription = null,
            tint = if (checked) DokiColors.RomancePink else DokiColors.SecondaryText,
            modifier = Modifier.size(22.dp),
        )
        Spacer(Modifier.width(10.dp))
        Text(
            title,
            color = DokiColors.PrimaryText,
            fontSize = if (bold) 15.sp else 14.sp,
            fontWeight = if (bold) FontWeight.Bold else FontWeight.Medium,
            modifier = Modifier.weight(1f),
        )
        if (onRead != null) {
            Text(
                LocaleStore.text("보기", "View"),
                color = DokiColors.SecondaryText,
                fontSize = 12.sp,
                fontWeight = FontWeight.SemiBold,
                // 글자는 작게 두고 누르는 영역만 44dp 로 키운다.
                modifier = Modifier.clickable(onClick = onRead).sizeIn(minWidth = 44.dp, minHeight = 44.dp)
                    .wrapContentSize(Alignment.Center),
            )
        }
    }
}

@Composable
private fun AccountInfoRow(label: String, value: String) {
    if (LocalDensity.current.fontScale >= 1.3f) {
        Column(Modifier.fillMaxWidth()) {
            Text(label, color = DokiColors.SecondaryText, fontSize = 13.sp)
            Text(
                value,
                color = DokiColors.PrimaryText,
                fontSize = 14.sp,
                fontWeight = FontWeight.SemiBold,
                modifier = Modifier.fillMaxWidth().padding(top = 2.dp),
                textAlign = TextAlign.End,
            )
        }
    } else {
        Row(Modifier.fillMaxWidth()) {
            Text(label, color = DokiColors.SecondaryText, fontSize = 13.sp)
            Spacer(Modifier.weight(1f))
            Text(value, color = DokiColors.PrimaryText, fontSize = 14.sp, fontWeight = FontWeight.SemiBold)
        }
    }
}

@Composable
private fun NotificationSettingsScreen(
    repository: DokiRepository,
    isGuest: Boolean,
    onBack: () -> Unit,
) {
    fun t(ko: String, en: String) = LocaleStore.text(ko, en)
    val context = LocalContext.current
    var enabled by remember { mutableStateOf(NotificationManagerCompat.from(context).areNotificationsEnabled()) }
    val notificationPermission = rememberLauncherForActivityResult(
        androidx.activity.result.contract.ActivityResultContracts.RequestPermission(),
    ) { allowed ->
        enabled = allowed
        if (allowed) PushRegistration.refresh()
    }
    val owner = LocalLifecycleOwner.current
    DisposableEffect(owner) {
        val observer = LifecycleEventObserver { _, event ->
            if (event == Lifecycle.Event.ON_RESUME) {
                enabled = NotificationManagerCompat.from(context).areNotificationsEnabled()
            }
        }
        owner.lifecycle.addObserver(observer)
        onDispose { owner.lifecycle.removeObserver(observer) }
    }
    val scope = rememberCoroutineScope()
    var marketingOptIn by remember { mutableStateOf(false) }
    var saving by remember { mutableStateOf(false) }
    var saveFailed by remember { mutableStateOf(false) }
    LaunchedEffect(isGuest) {
        if (!isGuest) marketingOptIn = repository.loadMarketingOptIn() ?: false
    }

    Column(Modifier.fillMaxSize().statusBarsPadding().background(DokiColors.Background)) {
        TopBar(t("알림 설정", "Notification settings"), onBack)
        Column(Modifier.padding(horizontal = 20.dp), verticalArrangement = Arrangement.spacedBy(10.dp)) {
            if (isGuest) {
                // 게스트는 계정이 없어 마케팅 수신을 관리할 수 없다. 이유를 보여 준다.
                Text(
                    t("로그인하면 마케팅 수신 설정을 관리할 수 있어요", "Sign in to manage marketing preferences"),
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
                        Text(t("마케팅 정보 수신", "Marketing updates"), color = DokiColors.PrimaryText, fontSize = 14.sp, fontWeight = FontWeight.SemiBold)
                        Text(t("새 캐릭터, 이벤트 및 혜택 소식", "News about new characters, events, and benefits"), color = DokiColors.SecondaryText, fontSize = 12.sp)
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
                        t("변경 사항이 적용되지 않았습니다. 잠시 후 다시 시도해 주세요.", "Your changes were not applied. Please try again shortly."),
                        color = DokiColors.UrgentRed,
                        fontSize = 12.sp,
                    )
                }
                if (marketingOptIn && !enabled) {
                    Text(
                        t("수신 동의는 저장됐지만, 기기 알림이 꺼져 있어 소식을 받을 수 없어요.", "Your preference was saved, but device notifications are off, so updates can't be delivered."),
                        color = DokiColors.SecondaryText,
                        fontSize = 12.sp,
                        lineHeight = 18.sp,
                    )
                }
            }
            Column(Modifier.fillMaxWidth().padding(vertical = 14.dp)) {
                Text(t("푸시 알림", "Push notifications"), color = DokiColors.PrimaryText, fontWeight = FontWeight.SemiBold)
                Text(
                    if (enabled) t("허용됨", "Allowed") else t("꺼짐", "Off"),
                    color = DokiColors.SecondaryText,
                    fontSize = 12.sp,
                )
                if (!enabled && android.os.Build.VERSION.SDK_INT >= 33) {
                    TextButton(onClick = {
                        notificationPermission.launch(android.Manifest.permission.POST_NOTIFICATIONS)
                    }) { Text(t("알림 허용", "Enable notifications")) }
                }
                TextButton(onClick = {
                    context.startActivity(Intent(android.provider.Settings.ACTION_APP_NOTIFICATION_SETTINGS)
                        .putExtra(android.provider.Settings.EXTRA_APP_PACKAGE, context.packageName))
                }) { Text(t("알림 설정 열기", "Open notification settings")) }
            }
        }
    }
}

@Composable
private fun BlockedListScreen(repository: DokiRepository, onBack: () -> Unit) {
    fun t(ko: String, en: String) = LocaleStore.text(ko, en)
    val isKorean = LocaleStore.text("ko", "en") == "ko"
    var blocks by remember { mutableStateOf<List<BlockedCharacter>>(emptyList()) }
    var loading by remember { mutableStateOf(true) }
    val scope = rememberCoroutineScope()
    LaunchedEffect(Unit) {
        blocks = repository.loadBlockedCharacters()
        loading = false
    }
    Column(Modifier.fillMaxSize().statusBarsPadding().background(DokiColors.Background)) {
        TopBar(t("차단 목록", "Blocked accounts"), onBack)
        when {
            loading -> Box(Modifier.fillMaxSize(), contentAlignment = Alignment.Center) {
                CircularProgressIndicator(color = DokiColors.AccentBlue)
            }
            blocks.isEmpty() -> EmptyStateContent(t("차단한 캐릭터가 없습니다", "No blocked characters"), "", Modifier.fillMaxSize())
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
                            Text(block.name ?: LocaleStore.text("캐릭터 {n}", "Character {n}").replace("{n}", block.characterId.toString()), color = DokiColors.PrimaryText, fontSize = 14.sp, fontWeight = FontWeight.SemiBold, modifier = Modifier.weight(1f))
                            OutlinedButton(onClick = {
                                val before = blocks
                                blocks = blocks.filterNot { it.characterId == block.characterId }
                                scope.launch {
                                    if (!repository.unblockCharacter(block.characterId)) blocks = before
                                }
                            }, shape = CircleShape) {
                                Text(t("차단 해제", "Unblock"), color = DokiColors.AccentBlue, fontSize = 12.sp)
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
    fun t(ko: String, en: String) = LocaleStore.text(ko, en)
    var notices by remember { mutableStateOf<List<NoticeItem>>(emptyList()) }
    var loading by remember { mutableStateOf(true) }
    LaunchedEffect(Unit) {
        notices = repository.loadNotices()
        loading = false
    }
    Column(Modifier.fillMaxSize().statusBarsPadding().background(DokiColors.Background)) {
        TopBar(t("공지사항", "Notices"), onBack)
        when {
            loading -> Box(Modifier.fillMaxSize(), contentAlignment = Alignment.Center) { CircularProgressIndicator(color = DokiColors.AccentBlue) }
            notices.isEmpty() -> EmptyStateContent(t("등록된 공지가 없습니다", "No notices yet"), "", Modifier.fillMaxSize())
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
        TopBar(LocaleStore.text("공지사항", "Notices"), onBack)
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
    val licenseUriHandler = androidx.compose.ui.platform.LocalUriHandler.current
    fun t(ko: String, en: String) = LocaleStore.text(ko, en)
    // 사업자 정보는 서버가 언어별 항목명으로 만들어 준다(company_info.localized). 앱은 그대로 보인다.
    // 지난 실행에 받은 값이 폰에 남아 있어 망이 없어도 대개 보인다. 그마저 없으면 서버 원문(한국어), 그다음 안내.
    var config by remember { mutableStateOf(RemoteConfig.current) }
    LaunchedEffect(Unit) { config = RemoteConfig.ensureFresh(repository::loadAppConfig) }
    val locale = LocaleStore.get(LocalContext.current)
    val displayedCompanyInfo = config.companyInfo(LocaleStore.languageOf(locale))
        ?: config.text("company_info")
        ?: t("사업자 정보를 불러오지 못했어요. 잠시 뒤 다시 열어 주세요.", "Couldn't load the business information. Please try again in a moment.")
    Column(Modifier.fillMaxSize().statusBarsPadding().background(DokiColors.Background)) {
        TopBar(t("앱 정보", "App information"), onBack)
        Column(Modifier.verticalScroll(rememberScrollState()).padding(horizontal = 20.dp), verticalArrangement = Arrangement.spacedBy(12.dp)) {
            SettingsGroupTitle(t("버전", "Version"))
            Card(colors = CardDefaults.cardColors(containerColor = DokiColors.Surface), border = BorderStroke(1.dp, DokiColors.Border), shape = RoundedCornerShape(16.dp)) {
                Row(Modifier.fillMaxWidth().padding(16.dp)) {
                    Text(t("앱 버전", "App version"), color = DokiColors.PrimaryText, fontSize = 14.sp, fontWeight = FontWeight.SemiBold)
                    Spacer(Modifier.weight(1f))
                    Text("${BuildConfig.VERSION_NAME} (${BuildConfig.VERSION_CODE})", color = DokiColors.SecondaryText, fontSize = 14.sp)
                }
            }
            SettingsGroupTitle(t("사업자 정보", "Business information"))
            Text(displayedCompanyInfo, color = DokiColors.PrimaryText, fontSize = 13.sp, lineHeight = 19.sp, modifier = Modifier.fillMaxWidth().clip(RoundedCornerShape(16.dp)).background(DokiColors.Surface).border(1.dp, DokiColors.Border, RoundedCornerShape(16.dp)).padding(16.dp))
            SettingsGroupTitle(t("오픈소스 라이선스", "Open-source licenses"))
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
                // 통화 음성 회선. 오늘 붙였으니 고지도 같이 올린다.
                "WebRTC (Stream)" to "BSD-3-Clause",
            ).forEach { item ->
                Card(colors = CardDefaults.cardColors(containerColor = DokiColors.Surface), border = BorderStroke(1.dp, DokiColors.Border), shape = RoundedCornerShape(16.dp)) {
                    Row(Modifier.fillMaxWidth().clickable {
                        licenseUriHandler.openUri(if (item.second == "BSD-3-Clause") "https://webrtc.org/support/license" else "https://www.apache.org/licenses/LICENSE-2.0.txt")
                    }.padding(16.dp)) {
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
    fun t(ko: String, en: String) = LocaleStore.text(ko, en)
    val context = LocalContext.current
    var email by remember { mutableStateOf(RemoteConfig.current.supportEmail) }
    LaunchedEffect(Unit) {
        email = RemoteConfig.ensureFresh(repository::loadAppConfig).supportEmail
    }
    var opened by remember { mutableStateOf<Int?>(null) }

    val questions = listOf(
        t("통화 중에 목소리가 안 들려요", "I can't hear the voice during a call") to
            t(
                "무음 모드거나 볼륨이 내려가 있는 경우가 가장 많아요. 옆면 볼륨 버튼을 올려 보세요.\n\n그래도 안 들리면 통화를 나갔다 다시 들어와 주세요. 연결이 끊기면 자막만 나오는 상태가 될 수 있어요.",
                "First, check whether your device is muted or the volume is low. Try raising the volume with the side buttons.\n\nIf you still can't hear anything, leave the call and join again. If the connection drops, only captions may appear.",
            ),
        t("대화 횟수는 어떻게 세나요", "How are conversation turns counted?") to
            t(
                "한 번의 통화에서 내가 보내는 말만 세요. 캐릭터가 하는 대답은 횟수에 들어가지 않아요.\n\n횟수를 다 쓰면 그 통화는 거기서 끝나고, 결과를 볼지 물어봐요.",
                "Only messages you send during a call count. Character replies don't use a turn.\n\nWhen you use all your turns, the call ends and you can choose whether to view the result.",
            ),
        t("고백은 언제 할 수 있나요", "When can I confess?") to
            t(
                "몇 마디 나눈 뒤부터 언제든 할 수 있어요. 횟수를 다 쓸 때까지 기다리지 않아도 돼요.\n\n다만 한 통화에 한 번뿐이고, 고백하면 그 자리에서 결과가 나요. 남은 횟수는 사라져요.",
                "You can confess after exchanging a few messages. You don't need to use every turn first.\n\nYou can try only once per call, and the result appears immediately. Any remaining turns will be lost.",
            ),
        t("다음 단계가 안 열려요", "The next stage won't unlock") to
            t(
                "단계는 앞 단계를 넘겨야 열려요. 통화가 끝나면 나눈 이야기를 보고 넘겼는지 정해져요.\n\n넘기지 못했다면 같은 단계를 다시 도전할 수 있어요.",
                "You must clear the previous stage to unlock the next one. After the call, the conversation determines whether you passed.\n\nIf you didn't pass, you can retry the same stage.",
            ),
        t("계정을 지우고 싶어요", "I want to delete my account") to
            t(
                "설정 > 계정 설정 > 회원 탈퇴에서 직접 지울 수 있어요.\n\n지우면 대화 기록과 진행 상황이 함께 사라지고 되돌릴 수 없어요.",
                "Go to Settings > Account settings > Delete account.\n\nDeleting your account permanently removes your conversations and progress.",
            ),
    )

    Column(Modifier.fillMaxSize().statusBarsPadding().background(DokiColors.Background)) {
        TopBar(t("고객센터", "Help center"), onBack)
        LazyColumn(
            contentPadding = androidx.compose.foundation.layout.PaddingValues(20.dp),
            verticalArrangement = Arrangement.spacedBy(10.dp),
        ) {
            item {
                Column(verticalArrangement = Arrangement.spacedBy(6.dp)) {
                    Text(t("무엇을 도와드릴까요", "How can we help?"), color = DokiColors.PrimaryText, fontSize = 20.sp, fontWeight = FontWeight.Bold)
                    Text(
                        t("아래에서 답을 찾지 못하셨다면 메일로 알려 주세요.", "If you can't find an answer below, send us an email."),
                        color = DokiColors.SecondaryText,
                        fontSize = 13.sp,
                    )
                    Spacer(Modifier.height(6.dp))
                    Text(t("자주 묻는 것", "Frequently asked questions"), color = DokiColors.PrimaryText, fontSize = 14.sp, fontWeight = FontWeight.SemiBold)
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
                    Text(t("그래도 안 풀렸다면", "Still need help?"), color = DokiColors.PrimaryText, fontSize = 14.sp, fontWeight = FontWeight.SemiBold)
                    Text(email, color = DokiColors.SecondaryText, fontSize = 13.sp)
                    Button(
                        onClick = {
                            val uri = Uri.parse("mailto:$email?subject=${Uri.encode(t("dokilabs 문의", "dokilabs support request"))}")
                            runCatching { context.startActivity(Intent(Intent.ACTION_SENDTO, uri)) }
                        },
                        modifier = Modifier.fillMaxWidth().height(48.dp),
                        shape = RoundedCornerShape(14.dp),
                        colors = ButtonDefaults.buttonColors(containerColor = DokiColors.AccentBlue),
                    ) {
                        Text(t("메일로 문의하기", "Contact us by email"), color = Color.White, fontSize = 15.sp, fontWeight = FontWeight.Bold)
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
    fun t(korean: String, english: String) = LocaleStore.text(korean, english)
    var documents by remember { mutableStateOf<List<TermsDocument>>(emptyList()) }
    var selected by remember { mutableStateOf<TermsDocument?>(null) }
    var loading by remember { mutableStateOf(true) }
    LaunchedEffect(Unit) {
        documents = repository.loadTerms()
        selected = initialDocumentKey?.let { key -> documents.firstOrNull { it.key == key } }
        loading = false
    }
    BackHandler(enabled = selected != null) { selected = null }
    Column(Modifier.fillMaxSize().statusBarsPadding().background(DokiColors.Background)) {
        TopBar(selected?.title ?: t("약관 및 정책", "Terms & policies")) { if (selected != null) selected = null else onBack() }
        when {
            loading -> Box(Modifier.fillMaxSize(), contentAlignment = Alignment.Center) { CircularProgressIndicator(color = DokiColors.AccentBlue) }
            selected != null -> Text(
                selected!!.body,
                color = DokiColors.PrimaryText,
                fontSize = 14.sp,
                lineHeight = 21.sp,
                modifier = Modifier.verticalScroll(rememberScrollState()).padding(20.dp),
            )
            documents.isEmpty() -> EmptyStateContent(
                t("약관을 불러오지 못했습니다", "Could not load the terms"),
                t("네트워크 연결 후 다시 시도해 주세요.", "Check your connection and try again."),
                Modifier.fillMaxSize(),
            )
            else -> LazyColumn(
                contentPadding = androidx.compose.foundation.layout.PaddingValues(horizontal = 20.dp),
                verticalArrangement = Arrangement.spacedBy(10.dp),
            ) {
                items(documents, key = { it.key }) { document ->
                    SettingsRow(Icons.Default.Policy, document.title, "${t("버전", "Version")} ${document.version}") { selected = document }
                }
            }
        }
    }
}

@Composable
private fun MorningCallScreen(repository: DokiRepository, characters: List<DokiCharacter>, onBack: () -> Unit, onExplore: () -> Unit) {
    /*
     * 모닝콜. iOS `MorningCallView` 이식.
     *
     * 예전에는 "오전 7:30" 이 박혀 있고 알림음·첫 메시지 줄이 눌러도 아무 일도 안 했다.
     * iOS 는 **여자친구별로** 신청하고 시각을 정하는 화면이다 — 여자친구가 없으면
     * 신청할 대상 자체가 없으므로 그 사실을 말해 준다.
     */
    val scope = rememberCoroutineScope()
    val context = LocalContext.current
    var notificationsAllowed by remember { mutableStateOf(androidx.core.app.NotificationManagerCompat.from(context).areNotificationsEnabled()) }
    var fullScreenAllowed by remember { mutableStateOf(MorningCallNotifications.canUseFullScreenIntent(context)) }
    val pushRegistered by PushRegistration.registered.collectAsState()
    val permission = androidx.activity.compose.rememberLauncherForActivityResult(
        androidx.activity.result.contract.ActivityResultContracts.RequestPermission()
    ) { allowed -> notificationsAllowed = allowed; if (allowed) PushRegistration.refresh() }
    val owner = LocalLifecycleOwner.current
    DisposableEffect(owner) {
        val observer = LifecycleEventObserver { _, event ->
            if (event == Lifecycle.Event.ON_RESUME) {
                notificationsAllowed = androidx.core.app.NotificationManagerCompat.from(context).areNotificationsEnabled()
                fullScreenAllowed = MorningCallNotifications.canUseFullScreenIntent(context)
                PushRegistration.refresh()
            }
        }
        owner.lifecycle.addObserver(observer)
        onDispose { owner.lifecycle.removeObserver(observer) }
    }
    val girlfriends = remember(characters) { characters.filter(::isGirlfriend) }
    var schedules by remember { mutableStateOf<Map<String, com.dokilabs.android.data.MorningCallSchedule>>(emptyMap()) }
    var loading by remember { mutableStateOf(true) }
    var saving by remember { mutableStateOf(false) }
    var error by remember { mutableStateOf<String?>(null) }
    var editing by remember { mutableStateOf<DokiCharacter?>(null) }
    var reload by remember { mutableIntStateOf(0) }
    LaunchedEffect(reload) {
        loading = true
        val loaded = repository.loadMorningCalls()
        if (loaded == null) error = LocaleStore.text("예약을 불러오지 못했어요. 다시 시도해 주세요.", "Couldn't load your reservation. Please try again.")
        else { schedules = loaded; error = null }
        loading = false
    }

    editing?.let { target ->
        MorningCallTimeSheet(
            character = target,
            initial = schedules[target.id] ?: com.dokilabs.android.data.MorningCallSchedule.DEFAULT,
            isOn = schedules.containsKey(target.id),
            busy = saving,
            onSave = { schedule ->
                if (!saving) scope.launch {
                    saving = true
                    if (repository.saveMorningCall(target.id, schedule)) {
                        schedules = schedules + (target.id to schedule)
                        error = null
                        editing = null
                    } else { error = LocaleStore.text("예약을 저장하지 못했어요. 다시 시도해 주세요.", "Couldn't save your reservation. Please try again."); editing = null }
                    saving = false
                }
            },
            onCancel = {
                if (!saving) scope.launch {
                    saving = true
                    if (repository.removeMorningCall(target.id)) {
                        schedules = schedules - target.id
                        error = null
                        editing = null
                    } else { error = LocaleStore.text("예약을 해지하지 못했어요. 다시 시도해 주세요.", "Couldn't cancel your reservation. Please try again."); editing = null }
                    saving = false
                }
            },
            onDismiss = { if (!saving) editing = null },
        )
    }

    Column(Modifier.fillMaxSize().statusBarsPadding().background(DokiColors.Background)) {
        TopBar(LocaleStore.text("모닝콜", "Morning call"), onBack)
        LazyColumn(
            Modifier.fillMaxSize(),
            contentPadding = PaddingValues(start = 20.dp, end = 20.dp, top = 8.dp, bottom = 24.dp),
            verticalArrangement = Arrangement.spacedBy(14.dp),
        ) {
            item {
                Text(
                    LocaleStore.text("예약은 계정에 저장돼요. 같은 계정으로 로그인한 휴대폰에서 알림을 허용하면 모닝콜을 받아요.", "Reservations are saved to your account. You'll get morning calls on any phone signed in to the same account with notifications allowed."),
                    color = DokiColors.SecondaryText,
                    fontSize = 14.sp,
                )
                if (!notificationsAllowed) {
                    Text(LocaleStore.text("이 휴대폰의 알림이 꺼져 있어요. 예약을 저장해도 여기서는 알림이 울리지 않아요.", "Notifications are off on this phone. Even if you save a reservation, it won't ring here."), color = DokiColors.PrimaryText)
                    if (android.os.Build.VERSION.SDK_INT >= 33) TextButton(onClick = {
                        permission.launch(android.Manifest.permission.POST_NOTIFICATIONS)
                    }) { Text(LocaleStore.text("알림 허용", "Enable notifications")) }
                    TextButton(onClick = {
                        context.startActivity(Intent(android.provider.Settings.ACTION_APP_NOTIFICATION_SETTINGS)
                            .putExtra(android.provider.Settings.EXTRA_APP_PACKAGE, context.packageName))
                    }) { Text(LocaleStore.text("알림 설정 열기", "Open notification settings")) }
                } else if (!pushRegistered) {
                    Text(LocaleStore.text("알림 수신 등록을 확인하고 있어요. 연결되지 않으면 다시 시도해 주세요.", "Checking notification registration. If it doesn't connect, please try again."), color = DokiColors.PrimaryText)
                    TextButton(onClick = { PushRegistration.refresh() }) { Text(LocaleStore.text("수신 등록 다시 시도", "Retry registration")) }
                } else if (!fullScreenAllowed) {
                    // Android 14+: 꺼져 있으면 잠금 화면에 수신 화면이 뜨지 않고 알림만 계속 울린다.
                    Text(LocaleStore.text("잠금 화면에 모닝콜 수신 화면을 띄우려면 '전체 화면 알림'을 허용해 주세요.", "To show the morning call screen on your lock screen, allow full-screen notifications."), color = DokiColors.SecondaryText, fontSize = 13.sp)
                    MorningCallNotifications.fullScreenSettingsIntent(context)?.let { settings ->
                        TextButton(onClick = { runCatching { context.startActivity(settings) } }) { Text(LocaleStore.text("전체 화면 알림 허용", "Allow full-screen notifications")) }
                    }
                }
            }
            if (loading) { item { CircularProgressIndicator() } }
            error?.let { message -> item {
                Text(message, color = DokiColors.SecondaryText)
                TextButton(onClick = { reload += 1 }) { Text(LocaleStore.text("다시 시도", "Retry")) }
            } }
            if (girlfriends.isEmpty()) {
                item {
                    Text(
                        PartnerLabels.morningCallNoPartner(characters.map { it.partner }),
                        color = DokiColors.SecondaryText,
                        fontSize = 13.sp,
                        lineHeight = 20.sp,
                        modifier = Modifier.padding(vertical = 10.dp),
                    )
                    TextButton(onClick = onExplore) { Text(LocaleStore.text("캐릭터 둘러보기", "Explore characters")) }
                }
            } else {
                items(girlfriends) { girlfriend ->
                    run {
                        val on = schedules.containsKey(girlfriend.id)
                        Row(
                            Modifier
                                .fillMaxWidth()
                                .clip(RoundedCornerShape(16.dp))
                                .background(DokiColors.Surface)
                                .border(1.dp, DokiColors.Border, RoundedCornerShape(16.dp))
                                .clickable(enabled = !loading && !saving) { editing = girlfriend }
                                .padding(14.dp),
                            verticalAlignment = Alignment.CenterVertically,
                        ) {
                            Avatar(girlfriend, 42)
                            Spacer(Modifier.width(12.dp))
                            Column(Modifier.weight(1f)) {
                                Text(
                                    girlfriend.name,
                                    color = DokiColors.PrimaryText,
                                    fontSize = 14.sp,
                                    fontWeight = FontWeight.SemiBold,
                                    maxLines = 1,
                                )
                                Text(
                                    if (on) schedules[girlfriend.id]?.summary.orEmpty()
                                    else LocaleStore.text("아직 신청하지 않았어요", "Not set up yet"),
                                    color = DokiColors.SecondaryText,
                                    fontSize = 12.sp,
                                    modifier = Modifier.padding(top = 2.dp),
                                )
                            }
                            if (on) {
                                Icon(
                                    Icons.Default.Alarm,
                                    null,
                                    tint = DokiColors.MorningCallTint,
                                    modifier = Modifier.size(20.dp),
                                )
                            } else {
                                Text(
                                    LocaleStore.text("신청", "Set up"),
                                    color = Color.White,
                                    fontSize = 12.sp,
                                    fontWeight = FontWeight.Bold,
                                    modifier = Modifier
                                        .clip(CircleShape)
                                        .background(DokiColors.MorningCallGradient)
                                        .padding(horizontal = 14.dp, vertical = 7.dp),
                                )
                            }
                        }
                    }
                }
            }
        }
    }
}

/**
 * 오전/오후·시·분을 iOS 처럼 위아래로 넘기는 휠로 고르고, 반복 요일과 수신 화면 배경을 고른다.
 * 휠의 가운데 값을 누르면 직접 입력 칸으로 바뀐다.
 */
@OptIn(ExperimentalMaterial3Api::class)
@Composable
private fun MorningCallTimeSheet(
    character: DokiCharacter,
    initial: com.dokilabs.android.data.MorningCallSchedule,
    isOn: Boolean,
    busy: Boolean,
    onSave: (com.dokilabs.android.data.MorningCallSchedule) -> Unit,
    onCancel: () -> Unit,
    onDismiss: () -> Unit,
) {
    val initialMinuteOfDay = initial.minuteOfDay
    var weekdays by remember(initial) { mutableStateOf(initial) }
    var afternoon by remember(initialMinuteOfDay) { mutableStateOf(initialMinuteOfDay / 60 >= 12) }
    var hourText by remember(initialMinuteOfDay) {
        mutableStateOf("${(initialMinuteOfDay / 60 + 11) % 12 + 1}")
    }
    var minuteText by remember(initialMinuteOfDay) { mutableStateOf("%02d".format(initialMinuteOfDay % 60)) }
    val hour = hourText.toIntOrNull()
    val minute = minuteText.toIntOrNull()
    val validTime = hour != null && hour in 1..12 && minute != null && minute in 0..59
    var typing by remember { mutableStateOf(false) }
    // 반쯤 열린 상태로 뜨면 배경·저장 버튼이 화면 밖(내비게이션 바 아래)에 묻힌다. 처음부터 끝까지 연다.
    ModalBottomSheet(
        onDismissRequest = onDismiss,
        containerColor = DokiColors.Surface,
        sheetState = rememberModalBottomSheetState(skipPartiallyExpanded = true),
    ) {
        Column(
            Modifier.fillMaxWidth().verticalScroll(rememberScrollState()).navigationBarsPadding()
                .padding(horizontal = 20.dp).padding(bottom = 28.dp),
            horizontalAlignment = Alignment.CenterHorizontally,
            verticalArrangement = Arrangement.spacedBy(16.dp),
        ) {
            Text(
                LocaleStore.text("{name}의 모닝콜", "{name}'s wake-up call").replace("{name}", character.name),
                color = DokiColors.PrimaryText,
                fontSize = 17.sp,
                fontWeight = FontWeight.Bold,
            )
            Text(
                if (typing) LocaleStore.text("오전·오후와 시·분을 직접 입력해 주세요.", "Enter AM/PM, hour, and minute.") else LocaleStore.text("위아래로 넘겨 고르고, 시간을 누르면 직접 입력할 수 있어요.", "Scroll to choose, or tap the time to type it."),
                color = DokiColors.SecondaryText,
                fontSize = 13.sp,
            )
            if (!typing) {
                MorningCallTimeWheels(
                    afternoon = afternoon,
                    hour = hour?.takeIf { it in 1..12 } ?: 7,
                    minute = minute?.takeIf { it in 0..59 } ?: 0,
                    onAfternoon = { afternoon = it },
                    onHour = { hourText = "$it" },
                    onMinute = { minuteText = "%02d".format(it) },
                    onTapSelected = { typing = true },
                )
            } else {
            Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                listOf(false to LocaleStore.text("오전", "AM"), true to LocaleStore.text("오후", "PM")).forEach { (isAfternoon, label) ->
                    Button(
                        onClick = { afternoon = isAfternoon },
                        colors = ButtonDefaults.buttonColors(
                            containerColor = if (afternoon == isAfternoon) DokiColors.MorningCallTint else DokiColors.Surface,
                            contentColor = if (afternoon == isAfternoon) Color.White else DokiColors.PrimaryText,
                        ),
                        border = if (afternoon == isAfternoon) null else BorderStroke(1.dp, DokiColors.SecondaryText),
                    ) { Text(label) }
                }
            }
            Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(12.dp)) {
                OutlinedTextField(
                    value = hourText,
                    onValueChange = { if (it.length <= 2 && it.all(Char::isDigit)) hourText = it },
                    label = { Text(LocaleStore.text("시", "Hour")) },
                    singleLine = true,
                    keyboardOptions = KeyboardOptions(keyboardType = KeyboardType.Number),
                    isError = hourText.isNotEmpty() && (hour == null || hour !in 1..12),
                    modifier = Modifier.weight(1f),
                )
                Text(":", color = DokiColors.PrimaryText, fontSize = 24.sp)
                OutlinedTextField(
                    value = minuteText,
                    onValueChange = { if (it.length <= 2 && it.all(Char::isDigit)) minuteText = it },
                    label = { Text(LocaleStore.text("분", "Minute")) },
                    singleLine = true,
                    keyboardOptions = KeyboardOptions(keyboardType = KeyboardType.Number),
                    isError = minuteText.isNotEmpty() && (minute == null || minute !in 0..59),
                    modifier = Modifier.weight(1f),
                )
            }
            if (!validTime) {
                Text(LocaleStore.text("시는 1~12, 분은 0~59로 입력해 주세요.", "Enter an hour from 1–12 and minutes from 0–59."), color = DokiColors.MorningCallTint, fontSize = 13.sp)
            }
            Text(
                LocaleStore.text("휠로 고르기", "Use the wheel"),
                color = DokiColors.MorningCallTint,
                fontSize = 13.sp,
                fontWeight = FontWeight.SemiBold,
                modifier = Modifier.clickable(enabled = validTime) { typing = false }.padding(8.dp),
            )
            }
            MorningCallWeekdayPicker(weekdays.weekdays) { day -> weekdays = weekdays.toggling(day) }
            if (isOn) MorningCallBackgroundPicker(character.id, character.imageUrl)
            Button(
                enabled = !busy && validTime,
                onClick = {
                    onSave(com.dokilabs.android.data.MorningCallSchedule(
                        (hour!! % 12 + if (afternoon) 12 else 0) * 60 + minute!!, weekdays.weekdays,
                    ))
                },
                shape = CircleShape,
                colors = ButtonDefaults.buttonColors(containerColor = DokiColors.MorningCallTint),
                modifier = Modifier.fillMaxWidth().height(50.dp),
            ) {
                Text(
                    if (isOn) LocaleStore.text("저장하기", "Save") else LocaleStore.text("신청하기", "Set up"),
                    color = Color.White,
                    fontWeight = FontWeight.Bold,
                    fontSize = 15.sp,
                )
            }
            if (isOn) {
                Text(
                    LocaleStore.text("신청 취소", "Cancel reservation"),
                    color = DokiColors.SecondaryText,
                    fontSize = 13.sp,
                    fontWeight = FontWeight.SemiBold,
                    modifier = Modifier.clickable(enabled = !busy) { onCancel() }.padding(8.dp),
                )
            }
        }
    }
}

private val MorningCallWheelRow = 44.dp
private const val MORNING_CALL_WHEEL_ROWS = 5

/** 오전/오후 · 시 · 분 세 개의 휠. 가운데 줄이 고른 값이다. */
@Composable
private fun MorningCallTimeWheels(
    afternoon: Boolean,
    hour: Int,
    minute: Int,
    onAfternoon: (Boolean) -> Unit,
    onHour: (Int) -> Unit,
    onMinute: (Int) -> Unit,
    onTapSelected: () -> Unit,
) {
    Box(Modifier.fillMaxWidth().height(MorningCallWheelRow * MORNING_CALL_WHEEL_ROWS), contentAlignment = Alignment.Center) {
        // 가운데 줄 띠. iOS 휠의 회색 선택 띠와 같은 자리다.
        Box(Modifier.fillMaxWidth().height(MorningCallWheelRow).clip(RoundedCornerShape(12.dp)).background(DokiColors.Background))
        Row(Modifier.fillMaxSize(), verticalAlignment = Alignment.CenterVertically) {
            MorningCallWheel(listOf(LocaleStore.text("오전", "AM"), LocaleStore.text("오후", "PM")), if (afternoon) 1 else 0, loop = false, description = LocaleStore.text("오전 오후", "AM or PM"),
                onSelected = { onAfternoon(it == 1) }, onTapSelected = onTapSelected, modifier = Modifier.weight(1f))
            MorningCallWheel((1..12).map { "$it" }, hour - 1, loop = true, description = LocaleStore.text("시", "Hour"),
                onSelected = { onHour(it + 1) }, onTapSelected = onTapSelected, modifier = Modifier.weight(1f))
            Text(":", color = DokiColors.PrimaryText, fontSize = 22.sp, fontWeight = FontWeight.Bold)
            MorningCallWheel((0..59).map { "%02d".format(it) }, minute, loop = true, description = LocaleStore.text("분", "Minute"),
                onSelected = onMinute, onTapSelected = onTapSelected, modifier = Modifier.weight(1f))
        }
    }
}

/**
 * 위아래로 넘기는 휠 하나. 놓으면 가장 가까운 줄에 맞춰 선다.
 *
 * `loop` 면 끝에서 처음으로 이어진다 — 목록을 크게 늘려 가운데에서 시작한다(12시 다음 1시).
 * 가운데 값을 누르면 [onTapSelected](직접 입력), 다른 줄을 누르면 그 줄로 굴러간다.
 */
@Composable
private fun MorningCallWheel(
    labels: List<String>,
    selected: Int,
    loop: Boolean,
    description: String,
    onSelected: (Int) -> Unit,
    onTapSelected: () -> Unit,
    modifier: Modifier = Modifier,
) {
    val size = labels.size
    val count = if (loop) size * 400 else size
    val base = if (loop) size * 200 else 0
    val state = rememberLazyListState(initialFirstVisibleItemIndex = base + selected)
    val fling = androidx.compose.foundation.gestures.snapping.rememberSnapFlingBehavior(
        lazyListState = state,
        snapPosition = androidx.compose.foundation.gestures.snapping.SnapPosition.Center,
    )
    val scope = rememberCoroutineScope()
    val center by remember(state) {
        androidx.compose.runtime.derivedStateOf {
            val info = state.layoutInfo
            val mid = (info.viewportStartOffset + info.viewportEndOffset) / 2
            info.visibleItemsInfo.minByOrNull { kotlin.math.abs(it.offset + it.size / 2 - mid) }?.index
                ?: (base + selected)
        }
    }
    // 멈췄을 때만 값을 올린다. 굴러가는 동안 매 줄마다 바꾸면 저장 값이 흔들린다.
    LaunchedEffect(state) {
        androidx.compose.runtime.snapshotFlow { state.isScrollInProgress }
            .collect { scrolling -> if (!scrolling) onSelected(center % size) }
    }
    // 직접 입력에서 돌아오면 바깥 값에 맞춰 다시 선다.
    LaunchedEffect(selected) {
        if (!state.isScrollInProgress && center % size != selected) {
            state.scrollToItem(center - center % size + selected)
        }
    }
    LazyColumn(
        state = state,
        flingBehavior = fling,
        contentPadding = PaddingValues(vertical = MorningCallWheelRow * (MORNING_CALL_WHEEL_ROWS / 2)),
        horizontalAlignment = Alignment.CenterHorizontally,
        modifier = modifier.height(MorningCallWheelRow * MORNING_CALL_WHEEL_ROWS)
            .semantics { contentDescription = "$description ${labels[selected.coerceIn(0, size - 1)]}" },
    ) {
        items(count) { index ->
            val distance = kotlin.math.abs(index - center)
            Box(
                Modifier.fillMaxWidth().height(MorningCallWheelRow).clickable {
                    if (index == center) onTapSelected() else scope.launch { state.animateScrollToItem(index - MORNING_CALL_WHEEL_ROWS / 2) }
                },
                contentAlignment = Alignment.Center,
            ) {
                Text(
                    labels[index % size],
                    color = if (distance == 0) DokiColors.PrimaryText else DokiColors.SecondaryText,
                    fontSize = if (distance == 0) 22.sp else 18.sp,
                    fontWeight = if (distance == 0) FontWeight.Bold else FontWeight.Normal,
                    modifier = Modifier.graphicsLayer { alpha = (1f - distance * 0.3f).coerceAtLeast(0.2f) },
                )
            }
        }
    }
}

/** 반복 요일 일곱 칸. 마지막 남은 요일은 끌 수 없다(서버가 빈 요일을 받지 않는다). */
@Composable
private fun MorningCallWeekdayPicker(selected: Set<Int>, onToggle: (Int) -> Unit) {
    Column(Modifier.fillMaxWidth(), verticalArrangement = Arrangement.spacedBy(8.dp)) {
        Row(Modifier.fillMaxWidth()) {
            Text(LocaleStore.text("반복 요일", "Repeat on"), color = DokiColors.PrimaryText, fontSize = 14.sp, fontWeight = FontWeight.Medium, modifier = Modifier.weight(1f))
            Text(com.dokilabs.android.data.MorningCallSchedule.weekdaysLabel(selected), color = DokiColors.SecondaryText, fontSize = 12.sp)
        }
        Row(Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.spacedBy(6.dp)) {
            com.dokilabs.android.data.MorningCallSchedule.SYMBOLS.forEachIndexed { day, symbol ->
                val on = day in selected
                Box(
                    Modifier
                        .weight(1f)
                        .aspectRatio(1f)
                        .clip(CircleShape)
                        .then(if (on) Modifier.background(DokiColors.MorningCallGradient) else Modifier.background(DokiColors.Background))
                        .border(1.dp, if (on) Color.Transparent else DokiColors.Border, CircleShape)
                        .clickable { onToggle(day) }
                        .semantics { contentDescription = (if (LocaleStore.language() == "ko") "${symbol}요일" else symbol) + if (on) LocaleStore.text(" 선택됨", ", selected") else "" },
                    contentAlignment = Alignment.Center,
                ) {
                    Text(symbol, color = if (on) Color.White else DokiColors.SecondaryText, fontSize = 13.sp, fontWeight = FontWeight.Bold)
                }
            }
        }
    }
}

/** 수신 화면 배경. 앨범 사진을 이 기기에만 저장한다(권한 요청 없는 시스템 사진 선택기). */
@Composable
private fun MorningCallBackgroundPicker(characterId: String, profilePhoto: String?) {
    val context = LocalContext.current
    val scope = rememberCoroutineScope()
    val member = remember { com.dokilabs.android.data.MorningCallBackground.memberKey(DokiSession.accessToken.takeIf { DokiSession.isMember }) }
    var preview by remember(characterId) { mutableStateOf<android.graphics.Bitmap?>(null) }
    var failed by remember(characterId) { mutableStateOf(false) }
    LaunchedEffect(characterId, member) {
        preview = withContext(Dispatchers.IO) { com.dokilabs.android.data.MorningCallBackground.load(context, characterId, member) }
    }
    val picker = rememberLauncherForActivityResult(androidx.activity.result.contract.ActivityResultContracts.PickVisualMedia()) { uri ->
        if (uri != null) scope.launch {
            val saved = withContext(Dispatchers.IO) { com.dokilabs.android.data.MorningCallBackground.save(context, uri, characterId, member) }
            failed = !saved
            if (saved) preview = withContext(Dispatchers.IO) { com.dokilabs.android.data.MorningCallBackground.load(context, characterId, member) }
        }
    }
    Row(
        Modifier.fillMaxWidth().clip(RoundedCornerShape(16.dp)).border(1.dp, DokiColors.Border, RoundedCornerShape(16.dp)).padding(12.dp),
        verticalAlignment = Alignment.CenterVertically,
        horizontalArrangement = Arrangement.spacedBy(12.dp),
    ) {
        Box(Modifier.size(width = 44.dp, height = 64.dp).clip(RoundedCornerShape(8.dp)).background(Color(0xFF10151F)), contentAlignment = Alignment.Center) {
            // 고른 사진이 없으면 수신 화면은 캐릭터 프로필 사진을 깐다. 미리보기도 같게.
            when {
                preview != null -> Image(preview!!.asImageBitmap(), null, contentScale = ContentScale.Crop, modifier = Modifier.fillMaxSize())
                profilePhoto != null -> AsyncImage(model = profilePhoto, contentDescription = null, contentScale = ContentScale.Crop, modifier = Modifier.fillMaxSize())
                else -> Icon(Icons.Default.Image, null, tint = Color.White.copy(alpha = 0.6f))
            }
        }
        Column(Modifier.weight(1f)) {
            Text(LocaleStore.text("수신 화면 배경", "Incoming call background"), color = DokiColors.PrimaryText, fontSize = 14.sp, fontWeight = FontWeight.Medium)
            Text(
                when {
                    member == null -> LocaleStore.text("로그인한 계정에서만 고를 수 있어요", "Available only when signed in")
                    failed -> LocaleStore.text("사진을 불러오지 못했어요. 다른 사진을 골라 주세요.", "Couldn't load the photo. Please choose another one.")
                    preview == null -> LocaleStore.text("기본 · 캐릭터 프로필 사진", "Default · Character profile photo")
                    else -> LocaleStore.text("앨범 사진 · 이 기기에만 저장돼요", "Album photo · Saved only on this device")
                },
                color = if (failed) Color(0xFFD94A50) else DokiColors.SecondaryText,
                fontSize = 12.sp,
            )
        }
        if (preview != null) TextButton(onClick = {
            com.dokilabs.android.data.MorningCallBackground.remove(context, characterId, member)
            preview = null
        }) { Text(LocaleStore.text("기본", "Default"), color = DokiColors.SecondaryText, fontSize = 12.sp) }
        TextButton(enabled = member != null, onClick = {
            picker.launch(androidx.activity.result.PickVisualMediaRequest(androidx.activity.result.contract.ActivityResultContracts.PickVisualMedia.ImageOnly))
        }) { Text(if (preview == null) LocaleStore.text("사진 선택", "Choose photo") else LocaleStore.text("변경", "Change"), color = DokiColors.MorningCallTint, fontSize = 12.sp, fontWeight = FontWeight.Bold) }
    }
}

@Composable
private fun CallStagePickerScreen(
    character: DokiCharacter,
    repository: DokiRepository,
    transition: StageUnlockTransition?,
    startRequestPending: Boolean = false,
    onCancelStart: () -> Unit = {},
    onBack: () -> Unit,
    onTransitionFinished: () -> Unit,
    /** 고른 단계와 그 단계 그림. 그림은 연결·통화 화면의 포스터로 넘긴다. */
    onStart: (CallStage, String?) -> Unit,
    /** 통화 언어 안내에서 고른 앱 언어로 바꾼다([switchCallLanguage]). 저장은 화면을 떠나도 끝나야 해서 앱이 돈다. */
    onSwitchCallLanguage: (String) -> Unit,
) {
    fun t(ko: String, en: String) = LocaleStore.text(ko, en)
    val pickerContext = LocalContext.current
    val isKorean = LocaleStore.get(pickerContext) == "ko-KR"
    /*
     * 단계 목록은 서버가 정본이다 (iOS `CallStageCatalog`). 앱에 이름을 박아 두면
     * 특전(보너스) 단계가 표시할 이름을 잃는다. 잠금·클리어도 같은 응답에서 온다.
     */
    var catalog by remember(character.id) { mutableStateOf<DokiRepository.StageCatalog?>(null) }
    var loadFailed by remember(character.id) { mutableStateOf(false) }
    var reloadKey by remember { mutableIntStateOf(0) }
    LaunchedEffect(character.id, reloadKey) {
        loadFailed = false
        catalog = null
        val loadedCatalog = repository.fetchStageCatalog(character.id)
        if (loadedCatalog == null) loadFailed = true else catalog = loadedCatalog
    }

    val loaded = catalog
    if (loaded == null) {
        // 로딩과 실패. 목록 없이 그릴 수 있는 게 없다 (iOS loading/failureContent).
        Box(Modifier.fillMaxSize().background(DokiColors.Background), contentAlignment = Alignment.Center) {
            if (loadFailed) {
                Column(horizontalAlignment = Alignment.CenterHorizontally, verticalArrangement = Arrangement.spacedBy(16.dp)) {
                    Text(t("스테이지를 불러오지 못했어요", "Could not load stages"), color = DokiColors.PrimaryText, fontSize = 18.sp, fontWeight = FontWeight.Bold)
                    Button(onClick = { reloadKey += 1 }) { Text(t("다시 시도", "Try again")) }
                }
            } else {
                Column(horizontalAlignment = Alignment.CenterHorizontally, verticalArrangement = Arrangement.spacedBy(16.dp)) {
                    CircularProgressIndicator(color = DokiColors.RomancePink)
                    Text(t("스테이지를 불러오는 중이에요", "Loading stages"), color = DokiColors.SecondaryText, fontSize = 14.sp, fontWeight = FontWeight.SemiBold)
                }
            }
        }
        return
    }

    val stages = loaded.stages
    val artwork = loaded.artwork
    val girlfriend = isGirlfriend(character)
    val scope = rememberCoroutineScope()
    /* 시작 카드는 지금 도전할 단계다. 다 깼으면 마지막 열린 단계. 카드는 영상 없이 사진만 쓴다. */
    val transitionStartPage = transition?.let { target ->
        stages.indexOfFirst { it.index == target.completedStageIndex }.takeIf { it >= 0 }
    }
    val startPage = transitionStartPage ?: stages.indexOfFirst { it.playable }
        .let { if (it >= 0) it else stages.indexOfLast { s -> !s.locked } }
        .coerceAtLeast(0)
    val pagerState = rememberPagerState(initialPage = startPage, pageCount = { stages.size })
    var storyStage by remember { mutableStateOf<CallStage?>(null) }
    var unlockPhase by remember(transition) {
        mutableStateOf(if (transition == null) StageUnlockPhase.Idle else StageUnlockPhase.Preparing)
    }
    /*
     * 나갔다 돌아올 수 있는 열린 판. 그 단계 버튼이 "이어서 하기"가 된다(iOS·웹과 같다).
     * 확인 못 하면 평소대로 — 통화 화면에 들어가면 서버가 어차피 같은 판을 돌려준다.
     */
    var resumable by remember(character.id) { mutableStateOf<ResumableCall?>(null) }
    LaunchedEffect(character.id, girlfriend) {
        resumable = if (girlfriend) null else repository.findResumableCall(character.id)
    }
    /** "처음부터 다시"는 진행을 버린다 — 한 번 누르면 확인 문구로 바뀌고 다시 눌러야 판을 닫는다. */
    var restartConfirmStage by remember { mutableStateOf<Int?>(null) }
    var restartClosing by remember { mutableStateOf(false) }
    /** 지금 언어로는 이 캐릭터와 통화할 수 없다 — 연결 화면으로 가기 전에 언어를 바꾸게 한다. 고른 단계를 함께 든다. */
    var languageBlock by remember(character.id) {
        mutableStateOf<Pair<CallStage, CallStartResult.VoiceLanguageUnavailable>?>(null)
    }
    /*
     * 연결 화면으로 가는 길은 모두 여기를 지난다. 지금 언어로 통화할 수 없으면(상세 `call_locales`)
     * 회선을 열기 전에 막는다 — 열고 나서 서버 409 를 받으면 통화 화면에 들어간 뒤에야 안내가 뜬다.
     */
    fun start(stage: CallStage) {
        val block = callLanguageBlockOf(loaded.callLocales, LocaleStore.get(pickerContext))
        if (block != null) {
            languageBlock = stage to block
            return
        }
        onStart(stage, artwork[stage.index]?.photoUrl)
    }
    /*
     * 이야기 시트(그리고 그 안의 도전 버튼)를 열 수 있는 카드인가. 2026-10-21
     * 도전 중에는 지금 도전할 단계(playable)만 — 깬 단계를 열면 시트의 시작 버튼으로 같은 단계를 다시
     * 도전하게 되고(크레딧까지 나간다) 그건 막아야 한다. 여자친구는 단계가 만날 장소라 예전 그대로 연다.
     */
    fun opensStory(stage: CallStage): Boolean = if (girlfriend) !stage.locked || stage.cleared else stage.playable
    /** 이 카드가 열린 판의 단계인가. 서버가 단계를 안 실었으면 지금 도전할 첫 단계로 본다. */
    fun resumes(stage: CallStage): Boolean {
        val open = resumable ?: return false
        if (girlfriend || !stage.playable) return false
        open.stage?.let { return it == stage.index }
        return stage.index == stages.firstOrNull { it.playable }?.index
    }

    LaunchedEffect(loaded, transition) {
        if (transition == null) return@LaunchedEffect
        val completedPage = stages.indexOfFirst { it.index == transition.completedStageIndex }
        val unlockedPage = stages.indexOfFirst { it.index == transition.unlockedStageIndex }
        if (completedPage < 0 || unlockedPage < 0) {
            unlockPhase = StageUnlockPhase.Idle
            onTransitionFinished()
            return@LaunchedEffect
        }
        unlockPhase = StageUnlockPhase.Preparing
        pagerState.scrollToPage(completedPage)
        delay(420)
        unlockPhase = StageUnlockPhase.Clearing
        delay(1650)
        unlockPhase = StageUnlockPhase.Sliding
        pagerState.animateScrollToPage(unlockedPage, animationSpec = tween(860, easing = CubicBezierEasing(0.2f, 0.85f, 0.3f, 1f)))
        delay(60)
        unlockPhase = StageUnlockPhase.Unlocking
        delay(1400)
        unlockPhase = StageUnlockPhase.Revealed
        delay(360)
        unlockPhase = StageUnlockPhase.Idle
        onTransitionFinished()
    }

    Box(Modifier.fillMaxSize().background(DokiColors.Background)) {
        Column(Modifier.fillMaxSize().statusBarsPadding()) {
            Row(Modifier.fillMaxWidth().padding(horizontal = 12.dp, vertical = 8.dp), verticalAlignment = Alignment.CenterVertically) {
                IconButton(onClick = onBack, enabled = unlockPhase == StageUnlockPhase.Idle, modifier = Modifier.size(42.dp)) {
                    Icon(Icons.Default.ArrowBack, t("뒤로", "Back"), tint = DokiColors.PrimaryText)
                }
                // 캐릭터 이름은 카드마다 이미 있고, 여기 또 적으면 같은 말이 두 번이다.
            }
            HorizontalPager(
                state = pagerState,
                contentPadding = androidx.compose.foundation.layout.PaddingValues(horizontal = 44.dp),
                pageSpacing = 12.dp,
                userScrollEnabled = unlockPhase == StageUnlockPhase.Idle,
                modifier = Modifier.weight(1f),
            ) { page ->
                val stage = stages[page]
                val selected = pagerState.currentPage == page
                val hidesUnlockedState = transition?.unlockedStageIndex == stage.index &&
                    unlockPhase !in setOf(StageUnlockPhase.Idle, StageUnlockPhase.Unlocking, StageUnlockPhase.Revealed)
                val visuallyPlayable = stage.playable && !hidesUnlockedState
                val showClear = transition?.completedStageIndex == stage.index && unlockPhase == StageUnlockPhase.Clearing
                val showUnlock = transition?.unlockedStageIndex == stage.index && unlockPhase == StageUnlockPhase.Unlocking
                val scale by animateFloatAsState(if (selected) 1f else 0.9f, spring(dampingRatio = 0.85f), label = "stageCard")
                Box(
                    Modifier.fillMaxSize().padding(vertical = 18.dp)
                        .graphicsLayer { scaleX = scale; scaleY = scale; alpha = if (selected) 1f else 0.55f }
                        .clip(RoundedCornerShape(26.dp))
                        // 옆 카드를 눌렀을 땐 이야기부터 펼치지 않는다. 걸쳐 보이던 걸 끌어오는 게 먼저다.
                        .clickable(enabled = unlockPhase == StageUnlockPhase.Idle) {
                            if (selected) {
                                if (opensStory(stage)) storyStage = stage
                            }
                            else scope.launch { pagerState.animateScrollToPage(page) }
                        }
                        .background(Color.Black)
                        .border(
                            if (selected) 2.dp else 1.dp,
                            if (selected && visuallyPlayable) DokiColors.RomancePink else Color.White.copy(alpha = 0.25f),
                            RoundedCornerShape(26.dp),
                        ),
                ) {
                    // 카드는 늘 그 단계 사진이다(가운데 카드·열린 단계·해금 연출 모두). 단계 영상은
                    // 카드를 눌러 연 이야기 표지에서만 튼다 — 여기서 틀거나 미리 받지 않는다.
                    val art = artwork[stage.index]
                    DokiImage(art?.photoUrl ?: character.imageUrl, null, ContentScale.Crop, Modifier.fillMaxSize())
                    Box(Modifier.fillMaxSize().background(Brush.verticalGradient(listOf(Color.Black.copy(alpha = 0.45f), Color.Transparent, Color.Transparent, Color.Black.copy(alpha = 0.85f)))))
                    // 잠긴 단계도 클립·사진은 보인다. 무엇을 향해 올라가는지 보여야 오르고 싶어진다.
                    if (!visuallyPlayable) Box(Modifier.fillMaxSize().background(Color.Black.copy(alpha = 0.4f)))

                    // 못 고르는 카드는 한가운데에 이유를 찍는다 (iOS stamp). 깬 것과 잠긴 것
                    // 모두 같은 자리에 같은 모양 — 눈이 한 군데만 보면 된다.
                    if (!showClear && !showUnlock && !visuallyPlayable) {
                        val stampIcon = if (stage.cleared) Icons.Default.Check else Icons.Default.Lock
                        val stampTint = if (stage.cleared) DokiColors.RomancePink else Color.Black.copy(alpha = 0.55f)
                        val stampTitle = if (stage.cleared) t("클리어", "Cleared") else t("잠김", "Locked")
                        val stampDetail = when {
                            hidesUnlockedState -> t("새로운 이야기가 열리고 있어요", "A new story is opening")
                            stage.cleared -> t("이미 넘긴 이야기예요", "You already completed this story")
                            stage.previousName != null -> LocaleStore.text("'{name}'를 먼저 넘겨야 열려요", "Complete '{name}' first to unlock").replace("{name}", stage.previousName.toString())
                            else -> t("아직 열리지 않은 이야기예요", "This story is still locked")
                        }
                        Column(Modifier.align(Alignment.Center), horizontalAlignment = Alignment.CenterHorizontally, verticalArrangement = Arrangement.spacedBy(9.dp)) {
                            Box(
                                Modifier.size(56.dp).clip(CircleShape).background(stampTint).border(2.dp, Color.White.copy(alpha = 0.4f), CircleShape),
                                contentAlignment = Alignment.Center,
                            ) { Icon(stampIcon, null, tint = Color.White, modifier = Modifier.size(24.dp)) }
                            Text(stampTitle, color = Color.White, fontSize = 17.sp, fontWeight = FontWeight.Black)
                            Text(stampDetail, color = Color.White.copy(alpha = 0.8f), fontSize = 12.sp, fontWeight = FontWeight.SemiBold, textAlign = TextAlign.Center, modifier = Modifier.padding(horizontal = 18.dp))
                        }
                    }

                    if (showClear) StageCelebration(stage.index, clear = true)
                    if (showUnlock) StageCelebration(stage.index, clear = false)

                    // 여자친구에게 단계는 관문이 아니라 '오늘 어디서 만날까'라서 배지를 걷는다.
                    if (!girlfriend) {
                        Text(
                            "STAGE ${stage.index}",
                            color = Color.White, fontSize = 12.sp, fontWeight = FontWeight.Bold,
                            modifier = Modifier.padding(18.dp).clip(CircleShape).background(Color.Black.copy(alpha = 0.4f)).border(1.dp, Color.White.copy(alpha = 0.28f), CircleShape).padding(horizontal = 10.dp, vertical = 7.dp),
                        )
                    }
                    Column(Modifier.align(Alignment.BottomStart).padding(18.dp)) {
                        Text(
                            // 여자친구에게 카드는 '오늘 어디서 만날까'다. 서버 이야기의 장소를 먼저 쓴다.
                            if (girlfriend) art?.introPanels?.firstNotNullOfOrNull { it.presentation?.place?.takeIf(String::isNotBlank) }
                                ?: storylineOf(stage.index, character.name, character.partner).place
                            else stage.title,
                            color = Color.White, fontSize = 26.sp, fontWeight = FontWeight.Bold,
                        )
                        // 왜 못 고르는지는 도장이 말한다. 고를 수 있는 카드의 밑줄은 여자친구뿐이다.
                        if (visuallyPlayable && girlfriend) {
                            Text(LocaleStore.text("{name}와 추억이 있는 곳이에요", "A place filled with memories of {name}").replace("{name}", character.name), color = Color.White.copy(alpha = 0.75f), fontSize = 12.sp, modifier = Modifier.padding(top = 5.dp))
                        }
                        // 눌러야 나오는 걸 누를 수 있다고 알려주는 유일한 표시라, 가운데 카드에는 늘 붙여 둔다.
                        if (selected && opensStory(stage)) {
                            Row(Modifier.padding(top = 7.dp).clip(CircleShape).background(Color.White.copy(alpha = 0.18f)).border(1.dp, Color.White.copy(alpha = 0.35f), CircleShape).padding(horizontal = 11.dp, vertical = 8.dp), verticalAlignment = Alignment.CenterVertically) {
                                Icon(Icons.Default.Policy, null, tint = Color.White, modifier = Modifier.size(13.dp))
                                Spacer(Modifier.width(5.dp))
                                Text(t("어떤 이야기인지 보기", "View story"), color = Color.White, fontSize = 12.sp, fontWeight = FontWeight.Bold)
                            }
                        }
                    }
                }
            }
            Row(
                Modifier.fillMaxWidth().padding(top = 4.dp),
                horizontalArrangement = Arrangement.Center,
            ) {
                stages.forEachIndexed { index, stage ->
                    Box(
                        Modifier
                            .padding(horizontal = 3.dp)
                            .width(if (pagerState.currentPage == index) 20.dp else 6.dp)
                            .height(6.dp)
                            .clip(CircleShape)
                            .background(
                                when {
                                    pagerState.currentPage != index -> DokiColors.Border
                                    stage.playable -> DokiColors.RomancePink
                                    else -> DokiColors.SecondaryText
                                },
                            ),
                    )
                }
            }
            /*
             * CTA. 도전이면 바로 걸지 않고 이야기부터 편다 — 목표와 턴 수를 통화 안에서
             * 처음 보면 이미 늦다. 여자친구는 도전이 아니라 그냥 만나는 거라 바로 건다.
             * 못 누르는 버튼은 왜 못 누르는지를 직접 말한다 (iOS ctaTitle).
             */
            val current = stages[pagerState.currentPage]
            val currentResumes = resumes(current)
            // 확인은 누른 그 카드에만 유효하다 — 다른 카드로 넘기면 저절로 풀린다.
            LaunchedEffect(pagerState.currentPage) { restartConfirmStage = null }
            Button(
                // 이어서 하는 판은 이미 읽은 이야기라 바로 건다.
                onClick = { if (girlfriend || currentResumes) start(current) else storyStage = current },
                enabled = current.playable && unlockPhase == StageUnlockPhase.Idle,
                modifier = Modifier.fillMaxWidth()
                    .then(if (currentResumes) Modifier else Modifier.navigationBarsPadding())
                    .padding(horizontal = 22.dp, vertical = 12.dp).height(54.dp),
                shape = CircleShape,
                colors = ButtonDefaults.buttonColors(containerColor = DokiColors.RomancePink, disabledContainerColor = DokiColors.MutedFill, disabledContentColor = DokiColors.SecondaryText),
            ) {
                Icon(
                    when {
                        current.cleared -> Icons.Default.CheckCircle
                        current.locked -> Icons.Default.Lock
                        girlfriend -> Icons.Default.Videocam
                        else -> Icons.Default.Favorite
                    },
                    null,
                )
                Spacer(Modifier.width(8.dp))
                Text(
                    when {
                        current.cleared -> LocaleStore.text("클리어한 이야기예요", "Story completed")
                        current.locked -> current.previousName?.let { LocaleStore.text("'{name}'를 넘겨야 열려요", "Complete '{name}' to unlock").replace("{name}", it) } ?: LocaleStore.text("아직 잠긴 단계예요", "This stage is still locked")
                        girlfriend -> LocaleStore.text("여기서 만나기", "Meet here")
                        currentResumes -> resumable?.turnsRemaining
                            ?.let { LocaleStore.text("이어서 하기 · {n}턴 남음", "Continue · {n} turns left").replace("{n}", it.toString()) }
                            ?: LocaleStore.text("이어서 하기", "Continue")
                        else -> LocaleStore.text("스테이지 도전하기", "Start stage")
                    },
                    fontWeight = FontWeight.Bold,
                )
            }
            /*
             * 이어하기 판이 있을 때만: 진행을 버리고 이 단계를 새로 시작한다. 주 버튼보다 덜 띄게.
             * 첫 탭은 확인 문구로 바꾸기만 하고, 두 번째 탭에 판을 닫는다. 닫힌 걸 확인한 뒤에야
             * 이야기를 연다 — 닫히기 전에 걸면 서버가 같은 판을 돌려줘 또 이어진다.
             */
            if (currentResumes) {
                val confirming = restartConfirmStage == current.index
                TextButton(
                    onClick = {
                        val open = resumable ?: return@TextButton
                        if (!confirming) {
                            restartConfirmStage = current.index
                            return@TextButton
                        }
                        restartClosing = true
                        scope.launch {
                            val closed = repository.abandonCallAndWait(open.callId)
                            restartClosing = false
                            restartConfirmStage = null
                            if (closed) {
                                resumable = null
                                storyStage = current
                            }
                        }
                    },
                    enabled = !restartClosing && unlockPhase == StageUnlockPhase.Idle,
                    modifier = Modifier.fillMaxWidth().navigationBarsPadding().padding(horizontal = 22.dp).padding(bottom = 8.dp).heightIn(min = 44.dp),
                ) {
                    Text(
                        if (confirming) t("지금까지의 호감도와 대화가 사라져요 · 다시 눌러 시작", "Your affinity and chat so far will be lost · tap again")
                        else t("처음부터 다시", "Start over"),
                        color = if (confirming) DokiColors.RomancePink else DokiColors.SecondaryText,
                        fontSize = 14.sp,
                        fontWeight = FontWeight.SemiBold,
                        textAlign = TextAlign.Center,
                    )
                }
            }
        }
        storyStage?.takeIf(::opensStory)?.let { selected ->
            StageStorySheet(
                character = character,
                stage = selected,
                repository = repository,
                art = artwork[selected.index],
                previousName = selected.previousName,
                startRequestPending = startRequestPending,
                onDismiss = { onCancelStart(); storyStage = null },
                onStart = { start(selected) },
            )
        }
        languageBlock?.let { (stage, block) ->
            CallLanguageDialog(
                characterName = character.name,
                block = block,
                onSwitch = { code ->
                    languageBlock = null
                    onSwitchCallLanguage(code)
                    onStart(stage, artwork[stage.index]?.photoUrl)
                },
                // 단계 화면에 머문다. 이야기 시트는 시작 버튼이 눌린 채 남으므로 함께 닫는다.
                onLeave = {
                    languageBlock = null
                    storyStage = null
                },
                onDismissRequest = {
                    languageBlock = null
                    storyStage = null
                },
            )
        }
    }
}

/** iOS StageClearCelebration / StageUnlockCelebration의 원형 파동·파티클·도장. */
@Composable
private fun StageCelebration(stage: Int, clear: Boolean) {
    val progress = remember { Animatable(0f) }
    val pop = remember { Animatable(0.3f) }
    LaunchedEffect(clear, stage) { progress.animateTo(1f, tween(1300)) }
    LaunchedEffect(clear, stage, "pop") { pop.animateTo(1f, spring(dampingRatio = 0.6f, stiffness = Spring.StiffnessMediumLow)) }
    Box(Modifier.fillMaxSize().background(Brush.radialGradient(listOf(DokiColors.RomancePink.copy(alpha = 0.38f), Color.Transparent))), contentAlignment = Alignment.Center) {
        repeat(2) { index ->
            Box(Modifier.size((if (index == 0) 280 else 220).dp)
                .graphicsLayer { scaleX = 0.2f + progress.value * 1.25f; scaleY = scaleX; alpha = 1f - progress.value }
                .border(2.dp, if (index == 0) Color.White else DokiColors.RomancePink, CircleShape))
        }
        repeat(24) { index ->
            val angle = Math.toRadians(index * 15.0)
            val radius = progress.value * (155f + index % 3 * 20f)
            Box(Modifier.offset((kotlin.math.cos(angle) * radius).toFloat().dp, (kotlin.math.sin(angle) * radius).toFloat().dp)
                .size(width = (if (index % 2 == 0) 7 else 5).dp, height = (if (index % 3 == 0) 16 else 9).dp)
                .graphicsLayer { alpha = 1f - progress.value; rotationZ = index * 47f * progress.value }
                .clip(CircleShape).background(when (index % 3) { 0 -> Color.White; 1 -> DokiColors.RomancePink; else -> Color(0xFFFFD44D) }))
        }
        val shape = if (clear) CircleShape else RoundedCornerShape(28.dp)
        Column(
            Modifier.size(width = (if (clear) 224 else 240).dp, height = (if (clear) 224 else 190).dp)
                .graphicsLayer { scaleX = pop.value; scaleY = pop.value; rotationZ = if (clear) -12f * (1f - pop.value) else 0f }
                .shadow(30.dp, shape).clip(shape)
                .background(if (clear) Brush.linearGradient(listOf(Color(0xFFFF6BAB), DokiColors.RomancePink, Color(0xFFC71F5E))) else SolidColor(Color.Black.copy(alpha = 0.68f)))
                .border(2.dp, if (clear) Color.White.copy(alpha = 0.82f) else DokiColors.RomancePink, shape),
            horizontalAlignment = Alignment.CenterHorizontally, verticalArrangement = Arrangement.Center,
        ) {
            if (clear) {
                Text("✦", color = Color.White, fontSize = 18.sp)
                Box(Modifier.size(52.dp).clip(CircleShape).background(Color.White), contentAlignment = Alignment.Center) {
                    Icon(Icons.Default.Check, null, tint = DokiColors.RomancePink, modifier = Modifier.size(32.dp))
                }
            } else Icon(Icons.Default.LockOpen, null, tint = Color.White, modifier = Modifier.size(48.dp))
            Text("STAGE $stage", color = Color.White, fontSize = 14.sp, fontWeight = FontWeight.Black, letterSpacing = 1.6.sp, modifier = Modifier.padding(top = 5.dp))
            Text(if (clear) "CLEAR!" else "UNLOCK", color = Color.White, fontSize = (if (clear) 40 else 36).sp, fontWeight = FontWeight.Black)
        }
    }
}

/**
 * 글자를 하나씩 떨어뜨려 보여 준다. iOS `TypedText` 를 그대로 옮겼다.
 *
 * 문장부호에서 한 박자 쉰다. 고르게 흐르면 기계가 찍어 내는 것처럼 읽히는데,
 * 쉼표와 마침표에서 멈추면 말하는 리듬이 생긴다.
 */
@Composable
private fun TypedText(
    text: String,
    color: Color,
    fontSize: androidx.compose.ui.unit.TextUnit,
    modifier: Modifier = Modifier,
    fontWeight: FontWeight? = null,
    lineHeight: androidx.compose.ui.unit.TextUnit = androidx.compose.ui.unit.TextUnit.Unspecified,
    perCharacter: Double = 0.038,
    startDelay: Double = 0.12,
    /** 이 장이 지금 화면에 보이는가. 옆 장이 미리 만들어질 때 연출이 돌아 버리는 걸 막는다. */
    isActive: Boolean = true,
) {
    var shown by remember(text) { mutableIntStateOf(0) }
    LaunchedEffect(text, isActive) {
        shown = 0
        // 안 보이는 동안은 빈 채로 대기 — 보이는 순간 처음부터 친다.
        if (!isActive) return@LaunchedEffect
        delay((startDelay * 1000).toLong())
        for (ch in text) {
            shown += 1
            val pause = when (ch) {
                ',' -> 0.095
                '.' -> 0.17
                '?' -> 0.21
                '!' -> 0.19
                '…' -> 0.25
                else -> 0.0
            }
            delay(((perCharacter + pause) * 1000).toLong())
        }
    }
    // 글자가 늘어날 때마다 줄이 흔들리지 않게, 안 보이는 전체 글로 자리를 미리 잡아 둔다.
    Box(modifier) {
        Text(text, color = Color.Transparent, fontSize = fontSize, fontWeight = fontWeight, lineHeight = lineHeight)
        Text(text.take(shown), color = color, fontSize = fontSize, fontWeight = fontWeight, lineHeight = lineHeight)
    }
}

/** 단계별 기본 이야기. 서버 글이 없을 때만 쓴다. iOS `CallStoryline.of` 와 같은 문구다. */
private data class StageStoryline(val logline: String, val place: String, val time: String, val beats: List<String>, val objective: String)

private fun storylineOf(stageIndex: Int, name: String, partner: Partner = Partner.Girlfriend): StageStoryline = when (stageIndex) {
    1 -> StageStoryline(
        logline = LocaleStore.text("소개로 오늘 처음 만난 사이. 아직 서로를 하나도 모른다.", "A friend set you up, and today is your first meeting. You know nothing about each other yet."),
        place = LocaleStore.text("약속 장소 앞 카페", "A café by the meeting spot"), time = LocaleStore.text("토요일 오후", "Saturday afternoon"),
        beats = listOf(
            LocaleStore.text("친구 소개로 {name}의 얼굴을 오늘 처음 봤어요", "A friend introduced you, and today you saw {name} for the first time").replace("{name}", name),
            LocaleStore.text("{name}는 당신을 뭐라고 불러야 할지도 아직 몰라요", "{name} doesn't even know what to call you yet").replace("{name}", name),
            LocaleStore.text("이름·취미·좋아하는 것부터 하나씩 물어보세요", "Start by asking her name, hobbies, and favorite things"),
        ),
        objective = LocaleStore.text("알아가는 사이가 되어라", "Start getting to know each other"),
    )
    2 -> StageStoryline(
        logline = LocaleStore.text("먼저 연락하는 쪽이 누구인지, 둘 다 세고 있다.", "You're both keeping track of who texts first."),
        place = LocaleStore.text("각자 집으로 가는 퇴근길", "Heading home separately after work"), time = LocaleStore.text("평일 밤", "A weeknight"),
        beats = listOf(
            LocaleStore.text("몇 번 더 만난 뒤로 연락이 매일 이어지고 있어요", "After a few more dates, you've been talking every day"),
            LocaleStore.text("{name}도 마음이 있는 것 같은데 티는 안 내요", "{name} seems interested too, but she won't show it").replace("{name}", name),
            LocaleStore.text("떠보지만 말고 오늘은 마음을 한 번 드러내 보세요", "Stop testing the waters and show her how you feel today"),
        ),
        objective = LocaleStore.text("썸타는 사이가 되어라", "Become more than friends"),
    )
    else -> StageStoryline(
        logline = LocaleStore.text("마음은 서로 안다. 이제 남은 건 말로 하는 일뿐.", "You both know how you feel. All that's left is to say it."),
        place = LocaleStore.text("둘이 자주 걷던 강변", "The riverside where you two often walked"), time = LocaleStore.text("고백하기로 마음먹은 밤", "The night you decided to confess"),
        beats = listOf(
            LocaleStore.text("이제 {name}와 하루에 몇 번씩 통화하는 사이가 됐어요", "Now you and {name} call each other several times a day").replace("{name}", name),
            LocaleStore.text("{name}도 오늘 무슨 말이 나올지 눈치채고 있어요", "{name} can already tell what you're going to say today").replace("{name}", name),
            LocaleStore.text("돌려 말하지 말고 제대로 고백하세요", "Don't beat around the bush. Confess properly"),
        ),
        objective = PartnerLabels.becomeObjective(partner),
    )
}

/** 전체 화면으로 읽는 통화 직전 이야기. 마지막 줄에 도달해야 통화 버튼이 열린다. */
@androidx.annotation.OptIn(markerClass = [androidx.media3.common.util.UnstableApi::class])
@Composable
private fun StageStorySheet(
    character: DokiCharacter,
    stage: CallStage,
    repository: DokiRepository,
    art: DokiRepository.StageArtwork?,
    previousName: String?,
    startRequestPending: Boolean = false,
    onDismiss: () -> Unit,
    onStart: () -> Unit,
    /** 디버그 미리보기 전용: 표지·배너·첫 선택지를 자동으로 넘기고 확인 지점을 로그로 남긴다. */
    qaAutoplay: Boolean = false,
    onQaMarker: ((String) -> Unit)? = null,
) {
    fun t(ko: String, en: String) = LocaleStore.text(ko, en)
    val storyView = LocalView.current
    DisposableEffect(storyView) {
        val window = (storyView.context as? Activity)?.window
        val controller = window?.let { WindowCompat.getInsetsController(it, storyView) }
        val oldStatus = controller?.isAppearanceLightStatusBars
        val oldNavigation = controller?.isAppearanceLightNavigationBars
        controller?.isAppearanceLightStatusBars = false
        controller?.isAppearanceLightNavigationBars = false
        onDispose {
            oldStatus?.let { controller?.isAppearanceLightStatusBars = it }
            oldNavigation?.let { controller?.isAppearanceLightNavigationBars = it }
        }
    }
    val panels = remember(art, character.id, stage.index) {
        art?.introPanels?.takeIf { it.isNotEmpty() }?.sortedBy { it.no } ?: run {
            val story = storylineOf(stage.index, character.name, character.partner)
            val lines = when {
                !art?.intro.isNullOrEmpty() -> art!!.intro.map { listOfNotNull(it.title, it.body).filter { text -> text.isNotBlank() }.joinToString("\n") }
                !art?.story.isNullOrBlank() -> art!!.story!!.split("\n\n").filter { it.isNotBlank() }
                else -> listOf(story.logline) + story.beats
            }
            lines.mapIndexed { index, text -> DokiRepository.StageIntroPanel(index, "MONOLOGUE", text, null) }
        }
    }
    var finished by remember(panels, character.id, stage.index) { mutableStateOf(false) }
    val arrival = panels.firstOrNull { it.type == "ARRIVAL" }
    val presentation = panels.firstNotNullOfOrNull { it.presentation }
    val prologue = storyProloguePanels(panels)
    val feed = storyFeedPanels(panels)
    var phase by remember(panels) { mutableStateOf("cover") }
    var introIndex by remember(panels) { mutableIntStateOf(0) }
    val currentPhase = if (presentation == null) "story" else phase
    val warmContext = LocalContext.current
    var started by remember(panels) { mutableStateOf(false) }
    // 스토리를 시작하는 순간(표지를 넘기는 순간, 표지가 없으면 시트가 열리는 순간)부터 이번 단계의
    // 통화 영상을 한 줄로 받는다(CallMediaPrefetcher). 연결 화면·통화 화면이 같은 줄을 이어 쓴다 —
    // 대화하기를 눌러 이 시트가 닫혀도 줄은 계속 흐른다. 표지로 돌아가거나 시작하지 않고 나가면 끊는다.
    var warming by remember(character.id, stage.index) { mutableStateOf(false) }
    LaunchedEffect(character.id, stage.index, currentPhase != "cover") {
        if (currentPhase == "cover") {
            if (warming) { warming = false; CallMediaPrefetcher.stop() }
            return@LaunchedEffect
        }
        warming = true
        val set = runCatching { repository.fetchCallClipSet(character.id, stage.index) }.getOrNull()
        // 도전 중에는 특별 행동이 잠겨 있고 Android 통화 화면은 말하기 클립을 재생하지 않는다.
        // 먼저 보일 대기를 받은 뒤, 실제 답변에 쓰일 반응 클립을 받는다.
        val ordered = buildList {
            set?.let {
                addAll(it.idleUrls("good"))
                addAll(it.reaction.map { pair -> pair.second })
                addAll(it.followup.map { pair -> pair.second })
                addAll(it.idle.values.flatten())
            }
        }.distinct()
        if (!isActive) return@LaunchedEffect
        CallMediaPrefetcher.replace(warmContext, ordered)
    }
    val latestStarted by rememberUpdatedState(started)
    DisposableEffect(character.id, stage.index) {
        onDispose { if (warming && !latestStarted) CallMediaPrefetcher.stop() }
    }
    LaunchedEffect(startRequestPending) { if (!startRequestPending) started = false }
    val canStart = stage.playable && finished && !started
    // 서버가 presentation.layout = "photo_chat" 을 준 스테이지만 사진 채팅 화면. 표지는 그대로 쓴다.
    val photoChat = presentation != null && isPhotoChatLayout(panels)
    // 단계 영상은 이 시트가 열릴 때부터 받는다(스테이지 카드에서는 받지 않는다). photo_chat 표지의 배경이다.
    val storyContext = LocalContext.current
    LaunchedEffect(art?.previewUrl) { art?.previewUrl?.let { ShortsMediaCache.prefetch(storyContext, it) } }
    fun startMeeting() { if (stage.playable && !started) { started = true; onStart() } }
    fun backFromStory() {
        when {
            currentPhase == "photo" -> phase = "cover"
            currentPhase == "arrival" -> phase = "story"
            currentPhase == "story" && presentation != null && prologue.isNotEmpty() -> { introIndex = prologue.lastIndex; phase = "prologue" }
            currentPhase == "prologue" && introIndex > 0 -> introIndex -= 1
            currentPhase == "prologue" -> phase = "cover"
            else -> onDismiss()
        }
    }
    BackHandler(onBack = ::backFromStory)
    if (qaAutoplay && photoChat) LaunchedEffect(Unit) { delay(2500); onQaMarker?.invoke("cover"); delay(3000); phase = "photo" }
    if (photoChat && currentPhase == "photo") {
        PhotoChatStory(
            panels = panels, characterName = character.name, avatarUrl = character.imageUrl,
            stagePhoto = art?.photoUrl, canStart = stage.playable && !started,
            lockedNotice = when {
                stage.cleared -> t("클리어한 이야기예요", "Story completed")
                previousName != null -> t("이전 이야기를 먼저 완료해 주세요", "Complete the previous story first")
                else -> t("아직 잠긴 이야기예요", "Story locked")
            },
            onStart = ::startMeeting, onBack = ::backFromStory,
            autoplay = qaAutoplay, onQaMarker = onQaMarker,
        )
        return
    }
    Column(
        Modifier.fillMaxSize().background(Brush.linearGradient(listOf(Color(0xFF1A1422), Color(0xFF0E0D13))))
            .statusBarsPadding().navigationBarsPadding(),
    ) {
        Row(Modifier.fillMaxWidth().padding(horizontal = 12.dp), verticalAlignment = Alignment.CenterVertically) {
            IconButton(onClick = ::backFromStory) { Icon(Icons.Default.ArrowBack, t("뒤로가기", "Back"), tint = Color.White) }
            Text(if (currentPhase == "prologue") presentation?.place ?: character.name else character.name, color = Color.White, fontSize = 17.sp, fontWeight = FontWeight.SemiBold,
                textAlign = TextAlign.Center, modifier = Modifier.weight(1f))
            Spacer(Modifier.width(48.dp))
        }
        Box(Modifier.weight(1f)) {
            Box(Modifier.fillMaxSize().graphicsLayer { alpha = if (currentPhase == "story") 1f else 0f }.then(if (currentPhase != "story") Modifier.clearAndSetSemantics {} else Modifier)) {
                StageIntroPanelsPane(panels = feed, characterName = character.name, isActive = currentPhase == "story", onProgress = { finished = it })
            }
            if (presentation != null && currentPhase in setOf("cover", "prologue")) {
                StageOpeningPane(presentation, panels.firstOrNull { it.type == "PHOTO" }?.image ?: art?.photoUrl,
                    character.name, stage.index, if (currentPhase == "prologue") prologue.getOrNull(introIndex)?.text else null,
                    introIndex, prologue.size, feed.none { it.type == "MESSAGE" },
                    onNext = {
                        if (currentPhase == "cover" && photoChat) phase = "photo"
                        else if (currentPhase == "cover") { introIndex = 0; phase = if (prologue.isEmpty()) "story" else "prologue" }
                        else if (introIndex + 1 < prologue.size) introIndex += 1
                        else phase = "story"
                    }, onSkip = { phase = "story" }, pinkCover = photoChat,
                    coverVideo = if (photoChat) ({ modifier, onError -> ResourceVideo(uri = art?.previewUrl, modifier = modifier, isMuted = true, hideUntilFirstFrame = true, onError = onError) }) else null,
                    hasCoverVideo = photoChat && !art?.previewUrl.isNullOrBlank())
            }
            if (currentPhase == "arrival" && arrival != null) StoryArrivalPanel(arrival, panels.lastOrNull { it.type == "PHOTO" }?.image ?: art?.photoUrl)
        }
        if (currentPhase == "story" || currentPhase == "arrival") {
        Column(Modifier.fillMaxWidth().padding(horizontal = 22.dp).padding(top = 12.dp, bottom = 4.dp), horizontalAlignment = Alignment.CenterHorizontally) {
            if (!finished) Text(t("아래로 내려 이야기를 끝까지 읽어보세요", "Scroll down to read the full story"),
                color = Color.White.copy(alpha = 0.65f), fontSize = 12.sp, modifier = Modifier.padding(bottom = 10.dp))
            Button(
                onClick = { if (arrival != null && currentPhase == "story") phase = "arrival" else startMeeting() }, enabled = canStart,
                modifier = Modifier.fillMaxWidth().heightIn(min = 56.dp), shape = RoundedCornerShape(18.dp),
                colors = ButtonDefaults.buttonColors(containerColor = if (arrival != null) Color(0xFF587A45) else DokiColors.RomancePink, contentColor = Color.White,
                    disabledContainerColor = Color.White.copy(alpha = 0.09f), disabledContentColor = Color.White.copy(alpha = 0.45f)),
            ) {
                if (arrival == null) Icon(if (stage.playable) Icons.Default.Videocam else Icons.Default.Lock, null, modifier = Modifier.size(20.dp))
                Spacer(Modifier.width(9.dp))
                Text(when {
                    stage.playable && arrival != null -> if (currentPhase == "arrival") arrival.actionText.orEmpty() else t("만나러 가기", "Go meet her")
                    stage.playable -> t("통화하기", "Call")
                    stage.cleared -> t("클리어한 이야기예요", "Story completed")
                    previousName != null -> t("이전 이야기를 먼저 완료해 주세요", "Complete the previous story first")
                    else -> t("아직 잠긴 이야기예요", "Story locked")
                }, fontSize = 17.sp, fontWeight = FontWeight.Bold)
            }
            TextButton(onClick = ::startMeeting, enabled = stage.playable && !started, modifier = Modifier.heightIn(min = 44.dp)) {
                Text(if (arrival != null) t("이야기 건너뛰고 만나기", "Skip story and meet") else t("건너뛰고 통화하기", "Skip and call"), fontSize = 13.sp,
                    color = Color.White.copy(alpha = if (stage.playable) 0.7f else 0.35f))
            }
        }
        }
    }
}

/** 앞장: 이번 판의 규칙. 통화 안에서 처음 알게 되면 이미 늦다. */
@Composable
private fun StageRulesPage(character: DokiCharacter, story: StageStoryline) {
    Column(Modifier.fillMaxSize().verticalScroll(rememberScrollState()).padding(horizontal = 22.dp).padding(bottom = 28.dp), verticalArrangement = Arrangement.spacedBy(18.dp)) {
        // 이번 도전의 목표
        Row(
            Modifier.fillMaxWidth().clip(RoundedCornerShape(16.dp)).background(Color.White.copy(alpha = 0.06f)).padding(14.dp),
            verticalAlignment = Alignment.CenterVertically,
        ) {
            Box(Modifier.size(38.dp).clip(CircleShape).background(DokiColors.RomancePink.copy(alpha = 0.15f)), contentAlignment = Alignment.Center) {
                Icon(Icons.Default.GpsFixed, null, tint = DokiColors.RomancePink, modifier = Modifier.size(18.dp))
            }
            Column(Modifier.padding(start = 12.dp)) {
                Text(LocaleStore.text("이번 도전의 목표", "Goal for this challenge"), color = Color.White.copy(alpha = 0.5f), fontSize = 12.sp, fontWeight = FontWeight.Bold)
                Text(story.objective, color = Color.White, fontSize = 16.sp, fontWeight = FontWeight.Bold, modifier = Modifier.padding(top = 2.dp))
            }
        }
        Column(verticalArrangement = Arrangement.spacedBy(16.dp)) {
            StageRule(
                Icons.Default.Forum,
                LocaleStore.text("내가 말할 수 있는 건 {n}번이에요", "You can speak {n} times").replace("{n}", RemoteConfig.current.callTurnLimit.toString()),
                LocaleStore.text("내가 보내는 말만 세요. {name} 하는 대답은 횟수에 들어가지 않아요. {n}번을 다 쓰면 이번 도전은 거기서 끝나요.", "Only your messages count. {name}'s replies don't. Once you've used all {n}, the challenge ends there.").replace("{name}", (if (LocaleStore.language() == "ko") character.name.withParticle("이", "가") else character.name)).replace("{n}", RemoteConfig.current.callTurnLimit.toString()),
            )
            StageRule(
                Icons.Default.Favorite,
                LocaleStore.text("중간에 고백할 수 있어요", "You can confess partway through"),
                LocaleStore.text("몇 마디 나눈 뒤부터 고백할 수 있어요. 다만 고백하면 그 자리에서 판정이 나고 통화가 끝나요 — 남은 횟수는 사라져요.", "You can confess after a few exchanges. But once you do, the result is decided on the spot and the call ends — any turns you have left are lost."),
            )
            StageRule(
                Icons.Default.TrendingUp,
                LocaleStore.text("나눈 이야기로 호감도가 매겨져요", "Your conversation decides her affinity"),
                LocaleStore.text("통화가 끝나면 친밀 · 신뢰 · 편안 · 끌림 네 가지를 매겨서 이번 사이를 넘겼는지 정해요. 넘기면 다음 이야기가 열려요.", "When the call ends, she's scored on closeness, trust, comfort, and attraction to decide whether you've cleared this stage. Clear it to unlock the next story."),
            )
            StageRule(
                Icons.Default.Lightbulb,
                LocaleStore.text("무슨 얘길 할지 모르겠다면", "Not sure what to talk about?"),
                LocaleStore.text("프로필에 {name} 좋아하는 것과 TMI가 적혀 있어요. 아무 말이나 꺼내는 것보다 그 사람이 좋아하는 이야기를 꺼내는 쪽이 훨씬 잘 통해요.", "{name}'s profile lists her favorite things and fun facts. Bringing up something she likes works much better than saying just anything.").replace("{name}", (if (LocaleStore.language() == "ko") character.name.withParticle("이", "가") else character.name)),
            )
        }
    }
}

@Composable
private fun StageRule(icon: androidx.compose.ui.graphics.vector.ImageVector, title: String, detail: String) {
    Row(verticalAlignment = Alignment.Top) {
        Box(Modifier.size(26.dp).clip(CircleShape).background(Color.White.copy(alpha = 0.08f)), contentAlignment = Alignment.Center) {
            Icon(icon, null, tint = Color.White.copy(alpha = 0.6f), modifier = Modifier.size(14.dp))
        }
        Column(Modifier.padding(start = 12.dp)) {
            Text(title, color = Color.White, fontSize = 15.sp, fontWeight = FontWeight.Bold)
            Text(detail, color = Color.White.copy(alpha = 0.65f), fontSize = 13.sp, lineHeight = 19.sp, modifier = Modifier.padding(top = 3.dp))
        }
    }
}

/** 뒷장: 이 챕터의 이야기. 서버가 쓴 글이 있으면 그대로, 문단만 나눠 소설처럼 앉힌다. */
@Composable
private fun StageStoryPage(story: StageStoryline, serverStory: String?, isActive: Boolean) {
    // 서버 글은 빈 줄로 문단을 나눈 그대로. 없으면 앱 안 문구를 이어 붙여 한 덩이로 읽히게 한다.
    val paragraphs = remember(serverStory, story) {
        val raw = serverStory?.trim().orEmpty()
        if (raw.isNotEmpty()) {
            raw.split("\n\n").map { it.trim() }.filter { it.isNotEmpty() }.ifEmpty { listOf(raw) }
        } else {
            listOf(story.logline, story.beats.joinToString(" ")).filter { it.isNotEmpty() }
        }
    }
    Column(Modifier.fillMaxSize().verticalScroll(rememberScrollState()).padding(horizontal = 22.dp).padding(bottom = 28.dp), verticalArrangement = Arrangement.spacedBy(16.dp)) {
        Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
            StageSettingChip(Icons.Default.Place, story.place)
            StageSettingChip(Icons.Default.Schedule, story.time)
        }
        // 이야기도 한 글자씩 떨어진다. 문단은 앞 문단이 다 떨어진 뒤에 시작한다.
        paragraphs.forEachIndexed { idx, paragraph ->
            TypedText(
                paragraph, color = Color.White.copy(alpha = 0.88f), fontSize = 15.sp, lineHeight = 24.sp,
                perCharacter = 0.018,
                startDelay = 0.15 + paragraphs.take(idx).sumOf { it.length } * 0.018 + idx * 0.35,
                isActive = isActive,
            )
        }
    }
}

@Composable
private fun StageSettingChip(icon: androidx.compose.ui.graphics.vector.ImageVector, text: String) {
    Row(
        Modifier.clip(CircleShape).background(Color.White.copy(alpha = 0.08f)).padding(horizontal = 11.dp).height(30.dp),
        verticalAlignment = Alignment.CenterVertically,
    ) {
        Icon(icon, null, tint = Color.White.copy(alpha = 0.7f), modifier = Modifier.size(13.dp))
        Spacer(Modifier.width(5.dp))
        Text(text, color = Color.White.copy(alpha = 0.7f), fontSize = 12.sp, fontWeight = FontWeight.SemiBold)
    }
}

/*
 * 통화 연결 화면에서 기다릴 영상 — **이번 통화에 고른 단계**의 첫 대기 영상만.
 *
 * 감정 클립은 스토리/통화 대기열에서 받다가 턴마다 실제로 선택되면 앞당긴다.
 * 특별 행동은 여자친구 통화에서 일반 영상들 뒤에만 넣는다.
 *
 * 여자친구도 여기서는 고른 단계 세트만 받는다. 다른 열린 단계 영상은 통화에 들어간 뒤 배경 줄이
 * 그 뒤에 붙여 받는다 — 연결 화면을 다른 단계 영상에 묶어 두면 고른 단계가 늦게 받힌다.
 */
private suspend fun callConnectMediaUrls(
    repository: DokiRepository,
    characterId: String,
    stage: Int,
): List<String> {
    val clips = runCatching { repository.fetchCallClipSet(characterId, stage) }.getOrNull()
    // 연결 화면은 실제로 곧 보일 대기 영상 두 편까지만 기다린다. 반응 영상은
    // 스토리/통화 대기열이 이어 받고, 선택되면 최우선으로 옮긴다.
    return clips?.idleUrls("good")?.take(2).orEmpty()
}

@androidx.annotation.OptIn(markerClass = [androidx.media3.common.util.UnstableApi::class])
@Composable
private fun CallConnectingScreen(
    character: DokiCharacter,
    stage: CallStage,
    stagePhotoUrl: String?,
    /** 이 통화의 음성 회선. 연결 화면에서 열고, 통화 화면이 이어받아 쓴다. */
    voice: CallVoice,
    repository: DokiRepository,
    /** 연결됐다. 찾아 둔 단계 그림을 통화 화면에 넘긴다. */
    onConnected: (stagePhotoUrl: String?) -> Unit,
    onCancel: () -> Unit,
) {
    fun t(ko: String, en: String) = LocaleStore.text(ko, en)
    val stagePhoto by rememberStagePhoto(repository, character.id, stage.index, stagePhotoUrl)
    val pulse = remember { Animatable(0f) }
    var dots by remember { mutableIntStateOf(0) }

    /*
     * 실제로 게이트웨이에 회선을 연다. 예전에는 여기서 3초를 세고 연결된 척했다.
     *
     * 최소 2.5초는 붙어도 기다린다(iOS CONNECT_MIN_WAIT). 회선이 0.3초 만에 서면 화면이
     * 깜빡하고 지나가서, 무엇이 일어났는지 읽을 틈이 없다. 상한은 회선·영상 합쳐 10초다.
     *
     * **회선이 안 서도 통화로 넘어간다.** 목소리는 못 듣지만 자막과 대화는 그대로 돌아간다 —
     * 소리 하나 때문에 통화 자체를 막으면 잃는 게 더 크다(웹도 같은 판단이다).
     */
    val mediaContext = LocalContext.current
    // 통화로 넘어갔는지. 넘어가지 않고 이 화면이 사라지면(취소·뒤로가기) 받던 영상을 끊는다.
    var handedOff by remember { mutableStateOf(false) }
    DisposableEffect(character.id, stage.index) {
        onDispose { if (!handedOff) CallMediaPrefetcher.stop() }
    }
    LaunchedEffect(character.id, stage.index) {
        val started = System.currentTimeMillis()
        val deadline = started + DokiConfig.CONNECT_MAX_WAIT_MS
        fun remaining() = (deadline - System.currentTimeMillis()).coerceAtLeast(0L)
        /*
         * 회선을 여는 동안 이 단계에서 **바로 쓰일 영상을 받는다**(iOS `prepareMedia`).
         * 통화에 들어간 뒤 받기 시작하면 인사·대기 영상 자리에 검은 화면이나 버퍼링이 보인다.
         *
         * 받기는 통화 영상 줄(CallMediaPrefetcher) 하나로 돈다. 스토리에서 이미 줄을 세웠으면
         * 그 앞으로 당기고, 마감이 지나 통화로 넘어가도 남은 것은 그 줄에서 계속 받는다 —
         * 통화 화면은 같은 줄 뒤에 붙이므로 같은 URL 을 두 번 받지 않는다.
         * 마감은 지킨다(회선·영상 합쳐 10초). 느린 망에서 화면을 네트워크에 묶으면 앱이 멈춘 것처럼 보인다.
         */
        val media = async {
            val wanted = callConnectMediaUrls(repository, character.id, stage.index)
            CallMediaPrefetcher.prioritize(mediaContext, wanted)
            CallMediaPrefetcher.awaitSettled(wanted)
        }
        val line = async { withTimeoutOrNull(remaining()) { voice.connect() } ?: false }
        withTimeoutOrNull(remaining()) { media.await() }
        val ok = line.await()
        if (!ok) Log.w("doki.call", "회선을 열지 못했습니다. 자막만으로 진행합니다.")
        val elapsed = System.currentTimeMillis() - started
        if (elapsed < DokiConfig.CONNECT_MIN_WAIT_MS) delay(DokiConfig.CONNECT_MIN_WAIT_MS - elapsed)
        handedOff = true
        onConnected(stagePhoto)
    }
    // 기기 뒤로가기는 아래 취소 버튼과 같다. 앱 전체의 뒤로가기에 맡기면 회선을 접지 않은 채
    // 탭으로 튀어서, 열어 둔 게이트웨이 자리가 유예 시간 동안 잡혀 있다.
    // 취소하면 이 화면이 줄에 넣은 영상 받기를 그 자리에서 끊는다(받던 한 편도 CacheWriter.cancel).
    fun cancelConnecting() {
        CallMediaPrefetcher.stop()
        onCancel()
    }
    BackHandler { cancelConnecting() }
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
        // 배경과 가운데 원은 고른 단계의 그림이다. 프로필 사진을 쓰면 다음 화면(단계 옷을 입은
        // 대기 영상)으로 넘어갈 때 다른 얼굴이 번쩍인다. 그림이 없으면 검게 둔다.
        StagePoster(stagePhoto, Modifier.fillMaxSize().blur(28.dp).alpha(0.5f))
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
                        .border(2.dp, DokiColors.RomancePink.copy(alpha = 0.55f), CircleShape),
                )
                Box(Modifier.shadow(24.dp, CircleShape).border(1.dp, Color.White.copy(alpha = 0.28f), CircleShape)) {
                    StagePoster(
                        stagePhoto,
                        Modifier.size(136.dp).clip(CircleShape).background(Color.Black)
                            .border(2.dp, Color.White.copy(alpha = 0.8f), CircleShape),
                    )
                }
            }
            Text(character.name, color = Color.White, fontSize = 28.sp, fontWeight = FontWeight.Bold, modifier = Modifier.padding(top = 2.dp))
            Text("${t("연결 중", "Connecting")}${".".repeat(dots)}", color = Color.White.copy(alpha = 0.65f), fontSize = 14.sp, modifier = Modifier.padding(top = 6.dp))
        }
        IconButton(
            onClick = { cancelConnecting() },
            modifier = Modifier.align(Alignment.BottomCenter).navigationBarsPadding().padding(bottom = 46.dp).size(64.dp).clip(CircleShape).background(DokiColors.HangUpRed),
        ) {
            Icon(Icons.Default.Close, t("통화 취소", "Cancel call"), tint = Color.White, modifier = Modifier.size(26.dp))
        }
    }
}

@androidx.annotation.OptIn(markerClass = [androidx.media3.common.util.UnstableApi::class])
@Composable
private fun VideoCallScreen(
    character: DokiCharacter,
    stage: CallStage?,
    initialCallId: Int? = null,
    /** 연결 화면이 찾아 둔 단계 그림. 대기 영상 첫 프레임 전 포스터다. */
    stagePhotoUrl: String? = null,
    repository: DokiRepository,
    /** 연결 화면에서 열어 둔 음성 회선. 붙어 있으면 목소리가 이 회선으로 온다. */
    voice: CallVoice,
    onBack: () -> Unit,
    onProfile: () -> Unit,
    onRetryStage: (CallStage) -> Unit,
    /** 성공 뒤 단계 선택 화면에서 CLEAR → UNLOCK 전환을 보여 준다. */
    onStageCleared: (completedStage: Int, nextStage: CallStage, relationshipStage: Int) -> Unit,
    onResultClose: (relationshipStage: Int) -> Unit,
    onFailedResultClose: () -> Unit,
    /** 게스트가 체험 벽에서 '로그인'을 눌렀다. 게스트 세션을 접고 로그인 화면으로 간다(iOS `signOut`). */
    onLogin: () -> Unit,
) {
    fun t(ko: String, en: String) = LocaleStore.text(ko, en)
    val callLocale = LocaleStore.get(LocalContext.current)
    val gateContext = LocalContext.current
    // 글로 보낸 뒤 키보드를 내린다. 남아 있으면 캐릭터 얼굴과 자막을 가린 채 다음 말을 듣게 된다.
    val callKeyboard = androidx.compose.ui.platform.LocalSoftwareKeyboardController.current
    val callFocus = androidx.compose.ui.platform.LocalFocusManager.current
    /*
     * 키보드가 올라와도 영상(캐릭터 얼굴)은 제자리에 둔다. 2026-10-21
     *
     * 매니페스트에 windowSoftInputMode 가 없어 시스템이 adjustPan 으로 골랐다 — 입력칸을 보이게
     * 하려고 창 전체를 키보드 높이만큼 밀어 올려서, 영상·헤더까지 화면 밖으로 올라갔다.
     * 통화 화면에 있는 동안만 adjustResize 로 바꾼다. edge-to-edge 라 창 크기는 그대로고
     * 키보드 높이는 IME 인셋으로만 온다 — 아래 하단 묶음의 imePadding() 이 그만큼 입력줄을
     * 올린다. 나가면 원래 모드로 되돌린다(채팅방 등 다른 화면의 동작은 그대로).
     */
    val callWindowView = LocalView.current
    DisposableEffect(callWindowView) {
        val window = (callWindowView.context as? Activity)?.window
        val previous = window?.attributes?.softInputMode
        window?.setSoftInputMode(
            (previous ?: 0) and android.view.WindowManager.LayoutParams.SOFT_INPUT_MASK_ADJUST.inv() or
                android.view.WindowManager.LayoutParams.SOFT_INPUT_ADJUST_RESIZE,
        )
        onDispose { previous?.let { window.setSoftInputMode(it) } }
    }
    /*
     * 입력 중에는 옆 버튼(자막·마이크·행동·갈아입기)을 접고 그 폭을 입력창이 다 차지한다(대표 지시 2026-10-21).
     * 뒤로 가기로 키보드만 내려도 Compose 포커스는 남는다 — 키보드가 내려가면 포커스를 풀어 버튼을 돌려놓는다.
     */
    var callInputFocused by remember { mutableStateOf(false) }
    @OptIn(ExperimentalLayoutApi::class)
    val callImeVisible = WindowInsets.isImeVisible
    LaunchedEffect(callImeVisible) { if (!callImeVisible && callInputFocused) callFocus.clearFocus() }
    /** 게스트 체험 끝. 통화 화면 위를 덮는다 — 뒤에서 대기 영상이 계속 돌면 통화가 되는 줄 알고 기다린다. */
    var guestBlock by remember { mutableStateOf<GuestCallBlock?>(null) }
    var showGuestConfessPrompt by remember { mutableStateOf(false) }
    val isKorean = callLocale == "ko-KR"
    /*
     * 통화 화면. iOS `VideoCallView.swift` 의 배치를 그대로 옮겼다.
     *
     * 헤더는 셋으로 나뉜다 — 왼쪽 뒤로가기, **화면 정중앙**에 얹은 단계 표기, 오른쪽 고백.
     * 가운데를 좌우 사이에 Spacer 로 끼우지 않고 오버레이로 얹는 이유는 iOS 와 같다:
     * 양옆 버튼 폭이 달라서 그 사이의 가운데가 화면 가운데가 아니다.
     *
     * 아래쪽은 자막 → 입력줄 순서로 쌓는다('말하는 중' 표시는 2026-10-21 뺐다 — 판정기·자막은
     * voice.speech.isSpeaking 을 직접 읽으므로 그대로다). 배경 그라데이션은 **위에만**
     * 건다. 아래를 어둡게 덮으면 얼굴이 묻히는데, 이 화면의 주인공은 얼굴이다.
     */
    var showChatLog by remember { mutableStateOf(true) }
    var usedTurns by remember { mutableIntStateOf(0) }
    var failedCallTurnId by remember { mutableStateOf<String?>(null) }
    var callError by remember { mutableStateOf<String?>(null) }
    var draft by remember { mutableStateOf("") }
    // 이번 통화에서 오간 말. iOS 는 자막을 '이름 + 본문' 말풍선으로 그리고,
    // 누르면 통화 처음까지 거슬러 올라가는 로그로 펼친다.
    val callLog = remember { mutableStateListOf<CallLine>() }
    var subtitleTurnStart by remember { mutableIntStateOf(0) }
    // 처음에는 비워 둔다. 캐릭터가 먼저 말을 거는데 그 위에 '대화를 시작해 보세요'가 깔리면
    // 사용자가 먼저 말해야 하는 줄 안다(iOS·웹에도 이 안내는 없다). 오류 안내에만 쓴다.
    var hint by remember { mutableStateOf("") }
    var logExpanded by remember { mutableStateOf(false) }
    var showActions by remember { mutableStateOf(false) }
    var selectedActionCategory by remember(character.id) { mutableStateOf<String?>(null) }
    var actions by remember { mutableStateOf<List<CallActionItem>>(emptyList()) }
    var pendingActionPurchase by remember { mutableStateOf<CallActionItem?>(null) }
    var actionAccessMessage by remember { mutableStateOf<String?>(null) }
    /** 해금이 크레딧 부족으로 막혔다. 충전이 열려 있으면 통화를 떠나지 않고 그 자리에서 충전한다. */
    var actionCreditShort by remember { mutableStateOf(false) }
    var showActionTopUp by remember { mutableStateOf(false) }
    /** 통화 중 신고. 통화를 끊지 않고 마지막 AI 발화를 신고한다. */
    var showCallReport by remember { mutableStateOf(false) }
    var callReportDone by remember { mutableStateOf(false) }
    var purchasingAction by remember { mutableStateOf(false) }
    /** 지금 배경에 트는 행동 클립. null 이면 평소 대기 영상. */
    var actionClip by remember { mutableStateOf<String?>(null) }
    var actionFrameReady by remember(actionClip) { mutableStateOf(false) }
    /** 이 단계의 클립 세트. 대기 영상을 무드별로 고른다. */
    var callClipSet by remember(character.id, stage?.index) { mutableStateOf<CallClipSet?>(null) }
    /*
     * 지금 대기 영상의 무드(iOS `mood`). 감정 클립이 끝나면 그 클립의 무드로 잇는다 —
     * 좋은 클립 뒤엔 좋은 대기, 나쁜 클립 뒤엔 나쁜 대기. 단계를 갈아입으면 good 으로 돌아간다.
     */
    var mood by remember(character.id, stage?.index) { mutableStateOf("good") }
    /** 지금 트는 감정 클립의 무드. 클립이 끝날 때 `mood` 로 옮긴다. */
    var actionClipMood by remember { mutableStateOf<String?>(null) }
    // 단계 세트가 비면 비운 채로 둔다. 예전에는 캐릭터 대표 영상(videoUrl)으로 떨어졌는데,
    // 단계와 옷·배경이 다른 영상이 통화 화면에 떠서 엉뚱한 사람처럼 보였다. 아래 포스터가 대신 선다.
    val callIdleUrls = remember(callClipSet, mood) { callClipSet?.idleUrls(mood).orEmpty() }
    var showTranscript by remember { mutableStateOf(false) }
    val stagePoster by rememberStagePhoto(repository, character.id, stage?.index, stagePhotoUrl)
    /*
     * 옷장(갈아입기). 여자친구일 때만 — 아직 단계를 오르는 중이면 이 통화가 어느 단계에
     * 도전하는지가 곧 미션이라, 도중에 갈아입게 하면 단계 자체가 무의미해진다 (iOS 와 같다).
     */
    var showWardrobe by remember { mutableStateOf(false) }
    var wardrobe by remember { mutableStateOf<Map<Int, DokiRepository.StageArtwork>>(emptyMap()) }
    /*
     * 서버 단계 카탈로그. 통화를 마치고 '다음 단계'를 정할 때 앱에 박힌 목록 대신 쓴다.
     * 결과가 뜬 뒤에 받으면 결과 화면의 다음 단계가 바뀌며 연출이 다시 돌므로 통화 시작에 받는다.
     */
    var stageCatalog by remember(character.id) { mutableStateOf<DokiRepository.StageCatalog?>(null) }
    LaunchedEffect(character.id) { stageCatalog = repository.fetchStageCatalog(character.id) }
    /** 이번 통화에서 갈아입은 세트. null 이면 들어온 그대로. */
    var wornStage by remember { mutableStateOf<Int?>(null) }
    // 서버가 정한 이 캐릭터·단계의 영상 속도(`call.video_rate`). 단계는 영상 묶음을 고르는 값과 같다(갈아입었으면 그 단계).
    // 없으면 null — 아래 박힌 속도를 그대로 쓴다.
    val callVideoRate = RemoteConfig.current.callVideoRate(character.id, wornStage ?: stage?.index)
    var confirmConfess by remember { mutableStateOf(false) }
    var showWrapUpConfirm by remember { mutableStateOf(false) }
    var wrapUpPromptShown by remember { mutableStateOf(false) }
    var didConfess by remember { mutableStateOf(false) }
    /** 이 판의 id. 없으면 끝낼 때 정산할 데가 없다. */
    var callId by remember { mutableStateOf<Int?>(null) }
    /** 판을 열지 못했다. 다시 시도하거나 나가기 전까지는 말을 보낼 수 없다(iOS `callRecovery == .start`). */
    var callStartFailed by remember { mutableStateOf(false) }
    /** 계정 언어로는 이 캐릭터 목소리가 없다(서버 409). 다시 시도로는 안 풀리니 언어를 바꾸게 한다. */
    var voiceLanguageBlock by remember { mutableStateOf<CallStartResult.VoiceLanguageUnavailable?>(null) }
    /** 크레딧이 모자라 판을 열지 못했다(서버 402). 충전하면 다시 연다. */
    var callConsentPrice by remember { mutableStateOf<Int?>(null) }
    var acceptedCallCreditPrice by remember { mutableStateOf<Int?>(null) }
    var callStartCreditShort by remember { mutableStateOf<com.dokilabs.android.network.CreditShortfall?>(null) }
    /** 여자친구 통화의 분당 과금(통화 시작 응답 `billing`, tick 응답). null 이면 과금 없음. */
    var callBilling by remember { mutableStateOf<com.dokilabs.android.network.CallBilling?>(null) }
    /** 통화 중 크레딧 소진. 입력·응답을 모두 막고 충전을 권하는 막을 덮는다. */
    var creditExhausted by remember { mutableStateOf(false) }
    /** 소진 막에서 tick 을 다시 부르는 중. */
    var creditRechecking by remember { mutableStateOf(false) }
    var creditRecheckMessage by remember { mutableStateOf<String?>(null) }
    /** 통화 시작·소진 막에서 연 충전 시트. */
    var showCallTopUp by remember { mutableStateOf(false) }
    /** 지금 도는 대화 턴. 크레딧이 떨어지면 끊는다. */
    var sendJob by remember { mutableStateOf<kotlinx.coroutines.Job?>(null) }
    /** 끝난 턴의 호감도를 따라 읽는 중인 폴링. 새 턴을 보내면 접는다. */
    var affinityPollJob by remember { mutableStateOf<kotlinx.coroutines.Job?>(null) }
    /** 특별행동 목록 전체가 여자친구 전이라 잠겼다(서버 `locked_reason`). */
    var actionsGirlfriendLocked by remember { mutableStateOf(false) }
    /** 다시 시도할 때마다 올려서 판 열기를 새로 돌린다. */
    var callStartAttempt by remember { mutableIntStateOf(0) }
    /**
     * 판을 열어 본 결과. null 은 아직 모름, false 는 새 판, true 는 나갔던 판으로 돌아옴(이어하기).
     * 첫 마디는 새 판일 때만 청한다 — 돌아온 판은 이미 들었고 서버도 409 로 막는다.
     */
    var resumedCall by remember { mutableStateOf<Boolean?>(null) }
    var outcome by remember { mutableStateOf<CallOutcome?>(null) }
    LaunchedEffect(outcome) {
        val done = outcome ?: return@LaunchedEffect
        if (done.settled) Track.callResult(character.id, done.missionCleared, done.stage)
    }
    // 정산이 준 관계 단계를 전역 캐시에 올린다. 여기서 여자친구가 되면 이 캐릭터를 들고 있는
    // 모든 화면(탐색·프로필·채팅)이 곧바로 여자친구 모드로 바뀐다(iOS `RelationshipStage.apply`).
    LaunchedEffect(outcome) {
        outcome?.takeIf { it.settled }?.let { com.dokilabs.android.data.RelationshipStages.record(character.id, it.stage) }
    }
    var finishing by remember { mutableStateOf(false) }
    var isSending by remember { mutableStateOf(false) }
    /** 말이 시작되고 끝나는 때를 스스로 보는 판정기(iOS `VoiceGate`). */
    // 문턱은 서버 설정(`voice.gate`). 통화 도중 값이 바뀌어도 이번 통화는 처음 값으로 간다.
    val voiceGate = remember { VoiceGate(RemoteConfig.current.voiceGate) }
    /** 마이크 음소거. 기본은 켜짐 — 권한이 있으면 들어오자마자 자동 감지로 듣는다(iOS 와 같다). */
    var micMuted by remember { mutableStateOf(initialMicrophoneMuted(gateContext)) }
    var gateRunning by remember { mutableStateOf(false) }
    /** 지금 받아쓰기 구간이 열려 있는가. */
    var isDictating by remember { mutableStateOf(false) }
    /** 통화 카메라 관찰(손짓·표정, 폰 안에서만). 상태·대화상자는 CallCamera.kt 에 둔다 — 이 함수가 DEX 메서드 한도에 닿아 있다. */
    val callCamera = rememberCallCamera(speaking = isDictating)
    /**
     * 받아쓴 글. **입력창과 따로 둔다** — 잘못 인식됐을 때 손으로 치던 글과 섞이지 않게.
     * iOS 처럼 화면에는 띄우지 않는다(중간 결과가 통화 화면을 가리지 않게).
     */
    var dictated by remember { mutableStateOf("") }
    var showMicrophoneSettings by remember { mutableStateOf(false) }
    /** 게이트웨이가 알린 받아쓰기 실패 문장. */
    var transcriptError by remember { mutableStateOf<String?>(null) }
    var affinity by remember { mutableStateOf<AffinityUpdate?>(null) }
    /** 호감도 게이지가 피해야 할 헤더 아래 끝·아래 묶음 위 끝(px, 화면 기준). */
    var headerBottomPx by remember { mutableFloatStateOf(0f) }
    var bottomChromeTopPx by remember { mutableFloatStateOf(0f) }
    var affinityDelta by remember { mutableStateOf<Int?>(null) }
    var replySuggestions by remember(character.id) { mutableStateOf(emptyList<ReplySuggestionItem>()) }
    var repliesLoading by remember(character.id) { mutableStateOf(false) }
    var replyTurnId by remember(character.id) { mutableStateOf<String?>(null) }
    var replySuggestionGeneration by remember(character.id) { mutableIntStateOf(0) }
    val transcript = remember { mutableStateOf(listOf<String>()) }
    val callScope = rememberCoroutineScope()
    /*
     * 마이크 진단 한 줄(iOS `DOKILABS_MIC_DIAGNOSTICS`). 디버그 빌드에서 명시적으로 켰을 때만 —
     * `adb shell setprop log.tag.doki.mic DEBUG` 후 통화에 들어간다. 평소 디버그 화면은 그대로다.
     */
    val micDiagnostics = remember { BuildConfig.DEBUG && Log.isLoggable("doki.mic", Log.DEBUG) }
    /** 지금 한 글자씩 흐르는 문장. 끝난 문장은 callLog 로 옮겨 간다. null 이면 마지막 줄을 띄운다. */
    var provisionalSubtitle by remember { mutableStateOf<String?>(null) }
    /*
     * 자막 타자기(iOS `StreamTextPacer`·웹 `useCallTurn` 과 같다). 초안을 받는 대로 20자/초로
     * 흘리고, 정본이 오면 다 흘린 뒤 맞춘다. 예전에는 정본이 오는 순간 문장 말풍선을 전체
     * 대답 하나로 갈아치워 글자가 통째로 튀었다.
     *
     * 저장소 콜백은 IO 스레드에서 온다. 페이서는 메인 스레드 전용이라 callScope 로 넘겨 부른다 —
     * 메인 디스패처는 넣은 순서대로 돌아서 조각 순서가 지켜진다.
     */
    val subtitles = remember {
        CallSubtitlePresenter(
            newPacer = { reveal -> StreamTextPacer(callScope, onReveal = reveal) },
            appendLine = { text -> CallLine(fromMe = false, text = text).also { callLog += it }.id },
            removeLines = { ids -> if (ids.isNotEmpty()) callLog.removeAll { it.id in ids } },
            setProvisional = { provisionalSubtitle = it },
        )
    }

    fun hideReplySuggestions() {
        replySuggestionGeneration += 1
        replySuggestions = emptyList()
        repliesLoading = false
        replyTurnId = null
    }

    fun beginReplySuggestions(turnId: String?) {
        hideReplySuggestions()
        // 여자친구가 된 뒤에는 추천 답변을 띄우지 않는다. 서버도 disabled 로 비워 주지만,
        // 여기서 막지 않으면 빈 결과 뒤에 "다시 추천받기" 버튼이 남는다.
        if (turnId.isNullOrBlank() || isGirlfriend(character)) return
        repliesLoading = true
        replyTurnId = turnId
        val generation = replySuggestionGeneration
        callScope.launch {
            val items = repository.loadReplySuggestions(character.id, turnId)
            if (generation == replySuggestionGeneration) { replySuggestions = items; repliesLoading = false }
        }
    }

    /*
     * 끝난 턴의 호감도를 통화 정보로 따라 읽는다(웹 useCallTurn 의 affinityPoll).
     * 턴은 대답이 확정되면 끝나고 호감도를 기다리지 않는다 — 칩을 내지 않는 run 이나 늦은 평가가
     * 다음 말을 막으면 안 된다. 그 턴까지 반영된 값을 보면 멈추고, 끝내 안 오면 게이지만 그대로 둔다.
     */
    fun followTurnAffinity(turnNo: Int?) {
        affinityPollJob?.cancel()
        val id = callId ?: return
        // 여자친구 통화에는 공략도가 없다(예전에도 칩을 기다리지 않았다).
        if (isGirlfriend(character)) return
        val expected = turnNo ?: ((affinity?.turnNo ?: 0) + 1)
        affinityPollJob = callScope.launch {
            pollTurnAffinity(
                expectedTurn = expected,
                fetch = { repository.fetchCallSession(id)?.affinity },
                onUpdate = { latest ->
                    val current = affinity
                    // 더 앞선 턴의 값으로 되돌리지 않는다. 새로 반영된 턴일 때만 변화량을 띄운다.
                    if (current == null || latest.turnNo > current.turnNo) {
                        affinityDelta = latest.turnTotal
                        affinity = latest
                    }
                },
            )
        }
    }

    /*
     * 여자친구 통화는 미션이 아니라 그냥 전화다(iOS `turnsExhausted`·`canConfess`).
     * 턴 개념도 고백할 것도 없다 — 여기서 10턴으로 잠그면 고백 버튼도 없는 화면이라
     * 갈 곳이 없는 막다른 길이 된다.
     */
    val girlfriendCall = isGirlfriend(character)
    // 턴 제한은 서버 설정(`game.call_turn_limit`). 한 통화 안에서는 처음 값으로 고정한다.
    val maxTurns = remember { RemoteConfig.current.callTurnLimit }
    val remainingTurns = (maxTurns - usedTurns).coerceAtLeast(0)
    val turnsExhausted = !girlfriendCall && usedTurns >= maxTurns
    val canSend = canSendCallTurn(draft, callId, turnsExhausted, didConfess) && failedCallTurnId == null && !creditExhausted
    /**
     * 크레딧 소진으로 들어가는 길. 실제 처리(enterCreditExhausted)는 마이크·판정기를 다루므로 아래에서
     * 정의하고 여기 채운다 — 지역 함수는 정의하기 전에 부를 수 없다.
     */
    val creditExhaustedHook = remember { arrayOfNulls<() -> Unit>(1) }
    fun enterCreditExhaustedLatest() { creditExhaustedHook[0]?.invoke() }
    /** 캐릭터가 먼저 건넨 한마디의 토큰. 다음 발화에 asides 로 실어 답이 그 말을 알게 한다. */
    val pendingAsides = remember { mutableListOf<String>() }
    CallReactionLoop(
        controller = callCamera,
        callId = callId,
        quiet = { !isSending && !isDictating && !voice.speech.isSpeaking && !finishing && outcome == null && !turnsExhausted && !creditExhausted },
        userBusy = { isSending || isDictating || creditExhausted },
        ttsClientId = { voice.clientId.takeIf { voice.isConnected } },
        request = { id, observation, tts ->
            repository.callReaction(id, observation, tts, onCreditShort = { callScope.launch { enterCreditExhaustedLatest() } })
        },
    ) { reaction ->
        if (creditExhausted) return@CallReactionLoop
        pendingAsides += reaction.token
        if (voice.isConnected) voice.speech.expectSoon()
        subtitles.beginTurn()
        transcript.value = transcript.value + "${character.name}: ${reaction.dialogue}"
        callScope.launch { subtitles.commit(reaction.dialogue) }
    }
    // iOS canConfess: 판이 아직 없거나, 판정이 도는 중이거나, 이미 고백했으면 못 누른다. 여자친구는 고백할 게 없다.
    val canConfess = !girlfriendCall && callId != null && !didConfess && !isSending && failedCallTurnId == null

    LaunchedEffect(affinity?.turnNo) {
        if (affinityDelta == null) return@LaunchedEffect
        delay(1600)
        affinityDelta = null
    }

    // 마지막 답변이 화면에 도착한 뒤 읽을 시간을 주고 결과로 안내한다.
    // 턴을 모두 쓴 뒤에는 더 대화할 수 없으므로 닫기/대기 선택지는 두지 않는다.
    LaunchedEffect(turnsExhausted, isSending, callLog.size, failedCallTurnId) {
        if (failedCallTurnId != null || !turnsExhausted || isSending || wrapUpPromptShown || didConfess || outcome != null) return@LaunchedEffect
        delay(5000)
        if (turnsExhausted && !isSending && failedCallTurnId == null && !didConfess && outcome == null) {
            wrapUpPromptShown = true
            showWrapUpConfirm = true
        }
    }

    /*
     * 통화에 들어가면 캐릭터가 **먼저** 말을 건다 (iOS 와 같은 순서).
     *
     * 연결 화면에서 회선을 이미 열어 뒀으므로 여기서 tts_client_id 를 실을 수 있다.
     * 문장이 오는 대로 하나씩 말풍선에 쌓는다 — 다 모아서 한 번에 띄우면 첫 문장이
     * 3초 만에 왔는데도 10초를 기다리게 된다.
     *
     * 첫 마디는 사용자의 턴이 아니다. usedTurns 를 올리지 않는다.
     */
    /**
     * 서버 전사(`GET /calls/{id}`)로 지난 대화·남은 턴·호감도를 깐다. 못 읽으면 그대로 둔다 — 입력부터 잇는다.
     * 나갔던 판으로 돌아왔을 때(`resumed`)와, 첫 마디를 청했더니 이미 대화가 오간 run 이었을 때(409) 쓴다.
     */
    suspend fun restoreFromServer(id: Int) {
        repository.fetchCallSession(id)?.let { session ->
            // 자막에는 마지막 턴만 보이게 그 턴의 첫 줄부터 펼친다.
            val lastTurn = session.lines.lastOrNull()?.turnNo
            var lastTurnStart: Int? = null
            for (line in session.lines) {
                if (line.turnNo == lastTurn && lastTurnStart == null) lastTurnStart = callLog.size
                callLog += CallLine(fromMe = line.fromMe, text = line.text)
                val who = if (line.fromMe) LocaleStore.text("나", "Me") else character.name
                transcript.value = transcript.value + "$who: ${line.text}"
            }
            lastTurnStart?.let { subtitleTurnStart = it }
            usedTurns = session.restoredUsedTurns(maxTurns)
            affinity = session.affinity
        }
    }

    LaunchedEffect(character.id, resumedCall) {
        if (resumedCall != false) return@LaunchedEffect
        hint = ""
        subtitles.beginTurn()
        // 첫 마디는 앱이 요청한다 — 소리가 오기 전부터 '곧 말한다'로 둔다(iOS expectSoon).
        if (voice.isConnected) voice.speech.expectSoon()
        // 첫 마디도 같은 타자기로 흘린다 — 첫 화면부터 문장이 통째로 튀면 대화가 아니라 공지처럼 보인다.
        var openingCommitted = false
        var alreadyPlayed = false
        // 크레딧이 떨어진 뒤에는 흐르던 첫 마디도 더 그리지 않는다.
        val turnId = repository.streamOpening(
                characterId = character.id,
                ttsClientId = voice.clientId.takeIf { voice.isConnected },
                onDraftDelta = { delta -> callScope.launch { if (!creditExhausted) subtitles.appendDraft(delta) } },
                onDraftReset = { callScope.launch { subtitles.clearDraft() } },
                onReplyReady = { reply ->
                    openingCommitted = true
                    callScope.launch {
                        if (creditExhausted) return@launch
                        transcript.value = transcript.value + "${character.name}: $reply"
                        subtitles.commit(reply)
                    }
                },
                onCreditShort = { callScope.launch { enterCreditExhaustedLatest() } },
                onAlreadyPlayed = { alreadyPlayed = true },
            ) { sentence -> callScope.launch { if (!creditExhausted) subtitles.appendSentence(sentence) } }
        // 새 통화로 열었는데 서버가 대화가 오간 열린 run 을 물려줬다(409). 빈 화면·0턴으로 두면 서버와 어긋난다 —
        // 첫 마디 자리를 비우고 서버 전사로 맞춘다(웹 onOpeningAlreadyPlayed). 추천 답변은 열지 않는다.
        if (alreadyPlayed) {
            subtitles.clearDraft()
            callId?.let { restoreFromServer(it) }
            return@LaunchedEffect
        }
        // 정본 없이 끊겼으면 흐르던 데까지만 보여 주고 멈춘다.
        if (!openingCommitted && !creditExhausted) callScope.launch { subtitles.finishAsShown() }
        if (!creditExhausted) beginReplySuggestions(turnId)
    }

    // 통화 한 판을 연다. 이 id 로 끝에 정산한다(iOS CallSessionAPI.start).
    //
    // 못 열면 그대로 두지 않는다. 예전에는 id 없이도 말이 오갔고, 고백하면 정산할 데가 없어
    // 앱이 "성공"을 지어냈다 — 서버에는 아무 기록도 없는 거짓 "미션 성공!"이었다.
    // 이제는 열 때까지 보내기를 막고, 실패하면 다시 시도·나가기를 묻는다(iOS 와 같다).
    LaunchedEffect(character.id, stage?.index, callStartAttempt) {
        callStartFailed = false
        if (initialCallId != null) {
            callId = initialCallId
            if (resumedCall == null) resumedCall = false
            return@LaunchedEffect
        }
        when (val started = repository.startCall(character.id, acceptedCallCreditPrice)) {
            is CallStartResult.Started -> {
                acceptedCallCreditPrice = null
                callId = started.callId
                if (!started.resumed) Track.callStart(character.id, stage?.index ?: 0)
                callBilling = started.billing
                if (started.resumed) {
                    // 나갔던 판이다. 지난 대화·남은 턴·호감도를 서버 전사로 깐다. 못 읽으면 입력부터 잇는다.
                    restoreFromServer(started.callId)
                    resumedCall = true
                } else if (resumedCall == null) {
                    resumedCall = false
                }
            }
            // 재시도로 풀릴 일이 아니다. "다시 시도해 주세요"를 띄우면 눌러도 계속 같은 벽에
            // 부딪힌다 — 무엇을 하면 되는지를 말해야 한다(iOS 와 같다).
            is CallStartResult.GuestLimit -> {
                callId = null
                guestBlock = GuestCallBlock.Calls(started.limit)
            }
            is CallStartResult.VoiceLanguageUnavailable -> {
                callId = null
                voiceLanguageBlock = started
            }
            // 크레딧이 모자라 판이 만들어지지 않았다. 다시 시도로는 안 풀린다 — 충전하게 한다.
            is CallStartResult.CreditConsent -> { callId = null; callConsentPrice = started.perMinute }
            is CallStartResult.CreditShort -> {
                callId = null
                callStartCreditShort = started.shortfall
            }
            // 본인인증 잠금. 다시 시도로는 안 풀린다 — 인증 안내 시트를 띄운다(나가기는 실패 화면이 준다).
            is CallStartResult.Locked -> {
                callId = null
                callStartFailed = true
                ContentLock.prompt(ContentLockPrompt(LockSubject.Character, started.reason, character.id))
            }
            CallStartResult.Failed -> {
                callId = null
                callStartFailed = true
            }
        }
    }

    // 행동은 버튼을 누르는 즉시 떠야 하므로 통화에 들어올 때 미리 받아 둔다(iOS loadActions).
    // 갈아입으면 그 단계의 행동 세트로 다시 받는다.
    // 본인인증을 마치고 돌아오면(IdentityVerificationFlow.completions) 성인 잠금이 풀린 목록으로 다시 받는다.
    LaunchedEffect(character.id, stage?.index, wornStage, IdentityVerificationFlow.completions) {
        val list = repository.fetchCallActionList(character.id, wornStage ?: stage?.index)
        actions = list.items
        actionsGirlfriendLocked = list.girlfriendLocked
    }

    LaunchedEffect(character.id, stage?.index, wornStage) {
        callClipSet = null
        mood = "good"
        callClipSet = repository.fetchCallClipSet(character.id, wornStage ?: stage?.index)
    }

    // 통화 영상을 뒤에서 **한 편씩** 계속 받아 둔다(iOS startDraining 과 같다). 턴마다 고른 감정
    // 영상을 그때 받기 시작하면 첫 프레임까지 몇 초가 걸린다. 한꺼번에 걸면 지금 틀 영상과 회선을
    // 다투므로 차례로 받는다.
    //
    // 받기는 연결 화면과 **같은 줄**(CallMediaPrefetcher)이다. 처음 들어올 때는 연결 화면이 못 다 받은
    // 것 뒤에 붙이고(이미 줄에 있거나 받는 중인 URL 은 건너뛴다 — 같은 파일을 둘이 동시에 받지 않는다),
    // 단계를 갈아입으면 줄을 새 단계 것으로 바꾼다. 통화를 나가면 줄을 끊는다.
    //
    // 여자친구가 아니면 **지금 단계 세트만** 받는다. 여자친구는 통화 중에 단계(옷)를 갈아입으므로
    // 지금 단계 다음에 **열린 다른 단계**의 첫 대기 영상과 나머지 일반 영상을 잇는다.
    // 특별 행동 영상은 이 일반 영상들을 모두 받은 뒤에만 자동으로 받는다.
    val prefetchContext = LocalContext.current
    LaunchedEffect(character.id, stage?.index, wornStage) {
        val current = wornStage ?: stage?.index
        val urls = buildList {
            addAll(repository.fetchCallClipUrls(character.id, current))
            if (isGirlfriend(character)) {
                val others = repository.fetchStageArtwork(character.id)
                    .filter { (index, art) -> art.unlocked && index != (current ?: 1) }
                    .keys.sorted()
                val sets = others.map { index -> repository.fetchCallClipUrls(character.id, index) }
                addAll(sets.mapNotNull { it.firstOrNull() })
                sets.forEach { addAll(it) }
                // 특별 행동은 여자친구에게만 열리고, 일반 통화 영상보다 우선할 이유가 없다.
                // 잠긴 영상은 받지 않으며, 사용자가 직접 누르면 재생기가 그때 원격으로 열 수 있다.
                addAll(runCatching {
                    repository.fetchCallActions(character.id, current)
                        .filter { !it.locked }
                        .mapNotNull { it.videoUrl }
                }.getOrDefault(emptyList()))
            }
        }.distinct()
        if (!isActive) return@LaunchedEffect
        if (wornStage == null) CallMediaPrefetcher.append(prefetchContext, urls)
        else CallMediaPrefetcher.replace(prefetchContext, urls)
    }
    DisposableEffect(character.id) {
        onDispose { CallMediaPrefetcher.stop() }
    }

    // 옷장 카탈로그. 여자친구일 때만 받는다 (iOS loadWardrobe).
    LaunchedEffect(character.id) {
        if (isGirlfriend(character)) wardrobe = repository.fetchStageArtwork(character.id)
    }

    /*
     * 판정기를 켜고, 그 판정으로 받아쓰기 구간을 여닫는다(iOS `startVoiceGate`).
     *
     * 받아쓰기는 **이미 서 있는 통화 회선**으로 간다 — 마이크 트랙을 실어 보내면 게이트웨이가
     * 받아쓰고, 글자가 ctrl 채널로 돌아온다. 마이크 버튼은 받아쓰기 시작 버튼이 아니라
     * 음소거다. 구간을 여닫는 손가락은 판정기가 대신한다.
     *
     * 회선이 아직 안 섰으면 열어 봐야 소리가 안 올라간다 — 그 순간은 건너뛰고 다음 판정을
     * 기다린다(판정기는 0.1초마다 다시 본다).
     */
    fun micPermissionGranted() =
        ContextCompat.checkSelfPermission(gateContext, android.Manifest.permission.RECORD_AUDIO) ==
            android.content.pm.PackageManager.PERMISSION_GRANTED

    fun startVoiceGate() {
        voice.setAsrLanguage(com.dokilabs.android.data.contentLocaleFor(LocaleStore.get(gateContext)))
        voiceGate.onOpen = {
            if (voice.isConnected && !isDictating) {
                dictated = ""
                isDictating = true
                voice.setDictating(true)
            }
        }
        voiceGate.onClose = {
            if (isDictating) {
                isDictating = false
                voice.setDictating(false)
                // 확정 문장은 ctrl 채널로 곧 온다(onTranscript, final=true).
                // 전송 판단은 그때 한다 — 여기서는 구간만 닫는다.
            }
        }
        // 권한은 통화를 걸기 전에 물었다. 여기서 다시 묻거나 경고하지 않는다 — 글로만 하는
        // 통화를 고른 사람에게 매번 팝업을 띄우면 통화가 방해받는다.
        if (!micPermissionGranted() || !voice.hasMicrophone) {
            voiceGate.setMuted(true)
            micMuted = true
            return
        }
        voiceGate.start()
        gateRunning = true
    }

    // 판이 열린 뒤에 듣기 시작한다(iOS 는 callID 를 받은 직후 startVoiceGate 를 부른다).
    LaunchedEffect(callId) {
        if (callId != null) startVoiceGate()
    }

    /*
     * 크레딧 소진(계약 2026-10-21). tick·턴·오프닝·reaction 중 하나라도 402 INSUFFICIENT_CREDIT 이면
     * 여기로 온다. 마이크·받아쓰기를 멈추고, 캐릭터 목소리를 끊고(flush·음소거), 흐르던 대답을 지우고,
     * 입력을 막는다(canSend·입력창). 막은 아래 상자에서 덮는다.
     */
    fun enterCreditExhausted() {
        if (creditExhausted) return
        creditExhausted = true
        creditRecheckMessage = null
        sendJob?.cancel()
        voiceGate.stop()
        gateRunning = false
        if (isDictating) voice.setDictating(false)
        isDictating = false
        dictated = ""
        voice.setRemoteMuted(true)
        voice.flush()
        subtitles.clearDraft()
        hideReplySuggestions()
        callKeyboard?.hide()
        callFocus.clearFocus()
    }

    creditExhaustedHook[0] = ::enterCreditExhausted

    /** 충전 뒤(또는 막의 '다시 시도') tick 을 다시 불러 200 이면 막을 걷고 통화를 잇는다. */
    fun recheckCredit(acceptedPrice: Int? = null) {
        val id = callId ?: return
        if (creditRechecking) return
        creditRechecking = true
        creditRecheckMessage = null
        callScope.launch {
            when (val result = repository.tickCall(id, acceptedPrice)) {
                is com.dokilabs.android.network.CallTickResult.Ok -> {
                    callBilling = result.billing
                    creditExhausted = false
                    voice.setRemoteMuted(false)
                    if (!micMuted) startVoiceGate()
                }
                is com.dokilabs.android.network.CallTickResult.CreditConsent -> { enterCreditExhausted(); callConsentPrice = result.perMinute }
                is com.dokilabs.android.network.CallTickResult.CreditShort ->
                    creditRecheckMessage = LocaleStore.text("아직 크레딧이 부족해요.", "Still not enough credits.")
                com.dokilabs.android.network.CallTickResult.Failed ->
                    creditRecheckMessage = LocaleStore.text("연결 상태를 확인하고 다시 시도해 주세요.", "Check your connection and try again.")
            }
            creditRechecking = false
        }
    }

    /*
     * 여자친구 통화의 1분 이용권을 미리 산다. 끝나기 5초 전에 tick, 실패하면 15초마다 다시.
     * 화면이 보일 때(STARTED)만 돈다 — 앱을 내려 둔 동안은 사지 않는다(계약: 앞으로만 1분씩 산다).
     */
    val tickLifecycle = LocalLifecycleOwner.current
    val billingActive = callBilling?.active == true
    LaunchedEffect(callId, billingActive, creditExhausted) {
        val id = callId ?: return@LaunchedEffect
        if (!billingActive || creditExhausted) return@LaunchedEffect
        tickLifecycle.lifecycle.repeatOnLifecycle(Lifecycle.State.STARTED) {
            var retrying = false
            while (isActive) {
                val wait = if (retrying) com.dokilabs.android.network.CallTickSchedule.RETRY_MS
                    else com.dokilabs.android.network.CallTickSchedule.delayMs(callBilling, System.currentTimeMillis()) ?: break
                delay(wait)
                when (val result = repository.tickCall(id)) {
                    is com.dokilabs.android.network.CallTickResult.Ok -> { callBilling = result.billing; retrying = false }
                    is com.dokilabs.android.network.CallTickResult.CreditConsent -> { enterCreditExhausted(); callConsentPrice = result.perMinute; break }
                    is com.dokilabs.android.network.CallTickResult.CreditShort -> { enterCreditExhausted(); break }
                    com.dokilabs.android.network.CallTickResult.Failed -> retrying = true
                }
            }
        }
    }

    /*
     * 0.1초마다 판정한다. 캐릭터가 말하는 중이면 판정기가 여는 문턱을 높인다 — 스피커 잔향이
     * 사용자 발화로 둔갑하지 않게.
     *
     * '말하는 중'은 iOS·웹처럼 내려오는 소리를 직접 잰 값이다(voice.speech). 발화를 요청하는
     * 순간(보내기·첫 마디) expectSoon 으로 미리 열어 두므로, 소리가 도착하기 전 잔향도 막는다.
     * 문턱만 올릴 뿐 막지는 않으므로 크게 말하면 끼어들 수 있다.
     */
    LaunchedEffect(gateRunning) {
        if (!gateRunning) return@LaunchedEffect
        MicLevel.drainPeak() // 앞 통화에서 남은 봉우리로 문이 열리지 않게 비운다.
        while (isActive) {
            voiceGate.step(
                peak = MicLevel.drainPeak(),
                now = System.nanoTime() / 1_000_000_000.0,
                characterSpeaking = voice.speech.isSpeaking,
            )
            if (!voiceGate.running) {
                gateRunning = false
                break
            }
            delay(VoiceGate.TICK_MS)
        }
    }

    fun send() {
        // 게스트는 여기까지다. 입력창을 미리 잠그지 않고 **보내는 순간** 막는다 — 잠가 두면
        // 무엇 때문에 못 쓰게 됐는지 모른 채 화면만 굳는다. 쓴 말을 보내려던 참에 이유를
        // 만나야 로그인이 그 자리에서 할 일이 된다(iOS sendMessage).
        if (!DokiSession.isMember && GuestCallGate.exhausted(gateContext)) {
            guestBlock = GuestCallBlock.Turns(GuestCallGate.limit)
            return
        }
        val text = draft.trim()
        // 판(callId)이 아직 없으면 보내지 않는다. 보내면 정산할 데 없는 대화가 쌓인다.
        if (!canSendCallTurn(text, callId, turnsExhausted, didConfess) || isSending || failedCallTurnId != null) return
        hideReplySuggestions()
        // 앞 턴(첫 마디 포함)이 아직 흐르는 중이면 정본으로 바로 마무리하고 새 턴을 연다.
        subtitles.beginTurn()
        subtitleTurnStart = callLog.size
        transcript.value = transcript.value + "${LocaleStore.text("나", "Me")}: $text"
        callLog += CallLine(fromMe = true, text = text)
        val transcriptBeforeReply = transcript.value
        callError = null
        if (!DokiSession.isMember) GuestCallGate.spend(gateContext)
        draft = ""
        callKeyboard?.hide()
        callFocus.clearFocus()
        // 넣지 않고 보낸 받아쓴 글이 다음 턴까지 남으면 헷갈린다.
        dictated = ""
        usedTurns += 1
        isSending = true
        hint = ""
        affinityPollJob?.cancel()
        sendJob = callScope.launch {
            try {
            // 끼어들기 — 하던 말을 끊는다. 새 질문을 던졌는데 지난 답이 계속 흐르면 겹친다.
            // 게이트웨이 대기열을 버리고(flush), 이미 내려온 꼬리는 받는 쪽 트랙을 꺼서 막는다
            // (iOS·웹 stopSpeech). 새 턴이 접수(accepted)되면 다시 켠다.
            voice.setRemoteMuted(true)
            voice.flush()
            /*
             * tts_client_id 는 **회선이 실제로 붙었을 때만** 넘긴다. 넘기면 서버가 mp3 를
             * 만들지 않고 WebRTC 로 바로 흘리므로, 회선이 죽어 있는데 넘기면 소리가 안 난다.
             */
            val ttsId = voice.clientId.takeIf { voice.isConnected }
            // 발화를 요청하는 건 이 앱이다. 소리가 오기 전부터 '곧 말한다'로 둔다.
            if (ttsId != null) voice.speech.expectSoon()
            // 감정 영상은 대답이 확정되는 즉시 고르러 보낸다(iOS·웹과 같은 시점). 서버가 영상을
            // 고른 즉시 URL을 상태에 넣고, 첫 프레임 전까지만 아래 idle 영상을 유지한다.
            var clipRequested = false
            fun requestClip(reply: String) {
                if (clipRequested || reply.isBlank()) return
                clipRequested = true
                callScope.launch {
                    repository.pickFollowupClip(
                        characterId = character.id,
                        replyText = reply,
                        userMessage = text,
                        stage = wornStage ?: stage?.index,
                    )?.takeIf { it.kind == "emotion" }?.let {
                        // 지금 화면에 쓸 영상이 정해지면 배경 다운로드를 중단하고 이 클립을 앞에 둔다.
                        CallMediaPrefetcher.prioritizeNow(prefetchContext, listOf(it.url), callIdleUrls)
                        actionClipMood = it.mood
                        actionClip = it.url
                    }
                }
            }
            val streamed = repository.streamChatTurn(
                characterId = character.id,
                message = text,
                ttsClientId = ttsId,
                observation = callCamera.observationForTurn(),
                asides = pendingAsides.toList().also { pendingAsides.clear() },
                onReplyReady = { reply ->
                    // 감정 영상은 자막을 다 흘리기 **전에** 고르러 보낸다 — 추론 시간이 말하는 시간 안에 묻힌다.
                    requestClip(reply)
                    callScope.launch {
                        if (creditExhausted) return@launch
                        transcript.value = transcriptBeforeReply + "${character.name}: $reply"
                        // 흐르던 자막을 끊지 않는다. 남은 글자를 다 흘린 뒤 정본과 다를 때만 맞춘다.
                        subtitles.commit(reply)
                    }
                },
                onDraftDelta = { delta ->
                    if (ttsId != null) voice.speech.expectSoon()
                    callScope.launch { if (!creditExhausted) subtitles.appendDraft(delta) }
                },
                onDraftReset = { callScope.launch { subtitles.clearDraft() } },
                onAccepted = { if (!creditExhausted) voice.setRemoteMuted(false) },
            ) { sentence ->
                // 초안을 안 주는 서버만 여기로 온다(초안이 보인 뒤의 sentence 는 저장소가 거른다).
                callScope.launch { if (!creditExhausted) subtitles.appendSentence(sentence) }
            }
            val failed = if (streamed.committed) null
                else IllegalStateException(streamed.failureCode ?: "INCOMPLETE_RESPONSE")
            if (streamed.creditShort || streamed.failureCode == "CALL_CREDIT_CONSENT_REQUIRED") {
                // 크레딧이 떨어져 서버가 턴을 받지 않았다. 턴·게스트 횟수는 돌려주고 쓴 글은 입력창에 되살린다.
                usedTurns = (usedTurns - 1).coerceAtLeast(0)
                if (!DokiSession.isMember) GuestCallGate.refund(gateContext)
                if (draft.isBlank()) draft = text
                enterCreditExhausted()
                if (streamed.failureCode == "CALL_CREDIT_CONSENT_REQUIRED") recheckCredit()
            } else if (failed != null) {
                Log.w("doki.call", "대화 턴 실패", failed)
                hint = callTurnFailureHint(streamed.failureCode, streamed.terminalFailure, streamed.opened)
                callError = hint
                failedCallTurnId = streamed.turnId.takeUnless { streamed.terminalFailure }
                // 확정되지 않은 초안·문장은 지운다. 상태 확인으로 정본을 받으면 그때 새로 흘린다.
                subtitles.clearDraft()
                // A transport failure after acceptance cannot prove that the server refunded a turn.
                if (!streamed.opened || streamed.terminalFailure) {
                    usedTurns = (usedTurns - 1).coerceAtLeast(0)
                    if (!DokiSession.isMember) GuestCallGate.refund(gateContext)
                    if (draft.isBlank()) draft = text
                }
            } else if (streamed.committed) {
                beginReplySuggestions(streamed.turnId)
                followTurnAffinity(streamed.turnNo)
            }
            } catch (cancelled: kotlinx.coroutines.CancellationException) { throw cancelled }
            catch (_: Exception) {
                hint = LocaleStore.text("응답을 받지 못했어요. 연결을 확인하고 다시 시도해 주세요.",
                    "Couldn't get a response. Check your connection and try again.")
                callError = hint
            } finally {
                isSending = false
                // 접수 전에 끊겼어도 소리는 되살린다. 안 그러면 이 통화가 통째로 무음이 된다.
                // 크레딧이 떨어져 끊은 턴은 막을 걷을 때(recheckCredit) 되살린다.
                if (!creditExhausted) voice.setRemoteMuted(false)
            }
        }
    }

    /*
     * 확정된 받아쓰기를 자동으로 보낸다(iOS `autoSendDictation`). 판단은 [decideDictation].
     *
     * 보낼 때는 **기존 전송 경로(send)를 그대로 탄다.** 게스트 한도·턴 한도·여자친구 규칙·
     * 감정 영상 고르기가 자판으로 칠 때와 똑같이 걸려야 한다. 보내기가 막히면(대답을 받는 중
     * 등) 글은 입력창에 남는다 — iOS 도 입력창에 넣고 sendMessage 를 부른다.
     */
    fun autoSendDictation() {
        when (val action = decideDictation(dictated, voiceGate.lastSpeechWasLongEnough(), draft)) {
            DictationAction.Ignore -> Unit
            // 반쯤 쓴 문장이 제멋대로 나가면 안 된다 — 뒤에 붙여만 둔다.
            is DictationAction.Append -> {
                draft = action.draft
                dictated = ""
            }
            is DictationAction.Send -> {
                dictated = ""
                draft = action.text
                send()
            }
        }
    }

    // 콜백은 한 번 걸고 오래 산다. 그 사이 화면이 다시 그려지면 send 가 붙든 값(턴 한도 등)이
    // 낡으므로, 늘 최신 판의 함수를 부르게 한다.
    val autoSendLatest by rememberUpdatedState(::autoSendDictation)
    DisposableEffect(voice) {
        voice.onTranscript = { said, isFinal, review ->
            // 자라는 중이든 확정이든 같은 자리에 쓴다. 입력창은 건드리지 않는다 —
            // 손으로 치던 글이 인식 결과에 덮이면 안 된다.
            if (isFinal || said.isNotEmpty()) dictated = said
            if (isFinal) {
                isDictating = false
                if (review) {
                    // 소음/머뭇거림 의심 결과는 입력창에 남겨 사용자가 고친 뒤 보낸다.
                    if (dictated.isNotBlank()) {
                        draft = listOf(draft.trim(), dictated.trim()).filter { it.isNotEmpty() }.joinToString(" ")
                        dictated = ""
                    }
                } else {
                    // 최종 자막이 도착하면 즉시 기존 메시지 전송 경로로 넘긴다(iOS 와 같다).
                    autoSendLatest()
                }
            }
        }
        voice.onTranscriptError = { message ->
            // 계속 열고 닫으며 실패 요청을 반복하지 않는다. 다음 통화에서 다시 시작하게 하고,
            // 원인은 화면에 분명히 보여 준다.
            voiceGate.stop()
            gateRunning = false
            isDictating = false
            dictated = ""
            transcriptError = message
        }
        onDispose {
            voice.onTranscript = null
            voice.onTranscriptError = null
            voiceGate.stop()
            gateRunning = false
            // 마이크를 켠 채 나가면 다음 통화가 그 상태로 시작한다. 나가는 길이라 받아쓸
            // 이유도 없으므로 구간을 닫는다.
            if (isDictating) voice.setDictating(false)
            isDictating = false
            dictated = ""
        }
    }

    /*
     * 기기 뒤로가기는 화면의 뒤로 버튼과 **같은 길**을 탄다.
     *
     * 앱 전체의 뒤로가기는 통화를 탭 화면으로 바로 돌려보내서, 확인도 없이 회선(voice)이
     * 열린 채 남고 판도 닫히지 않았다(abandonCall 누락). 여기서 먼저 받아 버튼과 똑같이 처리한다.
     *   - 판정 중: 무시한다. 결과가 곧 뜬다.
     *   - 결과를 본 뒤: 결과 화면의 닫기와 같다.
     *   - 통화 중: 고백했으면 바로 나가고, 미션 통화는 판을 열어 둔 채 나간다(이어하기).
     */
    /*
     * 판정 없이 나간다(iOS `leaveWithoutSettling`). 판이 열려 있으면 abandon 으로 닫는다 —
     * 나간 판을 정산하면 나눈 이야기가 모자라 늘 실패가 되는데, 사용자는 "그만한다"고 했지
     * "졌다"고 하지 않았다.
     */
    fun leaveWithoutSettling() {
        callId?.let { id -> callScope.launch { repository.abandonCall(id) } }
        onBack()
    }

    /*
     * 뒤로(화면 버튼·기기 뒤로가기 공통). 미션 통화는 판을 닫지 않고 나간다 — 다시 들어오면 이어진다.
     * 여자친구 통화는 도전권이 아니라 그냥 전화라서 바로 끊는다(iOS headerBar).
     */
    fun requestLeave() {
        when {
            didConfess -> onBack()
            girlfriendCall -> leaveWithoutSettling()
            // 미션 통화는 나가도 판을 닫지 않는다 — 다시 들어오면 이어서 하고, 새로 하려면 단계
            // 화면의 "처음부터 다시"를 고른다(웹 `callApi.leave`). 잃는 게 없으니 묻지 않는다.
            else -> {
                callId?.let(repository::leaveCall)
                onBack()
            }
        }
    }

    BackHandler {
        val result = outcome
        when {
            finishing -> Unit
            // 게스트 벽이 떠 있으면 그 화면의 '돌아가기'와 같다.
            guestBlock != null -> { guestBlock = null; onBack() }
            result != null -> when {
                result.missionCleared && result.settled -> onResultClose(result.stage)
                result.settled -> onFailedResultClose()
                else -> onBack()
            }
            else -> requestLeave()
        }
    }
    // 대화상자를 별도 컴포지션으로 분리해 통화 화면의 DEX 메서드 크기를 줄인다.
    @Composable
    fun CallDialogs() {
    // 마이크 버튼을 눌렀는데 권한이 없다(iOS showMicrophoneSettings).
    if (showMicrophoneSettings) {
        AlertDialog(
            onDismissRequest = { showMicrophoneSettings = false },
            title = { Text(t("마이크 접근이 꺼져 있어요", "Microphone access is off")) },
            text = { Text(t("설정에서 마이크 접근을 허용하면 음성으로 대화할 수 있어요.", "Allow microphone access in Settings to speak.")) },
            confirmButton = {
                Button(onClick = {
                    showMicrophoneSettings = false
                    openAppSettings(gateContext)
                }) { Text(t("설정으로 이동", "Open Settings")) }
            },
            dismissButton = { OutlinedButton(onClick = { showMicrophoneSettings = false }) { Text(t("취소", "Cancel")) } },
        )
    }
    transcriptError?.let { message ->
        AlertDialog(
            onDismissRequest = { transcriptError = null },
            title = { Text(t("오류", "Error")) },
            text = { Text(message) },
            confirmButton = { Button(onClick = { transcriptError = null }) { Text(t("확인", "OK")) } },
        )
    }
    if (showGuestConfessPrompt) {
        AlertDialog(
            onDismissRequest = { showGuestConfessPrompt = false },
            title = { Text(t("로그인하고 고백할까요?", "Sign in to confess?")) },
            text = {
                Text(t(
                    "고백은 결과가 남는 일이라 계정이 필요해요.\n로그인하면 지금 이 자리에서 이어서 할 수 있어요.",
                    "Confessing leaves a result, so it needs an account.\nSign in to pick up right where you left off.",
                ))
            },
            confirmButton = {
                // 게스트 세션을 접으면 앱이 로그인 화면으로 돌아간다.
                Button(onClick = {
                    showGuestConfessPrompt = false
                    onLogin()
                }) { Text(t("로그인하러 가기", "Sign in")) }
            },
            dismissButton = { OutlinedButton(onClick = { showGuestConfessPrompt = false }) { Text(t("나중에", "Later")) } },
        )
    }
    voiceLanguageBlock?.takeIf { outcome == null }?.let { block ->
        CallLanguageDialog(
            characterName = character.name,
            block = block,
            onSwitch = { code ->
                voiceLanguageBlock = null
                // 계정 언어까지 저장한 뒤에 판을 다시 연다.
                val saved = switchCallLanguage(gateContext, repository, callScope, code)
                callScope.launch {
                    saved.join()
                    callStartAttempt += 1
                }
            },
            onLeave = {
                voiceLanguageBlock = null
                onBack()
            },
        )
    }
    callConsentPrice?.takeIf { outcome == null }?.let { price ->
        AlertDialog(
            onDismissRequest = {},
            title = { Text(t("크레딧으로 통화를 계속할까요?", "Continue with credits?")) },
            // 단가는 {price} 자리로 넣는다 — 원문이 열쇠라 값이 박히면 서버 문구표(ui.copy)와 번역이 못 찾는다.
            text = { Text(t("지금 사용할 수 있는 무료 통화 시간이 없습니다. 동의하면 이 통화를 종료할 때까지 1분마다 {price}크레딧이 사용됩니다. 통화를 끝내면 추가 차감되지 않습니다.", "No free call time is currently available. Continuing uses {price} credits per minute until you end this call. Ending stops further charges.").replace("{price}", price.toString())) },
            confirmButton = { TextButton(onClick = {
                callConsentPrice = null
                if (callId == null) { acceptedCallCreditPrice = price; callStartAttempt++ }
                else recheckCredit(price)
            }) { Text(t("동의하고 계속", "Agree and continue")) } },
            dismissButton = { TextButton(onClick = { callConsentPrice = null; requestLeave() }) { Text(t("통화 끝내기", "End call")) } },
        )
    }
    callStartCreditShort?.takeIf { outcome == null && !showCallTopUp }?.let {
        CallStartCreditDialog(
            canTopUp = StorePolicy.canTopUp,
            onTopUp = { showCallTopUp = true },
            onLeave = {
                callStartCreditShort = null
                onBack()
            },
        )
    }
    if (showCallTopUp && StorePolicy.canTopUp) {
        var topUpMemberId by remember { mutableStateOf<Int?>(null) }
        LaunchedEffect(Unit) { topUpMemberId = repository.loadMemberProfile()?.id }
        com.dokilabs.android.billing.CreditTopUpSheet(
            repository = repository,
            memberId = topUpMemberId,
            onGranted = {
                showCallTopUp = false
                // 통화 시작이 막혔던 것이면 판을 다시 열고, 통화 중 소진이면 tick 으로 이용권을 다시 산다.
                if (callStartCreditShort != null) {
                    callStartCreditShort = null
                    callStartAttempt += 1
                } else if (creditExhausted) {
                    recheckCredit()
                }
            },
            onDismiss = { showCallTopUp = false },
        )
    }
    if (callStartFailed && outcome == null) {
        AlertDialog(
            // 고르지 않고 닫으면 보내기가 막힌 채 남는다. 둘 중 하나를 고르게 한다.
            onDismissRequest = {},
            title = { Text(t("통화를 시작하지 못했어요", "Couldn't start the call")) },
            text = { Text(t("연결 상태를 확인하고 다시 시도해 주세요.", "Check your connection and try again.")) },
            confirmButton = {
                Button(onClick = {
                    callStartFailed = false
                    callStartAttempt += 1
                }) { Text(t("다시 시도", "Retry")) }
            },
            dismissButton = {
                // 판이 열리지 않았으니 닫을 판도 없다. 회선만 접고 나간다.
                OutlinedButton(onClick = {
                    callStartFailed = false
                    onBack()
                }) { Text(t("나가기", "Leave")) }
            },
        )
    }
    if (confirmConfess) {
        AlertDialog(
            onDismissRequest = { if (!turnsExhausted) confirmConfess = false },
            title = { Text(t("지금 고백할까요?", "Confess now?")) },
            text = { Text(t("고백하면 이번 통화가 끝나고 결과가 정해져요.", "Confessing ends this call and determines the result.")) },
            confirmButton = {
                Button(onClick = {
                    confirmConfess = false
                    didConfess = true
                    finishing = true
                    callScope.launch {
                        /*
                         * 판정은 서버가 한다. 앱이 보내는 mission_cleared 는 "고백했다"는
                         * 사실일 뿐이고, 돌아온 값이 정본이다 — 나눈 이야기가 모자라면
                         * 고백해도 실패로 온다.
                         */
                        val id = callId
                        val ended = if (id != null) repository.endCall(id, missionCleared = true) else null
                        // 서버가 판정하지 않았으면(판이 없거나 망 오류) 성공이라고 말하지 않는다.
                        // 예전에는 여기서 앱이 "성공"을 지어냈다 — 서버 기록과 어긋나는 거짓이었다.
                        outcome = confessionOutcome(ended, stage?.index ?: 0)
                        finishing = false
                    }
                }) {
                    Text(t("고백하기", "Confess"))
                }
            },
            dismissButton = {
                if (!turnsExhausted) {
                    OutlinedButton(onClick = { confirmConfess = false }) { Text(t("조금 더", "Not yet")) }
                }
            },
        )
    }
    if (showWrapUpConfirm) {
        AlertDialog(
            onDismissRequest = {},
            title = { Text(when (callLocale) { "ko-KR" -> "마지막으로 고백할까요?"; "ja-JP" -> "最後に告白しますか？"; "hi-IN" -> "अपने दिल की बात कहने के लिए तैयार हैं?"; "es-ES" -> "¿Todo listo para confesarte?"; else -> "Ready to confess?" }) },
            text = { Text(when (callLocale) { "ko-KR" -> "${maxTurns}번의 대화를 모두 사용했어요.\n이제 마음을 전해 보세요."; "ja-JP" -> "${maxTurns}回の会話をすべて使いました。\n今こそ気持ちを伝えましょう。"; "hi-IN" -> "आपने बातचीत के सभी ${maxTurns} मौके इस्तेमाल कर लिए हैं।\nअब अपने दिल की बात कहें।"; "es-ES" -> "Usaste los ${maxTurns} turnos.\nAhora dile lo que sientes."; else -> "You've used all ${maxTurns} turns.\nNow tell her how you feel." }) },
            confirmButton = {
                Button(onClick = {
                    showWrapUpConfirm = false
                    didConfess = true
                    finishing = true
                    callScope.launch {
                        val id = callId
                        val ended = if (id != null) repository.endCall(id, missionCleared = true) else null
                        outcome = confessionOutcome(ended, stage?.index ?: 0)
                        finishing = false
                    }
                }) { Text(t("고백하기", "Confess")) }
            },
        )
    }
    if (showActions) {
        CallActionSheet(
            // 불러올 때 이미 걸렀지만, 서버 설정이 그 뒤에 바뀌었을 수 있어 시트를 열 때 한 번 더 거른다.
            actions = actions.filter { StorePolicy.allows(it) },
            girlfriendLocked = actionsGirlfriendLocked,
            partner = character.partner,
            selectedCategory = selectedActionCategory,
            onCategoryChange = { selectedActionCategory = it },
            onDismiss = { showActions = false },
            onPick = { action ->
                showActions = false
                if (!action.locked && action.videoUrl != null) {
                    // 선택된 프레임에 오버레이 플레이어부터 시작한다. 시트 애니메이션을
                    // 기다리던 고정 350ms 지연은 영상 전환과 무관하므로 제거한다.
                    actionClipMood = null
                    actionClip = action.videoUrl
                    val selectedUrl = action.videoUrl
                    callScope.launch {
                        CallMediaPrefetcher.prioritizeNow(prefetchContext, listOf(selectedUrl), callIdleUrls)
                    }
                    callLog += CallLine(fromMe = true, text = action.label)
                } else {
                    // 성인·유료 잠금 사유는 그 정책이 켜졌을 때만 말한다(iOS handleActionTap). 꺼져 있으면 목록에서
                    // 이미 빠지고(StorePolicy), 그래도 넘어오면 사유를 말하지 않는다 — 성인 인증·구매로 보내는 길이 없다.
                    val adult = StorePolicy.adultContentEnabled
                    val reason = action.lockReason
                    when {
                        // 여자친구 전에는 특별행동이 모두 잠긴다(서버 lock_reason). 구매로 열 수 없다.
                        reason == com.dokilabs.android.data.GIRLFRIEND_REQUIRED_REASON -> actionAccessMessage =
                            PartnerLabels.specialActionsLocked(character.partner)
                        // 본인인증 전 — 앱 안 본인인증(KCP) 화면을 바로 연다. 인증 진입점이 꺼져 있으면 이용 불가만 알린다.
                        adult && reason == "identity_verification_required" ->
                            if (!DokiSession.isMember) actionAccessMessage = LocaleStore.text("로그인하고 본인인증한 뒤 이용할 수 있어요.", "Sign in and verify your identity to use this.")
                            else if (RemoteConfig.current.identityVerificationEnabled) openIdentityVerification(gateContext)
                            else actionAccessMessage = LocaleStore.text("이 콘텐츠는 앱에서 이용할 수 없어요.", "This content isn't available in the app.")
                        adult && reason == com.dokilabs.android.data.ContentLock.SELF_DECLARATION ->
                            if (!DokiSession.isMember) actionAccessMessage = LocaleStore.text("로그인한 뒤 이용할 수 있어요.", "Sign in to continue.")
                            else openIdentityVerification(gateContext)
                        adult && reason == "adult_required" -> actionAccessMessage = LocaleStore.text("이 행동은 이용할 수 없어요.", "This action isn't available.")
                        reason == "purchase_required" && StorePolicy.sellsDigitalGoods -> pendingActionPurchase = action
                        else -> actionAccessMessage = LocaleStore.text("이 특별행동을 지금 열 수 없습니다. 잠시 후 다시 시도해 주세요.", "This special action can't be opened right now. Please try again shortly.")
                    }
                }
            },
        )
    }
    pendingActionPurchase?.takeIf { StorePolicy.sellsDigitalGoods }?.let { pending ->
        AlertDialog(
            onDismissRequest = { if (!purchasingAction) pendingActionPurchase = null },
            title = { Text(LocaleStore.text("특별행동 영구 해금", "Unlock special action permanently")) },
            text = { Text(LocaleStore.text("{n} 크레딧을 사용해요. 한 번 해금하면 다시 차감되지 않아요.", "Uses {n} credits. Once unlocked, you won't be charged again.").replace("{n}", (pending.creditPrice ?: 0).toString())) },
            confirmButton = {
                Button(
                    enabled = !purchasingAction,
                    onClick = {
                        if (purchasingAction) return@Button
                        purchasingAction = true
                        callScope.launch {
                            runCatching { repository.purchaseCallAction(character.id, pending) }
                                .onSuccess { unlocked ->
                                    actions = actions.map { if (it.assetRef == unlocked.assetRef) unlocked else it }
                                    pendingActionPurchase = null
                                    actionClipMood = null
                                    actionClip = unlocked.videoUrl
                                    unlocked.videoUrl?.let { selectedUrl ->
                                        callScope.launch {
                                            CallMediaPrefetcher.prioritizeNow(prefetchContext, listOf(selectedUrl), callIdleUrls)
                                        }
                                    }
                                    callLog += CallLine(fromMe = true, text = unlocked.label)
                                }
                                .onFailure { error ->
                                    pendingActionPurchase = null
                                    val raw = error.message.orEmpty()
                                    val adult = StorePolicy.adultContentEnabled
                                    if ("INSUFFICIENT_CREDIT" in raw && StorePolicy.canTopUp) {
                                        actionCreditShort = true
                                        return@onFailure
                                    }
                                    actionAccessMessage = when {
                                        "GIRLFRIEND_REQUIRED" in raw -> PartnerLabels.specialActionsLocked(character.partner)
                                        adult && "ADULT_SELF_DECLARATION_REQUIRED" in raw -> {
                                            openIdentityVerification(gateContext)
                                            null
                                        }
                                        adult && "IDENTITY_VERIFICATION_REQUIRED" in raw && RemoteConfig.current.identityVerificationEnabled -> {
                                            openIdentityVerification(gateContext)
                                            null
                                        }
                                        adult && "IDENTITY_VERIFICATION_REQUIRED" in raw -> LocaleStore.text("이 콘텐츠는 앱에서 이용할 수 없어요.", "This content isn't available in the app.")
                                        adult && "ADULT_REQUIRED" in raw -> LocaleStore.text("이 행동은 이용할 수 없어요.", "This action isn't available.")
                                        // 충전할 곳이 없으면 충전하라고 보내지 않는다(열려 있으면 위에서 충전 안내로 갔다).
                                        "INSUFFICIENT_CREDIT" in raw -> LocaleStore.text("크레딧이 부족해요.", "Not enough credits.")
                                        else -> LocaleStore.text("특별행동을 해금하지 못했습니다. 잠시 후 다시 시도해 주세요.", "Couldn't unlock the special action. Please try again shortly.")
                                    }
                                }
                            purchasingAction = false
                        }
                    },
                ) { Text(if (purchasingAction) LocaleStore.text("처리 중…", "Processing…") else LocaleStore.text("해금하기", "Unlock")) }
            },
            dismissButton = {
                OutlinedButton(
                    enabled = !purchasingAction,
                    onClick = { pendingActionPurchase = null },
                ) { Text(LocaleStore.text("취소", "Cancel")) }
            },
        )
    }
    if (showCallReport) {
        ReportDialog(
            onDismiss = { showCallReport = false },
            onComplete = { showCallReport = false; callReportDone = true },
            submit = { reason, detail ->
                val transcript = callLog.takeLast(12).joinToString("\n") { (if (it.fromMe) "나: " else "${character.name}: ") + it.text }
                repository.reportCallUtterance(character.id, callLog.lastOrNull { !it.fromMe }?.text, transcript, reason, detail)
            },
        )
    }
    if (callReportDone) {
        AlertDialog(
            onDismissRequest = { callReportDone = false },
            text = { Text(t("신고가 접수되었습니다. 검토 후 조치할게요.", "Your report was received. We'll review it.")) },
            confirmButton = { Button(onClick = { callReportDone = false }) { Text(t("확인", "OK")) } },
        )
    }
    if (actionCreditShort) {
        AlertDialog(
            onDismissRequest = { actionCreditShort = false },
            title = { Text(LocaleStore.text("크레딧이 부족해요", "Not enough credits")) },
            text = { Text(LocaleStore.text("충전한 뒤 다시 해금해 주세요.", "Top up, then unlock it again.")) },
            confirmButton = {
                Button(onClick = { actionCreditShort = false; showActionTopUp = true }) {
                    Text(LocaleStore.text("크레딧 충전하기", "Top up credits"))
                }
            },
            dismissButton = {
                OutlinedButton(onClick = { actionCreditShort = false }) { Text(LocaleStore.text("나중에", "Later")) }
            },
        )
    }
    if (showActionTopUp && StorePolicy.canTopUp) {
        // 결제 계정 표시(obfuscatedAccountId)에 회원 id 를 싣는다. 못 받으면 없이 간다.
        var topUpMemberId by remember { mutableStateOf<Int?>(null) }
        LaunchedEffect(Unit) { topUpMemberId = repository.loadMemberProfile()?.id }
        com.dokilabs.android.billing.CreditTopUpSheet(
            repository = repository,
            memberId = topUpMemberId,
            onGranted = {},
            onDismiss = { showActionTopUp = false },
        )
    }
    actionAccessMessage?.let { message ->
        AlertDialog(
            onDismissRequest = { actionAccessMessage = null },
            title = { Text(LocaleStore.text("특별행동 안내", "About special actions")) },
            text = { Text(message) },
            confirmButton = { Button(onClick = { actionAccessMessage = null }) { Text(LocaleStore.text("확인", "OK")) } },
        )
    }
    if (showWardrobe) {
        WardrobeSheet(
            wardrobe = wardrobe,
            current = wornStage ?: stage?.index ?: character.stage,
            fallbackImage = character.imageUrl,
            onDismiss = { showWardrobe = false },
            onPick = { index ->
                showWardrobe = false
                wornStage = index
            },
        )
    }
    if (showTranscript) {
        AlertDialog(
            onDismissRequest = { showTranscript = false },
            title = { Text(LocaleStore.text("통화 기록", "Call transcript")) },
            text = { Text(transcript.value.ifEmpty { listOf(LocaleStore.text("아직 주고받은 메시지가 없어요.", "No messages yet.")) }.joinToString("\n\n")) },
            confirmButton = { Button(onClick = { showTranscript = false }) { Text(LocaleStore.text("닫기", "Close")) } },
        )
    }

    }
    CallDialogs()

    // 결과·마무리·게스트 벽이 뜨면 카메라를 놓는다(iOS 와 같다).
    LaunchedEffect(outcome != null, finishing, guestBlock != null) {
        if (outcome != null || finishing || guestBlock != null) callCamera.stop()
    }
    CallCameraDialogs(callCamera)

    Box(Modifier.fillMaxSize().background(Color.Black)) {
        // 대기 영상 첫 프레임 전 포스터. 단계(갈아입었으면 그 단계) 그림이다 — 프로필 사진을 깔면
        // 영상이 뜨기 전 잠깐 다른 옷·배경의 얼굴이 번쩍인다. 그림을 모르면 검게 둔다.
        StagePoster(wornStage?.let { wardrobe[it]?.photoUrl } ?: stagePoster, Modifier.fillMaxSize())
        ResourceVideo(
            uri = callIdleUrls.firstOrNull(),
            playlist = callIdleUrls,
            hideUntilFirstFrame = true,
            modifier = Modifier.fillMaxSize(),
            isPlaying = !actionFrameReady && outcome == null,
            isMuted = actionClip != null,
            playbackSpeed = callVideoRate ?: 1f,
        )
        actionClip?.let { selected ->
            ResourceVideo(
                uri = selected,
                modifier = Modifier.fillMaxSize(),
                isMuted = false,
                repeat = false,
                playbackSpeed = callVideoRate ?: 1.4f,
                hideUntilFirstFrame = true,
                onFirstFrame = { if (actionClip == selected) actionFrameReady = true },
                onEnded = {
                    if (actionClip == selected) {
                        actionClip = null
                        // 좋은 클립 뒤엔 좋은 idle, 나쁜 클립 뒤엔 나쁜 idle 로 잇는다(iOS 와 같다).
                        actionClipMood?.let { mood = it }
                        actionClipMood = null
                    }
                },
                onError = { if (actionClip == selected) actionClip = null },
            )
        }
        // 행동 영상 첫 프레임 전에도 가운데 로딩을 띄우지 않는다(대표 지시 2026-10-21). 그동안 아래 대기 영상이
        // 그대로 돌고(hideUntilFirstFrame), 첫 프레임이 오는 순간 행동 영상으로 바뀐다.
        // 헤더 가독성용 그라데이션만. 하단은 덮지 않는다(iOS 와 같다).
        Box(
            Modifier
                .fillMaxSize()
                .background(
                    Brush.verticalGradient(
                        colors = listOf(Color.Black.copy(alpha = 0.45f), Color.Transparent),
                        startY = 0f,
                        endY = 900f,
                    ),
                ),
        )

        // 게스트 체험 끝. 통화 화면 위를 덮는다(iOS guestWall).
        guestBlock?.let { block ->
            GuestCallWall(
                block = block,
                onLogin = onLogin,
                onBack = {
                    guestBlock = null
                    onBack()
                },
            )
            return@Box
        }

        // 고백하면 판정이 돌고, 끝나면 이 층이 통화를 덮는다 (iOS resultCard).
        // 뒤에서 대기 영상이 계속 돌면 아직 통화 중인 줄 알고 기다리게 된다.
        outcome?.let { result ->
            val fallbackStages = StaticData.stagesFor(character)
            CallResultOverlay(
                outcome = result,
                characterName = character.name,
                characterImageUrl = character.imageUrl,
                partner = character.partner,
                completedStage = stage?.index ?: result.stage,
                // 성공하면 다음 단계가 열린다. 마지막 단계였으면 없다.
                nextStage = nextRelationshipStage(stage?.index ?: 0, stageCatalog?.stages, fallbackStages),
                onNextStage = { next -> onStageCleared(stage?.index ?: result.stage, next, result.stage) },
                onRetry = { stage?.let { again -> voice.close(); onRetryStage(again) } },
                canRetry = stage != null,
                onProfile = {
                    voice.close()
                    onProfile()
                },
                onClose = {
                    when {
                        result.missionCleared && result.settled -> onResultClose(result.stage)
                        result.settled -> onFailedResultClose()
                        else -> onBack()
                    }
                },
            )
            return@Box
        }
        if (finishing) {
            Box(
                Modifier.fillMaxSize().background(Color.Black.copy(alpha = 0.72f)),
                contentAlignment = Alignment.Center,
            ) {
                Column(horizontalAlignment = Alignment.CenterHorizontally) {
                    CircularProgressIndicator(color = DokiColors.RomancePink)
                    Text(
                        LocaleStore.text("결과를 확인하는 중…", "Checking the result…"),
                        color = Color.White,
                        fontSize = 14.sp,
                        fontWeight = FontWeight.SemiBold,
                        modifier = Modifier.padding(top = 14.dp),
                    )
                }
            }
            return@Box
        }

        /* ------------------------------ 헤더 ------------------------------ */
        Box(
            Modifier.onGloballyPositioned { headerBottomPx = it.boundsInParent().bottom }
                .fillMaxWidth().statusBarsPadding().padding(horizontal = 10.dp, vertical = 4.dp),
        ) {
            Row(Modifier.fillMaxWidth(), verticalAlignment = Alignment.CenterVertically) {
                Box(
                    Modifier
                        .size(34.dp)
                        .clip(CircleShape)
                        .background(Color.White.copy(alpha = 0.18f))
                        .clickable { requestLeave() },
                    contentAlignment = Alignment.Center,
                ) {
                    Icon(Icons.Default.ArrowBack, t("뒤로", "Back"), tint = Color.White, modifier = Modifier.size(17.dp))
                }
                Spacer(Modifier.width(8.dp))
                // 신고 — 통화를 나가지 않고 AI 의 말을 신고한다(Play 생성형 AI 정책).
                Box(
                    Modifier
                        .size(34.dp)
                        .clip(CircleShape)
                        .background(Color.White.copy(alpha = 0.18f))
                        .clickable { showCallReport = true },
                    contentAlignment = Alignment.Center,
                ) {
                    Icon(Icons.Default.Flag, t("신고하기", "Report"), tint = Color.White, modifier = Modifier.size(17.dp))
                }
                Spacer(Modifier.weight(1f))
                // 여자친구가 되면 고백할 일이 없다. 비활성으로 남겨 두면 '눌러야 하는데 안 눌리는
                // 것'으로 읽히므로 아예 지운다(iOS 와 같다).
                // 고백하기. 누를 수 없을 때는 잠그는 대신 흐리게 둬서 "아직"임을 보인다.
                if (!girlfriendCall) Row(
                    Modifier
                        .height(34.dp)
                        .clip(CircleShape)
                        .background(
                            if (canConfess) {
                                Brush.horizontalGradient(
                                    listOf(DokiColors.RomancePink, Color(0xFFFF736B)),
                                )
                            } else {
                                SolidColor(Color.White.copy(alpha = 0.22f))
                            },
                        )
                        .clickable(enabled = canConfess) {
                            // 게스트에게 고백은 결과 판정까지 가는 길이라 열어 줄 수 없다. 대신
                            // 잠그지 않는다 — 눌러 봐야 무엇이 가입 너머에 있는지 알게 된다(iOS).
                            when {
                                !DokiSession.isMember -> showGuestConfessPrompt = true
                                turnsExhausted -> showWrapUpConfirm = true
                                else -> confirmConfess = true
                            }
                        }
                        .padding(horizontal = if (canConfess) 14.dp else 11.dp),
                    verticalAlignment = Alignment.CenterVertically,
                ) {
                    Icon(Icons.Default.Favorite, null, tint = Color.White, modifier = Modifier.size(12.dp))
                    Spacer(Modifier.width(5.dp))
                    Text(t("고백하기", "Confess"), color = Color.White, fontSize = 12.sp, fontWeight = FontWeight.Bold)
                }
            }
            // 단계 표기는 **화면 정중앙**. 양옆 버튼 폭과 무관해야 해서 오버레이로 얹는다.
            // 여자친구는 이미 단계도 미션도 끝난 얘기라 이름만 남긴다(iOS stageIndicator).
            if (girlfriendCall) Column(
                Modifier.align(Alignment.Center).widthIn(max = 200.dp),
                horizontalAlignment = Alignment.CenterHorizontally,
            ) {
                Text(
                    character.name,
                    color = Color.White,
                    fontSize = 17.sp,
                    fontWeight = FontWeight.Bold,
                    maxLines = 1,
                    overflow = TextOverflow.Ellipsis,
                )
            } else Column(
                Modifier
                    .align(Alignment.Center)
                    .widthIn(max = 180.dp)
                    .clip(RoundedCornerShape(12.dp))
                    .background(Color.Black.copy(alpha = 0.35f))
                    .padding(horizontal = 10.dp, vertical = 4.dp),
                horizontalAlignment = Alignment.CenterHorizontally,
                verticalArrangement = Arrangement.spacedBy(2.dp),
            ) {
                Box(
                    Modifier
                        .height(26.dp)
                        .clip(CircleShape)
                        .background(Color.Black.copy(alpha = 0.4f))
                        .border(1.dp, Color.White.copy(alpha = 0.15f), CircleShape)
                        .padding(horizontal = 11.dp),
                    contentAlignment = Alignment.Center,
                ) {
                    Text(
                        // iOS CallMission.stageBadgeText — 단계 '이름'이 아니라 번호다.
                        stage?.index?.let { LocaleStore.text("스테이지 {n}", "Stage {n}").replace("{n}", it.toString()) } ?: t("영상통화", "Video call"),
                        color = Color.White,
                        fontSize = 13.sp,
                        fontWeight = FontWeight.Bold,
                        maxLines = 1,
                    )
                }
                Text(
                    "$usedTurns/${maxTurns}",
                    // 세 마디 남으면 색으로 알린다(iOS warmOrange).
                    color = if (remainingTurns <= 3) Color(0xFFFF8C52) else Color.White,
                    fontSize = 13.sp,
                    fontWeight = FontWeight.Black,
                )
                // 호감도 게이지는 여기서 뺐다 — 얼굴을 가릴 때가 있어 따로 끌어 옮기는 층(CallAffinityMeterLayer)에 둔다.
                // 통화 중에는 단계 번호와 턴 수만 남긴다. 관계 단계 문구는 진입 전 화면에서
                // 이미 보여 주므로 여기까지 반복하면 영상 위 헤더만 불필요하게 커진다 (iOS 와 같다).
            }
        }

        // 내 카메라 화면. 거울처럼 보인다(PreviewView 가 전면 카메라를 뒤집는다).
        CallCameraSelfView(
            callCamera,
            Modifier.align(Alignment.TopEnd).statusBarsPadding().padding(top = 52.dp, end = 12.dp),
        )

        // 호감도 게이지. 얼굴을 가릴 수 있어 사용자가 끌어 옮긴다(헤더와 아래 묶음 사이에서만).
        if (!girlfriendCall && !isGirlfriend(character)) {
            CallAffinityMeterLayer(topLimitPx = headerBottomPx, bottomLimitPx = bottomChromeTopPx) { modifier ->
                CallAffinityMeter(usedTurns, affinity, affinityDelta, modifier)
            }
        }

        /* ------------------------------ 하단 ------------------------------ */
        Column(
            Modifier
                .onGloballyPositioned { bottomChromeTopPx = it.boundsInParent().top }
                .align(Alignment.BottomCenter)
                .fillMaxWidth()
                .navigationBarsPadding()
                // 키보드가 뜨면 자막·입력줄 묶음만 그 위로 올라간다. 영상은 움직이지 않는다.
                // navigationBarsPadding 이 먼저 먹은 만큼은 빼고 더한다(겹치지 않는다).
                .imePadding()
                .padding(bottom = 8.dp),
            horizontalAlignment = Alignment.CenterHorizontally,
        ) {
            AnimatedVisibility(showChatLog) {
                val canExpand = callLog.size > 1
                Column(
                    Modifier.fillMaxWidth().padding(horizontal = 16.dp, vertical = 8.dp),
                    horizontalAlignment = Alignment.CenterHorizontally,
                    verticalArrangement = Arrangement.spacedBy(2.dp),
                ) {
                    // 펼침 손잡이. 나눈 말이 둘 이상일 때만 낸다 — 펼쳐도 같은 한 줄이면 헛손질이다.
                    if (canExpand) {
                        Box(
                            Modifier
                                .width(44.dp).height(32.dp)
                                .clickable { logExpanded = !logExpanded },
                            contentAlignment = Alignment.Center,
                        ) {
                            Box(
                                Modifier
                                    .width(26.dp).height(16.dp)
                                    .clip(CircleShape)
                                    .background(Color.Black.copy(alpha = 0.48f)),
                                contentAlignment = Alignment.Center,
                            ) {
                                Icon(
                                    if (logExpanded) Icons.Default.KeyboardArrowDown else Icons.Default.KeyboardArrowUp,
                                    if (logExpanded) LocaleStore.text("이번 턴 대화 접기", "Collapse this turn") else LocaleStore.text("이번 턴 대화 펼치기", "Expand this turn"),
                                    tint = Color.White.copy(alpha = 0.9f),
                                    modifier = Modifier.size(13.dp),
                                )
                            }
                        }
                    }

                    if (logExpanded && canExpand) {
                        val listState = rememberLazyListState()
                        // 새 말이 붙으면 맨 아래로 따라간다.
                        LaunchedEffect(callLog.size) {
                            if (callLog.isNotEmpty()) listState.animateScrollToItem(callLog.size - 1)
                        }
                        LazyColumn(
                            state = listState,
                            modifier = Modifier
                                .fillMaxWidth()
                                // 다 펼쳐도 얼굴을 덮지 않게 상한을 둔다(iOS 232pt).
                                .heightIn(max = 232.dp),
                            verticalArrangement = Arrangement.spacedBy(7.dp),
                        ) {
                            items(callLog) { line -> CallSubtitleBubble(line, character.name) }
                        }
                    } else {
                        // 흐르는 중인 문장이 있으면 그것을, 없으면 이번 턴의 마지막 문장을 띄운다.
                        // 펼친 기록(위)은 끝난 문장만 보여 준다 — 거기까지 타자기로 움직이면 읽기 어렵다.
                        val latest = provisionalSubtitle?.let { CallLine(fromMe = false, text = it, id = -1L) }
                            ?: callLog.drop(subtitleTurnStart).lastOrNull { !it.fromMe }
                        if (latest != null) {
                            Box(Modifier.clickable(enabled = canExpand) { logExpanded = true }) {
                                CallSubtitleBubble(latest, character.name)
                            }
                        } else if (hint.isNotBlank()) {
                            // 아직 한 마디도 안 나눴을 때만 안내를 띄운다.
                            Text(
                                hint,
                                color = Color.White,
                                fontSize = 14.sp,
                                fontWeight = FontWeight.SemiBold,
                                textAlign = TextAlign.Center,
                                modifier = Modifier
                                    .clip(RoundedCornerShape(14.dp))
                                    .background(Color.Black.copy(alpha = 0.5f))
                                    .padding(horizontal = 14.dp, vertical = 11.dp),
                            )
                        }
                    }
                }
            }
            // 판이 선 뒤에만 띄운다(iOS 는 callID 가 있을 때만 그린다).
            if (callId != null) {
                Row(
                    Modifier.fillMaxWidth().padding(horizontal = 16.dp).padding(bottom = 8.dp),
                    horizontalArrangement = Arrangement.spacedBy(8.dp),
                ) {
                    MicStatusPill(muted = micMuted, dictating = isDictating)
                    CallCameraToggle(callCamera)
                }
            }
            if (micDiagnostics) MicDiagnosticsLine(voice, voiceGate)
            callError?.let { error ->
                Text(error, color = Color.White, fontSize = 13.sp,
                    modifier = Modifier.fillMaxWidth().background(Color.Black.copy(alpha = 0.65f))
                        .padding(horizontal = 16.dp, vertical = 8.dp))
            }
            failedCallTurnId?.let { pendingTurn ->
                TextButton(enabled = !isSending, onClick = {
                    isSending = true
                    callScope.launch {
                        try {
                            val recovered = repository.recoverChatTurn(character.id, pendingTurn)
                            if (recovered.terminalFailure) {
                                failedCallTurnId = null
                                usedTurns = (usedTurns - 1).coerceAtLeast(0)
                                if (!DokiSession.isMember) GuestCallGate.refund(gateContext)
                            } else if (recovered.committed) {
                                failedCallTurnId = null
                                hint = ""
                                callError = null
                                recovered.reply?.let { answer ->
                                    transcript.value = transcript.value + "${character.name}: $answer"
                                    callScope.launch { subtitles.presentCanonical(answer) }
                                }
                                beginReplySuggestions(pendingTurn)
                                followTurnAffinity(recovered.turnNo)
                            }
                        } catch (cancelled: kotlinx.coroutines.CancellationException) { throw cancelled }
                        catch (_: Exception) {
                            hint = LocaleStore.text("응답을 받지 못했어요. 연결을 확인하고 다시 시도해 주세요.",
                                "Couldn't get a response. Check your connection and try again.")
                            callError = hint
                        } finally { isSending = false }
                    }
                }) { Text(LocaleStore.text("대화 상태 확인", "Check conversation status")) }
            }
            ReplySuggestionBar(
                items = replySuggestions,
                loading = repliesLoading,
                onRetry = replyTurnId?.let { turn -> { beginReplySuggestions(turn) } },
                dark = true,
                onSelect = { draft = it },
            )
            Row(
                Modifier.fillMaxWidth().padding(horizontal = 16.dp),
                verticalAlignment = Alignment.Bottom,
            ) {
                // 버튼 사이 간격은 접히는 묶음 안에 둔다 — 밖에 두면 접힌 뒤에도 빈 틈이 남는다.
                AnimatedVisibility(
                    visible = !callInputFocused,
                    enter = expandHorizontally(tween(180)) + fadeIn(tween(180)),
                    exit = shrinkHorizontally(tween(180)) + fadeOut(tween(180)),
                ) {
                Row(
                    Modifier.padding(end = 8.dp),
                    verticalAlignment = Alignment.Bottom,
                    horizontalArrangement = Arrangement.spacedBy(8.dp),
                ) {
                CallRoundButton(
                    icon = Icons.Default.ClosedCaption,
                    label = LocaleStore.text("자막", "Subtitles"),
                    active = showChatLog,
                    activeBackground = Color.White.copy(alpha = 0.15f),
                    idleBackground = Color.White.copy(alpha = 0.06f),
                    onClick = { showChatLog = !showChatLog },
                )
                /*
                 * 마이크 음소거. **받아쓰기 시작 버튼이 아니다** — 구간을 여닫는 것은 판정기(VoiceGate)가
                 * 하고, 이 버튼은 그 판정기를 통째로 껐다 켠다. 분홍이면 듣는 중, 회색 빗금이면 꺼둔 것.
                 */
                val micScale by animateFloatAsState(if (isDictating) 1.06f else 1f, label = "micDictating")
                CallRoundButton(
                    icon = if (micMuted) Icons.Default.MicOff else Icons.Default.Mic,
                    label = if (micMuted) t("마이크 켜기", "Turn mic on") else t("마이크 끄기", "Turn mic off"),
                    active = !micMuted,
                    activeBackground = DokiColors.RomancePink,
                    idleBackground = Color.White.copy(alpha = 0.15f),
                    idleIconAlpha = 1f,
                    enabled = !turnsExhausted,
                    modifier = Modifier.graphicsLayer { scaleX = micScale; scaleY = micScale },
                    onClick = {
                        when {
                            !micPermissionGranted() -> showMicrophoneSettings = true
                            // 권한 없이 연 회선에는 마이크 트랙이 없다. 붙이려면 재협상이 필요해
                            // 이번 통화에서는 켤 수 없다 — 아무 반응 없이 두면 고장으로 읽힌다.
                            !voice.hasMicrophone -> transcriptError = t(
                                "다음 통화부터 음성으로 대화할 수 있어요.",
                                "Voice input will be available from your next call.",
                            )
                            else -> {
                                if (micMuted) startVoiceGate()
                                val next = !micMuted
                                voiceGate.setMuted(next)
                                micMuted = next
                            }
                        }
                    },
                )
                CallRoundButton(
                    icon = Icons.Default.AutoAwesome,
                    label = LocaleStore.text("행동", "Actions"),
                    active = false,
                    activeBackground = Color.White.copy(alpha = 0.15f),
                    idleBackground = Color.White.copy(alpha = 0.15f),
                    onClick = { showActions = true },
                )
                // 갈아입기 — 여자친구이고 고를 게 둘 이상일 때만. 세트가 하나뿐인
                // 캐릭터에게 버튼만 띄우면 눌렀을 때 바꿀 것이 없어 고장으로 읽힌다.
                if (isGirlfriend(character) && wardrobe.values.count { it.unlocked } > 1) {
                    CallRoundButton(
                        icon = Icons.Default.Checkroom,
                        label = LocaleStore.text("갈아입기", "Change outfit"),
                        active = false,
                        activeBackground = Color.White.copy(alpha = 0.15f),
                        idleBackground = Color.White.copy(alpha = 0.15f),
                        onClick = { showWardrobe = true },
                    )
                }
                }
                }
                BasicTextField(
                    value = draft,
                    onValueChange = { draft = it },
                    enabled = !turnsExhausted && !creditExhausted,
                    textStyle = LocalTextStyle.current.copy(color = Color.White, fontSize = 14.sp),
                    cursorBrush = SolidColor(Color.White),
                    maxLines = 5,
                    modifier = Modifier
                        .weight(1f)
                        .onFocusChanged {
                            // 일부 기기(삼성 등)는 화면에 들어올 때 바꾼 adjustResize 가 키보드를 띄울 때
                            // 반영되지 않아 adjustPan 으로 창 전체를 밀어 올린다. 키보드가 뜨기 직전에 한 번 더 건다.
                            if (it.isFocused) {
                                (callWindowView.context as? Activity)?.window?.let { window ->
                                    window.setSoftInputMode(
                                        window.attributes.softInputMode and
                                            android.view.WindowManager.LayoutParams.SOFT_INPUT_MASK_ADJUST.inv() or
                                            android.view.WindowManager.LayoutParams.SOFT_INPUT_ADJUST_RESIZE,
                                    )
                                }
                            }
                            callInputFocused = it.isFocused
                        }
                        .heightIn(min = 44.dp)
                        .clip(RoundedCornerShape(22.dp))
                        .background(Color.Black.copy(alpha = if (turnsExhausted) 0.35f else 0.6f))
                        .border(1.dp, Color.White.copy(alpha = 0.25f), RoundedCornerShape(22.dp))
                        .padding(horizontal = 16.dp, vertical = 12.dp),
                    decorationBox = { inner ->
                        if (draft.isEmpty()) {
                            Text(
                                // 턴을 다 쓰면 왜 못 쓰는지를 자리표시자가 대신 말한다.
                                if (turnsExhausted) LocaleStore.text("{n}턴을 모두 썼어요 · 고백만 남았어요", "All {n} turns used · Only the confession is left").replace("{n}", maxTurns.toString())
                                else LocaleStore.text("메시지 입력...", "Type a message..."),
                                color = Color.White.copy(alpha = 0.5f),
                                fontSize = 14.sp,
                                maxLines = 1,
                            )
                        }
                        inner()
                    },
                )
                Box(
                    Modifier
                        .padding(start = 8.dp)
                        .size(44.dp)
                        .clip(CircleShape)
                        .background(if (canSend) DokiColors.RomancePink else Color.White.copy(alpha = 0.2f))
                        .clickable(enabled = canSend) { send() },
                    contentAlignment = Alignment.Center,
                ) {
                    Icon(Icons.Default.ArrowUpward, LocaleStore.text("전송", "Send"), tint = Color.White, modifier = Modifier.size(16.dp))
                }
            }
        }
        // 크레딧 소진 막. 입력줄까지 덮어 손이 닿지 않게 맨 위에 얹는다.
        if (creditExhausted) {
            CallCreditExhaustedOverlay(
                canTopUp = StorePolicy.canTopUp,
                busy = creditRechecking,
                message = creditRecheckMessage,
                onTopUp = { showCallTopUp = true },
                onRetry = { recheckCredit() },
                onEndCall = { leaveWithoutSettling() },
            )
        }
    }
}

private fun initialMicrophoneMuted(context: android.content.Context): Boolean =
    ContextCompat.checkSelfPermission(context, android.Manifest.permission.RECORD_AUDIO) !=
        android.content.pm.PackageManager.PERMISSION_GRANTED

private fun callTurnFailureHint(code: String?, terminal: Boolean, opened: Boolean): String = when {
    code == "PROVIDER_REQUEST_REJECTED" -> LocaleStore.text(
        "답변을 만들지 못했어요. 잠시 후 다시 시도해 주세요.",
        "Couldn't create a reply. Please try again later.",
    )
    terminal || !opened -> LocaleStore.text(
        "응답을 받지 못했어요. 연결을 확인하고 다시 시도해 주세요.",
        "Couldn't get a response. Check your connection and try again.",
    )
    else -> LocaleStore.text(
        "응답을 완료하지 못했어요. 같은 대화의 상태를 다시 확인해 주세요.",
        "Couldn't finish the response. Check this conversation's status again.",
    )
}

/** 이 앱의 시스템 설정 화면(권한을 켜는 곳)을 연다. iOS `UIApplication.openSettingsURLString`. */
/**
 * 권한 안내를 띄워도 되는 화면. 서비스를 시작할 때 한 번 묻도록 **로그인 화면에서도** 띄운다.
 * 통화 중(모닝콜로 바로 들어온 경우)에는 통화를 가리지 않고 끝난 뒤에 띄운다.
 */
private fun permissionNoticeAllowed(screen: AppScreen): Boolean = when (screen) {
    is AppScreen.CallConnecting,
    is AppScreen.VideoCall -> false
    else -> true
}

internal fun openAppSettings(context: android.content.Context) {
    runCatching {
        context.startActivity(
            Intent(android.provider.Settings.ACTION_APPLICATION_DETAILS_SETTINGS, Uri.fromParts("package", context.packageName, null))
                .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK),
        )
    }
}

/**
 * 마이크 상태 한 줄(iOS `microphoneStatus`).
 *
 * 마이크 버튼의 색만으로는 음소거인지, 자동 감지가 켜져 있는지 알기 어렵다. 통화 회선이 선
 * 뒤에는 현재 상태를 한 줄로 함께 보여 준다.
 */
@Composable
private fun MicStatusPill(muted: Boolean, dictating: Boolean) {
    val tint by animateColorAsState(
        if (muted) Color.White.copy(alpha = 0.62f) else DokiColors.RomancePink,
        tween(160),
        label = "micStatusTint",
    )
    val stroke by animateColorAsState(
        if (muted) Color.White.copy(alpha = 0.14f) else DokiColors.RomancePink.copy(alpha = 0.45f),
        tween(160),
        label = "micStatusStroke",
    )
    Row(
        Modifier
            .height(30.dp)
            .clip(CircleShape)
            .background(Color.Black.copy(alpha = 0.5f))
            .border(1.dp, stroke, CircleShape)
            .padding(horizontal = 11.dp),
        verticalAlignment = Alignment.CenterVertically,
        horizontalArrangement = Arrangement.spacedBy(6.dp),
    ) {
        Icon(
            when {
                muted -> Icons.Default.MicOff
                dictating -> Icons.Default.GraphicEq
                else -> Icons.Default.Mic
            },
            null,
            tint = tint,
            modifier = Modifier.size(11.dp),
        )
        Text(
            when {
                muted -> LocaleStore.text("마이크 꺼짐", "Mic off")
                dictating -> LocaleStore.text("음성 인식 중", "Listening")
                else -> LocaleStore.text("마이크 켜짐 · 자동 감지", "Mic on · Auto-detect")
            },
            color = tint,
            fontSize = 12.sp,
            fontWeight = FontWeight.SemiBold,
            maxLines = 1,
        )
    }
}

/** 통화 화면 호감도 게이지(점수·막대·이번 턴 변화). 자리는 [CallAffinityMeterLayer] 가 정한다. */
@Composable
private fun CallAffinityMeter(usedTurns: Int, affinity: AffinityUpdate?, affinityDelta: Int?, modifier: Modifier = Modifier) {
    fun t(ko: String, en: String) = LocaleStore.text(ko, en)
    val hidden = com.dokilabs.android.data.AffinityLabels.isHidden(usedTurns, affinity?.turnNo ?: 0)
    val current = if (hidden) null else affinity
    val progress = current?.let {
        (it.score.toFloat() / it.target.coerceAtLeast(1)).coerceIn(0f, 1f)
    } ?: 0f
    Column(
        modifier
            .width(150.dp)
            .clip(RoundedCornerShape(9.dp))
            .background(Color.Black.copy(alpha = 0.42f))
            .padding(horizontal = 9.dp, vertical = 5.dp),
        verticalArrangement = Arrangement.spacedBy(3.dp),
    ) {
        Row(verticalAlignment = Alignment.CenterVertically) {
            Icon(
                Icons.Default.Favorite,
                null,
                tint = DokiColors.RomancePink,
                modifier = Modifier.size(10.dp),
            )
            Spacer(Modifier.width(4.dp))
            Text(t("호감도", "Affinity"), color = Color.White.copy(alpha = 0.72f), fontSize = 9.sp)
            Spacer(Modifier.weight(1f))
            if (hidden) {
                Text(t("아직 비밀", "Still a secret"), color = Color.White.copy(alpha = 0.72f), fontSize = 9.sp)
            } else if (current != null) {
                Text("${current.score}", color = Color.White, fontSize = 11.sp, fontWeight = FontWeight.Black)
                Text(LocaleStore.text(" / {n}점", " / {n} pts").replace("{n}", current.target.toString()), color = Color.White.copy(alpha = 0.58f), fontSize = 9.sp)
            } else {
                Text(LocaleStore.text("대화 후 반영", "Updates after you talk"), color = Color.White.copy(alpha = 0.58f), fontSize = 9.sp)
            }
        }
        if (!hidden) {
            Box(
                Modifier.fillMaxWidth().height(18.dp),
                contentAlignment = Alignment.CenterStart,
            ) {
                Box(
                    Modifier.fillMaxWidth().height(2.dp)
                        .clip(CircleShape)
                        .background(Color.White.copy(alpha = 0.25f)),
                )
                Box(
                    Modifier.fillMaxWidth(progress).height(2.dp)
                        .clip(CircleShape)
                        .background(DokiColors.RomancePink),
                )
                Icon(
                    Icons.Default.Favorite,
                    null,
                    tint = Color.White,
                    modifier = Modifier.align(Alignment.CenterEnd).offset(x = 4.dp).size(11.dp),
                )
                Box(
                    Modifier
                        .offset(x = 114.dp * progress)
                        .size(18.dp)
                        .clip(CircleShape)
                        .background(Color.Black.copy(alpha = 0.9f))
                        .border(1.dp, Color.White.copy(alpha = 0.3f), CircleShape),
                    contentAlignment = Alignment.Center,
                ) {
                    Icon(
                        Icons.Default.Favorite,
                        null,
                        tint = DokiColors.RomancePink,
                        modifier = Modifier.size(8.dp),
                    )
                }
            }
        }
        if (!hidden) affinityDelta?.let { delta ->
            Text(
                affinityDeltaLabel(delta, current?.topCategory),
                color = if (delta < 0) Color.White.copy(alpha = 0.72f) else DokiColors.RomancePink,
                fontSize = 9.sp,
                fontWeight = FontWeight.Bold,
                modifier = Modifier.align(Alignment.End),
            )
        }
    }
}

private const val CALL_UI_PREFS = "dokilabs_call_ui"
private const val AFFINITY_METER_X = "affinity_meter_x"
private const val AFFINITY_METER_Y = "affinity_meter_y"

/**
 * 끌어 옮기는 호감도 게이지 층. 2026-10-21
 *
 * 헤더 가운데 붙어 있던 게이지가 캐릭터 얼굴을 가릴 때가 있었다. 터치 슬롭을 넘게 끌어야 움직이고,
 * 헤더 아래·아래 묶음(자막·입력줄) 위·화면 좌우 안쪽으로 가둔다. 놓으면 그 빈 칸 안의 비율(0…1)로
 * 기기에 남긴다 — 화면 크기가 달라도 같은 곳에 서고, 다음 통화에서도 사용자가 둔 자리에 선다.
 * 기본은 헤더 바로 아래 가운데. 층 자체는 터치를 받지 않고 게이지만 받는다.
 */
@Composable
private fun CallAffinityMeterLayer(
    topLimitPx: Float,
    bottomLimitPx: Float,
    meter: @Composable (Modifier) -> Unit,
) {
    val context = LocalContext.current
    val prefs = remember { context.getSharedPreferences(CALL_UI_PREFS, android.content.Context.MODE_PRIVATE) }
    var fractionX by remember { mutableFloatStateOf(prefs.getFloat(AFFINITY_METER_X, 0.5f)) }
    var fractionY by remember { mutableFloatStateOf(prefs.getFloat(AFFINITY_METER_Y, 0f)) }
    var meterSize by remember { mutableStateOf(androidx.compose.ui.unit.IntSize.Zero) }
    var dragging by remember { mutableStateOf<Offset?>(null) }
    val marginPx = with(androidx.compose.ui.platform.LocalDensity.current) { 8.dp.toPx() }
    androidx.compose.foundation.layout.BoxWithConstraints(Modifier.fillMaxSize()) {
        val width = constraints.maxWidth.toFloat()
        val height = constraints.maxHeight.toFloat()
        val minX = marginPx
        val maxX = (width - marginPx - meterSize.width).coerceAtLeast(minX)
        val minY = topLimitPx + marginPx
        val bottom = if (bottomLimitPx > 0f) bottomLimitPx else height
        val maxY = (bottom - marginPx - meterSize.height).coerceAtLeast(minY)
        fun clamp(point: Offset) = Offset(point.x.coerceIn(minX, maxX), point.y.coerceIn(minY, maxY))
        val resting = Offset(minX + (maxX - minX) * fractionX, minY + (maxY - minY) * fractionY)
        val position = clamp(dragging ?: resting)
        // pointerInput 은 경계가 바뀔 때만 다시 서므로, 끌기 시작점은 늘 지금 자리를 읽는다.
        val latestPosition by rememberUpdatedState(position)
        meter(
            Modifier
                .offset { androidx.compose.ui.unit.IntOffset(position.x.roundToInt(), position.y.roundToInt()) }
                .onSizeChanged { meterSize = it }
                .pointerInput(minX, maxX, minY, maxY) {
                    detectDragGestures(
                        onDragStart = { dragging = latestPosition },
                        onDrag = { change, amount ->
                            change.consume()
                            dragging = clamp((dragging ?: latestPosition) + amount)
                        },
                        onDragEnd = {
                            dragging?.let { end ->
                                fractionX = if (maxX > minX) (end.x - minX) / (maxX - minX) else 0.5f
                                fractionY = if (maxY > minY) (end.y - minY) / (maxY - minY) else 0f
                                prefs.edit().putFloat(AFFINITY_METER_X, fractionX).putFloat(AFFINITY_METER_Y, fractionY).apply()
                            }
                            dragging = null
                        },
                        onDragCancel = { dragging = null },
                    )
                },
        )
    }
}

private fun affinityDeltaLabel(delta: Int, category: String?): String =
    com.dokilabs.android.data.AffinityLabels.deltaLabel(delta, category)

/**
 * 통화 중에 세트(단계)를 갈아입는 시트. iOS `WardrobeSheet` 이식.
 *
 * 단계마다 의상·장소가 통째로 다르다. **사진 한 장으로 고른다** — 글자는 두지 않는다.
 * "썸타는 중" 같은 이름은 지금 뭘 고르는지 설명해 주지 못하고, 눈으로 보면 바로 아는
 * 것을 말로 덮을 뿐이다. 영상이 아니라 사진인 이유는 디코더다 — 카드 여러 장이 동시에
 * 뜨는 자리라 영상을 틀면 통화 영상과 다툰다.
 */
@OptIn(ExperimentalMaterial3Api::class)
@Composable
private fun WardrobeSheet(
    wardrobe: Map<Int, DokiRepository.StageArtwork>,
    current: Int?,
    fallbackImage: String?,
    onDismiss: () -> Unit,
    onPick: (Int) -> Unit,
) {
    val entries = remember(wardrobe) { wardrobe.entries.sortedBy { it.key } }
    val cardWidth = 132.dp
    val cardHeight = 212.dp
    val sidePadding = ((LocalConfiguration.current.screenWidthDp.dp - cardWidth) / 2).coerceAtLeast(0.dp)
    val listState = rememberLazyListState(
        initialFirstVisibleItemIndex = entries.indexOfFirst { it.key == current }.coerceAtLeast(0),
    )
    ModalBottomSheet(onDismissRequest = onDismiss, containerColor = Color(0xFF1A1A1A)) {
        // 제목도 두지 않는다. 사진만 늘어놓으면 무엇을 하는 자리인지 바로 보인다.
        LazyRow(
            state = listState,
            flingBehavior = androidx.compose.foundation.gestures.snapping.rememberSnapFlingBehavior(listState),
            horizontalArrangement = Arrangement.spacedBy(12.dp),
            contentPadding = PaddingValues(horizontal = sidePadding),
            modifier = Modifier.fillMaxWidth().padding(top = 18.dp, bottom = 32.dp).height(cardHeight + 12.dp),
        ) {
            itemsIndexed(entries, key = { _, e -> e.key }) { i, entry ->
                val option = entry.value
                val isCurrent = entry.key == current
                // 가운데를 벗어난 카드는 물러나 있게 해 초점을 하나로 묶는다.
                val focus by remember {
                    derivedStateOf {
                        val info = listState.layoutInfo.visibleItemsInfo.firstOrNull { it.index == i }
                            ?: return@derivedStateOf 0f
                        val viewportCenter = (listState.layoutInfo.viewportStartOffset + listState.layoutInfo.viewportEndOffset) / 2f
                        val itemCenter = info.offset + info.size / 2f
                        (1f - (kotlin.math.abs(viewportCenter - itemCenter) / info.size)).coerceIn(0f, 1f)
                    }
                }
                Box(
                    Modifier
                        .size(cardWidth, cardHeight)
                        .graphicsLayer {
                            val scale = 0.88f + 0.12f * focus
                            scaleX = scale; scaleY = scale
                            alpha = 0.55f + 0.45f * focus
                        }
                        .clip(RoundedCornerShape(18.dp))
                        .border(
                            if (isCurrent) 2.dp else 1.dp,
                            if (isCurrent) DokiColors.RomancePink else Color.White.copy(alpha = 0.18f),
                            RoundedCornerShape(18.dp),
                        )
                        // 지금 입고 있는 걸 다시 고르면 아무 일도 없다. 잠긴 카드는 눕힌다 —
                        // 감추지 않는 이유는 "다음에 열린다"가 보이는 편이 낫기 때문이다.
                        .clickable(enabled = !isCurrent && option.unlocked) { onPick(entry.key) },
                ) {
                    DokiImage(option.photoUrl ?: fallbackImage, null, ContentScale.Crop, Modifier.fillMaxSize().alpha(if (option.unlocked) 1f else 0.5f))
                    if (!option.unlocked) {
                        Box(Modifier.fillMaxSize().background(Color.Black.copy(alpha = 0.45f)), contentAlignment = Alignment.Center) {
                            Icon(Icons.Default.Lock, null, tint = Color.White.copy(alpha = 0.9f), modifier = Modifier.size(22.dp))
                        }
                    }
                }
            }
        }
    }
}

/**
 * 통화 중 행동 고르기. iOS `actionSheet` 이식 — 네 구역 탭과 좌우 스와이프가
 * 같은 pager 상태를 공유한다.
 *
 * 카드에 **영상을 틀지 않는다.** 행동이 캐릭터당 17개고 칸마다 플레이어를 붙이면
 * 통화 화면이 이미 물고 있는 것까지 스무 개가 넘는 디코더가 동시에 열린다. 어차피
 * 블러가 걸려 움직임은 보이지도 않으므로 이름과 설명만으로 족하다.
 *
 * 버튼은 등록된 행동이 없어도 항상 있다 — 그래서 빈 상태를 시트 안에서 안내한다.
 */
@OptIn(ExperimentalMaterial3Api::class)
@Composable
private fun CallActionSheet(
    actions: List<CallActionItem>,
    /**
     * 여자친구 전이라 목록 전체가 잠겼다(서버 `locked_reason: "girlfriend_required"`).
     * 탭·스와이프는 열린 때와 같고, 구역마다 그 목록 위에 큰 자물쇠를 덮는다.
     */
    girlfriendLocked: Boolean = false,
    /** 잠금 문구의 호칭("여자친구가 되면 열려요"/"남자친구가 되면 열려요"). */
    partner: Partner = Partner.Girlfriend,
    /** 고른 탭의 분류 id. */
    selectedCategory: String?,
    onCategoryChange: (String) -> Unit,
    onDismiss: () -> Unit,
    onPick: (CallActionItem) -> Unit,
) {
    // 탭 이름·순서는 서버 설정(`action.categories`). 탭에 없는 분류의 행동은 첫 탭에 넣는다.
    val categories = RemoteConfig.current.actionCategories
    val language = LocaleStore.language()
    fun tabOf(action: CallActionItem): Int = CallActionCategory.tabIndexOf(action.category, categories)
    val initialPage = (selectedCategory?.let { CallActionCategory.tabIndexOf(it, categories) }
        ?: actions.firstOrNull()?.let(::tabOf) ?: 0)
        .coerceIn(0, categories.lastIndex)
    val pagerState = rememberPagerState(initialPage = initialPage, pageCount = { categories.size })
    val notifyCategory by rememberUpdatedState(onCategoryChange)
    LaunchedEffect(pagerState) {
        snapshotFlow { pagerState.currentPage }.collect { notifyCategory(categories[it].id) }
    }
    val scope = rememberCoroutineScope()

    ModalBottomSheet(
        onDismissRequest = onDismiss,
        sheetState = rememberModalBottomSheetState(skipPartiallyExpanded = true),
        containerColor = Color(0xFF16181D),
    ) {
        Column(Modifier.fillMaxWidth().fillMaxHeight(0.92f)) {
        Row(
            Modifier.fillMaxWidth().padding(start = 20.dp, end = 12.dp, top = 4.dp, bottom = 5.dp),
            verticalAlignment = Alignment.CenterVertically,
        ) {
            Column(Modifier.weight(1f), verticalArrangement = Arrangement.spacedBy(3.dp)) {
                Text(LocaleStore.text("특별 행동", "Special actions"), color = Color.White, fontSize = 20.sp, fontWeight = FontWeight.Bold)
                Text(LocaleStore.text("보고 싶은 순간을 골라보세요", "Pick a moment you want to see"), color = Color.White.copy(alpha = 0.45f), fontSize = 11.sp)
            }
            IconButton(onClick = onDismiss) {
                Icon(Icons.Default.Close, LocaleStore.text("특별 행동 닫기", "Close special actions"), tint = Color.White.copy(alpha = 0.8f))
            }
        }
        Row(
                Modifier.fillMaxWidth().height(49.dp)
                    .border(
                        width = 1.dp,
                        color = Color.White.copy(alpha = 0.06f),
                        shape = RoundedCornerShape(0.dp),
                    )
            ) {
                categories.forEachIndexed { index, category ->
                    Column(
                        Modifier.weight(1f).fillMaxHeight()
                            .clickable { scope.launch { pagerState.animateScrollToPage(index) } },
                        horizontalAlignment = Alignment.CenterHorizontally,
                        verticalArrangement = Arrangement.Bottom,
                    ) {
                        Text(
                            category.title(language),
                            color = Color.White.copy(alpha = if (pagerState.currentPage == index) 1f else 0.4f),
                            fontSize = 13.sp,
                            fontWeight = FontWeight.Bold,
                            textAlign = TextAlign.Center, maxLines = 2,
                            modifier = Modifier.weight(1f).fillMaxWidth().padding(horizontal = 3.dp).wrapContentSize(Alignment.Center),
                        )
                        Box(
                            Modifier.width(28.dp).height(2.dp).clip(CircleShape)
                                .background(
                                    if (pagerState.currentPage == index) Color(0xFFA88CFF)
                                    else Color.Transparent,
                                ),
                        )
                    }
                }
            }
            HorizontalPager(
                state = pagerState,
                modifier = Modifier.fillMaxWidth().weight(1f),
            ) { page ->
                val category = categories[page]
                val categoryActions = actions.filter { tabOf(it) == page }
                Box(Modifier.fillMaxSize()) {
                if (categoryActions.isEmpty()) {
                    // 잠긴 빈 구역은 "준비 중" 대신 자물쇠만 보인다(아래에서 덮는다).
                    if (!girlfriendLocked) {
                    Column(
                        Modifier.fillMaxSize().padding(horizontal = 32.dp),
                        horizontalAlignment = Alignment.CenterHorizontally,
                        verticalArrangement = Arrangement.Center,
                    ) {
                        Box(
                            Modifier.size(58.dp).clip(CircleShape)
                                .background(Color.White.copy(alpha = 0.045f)),
                            contentAlignment = Alignment.Center,
                        ) {
                            Icon(
                                if (category.id == "private") Icons.Default.Favorite else Icons.Default.TouchApp,
                                null,
                                tint = Color(0xFFB59CFF),
                                modifier = Modifier.size(24.dp),
                            )
                        }
                        Spacer(Modifier.height(12.dp))
                        Text(
                            LocaleStore.text("아직 준비 중이에요", "Coming soon"),
                            color = Color.White.copy(alpha = 0.78f),
                            fontSize = 14.sp,
                            fontWeight = FontWeight.SemiBold,
                        )
                        Spacer(Modifier.height(8.dp))
                        Text(
                            category.description(language),
                            color = Color.White.copy(alpha = 0.42f),
                            fontSize = 12.sp,
                            textAlign = TextAlign.Center,
                        )
                    }
                    }
                } else {
                    LazyVerticalGrid(
                        columns = GridCells.Fixed(2),
                        // 잠겼으면 목록은 흐리게 비치기만 한다. 위아래로도 넘기지 않는다.
                        modifier = Modifier.fillMaxSize()
                            .then(if (girlfriendLocked) Modifier.blur(6.dp).alpha(0.45f) else Modifier),
                        userScrollEnabled = !girlfriendLocked,
                        contentPadding = PaddingValues(start = 18.dp, top = 18.dp, end = 18.dp, bottom = 30.dp),
                        horizontalArrangement = Arrangement.spacedBy(12.dp),
                        verticalArrangement = Arrangement.spacedBy(15.dp),
                    ) {
                        item(span = { GridItemSpan(maxLineSpan) }) {
                            Text(
                                category.description(language),
                                color = Color.White.copy(alpha = 0.46f),
                                fontSize = 12.sp,
                                modifier = Modifier.padding(horizontal = 2.dp, vertical = 2.dp),
                            )
                        }
                        items(categoryActions, key = { it.id }) { action ->
                            CallActionPreviewCard(action, onClick = { onPick(action) })
                        }
                    }
                }
                // 구역 하나에 자물쇠 하나. 탭을 삼켜 아래 카드가 눌리지 않는다.
                if (girlfriendLocked) CallActionsSectionLock(partner = partner)
                }
            }
    }
    }
}

/** Match the iOS still-thumbnail cards without adding a video decoder per tile. */
@Composable
private fun CallActionPreviewCard(action: CallActionItem, onClick: () -> Unit) {
    Column(Modifier.fillMaxWidth().clickable(onClick = onClick), verticalArrangement = Arrangement.spacedBy(8.dp)) {
        Box(Modifier.fillMaxWidth().aspectRatio(1.35f).clip(RoundedCornerShape(17.dp))
            .background(Brush.verticalGradient(listOf(Color(0xFF45404E), Color(0xFF16131B))))
            .border(1.dp, Color.White.copy(alpha = 0.1f), RoundedCornerShape(17.dp))) {
            if (!action.videoUrl.isNullOrBlank()) {
                AsyncImage(
                    model = ImageRequest.Builder(LocalContext.current).data(action.videoUrl).build(),
                    contentDescription = null,
                    contentScale = ContentScale.Crop,
                    modifier = Modifier.fillMaxSize().then(if (action.locked) Modifier.blur(16.dp).graphicsLayer {
                        scaleX = 1.3f; scaleY = 1.3f
                    } else Modifier),
                )
            }
            Box(Modifier.fillMaxSize().background(Color.Black.copy(alpha = 0.18f)))
            /*
             * 2026-10-21 특별행동 규칙: 여자친구가 되면 애교·상호작용·매력은 잠금 없이 열리고(서버가 locked=false 로 준다),
             * 프라이빗만 한 편씩 산다. 그래서 가격표는 **아직 안 산 유료 항목**(purchase_required)에만 붙인다 —
             * 열린 항목에 "◆ N" 이 남으면 무료로 열린 것을 또 사야 하는 것처럼 읽힌다.
             * 판매할 때만 값을 매긴다(Play 결제가 없으면 가격 표시 자체를 두지 않는다).
             * 값은 행동별 가격(서버 credit_price), 없으면 서버 기본값(price.call_action_cost) — iOS priceFor 와 같다.
             */
            val forSale = action.locked && action.lockReason == "purchase_required"
            // 여자친구 전 잠금은 구역 전체 자물쇠가 이미 말한다. 카드마다 또 붙이지 않는다(구매·성인·본인인증 잠금은 그대로).
            if (action.locked && action.lockReason != com.dokilabs.android.data.GIRLFRIEND_REQUIRED_REASON) {
                Row(
                    Modifier.align(Alignment.BottomEnd).padding(8.dp)
                        .background(Color.Black.copy(alpha = 0.55f), CircleShape)
                        .border(1.dp, Color.White.copy(alpha = 0.25f), CircleShape)
                        .padding(horizontal = 9.dp, vertical = 4.dp),
                    verticalAlignment = Alignment.CenterVertically,
                ) {
                    Icon(Icons.Default.Lock, null, tint = Color.White, modifier = Modifier.size(11.dp))
                    val price = action.creditPrice ?: RemoteConfig.current.int("price.call_action_cost")
                    if (forSale && StorePolicy.sellsDigitalGoods && price != null) {
                        Spacer(Modifier.width(4.dp))
                        Text(LocaleStore.text("{n} 크레딧", "{n} credits").replace("{n}", price.toString()),
                            color = Color.White, fontSize = 12.sp, fontWeight = FontWeight.Bold)
                    }
                }
            }
        }
        Text(action.label, color = Color.White, fontSize = 13.sp, fontWeight = FontWeight.SemiBold,
            maxLines = 1, overflow = TextOverflow.Ellipsis, modifier = Modifier.padding(horizontal = 4.dp))
    }
}

/**
 * 통화 결과. iOS `resultCard` 이식.
 *
 * 성공은 무엇이 열렸는지, 실패는 **다음에 무엇을 하면 되는지**를 말한다 —
 * "다음에 또 해보세요"로 끝내면 배울 게 없다.
 */
/**
 * 게스트가 체험 분량을 다 썼을 때 덮는 화면. iOS `VideoCallView.guestWall`.
 *
 * 재시도 버튼을 주지 않는다. 눌러도 같은 벽이라 "고장났다"로 읽힌다 — 무엇을 하면
 * 이어서 할 수 있는지만 말한다.
 */
@Composable
private fun GuestCallWall(block: GuestCallBlock, onLogin: () -> Unit, onBack: () -> Unit) {
    fun t(ko: String, en: String) = LocaleStore.text(ko, en)
    val locale = LocaleStore.get(LocalContext.current)
    val title: String
    val body: String
    when (block) {
        is GuestCallBlock.Calls -> {
            title = t("체험 통화를 모두 썼어요", "You've used all trial calls")
            body = when (locale) {
                "ko-KR" -> "게스트는 ${block.limit}번까지 통화할 수 있어요.\n로그인하면 이어서 대화할 수 있어요."
                "ja-JP" -> "ゲストは${block.limit}回まで通話できます。\nログインすると続けて会話できます。"
                "hi-IN" -> "गेस्ट अधिकतम ${block.limit} कॉल कर सकते हैं।\nबात जारी रखने के लिए लॉग इन करें।"
                "es-ES" -> "Los invitados pueden hacer hasta ${block.limit} llamadas.\nInicia sesión para seguir hablando."
                else -> "Guests can make up to ${block.limit} calls.\nSign in to keep talking."
            }
        }
        is GuestCallBlock.Turns -> {
            title = t("여기까지가 체험이에요", "That's the end of the trial")
            body = t("로그인하면 이어서 대화하고 고백할 수 있어요.", "Sign in to keep talking and confess.")
        }
    }
    Box(Modifier.fillMaxSize().background(Color.Black.copy(alpha = 0.94f)), contentAlignment = Alignment.Center) {
        Column(
            Modifier.fillMaxWidth().padding(horizontal = 40.dp),
            horizontalAlignment = Alignment.CenterHorizontally,
        ) {
            Icon(Icons.Default.PersonAdd, null, tint = Color.White.copy(alpha = 0.5f), modifier = Modifier.padding(bottom = 18.dp).size(44.dp))
            Text(title, color = Color.White, fontSize = 20.sp, fontWeight = FontWeight.Bold, textAlign = TextAlign.Center)
            Text(
                body,
                color = Color.White.copy(alpha = 0.65f),
                fontSize = 14.sp,
                lineHeight = 20.sp,
                textAlign = TextAlign.Center,
                modifier = Modifier.padding(top = 14.dp),
            )
            Box(
                Modifier
                    .padding(top = 24.dp)
                    .fillMaxWidth()
                    .height(50.dp)
                    .clip(RoundedCornerShape(14.dp))
                    .background(DokiColors.AccentBlue)
                    .clickable(onClick = onLogin),
                contentAlignment = Alignment.Center,
            ) {
                Text(t("로그인", "Sign in"), color = Color.White, fontSize = 15.sp, fontWeight = FontWeight.Bold)
            }
            Text(
                t("돌아가기", "Go back"),
                color = Color.White.copy(alpha = 0.5f),
                fontSize = 15.sp,
                fontWeight = FontWeight.SemiBold,
                modifier = Modifier.padding(top = 4.dp).clickable(onClick = onBack).padding(14.dp),
            )
        }
    }
}

@Composable
private fun CallResultOverlay(
    outcome: CallOutcome,
    characterName: String,
    characterImageUrl: String?,
    completedStage: Int,
    nextStage: CallStage?,
    canRetry: Boolean,
    onNextStage: (CallStage) -> Unit,
    onRetry: () -> Unit,
    /** 실패했을 때 프로필로 보낸다 — "좋아하는 걸 알아보라"는 안내와 짝이다(iOS `onProfile`). */
    onProfile: () -> Unit,
    onClose: () -> Unit,
    /** 결과 문구의 호칭. 미리보기 화면은 넘기지 않는다. */
    partner: Partner = Partner.Girlfriend,
) {
    fun t(ko: String, en: String) = LocaleStore.text(ko, en)
    val success = outcome.missionCleared
    val unsettled = !outcome.settled
    var resultVisible by remember(outcome) { mutableStateOf(outcome.resultVideoUrl.isNullOrBlank()) }
    var showGirlfriendReveal by remember(outcome) { mutableStateOf(false) }
    val advanceReveal = remember(outcome) { Animatable(0f) }
    val cardReveal = remember(outcome) { Animatable(0f) }

    LaunchedEffect(resultVisible) {
        if (!resultVisible) return@LaunchedEffect
        cardReveal.snapTo(0f)
        cardReveal.animateTo(1f, spring(dampingRatio = 0.75f, stiffness = Spring.StiffnessMediumLow))
    }

    LaunchedEffect(resultVisible, success, unsettled, completedStage, nextStage) {
        if (!resultVisible || !success || unsettled) return@LaunchedEffect
        delay(1900)
        advanceReveal.animateTo(1f, tween(650, easing = FastOutSlowInEasing))
        delay(150)
        if (nextStage != null) onNextStage(nextStage) else showGirlfriendReveal = true
    }

    if (showGirlfriendReveal) {
        GirlfriendRevealAndroid(characterName, characterImageUrl, onClose, partner)
        return
    }

    Box(Modifier.fillMaxSize().background(Color.Black.copy(alpha = 0.88f))) {
        // 서버 결과 영상이 끝난 뒤에만 카드가 나타난다. 우하단에서 바로 볼 수도 있다.
        outcome.resultVideoUrl?.let {
            ResourceVideo(
                uri = it,
                modifier = Modifier.fillMaxSize(),
                isMuted = true,
                repeat = false,
                onEnded = { resultVisible = true },
                onError = { resultVisible = true },
            )
        }
        if (resultVisible) Box(Modifier.fillMaxSize().background(Color.Black.copy(alpha = 0.45f)))
        IconButton(
            onClick = onClose,
            modifier = Modifier.statusBarsPadding().padding(10.dp).size(38.dp).clip(CircleShape).background(Color.Black.copy(alpha = 0.4f)),
        ) { Icon(Icons.Default.ArrowBack, LocaleStore.text("닫기", "Close"), tint = Color.White, modifier = Modifier.size(18.dp)) }

        if (!resultVisible) {
            Row(
                Modifier
                    .align(Alignment.BottomEnd)
                    .navigationBarsPadding()
                    .padding(18.dp)
                    .clip(CircleShape)
                    .background(Color.Black.copy(alpha = 0.48f))
                    .border(1.dp, Color.White.copy(alpha = 0.25f), CircleShape)
                    .clickable { resultVisible = true }
                    .padding(horizontal = 14.dp, vertical = 10.dp),
                verticalAlignment = Alignment.CenterVertically,
            ) {
                Icon(Icons.Default.FastForward, null, tint = Color.White, modifier = Modifier.size(14.dp))
                Spacer(Modifier.width(6.dp))
                Text(LocaleStore.text("결과 바로 보기", "See result now"), color = Color.White, fontSize = 13.sp, fontWeight = FontWeight.Bold)
            }
            return@Box
        }

        if (success && !unsettled) ResultHeartBurst()
        Column(
            Modifier
                .fillMaxSize()
                .navigationBarsPadding()
                .padding(horizontal = 28.dp)
                .graphicsLayer {
                    alpha = cardReveal.value
                    scaleX = 0.86f + cardReveal.value * 0.14f
                    scaleY = 0.86f + cardReveal.value * 0.14f
                },
            horizontalAlignment = Alignment.CenterHorizontally,
            verticalArrangement = Arrangement.Center,
        ) {
            Icon(
                when {
                    unsettled -> Icons.Default.Schedule
                    success -> Icons.Default.Favorite
                    else -> Icons.Default.HeartBroken
                },
                null,
                tint = if (success && !unsettled) DokiColors.Romance else Color.White.copy(alpha = 0.5f),
                modifier = Modifier.size(if (success && !unsettled) 88.dp else 40.dp),
            )
            Text(
                when {
                    // 서버가 판정을 못 한 경우. 성공도 실패도 아니므로 그렇게 말한다.
                    unsettled -> LocaleStore.text("결과를 정하지 못했어요", "No result yet")
                    success -> LocaleStore.text("미션 성공!", "Mission complete!")
                    else -> LocaleStore.text("이번엔 아쉽게 됐어요", "Not this time")
                },
                color = Color.White,
                fontSize = (if (success && !unsettled) 36 else 26).sp,
                fontWeight = FontWeight.Black,
                modifier = Modifier.padding(top = 10.dp),
            )
            /*
             * 성공 뒤 한 줄은 마지막 단계(여자친구)만. 앞 단계에 박혀 있던 "함께 뮤지컬을…" 같은 문구는
             * 캐릭터마다 맞지 않아 뺐다(대표 지시 2026-10-21). 줄이 없으면 자리도 두지 않는다.
             */
            val resultLine = when {
                unsettled ->
                    LocaleStore.text("아직 나눈 이야기가 많지 않아 판정이 되지 않았어요.\n조금 더 대화한 뒤에 고백해 보세요", "You haven't talked enough for a result yet.\nChat a little more before you confess")
                success -> if (completedStage >= 3) PartnerLabels.became(partner) else null
                else ->
                    LocaleStore.text("프로필에서 {name}이 좋아하는 걸 알아보고,\n그 이야기를 꺼내면 호감을 얻기 훨씬 쉬워요", "Check {name}'s profile for the things she likes.\nBringing them up makes winning her over much easier").replace("{name}", characterName)
            }
            if (resultLine != null) Text(
                resultLine,
                color = Color.White.copy(alpha = 0.9f),
                fontSize = 15.sp,
                fontWeight = FontWeight.SemiBold,
                textAlign = TextAlign.Center,
                lineHeight = 22.sp,
                modifier = Modifier.padding(top = 10.dp),
            )
            outcome.finalDialogue?.takeIf { it.isNotBlank() && !success }?.let {
                Text(
                    it,
                    color = Color.White.copy(alpha = 0.75f),
                    fontSize = 14.sp,
                    textAlign = TextAlign.Center,
                    modifier = Modifier
                        .padding(top = 18.dp)
                        .clip(RoundedCornerShape(14.dp))
                        .background(Color.White.copy(alpha = 0.08f))
                        .padding(horizontal = 14.dp, vertical = 11.dp),
                )
            }
            if (!success) Spacer(Modifier.height(34.dp))

            // 실패는 끝이 아니라 다시 시도할 수 있는 지점이다.
            if ((!success || unsettled) && canRetry) {
                val retryInteraction = remember { MutableInteractionSource() }
                val retryPressed by retryInteraction.collectIsPressedAsState()
                val retryScale by animateFloatAsState(
                    targetValue = if (retryPressed) 0.97f else 1f,
                    animationSpec = spring(dampingRatio = 0.72f, stiffness = Spring.StiffnessMedium),
                    label = "retryCallPress",
                )
                Row(
                    Modifier
                        .fillMaxWidth()
                        .height(52.dp)
                        .graphicsLayer { scaleX = retryScale; scaleY = retryScale }
                        .shadow(10.dp, CircleShape, ambientColor = DokiColors.RomancePink.copy(alpha = 0.3f), spotColor = DokiColors.RomancePink.copy(alpha = 0.3f))
                        .clip(CircleShape)
                        .background(DokiColors.CallButtonGradient)
                        .clickable(interactionSource = retryInteraction, indication = null) { onRetry() }
                        .padding(horizontal = 18.dp),
                    horizontalArrangement = Arrangement.Center,
                    verticalAlignment = Alignment.CenterVertically,
                ) {
                    Icon(Icons.Default.Refresh, null, tint = Color.White, modifier = Modifier.size(15.dp))
                    Spacer(Modifier.width(8.dp))
                    Text(t("다시 도전하기", "Try again"), color = Color.White, fontSize = 16.sp, fontWeight = FontWeight.Bold)
                }
                Spacer(Modifier.height(10.dp))
            }

            // 실패하면 그냥 내보내지 않고 위 안내대로 프로필로 보낸다(iOS '프로필 보러가기').
            // 나가는 길은 왼쪽 위 뒤로 버튼 하나로 둔다 — iOS 에도 따로 '나가기'가 없다.
            if (!success || unsettled) {
                val profileInteraction = remember { MutableInteractionSource() }
                val profilePressed by profileInteraction.collectIsPressedAsState()
                val profileScale by animateFloatAsState(
                    targetValue = if (profilePressed) 0.97f else 1f,
                    animationSpec = spring(dampingRatio = 0.72f, stiffness = Spring.StiffnessMedium),
                    label = "resultProfilePress",
                )
                Row(
                    Modifier
                        .fillMaxWidth()
                        .height(52.dp)
                        .graphicsLayer { scaleX = profileScale; scaleY = profileScale }
                        .clip(CircleShape)
                        .background(Color.White.copy(alpha = 0.2f))
                        .clickable(interactionSource = profileInteraction, indication = null) { onProfile() },
                    horizontalArrangement = Arrangement.Center,
                    verticalAlignment = Alignment.CenterVertically,
                ) {
                    Icon(Icons.Default.AccountBox, null, tint = Color.White, modifier = Modifier.size(15.dp))
                    Spacer(Modifier.width(8.dp))
                    Text(t("프로필 보러가기", "View profile"), color = Color.White, fontSize = 16.sp, fontWeight = FontWeight.Bold)
                }
            }
        }
        if (advanceReveal.value > 0f) {
            Box(Modifier.fillMaxSize().graphicsLayer {
                alpha = advanceReveal.value
                scaleX = 1.06f - advanceReveal.value * 0.06f
                scaleY = scaleX
            }.background(DokiColors.Background), contentAlignment = Alignment.Center) {
                Column(horizontalAlignment = Alignment.CenterHorizontally, verticalArrangement = Arrangement.spacedBy(16.dp)) {
                    Icon(Icons.Default.Favorite, null, tint = DokiColors.RomancePink, modifier = Modifier.size(64.dp))
                    Text(if (nextStage != null) LocaleStore.text("새로운 이야기가 열려요", "A new story unlocks") else LocaleStore.text("우리 이야기가 시작돼요", "Our story begins"), color = Color.Black.copy(alpha = 0.85f), fontSize = 20.sp, fontWeight = FontWeight.Bold)
                }
            }
        }
    }
}

@Composable
private fun ResultHeartBurst() {
    val progress = remember { Animatable(0f) }
    LaunchedEffect(Unit) { progress.animateTo(1f, tween(1650, easing = LinearOutSlowInEasing)) }
    Box(Modifier.fillMaxSize().background(Brush.radialGradient(listOf(DokiColors.RomancePink.copy(alpha = 0.4f), Color.Transparent))), contentAlignment = Alignment.Center) {
        repeat(3) { index ->
            val local = ((progress.value - index * 0.07f) / 0.86f).coerceIn(0f, 1f)
            Box(Modifier.size(140.dp).graphicsLayer { scaleX = 0.3f + local * 4.2f; scaleY = scaleX; alpha = 1f - local }
                .border(2.dp, DokiColors.RomancePink.copy(alpha = 0.7f), CircleShape))
        }
        repeat(24) { index ->
            val angle = Math.toRadians(index * 15.0)
            val radius = progress.value * (170f + index % 3 * 24f)
            Icon(Icons.Default.Favorite, null, tint = if (index % 2 == 0) DokiColors.RomancePink else Color.White,
                modifier = Modifier.offset((kotlin.math.cos(angle) * radius).toFloat().dp, (kotlin.math.sin(angle) * radius).toFloat().dp)
                    .size((14 + index % 3 * 4).dp).graphicsLayer { alpha = 1f - progress.value; scaleX = 0.2f + progress.value * 0.9f; scaleY = scaleX })
        }
    }
}

private data class GirlfriendBenefit(val icon: ImageVector, val title: String, val detail: String)

@Composable
private fun GirlfriendRevealAndroid(
    characterName: String,
    characterImageUrl: String?,
    onClose: () -> Unit,
    partner: Partner = Partner.Girlfriend,
) {
    val ink = Color(0xFF0E0E14)
    val warm = Color(0xFFFFD1B5)
    var details by remember { mutableStateOf(false) }
    val reveal = remember { Animatable(0f) }
    val bloom = remember { Animatable(0f) }
    LaunchedEffect(Unit) { reveal.animateTo(1f, tween(1200, easing = LinearOutSlowInEasing)) }
    LaunchedEffect(Unit) { bloom.animateTo(1f, tween(2300, easing = LinearOutSlowInEasing)) }
    LaunchedEffect(Unit) { delay(2100); details = true }
    val detailsAmount by animateFloatAsState(if (details) 1f else 0f, tween(850, easing = FastOutSlowInEasing), label = "relationshipDetails")
    val benefits = remember {
        listOf(
            GirlfriendBenefit(Icons.Default.Videocam, LocaleStore.text("언제든 통화", "Call anytime"), LocaleStore.text("더 편하게, 더 가까이", "More relaxed, closer")),
            GirlfriendBenefit(Icons.Default.AutoAwesome, LocaleStore.text("특별한 순간", "Special moments"), LocaleStore.text("통화 속 새로운 모습", "New sides of her on calls")),
            GirlfriendBenefit(Icons.Default.WbSunny, LocaleStore.text("아침 인사", "Morning greetings"), LocaleStore.text("모닝콜로 시작하는 하루", "Start your day with a wake-up call")),
            GirlfriendBenefit(Icons.Default.SmartDisplay, LocaleStore.text("둘만의 영상", "Videos just for you two"), LocaleStore.text("우리 사이에만 열린 장면", "Scenes only for the two of us")),
        )
    }
    BoxWithConstraints(Modifier.fillMaxSize().background(ink)) {
        val screenHeight = maxHeight
        Box(Modifier.fillMaxWidth().height(screenHeight * 0.68f).graphicsLayer { scaleX = 1.08f - reveal.value * 0.08f; scaleY = scaleX }) {
            DokiImage(characterImageUrl, characterName, ContentScale.Crop, Modifier.fillMaxSize())
            Box(Modifier.fillMaxSize().background(Brush.verticalGradient(listOf(Color.Black.copy(alpha = 0.12f), Color.Transparent, ink))))
        }
        Box(Modifier.fillMaxWidth().height(screenHeight * 0.8f), contentAlignment = Alignment.Center) {
            Box(Modifier.size(330.dp).graphicsLayer { alpha = (1f - bloom.value) * 0.4f; scaleX = 0.3f + bloom.value * 1.7f; scaleY = scaleX }
                .background(Brush.radialGradient(listOf(warm, Color.Transparent))))
            repeat(2) { index ->
                Box(Modifier.size(120.dp).offset(x = ((if (index == 0) -65 else 65) * (1f - bloom.value)).dp)
                    .graphicsLayer { alpha = 1f - bloom.value; scaleX = 0.6f + bloom.value * 2.2f; scaleY = scaleX; rotationZ = bloom.value * (index * 120 + 70) }
                    .border(1.dp, warm.copy(alpha = 0.8f), CircleShape))
            }
            repeat(24) { index ->
                val angle = Math.toRadians(index * 15.0)
                val radius = bloom.value * (100f + index % 5 * 24f)
                Box(Modifier.offset((kotlin.math.cos(angle) * radius).toFloat().dp, (kotlin.math.sin(angle) * radius).toFloat().dp)
                    .size((if (index % 3 == 0) 4 else 2).dp).alpha(1f - bloom.value).clip(CircleShape).background(if (index % 3 == 0) Color.White else warm))
            }
        }
        Column(Modifier.fillMaxSize().statusBarsPadding().navigationBarsPadding().verticalScroll(rememberScrollState())
            .graphicsLayer { alpha = reveal.value; translationY = 20.dp.toPx() * (1f - reveal.value) }
            .padding(horizontal = 26.dp).padding(bottom = 28.dp)) {
            Spacer(Modifier.height(screenHeight * (0.42f - detailsAmount * 0.13f)))
            Row(verticalAlignment = Alignment.CenterVertically) {
                Box(Modifier.width(22.dp).height(1.dp).background(warm))
                Text(LocaleStore.text("우리의 첫날", "Our first day"), color = warm, fontSize = 12.sp, fontWeight = FontWeight.SemiBold, letterSpacing = 2.sp, modifier = Modifier.padding(start = 8.dp))
            }
            Text(LocaleStore.text("오늘부터,\n우리.", "From today,\nit's us."), color = Color.White, fontSize = 46.sp, lineHeight = 48.sp, letterSpacing = (-2).sp, fontWeight = FontWeight.Bold, modifier = Modifier.padding(top = 14.dp))
            Text(PartnerLabels.becameReveal(partner), color = Color.White.copy(alpha = 0.72f), fontSize = 15.sp, lineHeight = 23.sp, modifier = Modifier.padding(top = 12.dp))
            if (details) {
                Column(Modifier.padding(top = 26.dp).alpha(detailsAmount), verticalArrangement = Arrangement.spacedBy(10.dp)) {
                    benefits.chunked(2).forEach { row ->
                        Row(horizontalArrangement = Arrangement.spacedBy(10.dp)) {
                            row.forEach { benefit ->
                                Column(Modifier.weight(1f).heightIn(min = 118.dp).clip(RoundedCornerShape(18.dp))
                                    .background(Color.White.copy(alpha = 0.045f)).border(1.dp, Color.White.copy(alpha = 0.10f), RoundedCornerShape(18.dp)).padding(14.dp), verticalArrangement = Arrangement.spacedBy(7.dp)) {
                                    Icon(benefit.icon, null, tint = warm, modifier = Modifier.size(20.dp))
                                    Text(benefit.title, color = Color.White, fontSize = 14.sp, fontWeight = FontWeight.SemiBold)
                                    Text(benefit.detail, color = Color.White.copy(alpha = 0.5f), fontSize = 11.sp)
                                }
                            }
                        }
                    }
                }
                Button(onClick = onClose, modifier = Modifier.padding(top = 24.dp).fillMaxWidth().height(56.dp), shape = CircleShape,
                    colors = ButtonDefaults.buttonColors(containerColor = warm, contentColor = ink)) {
                    Text(LocaleStore.text("우리 이야기 시작하기", "Start our story"), fontSize = 15.sp, fontWeight = FontWeight.Bold, modifier = Modifier.weight(1f))
                    Icon(Icons.Default.ArrowForward, null)
                }
            }
        }
        IconButton(onClick = onClose, modifier = Modifier.align(Alignment.TopEnd).statusBarsPadding().padding(top = 4.dp, end = 16.dp).size(44.dp).clip(CircleShape).background(Color.Black.copy(alpha = 0.25f))) {
            Icon(Icons.Default.Close, LocaleStore.text("닫기", "Close"), tint = Color.White, modifier = Modifier.size(14.dp))
        }
    }
}

/** 통화 중 오간 말 한 줄. */
/**
 * 마이크 진단(디버그 전용). 녹음 콜백 수가 0 이면 빨강 — 녹음 경로가 죽은 것이다(트랙을 꺼서
 * WebRTC 가 녹음을 멈춘 예전 증상). peak 는 int16 RMS, play 는 내려오는 소리의 정규화 RMS.
 */
@Composable
private fun MicDiagnosticsLine(voice: CallVoice, gate: VoiceGate) {
    var line by remember { mutableStateOf("") }
    var dead by remember { mutableStateOf(true) }
    LaunchedEffect(voice) {
        while (true) {
            val frames = MicLevel.frameCount
            dead = frames == 0L
            line = "MIC frames $frames · peak ${MicLevel.lastRms.toInt()} · ${if (gate.open) "OPEN" else "CLOSED"}" +
                " · play ${"%.3f".format(voice.speech.lastLevel)} ${if (voice.speech.isSpeaking) "SPEAKING" else "-"}"
            delay(250)
        }
    }
    Text(
        line,
        color = if (dead) Color.Red else Color.Yellow,
        fontSize = 10.sp,
        fontFamily = androidx.compose.ui.text.font.FontFamily.Monospace,
        modifier = Modifier.fillMaxWidth().padding(horizontal = 16.dp).padding(bottom = 6.dp),
    )
}

/**
 * 통화 기록 한 줄. [id] 로 지운다 — 자막 타자기가 정본과 맞출 때 개수·위치로 추측하면
 * 그 사이 끼어든 줄(행동 카드 등)을 잘못 지운다.
 */
private data class CallLine(val fromMe: Boolean, val text: String, val id: Long = CallLineIds.next())

private object CallLineIds {
    private val counter = java.util.concurrent.atomic.AtomicLong()
    fun next(): Long = counter.incrementAndGet()
}

/**
 * 자막 말풍선 하나. iOS `subtitleBubble` 이식.
 *
 * 이름을 **위에** 둔다. 이름과 본문을 한 줄에 나란히 세우면 본문이 남는 폭 안에서만
 * 자라고, 폭을 넘으면 상자가 세로로 크는 대신 잘린다.
 *
 * 길어지면 넉 줄까지 자라고 그 뒤로는 **앞을 잘라낸다** — 지금 하는 말이 늘 아래에 남아야
 * 한다. 높이를 고정하면 짧은 말에도 큰 상자가 떠서 얼굴을 가린다.
 */
@Composable
private fun CallSubtitleBubble(line: CallLine, characterName: String) {
    Column(
        Modifier
            .fillMaxWidth()
            .clip(RoundedCornerShape(14.dp))
            .background(Color.Black.copy(alpha = 0.5f))
            .border(1.dp, Color.White.copy(alpha = 0.12f), RoundedCornerShape(14.dp))
            .padding(horizontal = 14.dp, vertical = 11.dp),
        verticalArrangement = Arrangement.spacedBy(3.dp),
    ) {
        Text(
            if (line.fromMe) LocaleStore.text("나", "Me") else characterName,
            color = if (line.fromMe) DokiColors.RomancePink else Color.White.copy(alpha = 0.75f),
            fontSize = 12.sp,
            fontWeight = FontWeight.Bold,
            maxLines = 1,
        )
        Text(
            line.text,
            color = Color.White,
            fontSize = 15.sp,
            fontWeight = FontWeight.Medium,
            maxLines = 4,
            overflow = TextOverflow.Ellipsis,
        )
    }
}

/** 통화 화면 하단의 원형 버튼 하나 (iOS inputBar 의 44pt 원). */
@Composable
private fun CallRoundButton(
    icon: androidx.compose.ui.graphics.vector.ImageVector,
    label: String,
    active: Boolean,
    activeBackground: Color,
    idleBackground: Color,
    onClick: () -> Unit,
    /** 꺼진 상태의 아이콘 불투명도. 마이크처럼 꺼져도 흰 아이콘을 그대로 두는 버튼이 있다. */
    idleIconAlpha: Float = 0.5f,
    enabled: Boolean = true,
    modifier: Modifier = Modifier,
) {
    val interaction = remember { MutableInteractionSource() }
    val pressed by interaction.collectIsPressedAsState()
    val scale by animateFloatAsState(
        targetValue = if (pressed) 0.92f else 1f,
        animationSpec = spring(dampingRatio = 0.72f, stiffness = Spring.StiffnessMedium),
        label = "callToolPress",
    )
    Box(
        modifier
            .size(44.dp)
            .graphicsLayer { scaleX = scale; scaleY = scale }
            .clip(CircleShape)
            .background(if (active) activeBackground else idleBackground)
            .border(
                1.dp,
                if (active) Color.Transparent else Color.White.copy(alpha = 0.2f),
                CircleShape,
            )
            .clickable(interactionSource = interaction, indication = null, enabled = enabled, onClick = onClick),
        contentAlignment = Alignment.Center,
    ) {
        Icon(
            icon,
            label,
            tint = Color.White.copy(alpha = if (active) 1f else idleIconAlpha),
            modifier = Modifier.size(17.dp),
        )
    }
}

/*
 * 납작한 한 줄짜리 하단 바. iOS `CustomBottomBar` 와 같다.
 *
 * 높이는 48dp 그대로 두고, 그 안에 20dp 아이콘과 11sp 라벨을 함께 세운다. 아이콘만 두었더니
 * iOS 와 생김새가 갈렸고, 처음 쓰는 사람에게 "통화"·"MY" 는 아이콘만으로 뜻이 덜 읽혔다.
 * 지금 있는 자리는 채운 아이콘 + 진한 분홍(iOS `romancePinkAction`)으로 말한다 — 사진 위에
 * 띄울 때도 같은 분홍이라, 어느 탭에서든 "여기"가 같은 색으로 보인다.
 * 사진 위에 띄울 때는 불투명한 판 대신 아래에서 올라오는 옅은 어둠만 깔아 흰 아이콘이 어떤
 * 장면 위에서도 읽히게 한다.
 */
@Composable
private fun CustomBottomBar(
    activeTab: NavTab,
    isVisible: Boolean,
    onSelect: (NavTab) -> Unit,
    /** 바에 세울 탭(홈 스위치에 따라 탐색 또는 홈이 첫 칸). */
    tabs: List<NavTab>,
    floating: Boolean = false,
    /** 어두운 화면(홈) 아래에 붙일 때. 검은 판에 흰 아이콘이다. */
    dark: Boolean = false,
    /** 영상 위가 아니라 영상 아래에 붙는 검은 판(쇼츠 재생). 글자색은 [floating] 과 같다. */
    darkPlate: Boolean = false,
    modifier: Modifier = Modifier,
) {
    AnimatedVisibility(visible = isVisible, modifier = modifier) {
        val plate = if (darkPlate || (dark && !floating)) {
            Modifier.background(Color.Black)
        } else if (floating) {
            Modifier.drawBehind {
                // 그라데이션은 바보다 28dp 위에서 시작해야 경계가 보이지 않는다(iOS `.padding(.top, -28)`).
                val lift = 28.dp.toPx()
                drawRect(
                    Brush.verticalGradient(
                        listOf(Color.Transparent, Color.Black.copy(alpha = 0.5f)),
                        startY = -lift,
                        endY = size.height,
                    ),
                    topLeft = Offset(0f, -lift),
                    size = androidx.compose.ui.geometry.Size(size.width, size.height + lift),
                )
            }
        } else {
            Modifier
                .background(DokiColors.Background)
                .drawBehind {
                    // 위쪽 실선 한 줄. 콘텐츠와 바를 가르는 유일한 장치다.
                    drawLine(DokiColors.Border, Offset(0f, 0f), Offset(size.width, 0f), strokeWidth = 1.dp.toPx() / 2)
                }
        }
        Row(
            Modifier
                .fillMaxWidth()
                .then(plate)
                .navigationBarsPadding()
                .height(48.dp)
                .padding(horizontal = 12.dp),
            verticalAlignment = Alignment.CenterVertically,
        ) {
            tabs.forEach { tab ->
                val active = tab == activeTab
                val localizedTitle = when (tab) {
                    NavTab.Home -> LocaleStore.text("홈", "Home")
                    NavTab.Explore -> LocaleStore.text("탐색", "Explore")
                    NavTab.Shorts -> LocaleStore.text("숏츠", "Shorts")
                    NavTab.Chat -> LocaleStore.text("통화", "Calls")
                    NavTab.Profile -> "MY"
                }
                val interaction = remember { MutableInteractionSource() }
                val pressed by interaction.collectIsPressedAsState()
                val scale by animateFloatAsState(
                    targetValue = if (pressed) 0.9f else 1f,
                    animationSpec = spring(dampingRatio = 0.72f, stiffness = Spring.StiffnessMedium),
                    label = "bottomTabPress",
                )
                // iOS `tint(active:)` 와 같다 — 고른 탭은 어디서든 진한 분홍, 나머지는 판에 따라.
                val tint = when {
                    active -> DokiColors.RomancePinkAction
                    floating || dark || darkPlate -> Color.White.copy(alpha = 0.72f)
                    else -> DokiColors.SecondaryText
                }
                Column(
                    Modifier
                        .weight(1f)
                        .fillMaxHeight()
                        .graphicsLayer { scaleX = scale; scaleY = scale }
                        .clickable(interactionSource = interaction, indication = null) { onSelect(tab) },
                    horizontalAlignment = Alignment.CenterHorizontally,
                    verticalArrangement = Arrangement.spacedBy(1.dp, Alignment.CenterVertically),
                ) {
                    // 아이콘 칸은 23dp — iOS 가 20pt 기호를 23pt 틀에 넣어 라벨 줄을 맞춘다.
                    Box(Modifier.height(23.dp), contentAlignment = Alignment.Center) {
                        Icon(
                            if (active) tab.icon else tab.outlinedIcon,
                            contentDescription = null,
                            tint = tint,
                            modifier = Modifier.size(20.dp),
                        )
                    }
                    Text(
                        localizedTitle,
                        color = tint,
                        fontSize = 11.sp,
                        lineHeight = 13.sp,
                        fontWeight = if (active) FontWeight.SemiBold else FontWeight.Medium,
                        maxLines = 1,
                        overflow = TextOverflow.Ellipsis,
                    )
                }
            }
        }
    }
}

@androidx.annotation.OptIn(markerClass = [androidx.media3.common.util.UnstableApi::class])
@Composable
private fun ResourceVideo(
    uri: String?,
    modifier: Modifier = Modifier,
    isPlaying: Boolean = true,
    isMuted: Boolean = true,
    repeat: Boolean = true,
    playbackSpeed: Float = 1f,
    hideUntilFirstFrame: Boolean = false,
    playlist: List<String> = emptyList(),
    onFirstFrame: (() -> Unit)? = null,
    onEnded: (() -> Unit)? = null,
    onError: (() -> Unit)? = null,
) {
    if (uri.isNullOrBlank()) {
        Box(if (hideUntilFirstFrame) modifier else modifier.background(Color.Black))
        return
    }
    val context = LocalContext.current
    var firstFrameRendered by remember(uri) { mutableStateOf(false) }
    val firstFrameCallback by rememberUpdatedState(onFirstFrame)
    val endedCallback by rememberUpdatedState(onEnded)
    val errorCallback by rememberUpdatedState(onError)
    // Reuse the decoder across clips; repeated loops read cached bytes rather
    // than downloading the same MP4 again. Call downloads cannot evict shorts.
    val player = remember(context) {
        ExoPlayer.Builder(context)
            .setMediaSourceFactory(DefaultMediaSourceFactory(
                androidx.media3.datasource.DefaultDataSource.Factory(context, ShortsMediaCache.callDataSourceFactory(context)),
            ))
            .build()
    }
    DisposableEffect(player, uri) {
        val listener = object : Player.Listener {
            override fun onRenderedFirstFrame() {
                firstFrameRendered = true
                firstFrameCallback?.invoke()
            }
            override fun onPlaybackStateChanged(playbackState: Int) {
                if (playbackState == Player.STATE_ENDED) endedCallback?.invoke()
            }
            override fun onPlayerError(error: androidx.media3.common.PlaybackException) {
                errorCallback?.invoke()
            }
        }
        player.addListener(listener)
        onDispose { player.removeListener(listener) }
    }
    DisposableEffect(player) { onDispose { player.release() } }
    LaunchedEffect(player, uri, playlist) {
        player.setMediaItems((playlist.ifEmpty { listOf(uri) }).map { MediaItem.fromUri(it) })
        player.prepare()
    }
    val owner = LocalLifecycleOwner.current
    var resumed by remember(owner) { mutableStateOf(owner.lifecycle.currentState.isAtLeast(Lifecycle.State.RESUMED)) }
    DisposableEffect(owner) {
        val observer = LifecycleEventObserver { _, _ ->
            resumed = owner.lifecycle.currentState.isAtLeast(Lifecycle.State.RESUMED)
        }
        owner.lifecycle.addObserver(observer)
        onDispose { owner.lifecycle.removeObserver(observer) }
    }
    LaunchedEffect(player, isPlaying, isMuted, repeat, playlist.size, resumed, playbackSpeed) {
        player.repeatMode = if (!repeat) Player.REPEAT_MODE_OFF else if (playlist.size > 1) Player.REPEAT_MODE_ALL else Player.REPEAT_MODE_ONE
        player.volume = if (isMuted) 0f else 1f
        player.setPlaybackSpeed(playbackSpeed)
        player.playWhenReady = isPlaying && resumed
    }
    AndroidView(
        modifier = modifier.graphicsLayer {
            alpha = if (hideUntilFirstFrame && !firstFrameRendered) 0f else 1f
        },
        factory = { viewContext ->
            (LayoutInflater.from(viewContext).inflate(R.layout.view_player_texture, null) as PlayerView).apply {
                this.player = player
                setKeepContentOnPlayerReset(true)
            }
        },
        update = { view -> if (view.player !== player) view.player = player },
    )
}

@Composable
private fun ShortThumbnail(item: ShortItem, modifier: Modifier = Modifier, contentScale: ContentScale = ContentScale.Fit) {
    val context = LocalContext.current
    var thumbnailFailed by remember(item.id, item.thumbnailUrl) { mutableStateOf(false) }
    var mediaFailed by remember(item.id) { mutableStateOf(false) }
    var retry by remember(item.id) { mutableIntStateOf(0) }
    val useVideo = !item.isPhoto && (item.thumbnailUrl.isNullOrBlank() || thumbnailFailed)
    val source = if (useVideo || item.thumbnailUrl.isNullOrBlank()) item.videoUrl else item.thumbnailUrl
    Box(modifier.background(Color.Black), contentAlignment = Alignment.Center) {
        if (!mediaFailed && source != null) androidx.compose.runtime.key(source, retry) {
            AsyncImage(
                model = ImageRequest.Builder(context).data(source).build(),
                contentDescription = null, contentScale = contentScale, modifier = Modifier.fillMaxSize(),
                onError = { if (useVideo || item.isPhoto) mediaFailed = true else thumbnailFailed = true },
            )
        } else {
            TextButton(onClick = { thumbnailFailed = false; mediaFailed = false; retry += 1 }) {
                Text(LocaleStore.text("이미지 재시도", "Retry image"), fontSize = 11.sp)
            }
        }
    }
}

@Composable
internal fun DokiImage(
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

/**
 * 통화 단계 그림. 넘겨받은 게 있으면 그대로, 없으면 서버 단계 카탈로그에서 찾는다.
 * 못 찾으면 null — 부르는 쪽은 검은 화면으로 둔다(프로필 사진으로 떨어지지 않는다).
 */
@Composable
private fun rememberStagePhoto(
    repository: DokiRepository,
    characterId: String,
    stageIndex: Int?,
    given: String?,
): androidx.compose.runtime.State<String?> {
    val photo = remember(characterId, stageIndex, given) { mutableStateOf(given) }
    LaunchedEffect(characterId, stageIndex, given) {
        if (given.isNullOrBlank() && stageIndex != null) {
            photo.value = repository.fetchStageArtwork(characterId)[stageIndex]?.photoUrl
        }
    }
    return photo
}

/** 단계 그림. 없으면 아무것도 그리지 않는다 — [DokiImage] 의 회색 칸이 아니라 뒤의 검정이 보이게. */
@Composable
private fun StagePoster(url: String?, modifier: Modifier) {
    if (!url.isNullOrBlank()) DokiImage(url, null, ContentScale.Crop, modifier)
    else Box(modifier.background(Color.Black))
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
        Text(label, color = Color.White, fontSize = 12.sp, fontWeight = FontWeight.SemiBold)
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
                Text(LocaleStore.text("지금 받을 수 있는 영상통화", "Video calls available now"), color = Color.White, fontSize = 16.sp, fontWeight = FontWeight.Bold)
                Text(LocaleStore.text("연결 가능한 캐릭터가 기다리고 있어요", "Characters are waiting to connect"), color = Color.White.copy(alpha = 0.78f), fontSize = 12.sp)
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
                        Text(" LIVE", color = DokiColors.CallGreen, fontSize = 12.sp, fontWeight = FontWeight.Bold)
                    }
                }
                Text(row.preview, color = DokiColors.SecondaryText, fontSize = 13.sp, maxLines = 1, overflow = TextOverflow.Ellipsis)
            }
            Text(row.time, color = DokiColors.SecondaryText, fontSize = 12.sp)
        }
    }
}

@Composable
private fun RoomHeader(
    character: DokiCharacter,
    onBack: () -> Unit,
    onVideoCall: () -> Unit,
    preferences: RoomPreferences?,
    busy: Boolean,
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
        IconButton(onClick = onBack) { Icon(Icons.Default.ArrowBack, LocaleStore.text("뒤로", "Back"), tint = DokiColors.PrimaryText) }
        Avatar(character, 38)
        Spacer(Modifier.width(10.dp))
        Column(Modifier.weight(1f)) {
            Text(character.name, color = DokiColors.PrimaryText, fontSize = 15.sp, fontWeight = FontWeight.Bold)
            Text(if (character.online) LocaleStore.text("온라인", "Online") else LocaleStore.text("오프라인", "Offline"), color = DokiColors.SecondaryText, fontSize = 12.sp)
        }
        Button(onClick = onVideoCall, shape = CircleShape, colors = ButtonDefaults.buttonColors(containerColor = DokiColors.RomancePink), modifier = Modifier.height(34.dp)) {
            Icon(Icons.Default.Videocam, null, modifier = Modifier.size(15.dp))
            Spacer(Modifier.width(5.dp))
            Text(LocaleStore.text("통화", "Calls"), fontSize = 12.sp, fontWeight = FontWeight.Bold)
        }
        Box {
            IconButton(onClick = { showMenu = true }, modifier = Modifier.size(36.dp).clip(CircleShape).background(DokiColors.MutedFill)) {
                Icon(Icons.Default.MoreHoriz, LocaleStore.text("채팅방 메뉴", "Chat menu"), tint = DokiColors.SecondaryText, modifier = Modifier.size(18.dp))
            }
            DropdownMenu(expanded = showMenu, onDismissRequest = { showMenu = false }) {
                listOf("pin", "notifications", "leave").forEach { action ->
                    val label = when (action) {
                        "pin" -> if (preferences?.isPinned == true) LocaleStore.text("핀 고정 해제", "Unpin chat") else LocaleStore.text("핀 고정하기", "Pin chat")
                        "notifications" -> if (preferences?.notificationsMuted == true) LocaleStore.text("알림 켜기", "Turn on notifications") else LocaleStore.text("알림 끄기", "Mute notifications")
                        else -> LocaleStore.text("채팅방 나가기", "Leave chat")
                    }
                    DropdownMenuItem(
                        text = { Text(label, color = if (action == "leave") DokiColors.LikePink else DokiColors.PrimaryText, fontSize = 12.sp, fontWeight = FontWeight.SemiBold) },
                        onClick = { showMenu = false; onMenuAction(action) },
                        enabled = !busy && (action == "leave" || preferences != null),
                    )
                }
            }
        }
    }
}

@Composable
private fun MessageBubble(
    message: ChatMessage,
    character: DokiCharacter,
    /** AI 발화를 길게 누르면 신고. 내 말에는 걸지 않는다. */
    onReport: (() -> Unit)? = null,
    /** 이 사진의 해제 요청이 서버에 가 있다. 자물쇠 자리에 스피너를 그린다. */
    unlockingPhoto: Boolean = false,
    /** 잠긴 사진의 자물쇠를 눌렀다. null 이면 누를 수 없다. */
    onUnlockPhoto: ((ChatPhoto) -> Unit)? = null,
) {
    if (message.kind == MessageKind.Divider) {
        Row(Modifier.fillMaxWidth().padding(vertical = 8.dp), verticalAlignment = Alignment.CenterVertically) {
            Box(Modifier.weight(1f).height(1.dp).background(DokiColors.Border))
            Text("  ${message.text}  ", color = DokiColors.SecondaryText, fontSize = 12.sp, fontWeight = FontWeight.SemiBold)
            Box(Modifier.weight(1f).height(1.dp).background(DokiColors.Border))
        }
        return
    }

    // 캐릭터가 보낸 사진. 잠긴 사진은 흐려서 보여 준다 — 감추면 풀 이유도 안 보인다 (iOS photoBubble).
    // 잠긴 동안에는 원본 주소가 오지 않는다. 서버가 흐리게 만든 사본(previewUrl)을 그대로 깐다(웹과 같다).
    if (message.kind == MessageKind.Photo) {
        val photo = message.photo
        val locked = photo?.locked ?: false
        Row(Modifier.fillMaxWidth(), verticalAlignment = Alignment.Bottom) {
            Avatar(character, 32)
            Spacer(Modifier.width(8.dp))
            Column {
                Box(
                    Modifier
                        .size(200.dp, 267.dp)
                        .clip(RoundedCornerShape(16.dp))
                        .background(DokiColors.MutedFill)
                        .border(1.dp, DokiColors.Border, RoundedCornerShape(16.dp)),
                    contentAlignment = Alignment.Center,
                ) {
                    DokiImage(
                        if (locked) photo?.previewUrl else photo?.url, null, ContentScale.Crop,
                        Modifier.fillMaxSize(),
                    )
                    if (locked) {
                        Column(
                            Modifier
                                .clip(CircleShape)
                                .background(Color.Black.copy(alpha = 0.45f))
                                .then(
                                    if (photo != null && onUnlockPhoto != null && !unlockingPhoto) Modifier.clickable { onUnlockPhoto(photo) }
                                    else Modifier,
                                )
                                .padding(horizontal = 14.dp, vertical = 10.dp),
                            horizontalAlignment = Alignment.CenterHorizontally,
                            verticalArrangement = Arrangement.spacedBy(6.dp),
                        ) {
                            if (unlockingPhoto) CircularProgressIndicator(color = Color.White, modifier = Modifier.size(20.dp), strokeWidth = 2.dp)
                            else Icon(Icons.Default.Lock, null, tint = Color.White, modifier = Modifier.size(20.dp))
                            photo?.unlockCost?.takeIf { StorePolicy.sellsDigitalGoods }?.let { cost ->
                                Text(LocaleStore.text("{n} 크레딧으로 보기", "View for {n} credits").replace("{n}", cost.toString()), color = Color.White, fontSize = 12.sp, fontWeight = FontWeight.Bold)
                            }
                        }
                    }
                }
                val title = photo?.title
                if (!title.isNullOrEmpty() && !locked) {
                    Text(title, color = DokiColors.SecondaryText, fontSize = 12.sp, modifier = Modifier.padding(top = 4.dp))
                }
            }
            Spacer(Modifier.width(48.dp))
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
                // 길게 눌러 신고 (iOS 의 contextMenu 자리). 짧은 탭은 잡지 않는다 —
                // 말풍선은 누르는 것이 아니라 읽는 것이다.
                .then(
                    if (onReport != null) {
                        Modifier.pointerInput(message.id) {
                            detectTapGestures(onLongPress = { onReport() })
                        }
                    } else {
                        Modifier
                    },
                )
                .background(
                    when {
                        message.kind == MessageKind.Call && message.fromMe -> DokiColors.RomancePink
                        message.kind == MessageKind.Call -> DokiColors.RomancePink.copy(alpha = 0.14f)
                        message.fromMe -> DokiColors.AccentBlue
                        else -> DokiColors.Surface
                    },
                )
                .border(
                    1.dp,
                    if (!message.fromMe) {
                        if (message.kind == MessageKind.Call) DokiColors.RomancePink.copy(alpha = 0.35f) else DokiColors.Border
                    } else {
                        Color.Transparent
                    },
                    RoundedCornerShape(18.dp),
                )
                .padding(horizontal = 14.dp, vertical = 10.dp),
        ) {
            if (message.kind == MessageKind.Call) {
                Row(verticalAlignment = Alignment.CenterVertically) {
                    Icon(Icons.Default.Videocam, null, tint = if (message.fromMe) Color.White else DokiColors.RomancePink, modifier = Modifier.size(12.dp))
                    Spacer(Modifier.width(4.dp))
                    Text(LocaleStore.text("영상통화", "Video call"), color = if (message.fromMe) Color.White else DokiColors.RomancePink, fontSize = 12.sp, fontWeight = FontWeight.Bold)
                }
                Spacer(Modifier.height(4.dp))
            }
            Text(message.text, color = if (message.fromMe) Color.White else DokiColors.PrimaryText, fontSize = 14.sp)
        }
    }
}

/** 확정 답변 뒤의 최대 세 후보. 탭은 전송하지 않고 입력창만 채운다. */
@Composable
private fun ReplySuggestionBar(
    items: List<ReplySuggestionItem>,
    dark: Boolean = false,
    loading: Boolean = false,
    onRetry: (() -> Unit)? = null,
    onSelect: (String) -> Unit,
) {
    var expanded by remember(items) { mutableStateOf(false) }
    if (dark) {
        Box(Modifier.fillMaxWidth().height(46.dp).padding(horizontal = 16.dp)) {
            when {
                loading -> Row(Modifier.align(Alignment.CenterStart), verticalAlignment = Alignment.CenterVertically) {
                    CircularProgressIndicator(color = Color.White, strokeWidth = 2.dp, modifier = Modifier.size(14.dp))
                    Text(LocaleStore.text("답장 생각 중…", "Thinking of a reply…"), color = Color.White.copy(alpha = 0.8f), fontSize = 12.sp, modifier = Modifier.padding(start = 7.dp))
                }
                items.isNotEmpty() -> TextButton(onClick = { expanded = !expanded }, modifier = Modifier.align(Alignment.CenterStart).height(36.dp).clip(CircleShape).background(Color.Black.copy(alpha = 0.65f)).border(1.dp, Color.White.copy(alpha = 0.2f), CircleShape)) {
                    Icon(Icons.Default.AutoAwesome, null, tint = Color(0xFFFFD1B5), modifier = Modifier.size(14.dp))
                    Text(LocaleStore.text("추천 답장", "Suggested replies"), color = Color.White, fontSize = 13.sp, fontWeight = FontWeight.SemiBold, modifier = Modifier.padding(start = 7.dp))
                    Text("${minOf(items.size, 3)}", color = Color.White.copy(alpha = 0.6f), fontSize = 10.sp, modifier = Modifier.padding(start = 7.dp))
                    Icon(if (expanded) Icons.Default.ExpandMore else Icons.Default.ExpandLess, null, tint = Color.White, modifier = Modifier.padding(start = 5.dp).size(14.dp))
                }
                onRetry != null -> TextButton(onClick = onRetry) { Text(LocaleStore.text("다시 추천받기", "Suggest again"), color = Color.White, fontSize = 13.sp) }
            }
            DropdownMenu(expanded = expanded && items.isNotEmpty(), onDismissRequest = { expanded = false },
                modifier = Modifier.fillMaxWidth(0.92f), containerColor = Color(0xFF141414), shape = RoundedCornerShape(20.dp)) {
                Row(Modifier.fillMaxWidth().padding(start = 16.dp, end = 4.dp), verticalAlignment = Alignment.CenterVertically) {
                    Text(LocaleStore.text("이렇게 답해볼까요?", "How about replying like this?"), color = Color.White, fontSize = 15.sp, fontWeight = FontWeight.Bold, modifier = Modifier.weight(1f))
                    IconButton(onClick = { expanded = false }) { Icon(Icons.Default.Close, LocaleStore.text("추천 답장 닫기", "Close suggested replies"), tint = Color.White) }
                }
                items.take(3).forEachIndexed { index, suggestion ->
                    Row(Modifier.padding(horizontal = 14.dp, vertical = 4.dp).fillMaxWidth().heightIn(min = 54.dp)
                        .clip(RoundedCornerShape(12.dp)).background(Color.White.copy(alpha = 0.06f))
                        .border(1.dp, Color.White.copy(alpha = 0.07f), RoundedCornerShape(12.dp))
                        .clickable { expanded = false; onSelect(suggestion.text) }.padding(12.dp),
                        horizontalArrangement = Arrangement.spacedBy(10.dp)) {
                        Text("0${index + 1}", color = Color.White.copy(alpha = 0.4f), fontSize = 11.sp, modifier = Modifier.padding(top = 2.dp))
                        Text(suggestion.text, color = Color.White, fontSize = 14.sp, maxLines = 2, overflow = TextOverflow.Ellipsis)
                    }
                }
                Text(LocaleStore.text("선택하면 입력창에 담겨요 · 수정 후 전송", "Tap to put it in the message box · Edit, then send"), color = Color.White.copy(alpha = 0.55f), fontSize = 11.sp, modifier = Modifier.padding(horizontal = 16.dp, vertical = 8.dp))
            }
        }
        return
    }
    // AnimatedVisibility가 부모 높이를 애니메이션해 영상과 입력창까지 흔들던 문제를 막는다.
    Box(Modifier.fillMaxWidth().height(58.dp)) {
        if (items.isNotEmpty()) {
            LazyRow(
                modifier = Modifier.fillMaxSize().padding(bottom = 8.dp),
                contentPadding = PaddingValues(horizontal = 16.dp),
                horizontalArrangement = Arrangement.spacedBy(8.dp),
                verticalAlignment = Alignment.CenterVertically,
            ) {
                items(items, key = { it.id }) { suggestion ->
                    Text(
                        text = suggestion.text,
                        color = if (dark) Color.White else DokiColors.PrimaryText,
                        fontSize = 12.sp,
                        fontWeight = FontWeight.SemiBold,
                        maxLines = 2,
                        overflow = TextOverflow.Ellipsis,
                        modifier = Modifier
                            .clip(CircleShape)
                            .clickable { onSelect(suggestion.text) }
                            .background(if (dark) Color.Black.copy(alpha = 0.58f) else DokiColors.Surface)
                            .border(
                                1.dp,
                                DokiColors.RomancePink.copy(alpha = if (dark) 0.8f else 0.45f),
                                CircleShape,
                            )
                            .padding(horizontal = 14.dp, vertical = 10.dp),
                    )
                }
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
            placeholder = { Text(LocaleStore.text("메시지를 입력하세요", "Type a message"), color = DokiColors.SecondaryText, fontSize = 13.sp) },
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
            if (enabled) Icon(Icons.Default.Send, LocaleStore.text("전송", "Send"), tint = Color.White)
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
        Text(character.followers, color = DokiColors.SecondaryText, fontSize = 12.sp)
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
private fun LikedGalleryThumb(item: LikedGalleryMedia, onClick: () -> Unit) {
    Box(Modifier.width(92.dp).aspectRatio(1f).clip(RoundedCornerShape(12.dp)).clickable(onClick = onClick).background(Color.Black)) {
        DokiImage(item.thumbnailUrl ?: item.fullUrl, null, ContentScale.Crop, Modifier.fillMaxSize())
        if (item.isVideo) {
            Icon(Icons.Default.PlayArrow, null, tint = Color.White, modifier = Modifier.align(Alignment.Center).size(28.dp))
        }
    }
}

/**
 * 게시글 상세. iOS `GalleryViewer`(ProfileView.swift) 를 옮겼다 —
 * **세로로 넘기면 다른 게시글, 가로로 넘기면 같은 게시글의 다음 미디어.**
 *
 * 한 게시글이 미디어 여러 장을 묶는 단위라, 가로 스와이프를 게시글 이동에 쓰면 두 축이
 * 충돌한다. 그래서 가로는 묶음 안에서만 돌고 게시글 이동은 세로로 분리했다.
 *
 * [posts] 는 눌렀던 격자의 목록 그대로다(공개 탭이면 공개 글, "너에게만" 탭이면 그 글).
 * 잠긴 탭은 격자부터 그려지지 않으므로, 여기서도 잠긴 글로 넘어갈 길이 없다.
 *
 * 영상은 지금 보고 있는 글의 지금 보고 있는 장 하나만 튼다. 여러 개가 동시에 소리를 내거나
 * 지나간 글이 뒤에서 계속 도는 걸 막는다. 게시글은 눌러서 보는 콘텐츠라 기본은 소리를 켠다.
 */
@Composable
private fun GalleryPostViewer(
    posts: List<DokiPost>,
    startIndex: Int,
    repository: DokiRepository,
    onClose: () -> Unit,
    onLiked: (postId: Int, liked: Boolean) -> Unit,
) {
    Dialog(onDismissRequest = onClose, properties = DialogProperties(usePlatformDefaultWidth = false, decorFitsSystemWindows = false)) {
        val pagerState = rememberPagerState(
            initialPage = startIndex.coerceIn(0, (posts.size - 1).coerceAtLeast(0)),
            pageCount = { posts.size },
        )
        var likedIds by remember { mutableStateOf(posts.filter { it.liked }.map { it.id }.toSet()) }
        var burstTrigger by remember { mutableIntStateOf(0) }
        /** 화면을 눌러 직접 멈춘 상태. 다른 글로 넘어가면 풀린다 — 멈춘 채 도착한 영상은 고장으로 읽힌다. */
        var pausedByTap by remember { mutableStateOf(false) }
        var muted by remember { mutableStateOf(false) }
        val scope = rememberCoroutineScope()
        LaunchedEffect(pagerState.currentPage) { pausedByTap = false }

        // 좋아요는 낙관적으로 먼저 뒤집고 서버가 거절하면 되돌린다. 연출은 켤 때만 튄다(iOS `like`).
        fun like(post: DokiPost) {
            val wasLiked = post.id in likedIds
            likedIds = if (wasLiked) likedIds - post.id else likedIds + post.id
            if (!wasLiked) burstTrigger += 1
            scope.launch {
                if (repository.setGalleryLiked(post.id, !wasLiked)) {
                    onLiked(post.id, !wasLiked)
                } else {
                    likedIds = if (wasLiked) likedIds + post.id else likedIds - post.id
                }
            }
        }

        Box(Modifier.fillMaxSize().background(Color.Black)) {
            VerticalPager(state = pagerState, modifier = Modifier.fillMaxSize()) { page ->
                val post = posts[page]
                val isCurrent = pagerState.currentPage == page
                val items = post.media.ifEmpty {
                    listOfNotNull((post.fullUrl ?: post.imageUrl)?.let { PostMedia(it, post.isVideo) })
                }
                val mediaPager = rememberPagerState(pageCount = { items.size })
                // 화면을 벗어난 글은 첫 장으로 되돌린다. 다시 왔을 때 세 번째 사진부터 보이면 어디였는지 헷갈린다.
                LaunchedEffect(isCurrent) { if (!isCurrent && mediaPager.currentPage != 0) mediaPager.scrollToPage(0) }
                val currentItem = items.getOrNull(mediaPager.currentPage)
                val currentIsVideo = currentItem?.isVideo == true

                Box(
                    Modifier
                        .fillMaxSize()
                        // 두 번 탭은 좋아요, 한 번 탭은 영상 멈춤/재생(영상일 때만).
                        .pointerInput(post.id, currentIsVideo) {
                            detectTapGestures(
                                onDoubleTap = { like(post) },
                                onTap = { if (currentIsVideo) pausedByTap = !pausedByTap },
                            )
                        },
                ) {
                    HorizontalPager(state = mediaPager, modifier = Modifier.fillMaxSize()) { index ->
                        val item = items[index]
                        if (item.isVideo) {
                            ResourceVideo(
                                uri = item.url,
                                modifier = Modifier.fillMaxSize(),
                                isPlaying = isCurrent && mediaPager.currentPage == index && !pausedByTap,
                                isMuted = muted,
                            )
                        } else {
                            DokiImage(item.url, null, ContentScale.Fit, Modifier.fillMaxSize())
                        }
                    }

                    // 몇 장 중 몇 장째인지. 한 장뿐이면 알릴 것이 없다. 하트·음소거 줄 위, 어두운 판에 얹는다.
                    if (items.size > 1) {
                        Row(
                            Modifier
                                .align(Alignment.BottomCenter)
                                .navigationBarsPadding()
                                .padding(bottom = 100.dp)
                                .height(18.dp)
                                .clip(CircleShape)
                                .background(Color.Black.copy(alpha = 0.35f))
                                .padding(horizontal = 9.dp),
                            verticalAlignment = Alignment.CenterVertically,
                            horizontalArrangement = Arrangement.spacedBy(5.dp),
                        ) {
                            items.indices.forEach { offset ->
                                Box(
                                    Modifier.size(6.dp).clip(CircleShape)
                                        .background(Color.White.copy(alpha = if (mediaPager.currentPage == offset) 1f else 0.35f)),
                                )
                            }
                        }
                    }

                    // 음소거는 지금 보고 있는 장이 영상일 때만 의미가 있다. 하트 바로 위에 둔다.
                    if (currentIsVideo) {
                        Box(
                            Modifier
                                .align(Alignment.BottomEnd)
                                .navigationBarsPadding()
                                .padding(end = 24.dp, bottom = 100.dp)
                                .size(38.dp)
                                .clip(CircleShape)
                                .background(Color.Black.copy(alpha = 0.45f))
                                .border(1.dp, Color.White.copy(alpha = 0.22f), CircleShape)
                                .clickable { muted = !muted },
                            contentAlignment = Alignment.Center,
                        ) {
                            Icon(
                                if (muted) Icons.Default.VolumeOff else Icons.Default.VolumeUp,
                                LocaleStore.text(if (muted) "소리 켜기" else "소리 끄기", if (muted) "Unmute" else "Mute"),
                                tint = Color.White,
                                modifier = Modifier.size(16.dp),
                            )
                        }
                    }

                    // 눌러서 멈췄을 때만 표시한다. 자동으로 멈춘 건 화면 밖이라 보일 일이 없다.
                    if (isCurrent && currentIsVideo && pausedByTap) {
                        Box(
                            Modifier.align(Alignment.Center).size(72.dp).clip(CircleShape).background(Color.Black.copy(alpha = 0.45f)),
                            contentAlignment = Alignment.Center,
                        ) { Icon(Icons.Default.PlayArrow, null, tint = Color.White, modifier = Modifier.size(34.dp)) }
                    }

                    // 글 없이 사진·영상만 보여 준다. 하트 하나만 오른쪽 아래에 얹는다(iOS 와 같다).
                    val liked = post.id in likedIds
                    Box(
                        Modifier
                            .align(Alignment.BottomEnd)
                            .navigationBarsPadding()
                            .padding(end = 24.dp, bottom = 44.dp)
                            .size(44.dp)
                            .clickable(
                                interactionSource = remember { MutableInteractionSource() },
                                indication = null,
                            ) { like(post) },
                        contentAlignment = Alignment.Center,
                    ) {
                        Icon(
                            if (liked) Icons.Default.Favorite else Icons.Default.FavoriteBorder,
                            LocaleStore.text("좋아요", "Like"),
                            tint = if (liked) DokiColors.LikePink else Color.White,
                            modifier = Modifier.size(26.dp),
                        )
                    }
                }
            }

            // 쇼츠와 같은 하트 연출.
            HeartBurstEffect(burstTrigger)

            // 쇼츠와 같은 자리·같은 모양의 뒤로가기(iOS 와 같다).
            Box(
                Modifier
                    .statusBarsPadding()
                    .padding(start = 16.dp, top = 12.dp)
                    .size(38.dp)
                    .clip(CircleShape)
                    .background(Color.Black.copy(alpha = 0.35f))
                    .border(1.dp, Color.White.copy(alpha = 0.2f), CircleShape)
                    .clickable(onClick = onClose),
                contentAlignment = Alignment.Center,
            ) {
                Icon(Icons.Default.ArrowBack, LocaleStore.text("닫기", "Close"), tint = Color.White, modifier = Modifier.size(18.dp))
            }
        }
    }
}

@Composable
private fun ResolvedMedia(item: LikedViewerItem, repository: DokiRepository?, playing: Boolean, muted: Boolean) {
    var resolved by remember(item) { mutableStateOf<ShortItem?>(null) }
    var loading by remember(item) { mutableStateOf(item.short != null) }
    var failed by remember(item) { mutableStateOf(false) }
    var retry by remember(item) { mutableIntStateOf(0) }
    LaunchedEffect(item, retry) {
        if (item.short != null && repository != null) {
            loading = true
            resolved = runCatching { repository.resolveLikedShort(item.short) }.getOrNull()
            failed = resolved?.videoUrl.isNullOrBlank()
            loading = false
        }
    }
    val uri = if (item.short != null) resolved?.videoUrl else item.url
    val video = if (item.short != null) resolved?.isPhoto == false else item.isVideo
    Box(Modifier.fillMaxSize(), contentAlignment = Alignment.Center) {
        when {
            loading -> CircularProgressIndicator(color = Color.White)
            failed || uri.isNullOrBlank() -> Column(horizontalAlignment = Alignment.CenterHorizontally) {
                Text(LocaleStore.text("미디어를 불러오지 못했어요", "Could not load media"), color = Color.White)
                TextButton(onClick = { failed = false; retry += 1 }) { Text(LocaleStore.text("다시 시도", "Retry")) }
            }
            video -> androidx.compose.runtime.key(retry) {
                ResourceVideo(uri, Modifier.fillMaxSize(), isPlaying = playing, isMuted = muted, onError = { failed = true })
            }
            else -> DokiImage(uri, null, ContentScale.Fit, Modifier.fillMaxSize())
        }
    }
}

/** 뷰어가 넘기는 한 칸. 숏츠든 게시물이든 같은 형태다. */
private data class LikedViewerItem(val url: String?, val isVideo: Boolean, val title: String?, val short: LikedShort? = null)

/**
 * 좋아요한 것만 이어서 훑는 전체화면. 세로로 넘긴다. iOS `LikedMediaViewer` 이식.
 *
 * 영상은 지금 보고 있는 한 편만 재생한다. 벗어나면 멈추고, 다시 오면 처음부터 튼다.
 */
@Composable
private fun LikedMediaViewer(
    items: List<LikedViewerItem>,
    repository: DokiRepository? = null,
    startIndex: Int,
    onClose: () -> Unit,
) {
    Dialog(
        onDismissRequest = onClose,
        properties = DialogProperties(usePlatformDefaultWidth = false, decorFitsSystemWindows = false),
    ) {
        val pagerState = rememberPagerState(
            initialPage = startIndex.coerceIn(0, (items.size - 1).coerceAtLeast(0)),
            pageCount = { items.size },
        )
        var muted by remember { mutableStateOf(false) }
        var pausedByTap by remember { mutableStateOf(false) }
        // 다른 칸으로 넘어가면 멈춤 상태는 풀린다 — 멈춘 채 도착한 영상은 고장으로 읽힌다.
        LaunchedEffect(pagerState.currentPage) { pausedByTap = false }

        Box(Modifier.fillMaxSize().background(Color.Black)) {
            VerticalPager(state = pagerState, modifier = Modifier.fillMaxSize()) { page ->
                val item = items[page]
                val isCurrent = pagerState.currentPage == page
                Box(
                    Modifier.fillMaxSize().clickable(
                        indication = null,
                        interactionSource = remember { MutableInteractionSource() },
                    ) { if (item.isVideo) pausedByTap = !pausedByTap },
                ) {
                    ResolvedMedia(item, repository, isCurrent && !pausedByTap, muted)

                    if (item.isVideo && isCurrent && pausedByTap) {
                        Box(
                            Modifier.align(Alignment.Center).size(72.dp).clip(CircleShape).background(Color.Black.copy(alpha = 0.45f)),
                            contentAlignment = Alignment.Center,
                        ) { Icon(Icons.Default.PlayArrow, null, tint = Color.White, modifier = Modifier.size(34.dp)) }
                    }
                    if (item.isVideo) {
                        Box(
                            Modifier.align(Alignment.BottomEnd).padding(end = 24.dp, bottom = 90.dp)
                                .size(38.dp).clip(CircleShape).background(Color.Black.copy(alpha = 0.45f))
                                .border(1.dp, Color.White.copy(alpha = 0.22f), CircleShape)
                                .clickable { muted = !muted },
                            contentAlignment = Alignment.Center,
                        ) {
                            Icon(if (muted) Icons.Default.VolumeOff else Icons.Default.VolumeUp, null, tint = Color.White, modifier = Modifier.size(16.dp))
                        }
                    }
                    if (!item.title.isNullOrEmpty()) {
                        Text(
                            item.title, color = Color.White, fontSize = 15.sp, fontWeight = FontWeight.Bold,
                            modifier = Modifier.align(Alignment.BottomStart).padding(start = 24.dp, bottom = 96.dp),
                        )
                    }
                }
            }
            Box(
                Modifier.statusBarsPadding().padding(start = 20.dp, top = 16.dp)
                    .size(40.dp).clip(CircleShape).background(Color.Black.copy(alpha = 0.4f))
                    .clickable(onClick = onClose),
                contentAlignment = Alignment.Center,
            ) {
                Icon(Icons.Default.Close, LocaleStore.text("닫기", "Close"), tint = Color.White, modifier = Modifier.size(18.dp))
            }
        }
    }
}

/**
 * 본인인증은 앱 안 WebView 의 KCP 창에서 한다([IdentityVerificationActivity]). 외부 브라우저로 보내지 않는다.
 * 서버 설정(android.identity_verification)이 꺼져 있으면 아무 일도 하지 않는다.
 */
private fun openIdentityVerification(context: Context) = IdentityVerificationFlow.open(context)

/**
 * 본인인증 전이라 못 보는 숏츠를 덮는 막. 자물쇠와 짧은 안내만 — 나이 숫자·등급 문구는 쓰지 않는다.
 * 인증은 앱 안 본인인증 화면으로 보낸다(`android.identity_verification` 이 꺼져 있으면 안내만).
 */
@Composable
private fun AdultLockOverlay(onVerify: () -> Unit, modifier: Modifier = Modifier, reason: String? = null) {
    fun t(ko: String, en: String) = LocaleStore.text(ko, en)
    val mode = ContentLock.sheetMode(reason, RemoteConfig.current.identityVerificationEnabled, DokiSession.isMember)
    Column(
        modifier
            .clip(RoundedCornerShape(20.dp))
            .background(Color.Black.copy(alpha = 0.55f))
            .padding(horizontal = 22.dp, vertical = 20.dp),
        horizontalAlignment = Alignment.CenterHorizontally,
        verticalArrangement = Arrangement.spacedBy(8.dp),
    ) {
        Icon(Icons.Default.Lock, null, tint = Color.White, modifier = Modifier.size(26.dp))
        val (title, detail) = lockSheetTexts(LockSubject.Content, mode)
        Text(title, color = Color.White, fontSize = 15.sp, fontWeight = FontWeight.Bold, textAlign = TextAlign.Center)
        detail?.let { Text(it, color = Color.White.copy(alpha = 0.7f), fontSize = 12.sp, textAlign = TextAlign.Center) }
        if (mode == LockSheetMode.Verify) {
            Button(
                onClick = onVerify,
                shape = CircleShape,
                colors = ButtonDefaults.buttonColors(containerColor = DokiColors.AccentBlue),
                modifier = Modifier.padding(top = 4.dp).height(40.dp),
            ) {
                Text(t("본인인증하기", "Verify identity"), color = Color.White, fontSize = 14.sp, fontWeight = FontWeight.Bold)
            }
        }
    }
}

/** 잠금 안내의 제목·보조 문구. 나이 숫자·등급 문구 없이 중립적으로만 쓴다(대표 지시). */
private fun lockSheetTexts(subject: LockSubject, mode: LockSheetMode): Pair<String, String?> {
    fun t(ko: String, en: String) = LocaleStore.text(ko, en)
    val verifyTitle = when (subject) {
        LockSubject.Character -> t("본인인증을 하면 만날 수 있어요", "Verify your identity to meet this character")
        LockSubject.Content -> t("본인인증을 하면 볼 수 있어요", "Verify your identity to view this")
    }
    return when (mode) {
        LockSheetMode.Verify -> verifyTitle to null
        LockSheetMode.SignInFirst -> verifyTitle to t("로그인한 뒤 본인인증을 할 수 있어요", "Sign in first to verify your identity")
        LockSheetMode.NotYetAvailable -> t("지금은 앱에서 열 수 없어요", "This isn't available in the app yet") to
            t("곧 열릴 예정이에요", "It's coming soon")
        LockSheetMode.NotAllowed -> t("이 계정으로는 열 수 없어요", "This can't be opened with this account") to null
    }
}

/**
 * 잠긴 캐릭터·숏츠·게시글을 눌렀을 때(또는 서버가 403 으로 막았을 때) 뜨는 시트.
 * [본인인증하기] 는 앱 안 KCP 로 보낸다. 진입점이 꺼져 있으면 버튼 없이 "아직" 안내만 한다.
 */
@OptIn(ExperimentalMaterial3Api::class)
@Composable
private fun ContentLockSheet(prompt: ContentLockPrompt, onVerify: () -> Unit, onDismiss: () -> Unit) {
    fun t(ko: String, en: String) = LocaleStore.text(ko, en)
    val mode = ContentLock.sheetMode(prompt.reason, RemoteConfig.current.identityVerificationEnabled, DokiSession.isMember)
    // 해외는 본인인증이 아니라 "18세 이상" 확인이다 — 문구도 그쪽으로.
    val selfDeclare = ContentLock.normalize(prompt.reason) == ContentLock.SELF_DECLARATION
    val (title, detail) = if (selfDeclare && mode == LockSheetMode.Verify) {
        t("18세 이상만 볼 수 있어요", "Only for ages 18 and up") to null
    } else if (selfDeclare && mode == LockSheetMode.SignInFirst) {
        t("18세 이상만 볼 수 있어요", "Only for ages 18 and up") to t("로그인한 뒤 이용할 수 있어요.", "Sign in to continue.")
    } else lockSheetTexts(prompt.subject, mode)
    ModalBottomSheet(
        onDismissRequest = onDismiss,
        containerColor = DokiColors.Surface,
        sheetState = rememberModalBottomSheetState(skipPartiallyExpanded = true),
    ) {
        Column(
            Modifier.fillMaxWidth().navigationBarsPadding().padding(horizontal = 24.dp).padding(bottom = 28.dp),
            horizontalAlignment = Alignment.CenterHorizontally,
            verticalArrangement = Arrangement.spacedBy(12.dp),
        ) {
            Box(
                Modifier.size(52.dp).clip(CircleShape).background(DokiColors.RomancePink.copy(alpha = 0.14f)),
                contentAlignment = Alignment.Center,
            ) {
                Icon(Icons.Default.Lock, null, tint = DokiColors.RomancePink, modifier = Modifier.size(24.dp))
            }
            Text(title, color = DokiColors.PrimaryText, fontSize = 17.sp, fontWeight = FontWeight.Bold, textAlign = TextAlign.Center)
            detail?.let { Text(it, color = DokiColors.SecondaryText, fontSize = 13.sp, textAlign = TextAlign.Center) }
            if (mode == LockSheetMode.Verify) {
                Button(
                    onClick = onVerify,
                    shape = CircleShape,
                    colors = ButtonDefaults.buttonColors(containerColor = DokiColors.RomancePink),
                    modifier = Modifier.fillMaxWidth().padding(top = 8.dp).height(50.dp),
                ) {
                    Text(if (selfDeclare) t("확인하기", "Continue") else t("본인인증하기", "Verify identity"), color = Color.White, fontSize = 15.sp, fontWeight = FontWeight.Bold)
                }
            }
            TextButton(onClick = onDismiss, modifier = Modifier.fillMaxWidth()) {
                Text(t("닫기", "Close"), color = DokiColors.SecondaryText, fontSize = 14.sp, fontWeight = FontWeight.SemiBold)
            }
        }
    }
}

/**
 * 본인인증 — 결제와 성인 콘텐츠의 관문이라 MY 맨 위에 둔다. 미인증이면 멤버십 카드와
 * 같은 크기의 진한 카드, 인증했으면 얇은 상태 줄. iOS `SettingsView.identitySection` 과 같다.
 */
@Composable
private fun IdentityCard(status: IdentityStatus, onVerify: () -> Unit) {
    fun t(ko: String, en: String) = LocaleStore.text(ko, en)
    if (status.verified) {
        Row(
            Modifier
                .fillMaxWidth()
                .clip(RoundedCornerShape(14.dp))
                .background(DokiColors.Surface)
                .border(1.dp, DokiColors.Border, RoundedCornerShape(14.dp))
                .padding(horizontal = 14.dp, vertical = 10.dp),
            verticalAlignment = Alignment.CenterVertically,
        ) {
            Icon(Icons.Default.Verified, null, tint = DokiColors.SecondaryText, modifier = Modifier.size(16.dp))
            Spacer(Modifier.width(8.dp))
            Text(
                t("본인인증 완료", "Identity verified"),
                color = DokiColors.SecondaryText,
                fontSize = 12.sp,
                fontWeight = FontWeight.SemiBold,
            )
        }
        return
    }
    Row(
        Modifier
            .fillMaxWidth()
            .clip(RoundedCornerShape(18.dp))
            .clickable(onClick = onVerify)
            .background(DokiColors.PrimaryText)
            .padding(16.dp),
        verticalAlignment = Alignment.CenterVertically,
    ) {
        Box(Modifier.size(44.dp).clip(CircleShape).background(DokiColors.Background.copy(alpha = 0.2f)), contentAlignment = Alignment.Center) {
            Icon(Icons.Default.Verified, null, tint = DokiColors.Background, modifier = Modifier.size(22.dp))
        }
        Spacer(Modifier.width(14.dp))
        Column(Modifier.weight(1f)) {
            Text(t("본인인증을 완료해 주세요", "Verify your identity"), color = DokiColors.Background, fontSize = 15.sp, fontWeight = FontWeight.Bold)
            Text(t("크레딧 결제와 일부 콘텐츠 이용에 필요해요", "Required for credit purchases and some content"), color = DokiColors.Background.copy(alpha = 0.8f), fontSize = 12.sp, maxLines = 1)
        }
        Icon(Icons.Default.ChevronRight, null, tint = DokiColors.Background.copy(alpha = 0.9f), modifier = Modifier.size(18.dp))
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
            Text(LocaleStore.text("프리미엄 멤버십", "Premium membership"), color = Color.White, fontSize = 15.sp, fontWeight = FontWeight.Bold)
            Text(LocaleStore.text("매일 100 크레딧 · 무제한 영상통화", "100 credits daily · Unlimited video calls"), color = Color.White.copy(alpha = 0.85f), fontSize = 12.sp, maxLines = 1)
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
            subtitle?.let { Text(it, color = DokiColors.SecondaryText, fontSize = 12.sp) }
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
                            Text(it, color = Color.White, fontSize = 12.sp, fontWeight = FontWeight.Bold, modifier = Modifier.padding(start = 8.dp).clip(CircleShape).background(DokiColors.CallGreen).padding(horizontal = 8.dp, vertical = 4.dp))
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
            Text(LocaleStore.text("매일 {n} 크레딧", "{n} credits daily").replace("{n}", plan.dailyCredits.toString()), color = DokiColors.CallGreen, fontSize = 13.sp, fontWeight = FontWeight.Bold, modifier = Modifier.padding(top = 10.dp).clip(CircleShape).background(DokiColors.CallGreen.copy(alpha = 0.12f)).padding(horizontal = 10.dp, vertical = 6.dp))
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
            Box(Modifier.size(44.dp).clip(CircleShape).background(if (stage.locked) DokiColors.MutedFill else DokiColors.RomancePink.copy(alpha = 0.14f)), contentAlignment = Alignment.Center) {
                Icon(if (stage.locked) Icons.Default.Lock else Icons.Default.Videocam, null, tint = if (stage.locked) DokiColors.SecondaryText else DokiColors.RomancePink)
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
        IconButton(onClick = onBack) { Icon(Icons.Default.ArrowBack, LocaleStore.text("뒤로", "Back"), tint = DokiColors.PrimaryText) }
        Text(title, color = DokiColors.PrimaryText, fontSize = 18.sp, fontWeight = FontWeight.Bold, modifier = Modifier.weight(1f), textAlign = TextAlign.Center)
        Spacer(Modifier.size(48.dp))
    }
}


@Composable
private fun DebugSuccessVisualPreview(initial: String) {
    var phase by remember { mutableStateOf(initial) }
    var previewPhoto by remember { mutableStateOf<String?>(null) }
    LaunchedEffect(Unit) { previewPhoto = DokiRepository().fetchStageCatalog("2")?.artwork?.get(1)?.photoUrl }
    if (phase == "success") {
        CallResultOverlay(CallOutcome(true, 1, null, null), "이서연", null, 1, CallStage(2, "썸타는 중", ""), false,
            onNextStage = { phase = "clear" }, onRetry = {}, onProfile = {}, onClose = { phase = "clear" })
    } else if (phase == "final") {
        GirlfriendRevealAndroid("이서연", previewPhoto, onClose = { phase = "success" })
    } else {
        LaunchedEffect(phase) { if (phase == "clear") { delay(1650); phase = "unlock" } }
        Box(Modifier.fillMaxSize().background(DokiColors.Background), contentAlignment = Alignment.Center) {
            Box(Modifier.fillMaxWidth(0.84f).fillMaxHeight(0.72f).clip(RoundedCornerShape(28.dp)).background(Color(0xFF302A31))) {
                androidx.compose.runtime.key(phase) { StageCelebration(if (phase == "clear") 1 else 2, phase == "clear") }
            }
        }
    }
}

@Composable
private fun ShortsFeedStatus(loading: Boolean, failed: Boolean, onRetry: () -> Unit) {
    Row(
        Modifier.padding(12.dp).clip(CircleShape).background(Color.Black.copy(alpha = 0.86f))
            .padding(horizontal = 16.dp).heightIn(min = 48.dp),
        verticalAlignment = Alignment.CenterVertically,
        horizontalArrangement = Arrangement.spacedBy(10.dp),
    ) {
        if (loading) {
            CircularProgressIndicator(Modifier.size(18.dp), color = Color.White, strokeWidth = 2.dp)
            Text(LocaleStore.text("쇼츠를 불러오는 중", "Loading shorts"), color = Color.White, fontSize = 13.sp)
        } else if (failed) {
            Text(LocaleStore.text("쇼츠를 불러오지 못했어요", "Couldn't load shorts"), color = Color.White, fontSize = 13.sp)
            TextButton(onClick = onRetry) {
                Text(LocaleStore.text("다시 시도", "Retry"), color = Color.White)
            }
        }
    }
}

/**
 * 디버그 빌드 전용: 사진 채팅(photo_chat) 인트로를 샘플 데이터로 바로 연다.
 * 샘플은 src/debug/assets 에만 있어 릴리스에는 들어가지 않는다(BuildConfig.DEBUG 로도 막는다).
 */
@Composable
private fun DebugStageIntroPreview(sample: String, locked: Boolean, autoplay: Boolean, stagePhoto: String?) {
    val context = LocalContext.current
    val panels = remember(sample) {
        runCatching {
            val json = org.json.JSONObject(context.assets.open("stage-photo-chat-all.json").bufferedReader().use { it.readText() })
            com.dokilabs.android.network.parseStageIntroPanels(json.optJSONArray(sample))
        }.getOrDefault(emptyList())
    }
    val name = mapOf("seoyeon" to "이서연", "haeun" to "이하은", "sera" to "박세라", "somin" to "한소민", "jian" to "서지안", "gyuri" to "규리", "harin" to "하린")[sample.substringBefore('-')] ?: "Preview"
    val character = DokiCharacter(id = "debug", name = name, handle = "debug", description = "", followers = "0", posts = 0, online = true, hue = 0f,
        imageUrl = panels.lastOrNull { it.type == "PHOTO" }?.image)
    val stage = CallStage(index = sample.substringAfter('-').toIntOrNull() ?: 1, title = "Stage", subtitle = "", locked = locked, previousName = if (locked) "Stage 1" else null)
    var opened by remember { mutableIntStateOf(0) }
    key(opened) {
        StageStorySheet(character = character, stage = stage, repository = remember { DokiRepository() }, art = DokiRepository.StageArtwork(photoUrl = stagePhoto, introPanels = panels,
            // 서연 2 는 실제 단계 영상으로 표지 배경 영상을 확인한다.
            previewUrl = if (sample == "seoyeon-2") "https://cdn.dev.dokilabs.com/api-svc/characters/2/profile/9fb8d1576b6e4ec1875ecf90794c564e/original.mp4" else null), previousName = stage.previousName,
            onDismiss = { opened += 1 },
            onStart = { android.widget.Toast.makeText(context, "onStart (debug)", android.widget.Toast.LENGTH_SHORT).show(); opened += 1 },
            qaAutoplay = autoplay && opened == 0,
            onQaMarker = { android.util.Log.i("PhotoChatQA", "marker=$it stage=$sample") })
    }
}


/** 서버 콘텐츠 언어 코드 → (앱 언어 코드, 그 언어로 쓴 이름). 통화 언어 안내가 쓴다. */
private val CALL_LANGUAGE_UI = mapOf(
    "ko" to ("ko-KR" to "한국어"),
    "en" to ("en-US" to "English"),
    "ja" to ("ja-JP" to "日本語"),
    "hi" to ("hi-IN" to "हिन्दी"),
    "es" to ("es-ES" to "Español"),
    "yue" to ("zh-HK" to "廣東話"),
)

/** 언어 때문에 멈춘 여자친구 바로 걸기. [source] 는 건 화면, [connect] 는 고른 단계로 연결 화면에 가는 길. */
private data class CallLanguageEntry(
    val character: DokiCharacter,
    val block: CallStartResult.VoiceLanguageUnavailable,
    val source: AppScreen,
    val connect: () -> Unit,
)

/**
 * "이 언어로는 아직 통화할 수 없어요" 안내. 통화 화면(서버 409)과 연결 전(캐릭터 상세 `call_locales`)이
 * 같은 안내를 쓴다(웹 `CallLanguageDialog` 와 같다).
 *
 * @param onSwitch 바꿀 앱 언어 코드(`ko-KR` 등). 바꾸는 일은 부르는 쪽이 [switchCallLanguage] 로 한다.
 * @param onDismissRequest 바깥을 눌렀을 때. 통화 화면은 고르게 하려고 아무것도 안 한다.
 */
@Composable
private fun CallLanguageDialog(
    characterName: String,
    block: CallStartResult.VoiceLanguageUnavailable,
    onSwitch: (String) -> Unit,
    onLeave: () -> Unit,
    onDismissRequest: () -> Unit = {},
) {
    fun t(ko: String, en: String) = LocaleStore.text(ko, en)
    // 음성이 있는 언어 중 한국어를 먼저 권한다(모든 캐릭터의 기본 언어). 없으면 첫 번째.
    val target = (block.available.firstOrNull { it == "ko" } ?: block.available.firstOrNull())
        ?.let { CALL_LANGUAGE_UI[it] }
    AlertDialog(
        onDismissRequest = onDismissRequest,
        title = { Text(t("이 언어로는 아직 통화할 수 없어요", "Calls aren't available in this language yet")) },
        text = {
            Text(
                if (target != null) {
                    t("{name}은(는) 아직 지금 언어로 말하지 못해요. {lang}(으)로 바꾸면 바로 통화할 수 있어요.",
                        "{name} can't speak your language yet. Switch to {lang} to start the call.")
                        .replace("{lang}", target.second)
                } else {
                    t("{name}은(는) 아직 지금 언어로 말하지 못해요.", "{name} can't speak your language yet.")
                }.replace("{name}", characterName),
            )
        },
        confirmButton = {
            if (target != null) {
                Button(onClick = { onSwitch(target.first) }) {
                    Text(t("{lang}(으)로 바꾸고 통화하기", "Switch to {lang} and call").replace("{lang}", target.second))
                }
            }
        },
        dismissButton = {
            OutlinedButton(onClick = onLeave) { Text(t("나가기", "Leave")) }
        },
    )
}

/**
 * 통화 언어 안내의 '바꾸고 통화하기'. 앱 언어를 바로 바꾸고 계정 언어 저장을 [scope] 에서 돈다.
 * 반환한 Job 이 끝나면 저장까지 끝났다. 새 통화 시작(`startCall`)은 여기서 고른 언어를 기다려 맞추므로
 * 연결 전에는 끝나기를 기다리지 않고 바로 건다 — [scope] 는 화면이 바뀌어도 살아 있는 것이어야 한다.
 */
private fun switchCallLanguage(
    context: android.content.Context,
    repository: DokiRepository,
    scope: kotlinx.coroutines.CoroutineScope,
    appLocale: String,
): kotlinx.coroutines.Job {
    val version = repository.recordLocaleSelection(appLocale)
    LocaleStore.set(context, appLocale)
    return scope.launch { repository.updatePreferredLocale(appLocale, !DokiSession.isMember, version) }
}
