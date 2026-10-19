package com.dokilabs.android

import android.app.Activity
import android.os.Build
import android.provider.Settings
import androidx.compose.animation.AnimatedVisibility
import androidx.compose.animation.Crossfade
import androidx.compose.animation.animateColorAsState
import androidx.compose.animation.core.Animatable
import androidx.compose.animation.core.CubicBezierEasing
import androidx.compose.animation.core.RepeatMode
import androidx.compose.animation.core.StartOffset
import androidx.compose.animation.core.animateDpAsState
import androidx.compose.animation.core.animateFloat
import androidx.compose.animation.core.animateFloatAsState
import androidx.compose.animation.core.infiniteRepeatable
import androidx.compose.animation.core.keyframes
import androidx.compose.animation.core.rememberInfiniteTransition
import androidx.compose.animation.core.snap
import androidx.compose.animation.core.tween
import androidx.compose.animation.fadeIn
import androidx.compose.animation.slideInVertically
import androidx.compose.animation.slideOutVertically
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.interaction.MutableInteractionSource
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.filled.ArrowBack
import androidx.compose.material.icons.filled.PlayArrow
import androidx.compose.material3.CircularProgressIndicator
import androidx.compose.material3.Icon
import androidx.compose.material3.IconButton
import androidx.compose.material3.Text
import androidx.compose.runtime.*
import androidx.compose.ui.Alignment
import androidx.compose.ui.BiasAlignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.alpha
import androidx.compose.ui.draw.blur
import androidx.compose.ui.draw.clip
import androidx.compose.ui.draw.clipToBounds
import androidx.compose.ui.draw.drawBehind
import androidx.compose.ui.draw.scale
import androidx.compose.ui.draw.shadow
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Rect
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.Paint
import androidx.compose.ui.graphics.Shadow
import androidx.compose.ui.graphics.drawscope.drawIntoCanvas
import androidx.compose.ui.graphics.graphicsLayer
import androidx.compose.ui.graphics.nativeCanvas
import androidx.compose.ui.graphics.toArgb
import androidx.compose.ui.layout.ContentScale
import androidx.compose.ui.layout.boundsInWindow
import androidx.compose.ui.layout.layout
import androidx.compose.ui.layout.onGloballyPositioned
import androidx.compose.ui.layout.positionInWindow
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.platform.LocalView
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.Constraints
import androidx.compose.ui.unit.IntOffset
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.lerp
import androidx.compose.ui.unit.sp
import androidx.core.view.WindowCompat
import coil.compose.AsyncImage
import coil.imageLoader
import coil.request.ImageRequest
import com.dokilabs.android.data.LocaleStore
import com.dokilabs.android.network.DokiRepository
import kotlinx.coroutines.CompletableDeferred
import kotlinx.coroutines.delay
import kotlinx.coroutines.withTimeoutOrNull
import kotlin.math.roundToInt

/*
 * 만남 전 이야기 · 사진 채팅(photo_chat).
 * 명세 docs/specs/2026-10-05-stage-photo-chat.md, 시안 docs/prototypes/stage-photo-chat-2026-10-05.html.
 *
 * 앱은 렌더러다 — 문구·사진·순서는 전부 서버 패널이 정하고, 여기에는 화면 고정 문구만 있다.
 * 타임라인은 LaunchedEffect 하나가 돌린다. 화면을 떠나면 코루틴이 같이 취소되고, 다시 들어오면 처음부터다.
 */

internal const val PHOTO_CHAT_LAYOUT = "photo_chat"

internal fun isPhotoChatLayout(panels: List<DokiRepository.StageIntroPanel>): Boolean =
    panels.firstNotNullOfOrNull { it.presentation }?.layout == PHOTO_CHAT_LAYOUT

/**
 * 명세의 `timing` 기본값(ms). 서버의 `presentation.timing` 이 키별로 덮는다. 모르는 키는 무시한다.
 * 앱 재심사 없이 서버로 바꿀 수 있게 값은 기본값으로만 둔다(docs/specs/2026-10-14-stage-intro-tuning.md §4).
 */
internal data class PhotoChatTiming(
    val typingMs: Long = 600,
    val messageGapMs: Long = 900,
    // 2026-10-18 글 써지는 속도를 45ms 하나로 맞춘다(프롤로그·자막·첫마디, 처음 45·55·60). 서버 timing 덮어쓰기는 그대로 이긴다.
    val charMs: Long = 45,
    val subCharMs: Long = 45,
    val prologueHoldMs: Long = 1000,
    val subHoldMs: Long = 900,
    val photoLoadingMs: Long = 1300,
    val photoHoldMs: Long = 900,
    val expandMs: Long = 750,
    val crossfadeMs: Long = 1600,
    val choiceConfirmMs: Long = 320,
    /** 프롤로그 글을 지울 때 글자당 ms. 0 이면 한 번에 비운다(2026-10-14). 14 면 예전처럼 뒤에서부터 지운다. */
    val eraseCharMs: Long = 0,
    /** 첫마디(ending_line) 글자 속도. 2026-10-18 45ms 로 통일(처음 60). */
    val endingCharMs: Long = 45,
) {
    companion object {
        fun from(overrides: Map<String, Int>): PhotoChatTiming {
            val base = PhotoChatTiming()
            fun pick(key: String, fallback: Long) = overrides[key]?.takeIf { it >= 0 }?.toLong() ?: fallback
            return PhotoChatTiming(
                typingMs = pick("typing_ms", base.typingMs),
                messageGapMs = pick("message_gap_ms", base.messageGapMs),
                charMs = pick("char_ms", base.charMs),
                subCharMs = pick("sub_char_ms", base.subCharMs),
                prologueHoldMs = pick("prologue_hold_ms", base.prologueHoldMs),
                subHoldMs = pick("sub_hold_ms", base.subHoldMs),
                photoLoadingMs = pick("photo_loading_ms", base.photoLoadingMs),
                photoHoldMs = pick("photo_hold_ms", base.photoHoldMs),
                expandMs = pick("expand_ms", base.expandMs),
                crossfadeMs = pick("crossfade_ms", base.crossfadeMs),
                choiceConfirmMs = pick("choice_confirm_ms", base.choiceConfirmMs),
                eraseCharMs = pick("erase_char_ms", base.eraseCharMs),
                endingCharMs = pick("ending_char_ms", base.endingCharMs),
            )
        }
    }
}

/** PHOTO 중 그녀의 프로필 사진(`profile`). 장면 사진이 아니다 — 채팅방에서만 원형을 눌러 훔쳐본다. */
internal fun isProfilePhoto(panel: DokiRepository.StageIntroPanel): Boolean =
    panel.type == "PHOTO" && !panel.image.isNullOrBlank() && panel.profile != null

/** 채팅방의 그녀 원형: 그 단계 feed 에 프로필 사진이 있으면 그 사진, 없으면 받은 프로필 → 마지막 장면 사진 → 무대 사진. */
internal fun photoChatAvatar(feed: List<DokiRepository.StageIntroPanel>, avatarUrl: String?, stagePhoto: String?): String? =
    feed.firstOrNull(::isProfilePhoto)?.image ?: avatarUrl ?: photoChatScenePhotos(feed).lastOrNull() ?: stagePhoto

/** 장면 배경으로 쓰는 사진들. 프로필 사진은 넣지 않는다. */
internal fun photoChatScenePhotos(feed: List<DokiRepository.StageIntroPanel>): List<String> =
    feed.filter { it.type == "PHOTO" && !isProfilePhoto(it) }.mapNotNull { it.image }

// 프로필 사진 훔쳐보기(docs/specs/2026-10-14-stage-intro-tuning.md §3)
private const val PEEK_WAIT_MS = 600L
private const val PEEK_TAP_MS = 220L
private const val PEEK_EXPAND_MS = 550
private const val PEEK_OPEN_MS = 560L
private const val PEEK_AFTER_MS = 300L

private val KnownTypes = setOf("MONOLOGUE", "MESSAGE", "CHOICE", "PHOTO", "TRANSITION", "ARRIVAL")

/** 이 화면이 읽는 패널. `no` 순, 모르는 타입·선택지가 둘 미만인 CHOICE·사진 없는 PHOTO 는 건너뛴다. */
internal fun photoChatFeed(panels: List<DokiRepository.StageIntroPanel>): List<DokiRepository.StageIntroPanel> {
    val prologue = storyProloguePanels(panels).map { it.no }.toSet()
    return panels.sortedBy { it.no }.filter { p ->
        p.no !in prologue && p.type in KnownTypes &&
            (p.type != "CHOICE" || p.choices.size >= 2) && (p.type != "PHOTO" || !p.image.isNullOrBlank())
    }
}

// ── 색 (명세·시안 그대로) ──
private val Ink = Color(0xFF07080A)
private val Muted = Color(0xFF7C8590)
private val Line = Color(0xFFE8EDF0)
private val ChatBg = Color(0xFFF8F9FB)
private val Me = Color(0xFF2478FF)
private val Pink = Color(0xFFFF578A)
private val PinkSoft = Color(0xFFFFE6EE)
private val PinkInk = Color(0xFF7A2445)
private val TimeInk = Color(0xFF4B535D)
private val FaceAlignment = BiasAlignment(0f, -0.7f)      // 프로필: 얼굴(위 15%) 기준
private val SceneAlignment = BiasAlignment(0f, -0.64f)    // 장면 사진: 세로 18%
private val EaseOut = CubicBezierEasing(0.22f, 1f, 0.36f, 1f)
private val ExpandEase = CubicBezierEasing(0.6f, 0f, 0.2f, 1f)
private val Thump = CubicBezierEasing(0.2f, 0.9f, 0.3f, 1.3f)

/** 화면 고정 문구. 키는 웹·iOS 와 같은 storyIntro.* — ja·hi 는 번역 표에서, ko·en 은 여기서. */
private fun chrome(key: String, ko: String, en: String): String = LocaleStore.text(key, en).let { if (it == key) ko else it }

private enum class Mode { Prologue, Chat, Scene }

private sealed interface ChatItem { val id: Int }
private data class HerItem(override val id: Int, val text: String, val time: String) : ChatItem
private data class MeItem(override val id: Int, val text: String, val time: String) : ChatItem
private data class ThinkItem(override val id: Int, val text: String) : ChatItem
private data class SysItem(override val id: Int, val text: String) : ChatItem
private class PhotoItem(override val id: Int, val url: String, val time: String) : ChatItem { var loading by mutableStateOf(true) }

/** 원형 자리(`from`, 창 좌표)에서 화면 가득 열리는 프로필 사진. */
private data class ProfileOpen(val image: String, val name: String, val status: String?, val from: Rect)

/** 화면이 그리는 상태. 타임라인 코루틴만 바꾼다. */
private class PhotoChatUi {
    var mode by mutableStateOf(Mode.Prologue)
    var prologueText by mutableStateOf("")
    var pop by mutableIntStateOf(0)
    var banner by mutableStateOf<String?>(null)
    val items = mutableStateListOf<ChatItem>()
    var typing by mutableStateOf(false)
    var sheet by mutableStateOf<DokiRepository.StageIntroPanel?>(null)
    var chosen by mutableStateOf<Int?>(null)
    /** 답장 시트 머리말. null 이면 "{name}에게 보낼 말"(그녀 프로필과 함께). */
    var sheetTitle by mutableStateOf<String?>(null)
    var sceneImage by mutableStateOf<String?>(null)
    var sceneFadeMs by mutableIntStateOf(0)
    var caption by mutableStateOf("")
    var captionQuoted by mutableStateOf(false)
    var captionBig by mutableStateOf(false)
    var captionOut by mutableStateOf(false)
    var showAccept by mutableStateOf(false)
    /** 마지막 대사부터: 자막을 아래 버튼 위(약 30dp)로 올려 둔다. 버튼이 나타날 때 자막이 튀지 않게. */
    var ending by mutableStateOf(false)
    var expandUrl by mutableStateOf<String?>(null)
    var expandFrom by mutableStateOf<Rect?>(null)
    val expand = Animatable(0f)
    /** 맥박치는 원형이 달린 말풍선 id. null 이면 훔쳐보기 중이 아니다. */
    var peekId by mutableStateOf<Int?>(null)
    /** 원형을 누른 자리(창 좌표 중심)에 퍼지는 흰 원. 누를 때마다 새 키. */
    var tapDot by mutableStateOf<Pair<Int, Offset>?>(null)
    var profile by mutableStateOf<ProfileOpen?>(null)
    /** 다 열렸는가 — ✕·이름·상태가 나타난다. */
    var profileFull by mutableStateOf(false)
    /** 0 = 원형 자리, 1 = 화면 가득. reduce motion 에서는 크기 대신 투명도. */
    val profileT = Animatable(0f)
    // 아래는 그리기와 무관한 값 — 상태로 두지 않는다.
    var shotBounds: Rect? = null
    var rootBounds: Rect = Rect.Zero
    var bannerTap: CompletableDeferred<Unit>? = null
    var choiceTap: CompletableDeferred<Int>? = null
    /** 맥박치는 원형을 눌렀다(그 원형의 창 좌표). */
    var peekTap: CompletableDeferred<Rect>? = null
    var peekBounds: Rect? = null
    /** 다 열린 프로필 사진을 눌렀다. 다 열리기 전에는 null 이라 탭이 무시된다. */
    var profileClose: CompletableDeferred<Unit>? = null
    private var nextId = 0
    fun id() = nextId++
}

/** 화면을 누른 것. 글이 써지는 중이면 그 글을 다 보이게(skip), 머무는 중이면 깨운다(wake). */
private class TapGate {
    var skip = false
    var wake: (() -> Unit)? = null
    /** 프로필 훔쳐보기 중: 원형을 눌러야 진행한다. 평소 넘기기는 아무 일도 하지 않는다. */
    var blocked = false
    /** 다 써진 글을 눌러 넘긴 직후 이때까지의 탭(연타)은 무시 — 다음 글이 한 번에 뜨지 않고 써지게(웹 TAP_GRACE_MS). */
    var graceUntil = 0L
    fun tap() {
        if (blocked) return
        val now = android.os.SystemClock.uptimeMillis()
        if (now < graceUntil) return
        wake?.let { graceUntil = now + 700; it() } ?: run { skip = true }
    }
}

@Composable
internal fun PhotoChatStory(
    panels: List<DokiRepository.StageIntroPanel>,
    characterName: String,
    avatarUrl: String?,
    stagePhoto: String?,
    canStart: Boolean,
    lockedNotice: String?,
    onStart: () -> Unit,
    onBack: () -> Unit,
    /** 디버그 자동 재생: 배너와 첫 선택지를 대신 누른다. 운영 경로에서는 false. */
    autoplay: Boolean = false,
    /** 디버그 확인용 지점 알림(prologue·chat·dark·scene·ending). 운영 경로에서는 null. */
    onQaMarker: ((String) -> Unit)? = null,
) {
    val context = LocalContext.current
    val presentation = remember(panels) { panels.firstNotNullOfOrNull { it.presentation } }
    val timing = remember(presentation) { PhotoChatTiming.from(presentation?.timing.orEmpty()) }
    val reduced = remember { runCatching { Settings.Global.getFloat(context.contentResolver, Settings.Global.ANIMATOR_DURATION_SCALE, 1f) == 0f }.getOrDefault(false) }
    val prologue = remember(panels) { storyProloguePanels(panels).filter { !it.text.isNullOrBlank() } }
    val feed = remember(panels) { photoChatFeed(panels) }
    val photos = remember(feed) { photoChatScenePhotos(feed) }
    val avatar = photoChatAvatar(feed, avatarUrl, stagePhoto)
    val ui = remember(panels) { PhotoChatUi() }
    val gate = remember(panels) { TapGate() }

    // 상태 바 글자색: 흰 채팅방에서만 어둡게. 나갈 때는 이야기 시트가 쓰던 밝은 글자로 돌려 둔다.
    val view = LocalView.current
    val insets = remember(view) { (view.context as? Activity)?.window?.let { WindowCompat.getInsetsController(it, view) } }
    LaunchedEffect(ui.mode) {
        insets?.isAppearanceLightStatusBars = ui.mode == Mode.Chat
        insets?.isAppearanceLightNavigationBars = ui.mode == Mode.Chat
    }
    DisposableEffect(insets) { onDispose { insets?.isAppearanceLightStatusBars = false; insets?.isAppearanceLightNavigationBars = false } }

    LaunchedEffect(panels) {
        // 사진은 미리 받아 둔다 — 펼칠 때 빈 화면이 보이면 안 된다.
        (photos + listOfNotNull(avatar, stagePhoto)).distinct().forEach { url ->
            context.imageLoader.enqueue(ImageRequest.Builder(context).data(url).build())
        }
        runTimeline(
            ui, gate, timing, reduced, prologue, feed,
            time = presentation?.time.orEmpty(),
            endingLine = presentation?.endingLine,
            // 사진이 없는 편: 무대 사진 → 프로필 사진 → (없으면) 어두운 배경
            fallbackPhoto = photos.lastOrNull() ?: stagePhoto ?: avatarUrl,
            // 디버그 자동 재생: 확인 지점에서 잠깐 멈춰 화면을 찍을 시간을 준다. 운영 경로는 onQaMarker 가 null 이라 그냥 지나간다.
            mark = { marker -> onQaMarker?.let { it(marker); if (autoplay) delay(2500) } },
            awaitImage = { url -> withTimeoutOrNull(4000) { context.imageLoader.execute(ImageRequest.Builder(context).data(url).build()) } },
            characterName = characterName,
        )
    }

    if (autoplay) {
        LaunchedEffect(ui.banner) { if (ui.banner != null) { delay(1500); ui.bannerTap?.complete(Unit) } }
        LaunchedEffect(ui.sheet) { if (ui.sheet != null) { delay(4000); ui.choiceTap?.complete(0) } }
        LaunchedEffect(ui.peekId) { if (ui.peekId != null) { delay(1500); ui.peekTap?.complete(ui.peekBounds ?: Rect.Zero) } }
        LaunchedEffect(ui.profileFull) { if (ui.profileFull) { delay(2500); ui.profileClose?.complete(Unit) } }
    }

    Box(
        Modifier.fillMaxSize().background(Color(0xFF0F1115))
            .onGloballyPositioned { ui.rootBounds = it.boundsInWindow() }
            .clickable(indication = null, interactionSource = remember { MutableInteractionSource() }) { gate.tap() },
    ) {
        when (ui.mode) {
            Mode.Prologue -> PrologueLayer(ui, characterName, avatar, canStart, reduced, onStart)
            Mode.Chat -> ChatLayer(ui, characterName, avatar, reduced, canStart, onStart, onBack)
            Mode.Scene -> SceneLayer(ui, characterName, avatar, canStart, lockedNotice, reduced, onStart)
        }
        // 말풍선 속 사진이 화면 가득 커진다.
        val from = ui.expandFrom
        val url = ui.expandUrl
        if (from != null && url != null) {
            val t = ui.expand.value
            val root = ui.rootBounds
            val density = LocalDensity.current
            val left = from.left - root.left
            val top = from.top - root.top
            val x = left * (1 - t)
            val y = top * (1 - t)
            val w = from.width + (root.width - from.width) * t
            val h = from.height + (root.height - from.height) * t
            AsyncImage(
                model = url, contentDescription = null, contentScale = ContentScale.Crop, alignment = SceneAlignment,
                modifier = Modifier.offset { IntOffset(x.roundToInt(), y.roundToInt()) }
                    .size(with(density) { w.toDp() }, with(density) { h.toDp() })
                    .clip(RoundedCornerShape(lerp(16.dp, 0.dp, t))),
            )
        }
        ui.tapDot?.let { (key, center) -> key(key) { TapRipple(center - ui.rootBounds.topLeft) { if (ui.tapDot?.first == key) ui.tapDot = null } } }
        ui.profile?.let { ProfileOverlay(ui, it, reduced) }
    }
}

private suspend fun runTimeline(
    ui: PhotoChatUi,
    gate: TapGate,
    timing: PhotoChatTiming,
    reduced: Boolean,
    prologue: List<DokiRepository.StageIntroPanel>,
    feed: List<DokiRepository.StageIntroPanel>,
    time: String,
    endingLine: String?,
    fallbackPhoto: String?,
    mark: suspend (String) -> Unit,
    awaitImage: suspend (String) -> Unit,
    characterName: String,
) {
    // 채팅 없는 편(본편에 MESSAGE 가 없다): 배너·흰 채팅방 없이 어두운 화면에서 이어 간다.
    val chatless = feed.none { it.type == "MESSAGE" && !it.text.isNullOrBlank() }
    // 말풍선 옆 작은 시간: "오후 2:47" → "2:47"
    val bubbleTime = time.substringAfterLast(' ').takeIf { it.isNotBlank() }.orEmpty()

    suspend fun typeInto(value: String, charMs: Long, set: (String) -> Unit) {
        gate.skip = false
        if (reduced) { set(value); return }
        val built = StringBuilder()
        var i = 0
        while (i < value.length) {
            if (gate.skip) { set(value); ui.pop++; gate.skip = false; return }
            val cp = value.codePointAt(i)
            built.appendCodePoint(cp); i += Character.charCount(cp)
            set(built.toString())
            var wait = if (cp == '\n'.code) charMs * 4 else charMs
            while (wait > 0 && !gate.skip) { delay(minOf(15L, wait)); wait -= 15 }
        }
    }
    suspend fun tapWait(ms: Long): Boolean {
        gate.skip = false
        val woke = CompletableDeferred<Unit>()
        gate.wake = { gate.wake = null; woke.complete(Unit) }
        val result = withTimeoutOrNull(ms) { woke.await() } != null
        gate.wake = null
        return result
    }
    suspend fun push(item: ChatItem, wait: Long) { ui.typing = false; ui.items += item; delay(wait) }
    suspend fun herMessage(text: String) {
        ui.typing = true; delay(timing.typingMs)
        push(HerItem(ui.id(), text, bubbleTime), timing.messageGapMs)
    }
    suspend fun showCaption(text: String, charMs: Long, quoted: Boolean = false, big: Boolean = false) {
        // 자막은 한 번에 하나. 앞 것이 있으면 흐려지기 시작하고 400ms 뒤 바꾼다(웹과 같다).
        if (ui.caption.isNotEmpty()) { ui.captionOut = true; delay(400) }
        ui.caption = ""; ui.captionQuoted = quoted; ui.captionBig = big; ui.captionOut = false
        typeInto(text, charMs) { ui.caption = it }
    }
    /** 장면 자막 한 줄: 써지고 sub_hold_ms 머문다. 머무는 중 누르면 바로 다음 글로(웹 subtitle). */
    suspend fun subtitle(text: String, quoted: Boolean = false) {
        showCaption(text, timing.subCharMs, quoted)
        tapWait(timing.subHoldMs)
    }
    fun enterScene(url: String?, fadeMs: Int) {
        ui.sceneFadeMs = fadeMs; ui.sceneImage = url
        ui.typing = false; ui.sheet = null
        ui.mode = Mode.Scene; ui.items.clear()
    }
    var sheetMarked = false
    suspend fun pick(panel: DokiRepository.StageIntroPanel): DokiRepository.StageIntroChoice {
        val answer = CompletableDeferred<Int>()
        ui.chosen = null; ui.choiceTap = answer
        // 채팅 없는 편의 선택은 그녀에게 보내는 답장이 아니다 — 머리말은 패널 글 그대로.
        ui.sheetTitle = if (chatless) panel.text?.takeIf { it.isNotBlank() } else null
        ui.sheet = panel
        if (!sheetMarked) { sheetMarked = true; delay(700); mark("sheet") }
        val index = answer.await()
        ui.chosen = index; delay(timing.choiceConfirmMs)
        ui.sheet = null; ui.choiceTap = null
        return panel.choices[index]
    }

    /**
     * 어두운 화면 가운데 글: 앞 글을 비우고 300ms 쉰 뒤 다음 글을 한 글자씩 쓴다. 쉬는 중 누르면 바로 다음 글로 —
     * 다음 글은 평소처럼 써진다. `erase_char_ms` 가 0(기본, 2026-10-14)이면 한 번에 비우고, 0보다 크면
     * 그 간격으로 뒤에서부터 지운다(지우는 중 누르면 바로 비운다). 웹 eraseDark 와 같다.
     */
    suspend fun eraseCentered() {
        if (ui.prologueText.isEmpty()) return
        if (reduced) { ui.prologueText = ""; return }
        gate.skip = false
        if (timing.eraseCharMs > 0) {
            // 웹처럼 다 보인 글부터 빈 글까지 한 걸음마다 쉰다. 누르면 바로 비우고 쉬지 않는다 — 다음 글은 평소처럼 써진다.
            val full = ui.prologueText
            var end = full.length
            while (true) {
                if (gate.skip) { gate.skip = false; ui.prologueText = ""; return }
                ui.prologueText = full.substring(0, end); delay(timing.eraseCharMs)
                if (end == 0) break
                end = full.offsetByCodePoints(end, -1)
            }
        }
        ui.prologueText = ""
        var wait = 300L
        while (wait > 0 && !gate.skip) { delay(minOf(15L, wait)); wait -= 15 }
        gate.skip = false
    }
    suspend fun sayCentered(text: String, onTyped: suspend () -> Unit = {}) {
        eraseCentered()
        typeInto(text, timing.charMs) { ui.prologueText = it }
        onTyped()
        tapWait(timing.prologueHoldMs)
    }
    /** 어두운 화면에서 사진(또는 어두운 배경)으로 천천히 밝아지며 장면 모드로. */
    suspend fun fadeIntoScene(url: String?) {
        eraseCentered()
        url?.let { awaitImage(it) }
        enterScene(null, 0)
        delay(60)
        ui.sceneFadeMs = if (reduced) 0 else timing.crossfadeMs.toInt(); ui.sceneImage = url
        // 웹 revealScene: crossfade_ms(reduce motion 0) 뒤 400ms 더 쉰다. 사진이 없어도 같다.
        delay(if (reduced) 0 else timing.crossfadeMs)
        delay(400)
    }

    // ── 1. 프롤로그 ──
    ui.mode = Mode.Prologue
    delay(400)
    prologue.forEachIndexed { index, panel ->
        sayCentered(panel.text.orEmpty()) { if (index == 0) mark("prologue") }
    }
    if (!chatless) {
        val firstMessage = feed.first { it.type == "MESSAGE" && !it.text.isNullOrBlank() }
        delay(300)
        val tapped = CompletableDeferred<Unit>()
        ui.bannerTap = tapped; ui.banner = firstMessage.text
        tapped.await()                      // 배너를 눌러야 채팅으로 간다
        ui.bannerTap = null

        // ── 2. 채팅 ──
        ui.banner = null; ui.mode = Mode.Chat
        delay(500)
        if (time.isNotBlank()) push(SysItem(ui.id(), time), 300)
    }

    var finished = false
    var sceneMarked = false
    suspend fun markScene() { if (!sceneMarked) { sceneMarked = true; mark("scene") } }
    var chatMarked = false
    suspend fun markChat(kind: String) { if (!chatMarked) { chatMarked = true; mark(kind) } }
    suspend fun finish(arrival: DokiRepository.StageIntroPanel?) {
        when (ui.mode) {
            Mode.Prologue -> fadeIntoScene(fallbackPhoto)
            Mode.Chat -> { enterScene(fallbackPhoto, 600); delay(600) }
            Mode.Scene -> Unit
        }
        val arrivalText = arrival?.text?.takeIf { it.isNotBlank() }
        arrivalText?.let {
            // 웹: 자막(sub_hold_ms, 누르면 깨움) 뒤 모자란 만큼 더 — 합쳐 max(1100, sub_hold_ms).
            subtitle(it); markScene(); delay(maxOf(0L, 1100 - timing.subHoldMs))
        }
        // 도착 자막이 없어도 웹처럼 700 + 250 을 쉰다.
        ui.captionOut = true; delay(700)
        ui.caption = ""; ui.captionOut = false; delay(250)
        ui.ending = true
        val line = endingLine?.takeIf { it.isNotBlank() }
        if (line != null) {
            showCaption(line, timing.endingCharMs, quoted = true, big = true); delay(500)
        } else if (arrivalText != null) {
            // 첫마디가 없는 편: 도착 문장을 버튼 위 자리에 바로 다시 둔다(따옴표 없이, 써지지 않고) — 웹과 같다.
            ui.captionQuoted = false; ui.captionBig = false; ui.caption = arrivalText
        }
        ui.showAccept = true
        finished = true
        delay(900); mark("ending")
    }

    /**
     * 프로필 사진 훔쳐보기: 가장 최근 그녀 말풍선의 원형이 맥박치고, 누르면 그 자리에서 화면 가득 열린다.
     * 다 열린 뒤 아무 데나 누르면 거꾸로 닫히고 이야기가 이어진다.
     */
    suspend fun peekProfile(panel: DokiRepository.StageIntroPanel) {
        val url = panel.image ?: return
        val target = ui.items.lastOrNull { it is HerItem || it is PhotoItem } ?: return
        val tapped = CompletableDeferred<Rect>()
        gate.blocked = true
        try {
            ui.peekBounds = null; ui.peekTap = tapped; ui.peekId = target.id
            val from = tapped.await()
            ui.peekTap = null; ui.peekId = null
            if (!reduced) {
                ui.tapDot = ui.id() to from.center
                delay(PEEK_TAP_MS)
            }
            ui.profileT.snapTo(0f)
            ui.profile = ProfileOpen(url, panel.profile?.name?.takeIf { it.isNotBlank() } ?: characterName, panel.profile?.status, from)
            ui.profileFull = true
            ui.profileT.animateTo(1f, if (reduced) tween(250) else tween(PEEK_EXPAND_MS, easing = ExpandEase))
            delay(PEEK_OPEN_MS - (if (reduced) 250 else PEEK_EXPAND_MS))   // 커지는 중의 탭은 무시한다
            val close = CompletableDeferred<Unit>()
            ui.profileClose = close
            close.await()
            ui.profileClose = null
            ui.profileFull = false
            ui.profileT.animateTo(0f, if (reduced) tween(250) else tween(PEEK_EXPAND_MS, easing = ExpandEase))
            delay(10)
            ui.profile = null
            delay(PEEK_AFTER_MS)
        } finally {
            gate.blocked = false; gate.skip = false
            ui.peekTap = null; ui.peekId = null; ui.profileClose = null
        }
    }

    for (panel in feed) {
        if (finished) break
        val text = panel.text.orEmpty()
        when (panel.type) {
            "ARRIVAL" -> finish(panel)
            "MESSAGE" -> if (text.isNotBlank()) {
                if (ui.mode == Mode.Chat) { herMessage(text); if (ui.items.count { it is HerItem } >= 2) markChat("chat") }
                else if (ui.mode == Mode.Prologue) { sayCentered("\u201C$text\u201D") }
                else subtitle(text, quoted = true)
            }
            "MONOLOGUE", "TRANSITION" -> if (text.isNotBlank()) {
                if (ui.mode == Mode.Chat) push(ThinkItem(ui.id(), text), 2200)
                else if (ui.mode == Mode.Prologue) { sayCentered(text) { markChat("dark") } }
                else { subtitle(text); markScene() }
            }
            "CHOICE" -> {
                val choice = pick(panel)
                if (ui.mode == Mode.Chat) {
                    push(MeItem(ui.id(), choice.text, bubbleTime), 500)
                    if (choice.response.isBlank()) Unit
                    else if (choice.responseType == "MONOLOGUE") push(ThinkItem(ui.id(), choice.response), 2200)
                    else herMessage(choice.response)
                } else if (ui.mode == Mode.Prologue) {
                    // 어두운 화면: 고른 문장 → 반응을 가운데 글로 차례로
                    sayCentered(choice.text)
                    if (choice.response.isNotBlank()) sayCentered(if (choice.responseType == "MONOLOGUE") choice.response else "\u201C${choice.response}\u201D")
                } else {
                    // 웹: 고른 말 → 반응을 자막으로 차례로. 그녀에게 건넨 말(반응이 MESSAGE)일 때만 따옴표.
                    val spoken = choice.responseType != "MONOLOGUE"
                    subtitle(choice.text, quoted = spoken)
                    if (choice.response.isNotBlank()) subtitle(choice.response, quoted = spoken)
                }
            }
            "PHOTO" -> {
                val url = panel.image ?: continue
                // 프로필 사진은 장면이 아니다 — 채팅방에서만 훔쳐보고, 다른 화면에서는 건너뛴다.
                if (isProfilePhoto(panel)) {
                    if (ui.mode == Mode.Chat) { delay(PEEK_WAIT_MS); peekProfile(panel) }
                    continue
                }
                if (ui.mode == Mode.Prologue) {
                    // 채팅 없는 편의 첫 사진: 사진 메시지·펼치기 없이 어두운 화면에서 밝아진다.
                    fadeIntoScene(url)
                } else if (ui.mode == Mode.Chat) {
                    // 그녀가 사진을 보낸다: 입력 중 → 로딩 → 선명 → 화면 가득
                    // 웹 lastText: 마지막으로 쌓인 글(시간 칩 포함). 사진 말풍선은 글이 없어 건너뛴다.
                    val last = ui.items.asReversed().firstNotNullOfOrNull { item ->
                        when (item) { is HerItem -> item.text; is MeItem -> item.text; is ThinkItem -> item.text; is SysItem -> item.text; else -> null }
                    }.orEmpty()
                    delay(maxOf(900L, last.codePointCount(0, last.length) * 30L))
                    ui.typing = true; delay(timing.typingMs)
                    val shot = PhotoItem(ui.id(), url, bubbleTime)
                    ui.shotBounds = null
                    push(shot, timing.photoLoadingMs)
                    shot.loading = false
                    // 흐림이 걷히는 0.5s + photo_hold_ms (웹과 같다)
                    delay(500 + timing.photoHoldMs)
                    awaitImage(url)
                    val from = ui.shotBounds
                    if (from != null && !reduced) {
                        ui.expand.snapTo(0f); ui.expandFrom = from; ui.expandUrl = url
                        ui.expand.animateTo(1f, tween(timing.expandMs.toInt(), easing = ExpandEase))
                    }
                    enterScene(url, 0)
                    delay(50)
                    ui.expandFrom = null; ui.expandUrl = null
                    delay(350)
                } else {
                    delay(300)
                    ui.captionOut = true
                    ui.sceneFadeMs = timing.crossfadeMs.toInt(); ui.sceneImage = url
                    awaitImage(url)
                    delay(900)
                    ui.caption = ""; ui.captionOut = false
                    delay(600)
                }
            }
        }
    }
    if (!finished) finish(null)
}

// ─────────────────────────── 1. 프롤로그 ───────────────────────────

@Composable
private fun PrologueLayer(ui: PhotoChatUi, name: String, avatar: String?, canStart: Boolean, reduced: Boolean, onStart: () -> Unit) {
    Box(Modifier.fillMaxSize().darkStage()) {
        if (canStart) Text(
            LocaleStore.text("건너뛰기", "Skip"), color = Color.White.copy(alpha = 0.6f), fontSize = 11.sp,
            modifier = Modifier.align(Alignment.TopEnd).statusBarsPadding().padding(14.dp)
                .clip(RoundedCornerShape(20.dp)).border(1.dp, Color.White.copy(alpha = 0.2f), RoundedCornerShape(20.dp))
                .clickable(onClick = onStart).padding(horizontal = 12.dp, vertical = 6.dp),
        )
        // 누르면 살짝 커졌다 돌아오는 '쿵'
        val thump = remember { Animatable(1f) }
        LaunchedEffect(ui.pop) {
            if (ui.pop == 0 || reduced) return@LaunchedEffect
            thump.snapTo(0f); thump.animateTo(1f, tween(350, easing = Thump))
        }
        Text(
            ui.prologueText, color = Color.White, fontSize = 18.5.sp, lineHeight = 31.sp, fontWeight = FontWeight.SemiBold,
            letterSpacing = (-0.4).sp, textAlign = TextAlign.Center,
            modifier = Modifier.align(Alignment.Center).fillMaxWidth().padding(horizontal = 22.dp).heightIn(min = 72.dp)
                .wrapContentHeight(Alignment.CenterVertically)
                .graphicsLayer {
                    val v = thump.value
                    scaleX = 0.94f + 0.06f * v; scaleY = scaleX; alpha = (0.4f + 0.6f * v).coerceIn(0f, 1f)
                },
        )
        ui.banner?.let { NotificationBanner(it, name, avatar, reduced) { ui.bannerTap?.complete(Unit) } }
        // 채팅 없는 편의 선택: 같은 답장 시트를 어두운 화면 위에.
        ReplySheetHost(ui, name, avatar, reduced, Modifier.align(Alignment.BottomCenter))
    }
}

/** 프롤로그 배경: radial-gradient(120% 70% at 50% 110%, #3a1a2a, #14151a 55%, #0f1115). 사진 없는 장면도 이 위에. */
private fun Modifier.darkStage(): Modifier = drawBehind {
    drawRect(Color(0xFF0F1115))
    drawRect(Brush.radialGradient(
        0f to Color(0xFF3A1A2A), 0.55f to Color(0xFF14151A), 1f to Color(0xFF0F1115),
        center = Offset(size.width / 2, size.height * 1.1f), radius = size.height * 0.7f,
    ))
}

@Composable
private fun BoxScope.NotificationBanner(text: String, name: String, avatar: String?, reduced: Boolean, onTap: () -> Unit) {
    val slide = remember { Animatable(if (reduced) 1f else 0f) }
    LaunchedEffect(Unit) { slide.animateTo(1f, tween(900, easing = EaseOut)) }
    val pulse = rememberInfiniteTransition(label = "banner-glow")
    val glowRaw by pulse.animateFloat(0f, 1f, infiniteRepeatable(tween(550, easing = androidx.compose.animation.core.FastOutSlowInEasing), RepeatMode.Reverse), label = "glow")
    val glow = if (reduced || slide.value < 1f) 0f else glowRaw
    val shape = RoundedCornerShape(22.dp)
    var height by remember { mutableIntStateOf(0) }
    Row(
        Modifier.align(Alignment.TopCenter).statusBarsPadding().padding(top = 96.dp).padding(horizontal = 8.dp).fillMaxWidth()
            .onGloballyPositioned { height = it.size.height }
            .graphicsLayer {
                translationY = -height * 1.4f * (1 - slide.value)   // translateY(-140%) → 0
                alpha = slide.value
            }
            .drawBehind {
                // 분홍 빛: 1.1s 주기로 번쩍인다 (10→30 번짐, 0.2→0.65 진하기)
                val blur = (10 + 20 * glow).dp.toPx()
                val paint = Paint().asFrameworkPaint().apply {
                    isAntiAlias = true
                    color = Pink.toArgb()
                    setShadowLayer(blur, 0f, 0f, Pink.copy(alpha = 0.2f + 0.45f * glow).toArgb())
                }
                drawIntoCanvas { it.nativeCanvas.drawRoundRect(0f, 0f, size.width, size.height, 22.dp.toPx(), 22.dp.toPx(), paint) }
            }
            .shadow(12.dp, shape, ambientColor = Color.Black.copy(alpha = 0.18f), spotColor = Color.Black.copy(alpha = 0.18f))
            .border((2 + glow).dp, Pink.copy(alpha = 0.33f + 0.67f * glow), shape)
            .clip(shape).background(Color(0xFFF5F5F7))
            .clickable(onClick = onTap).padding(14.dp),
        verticalAlignment = Alignment.CenterVertically,
    ) {
        Avatar(avatar, 48.dp)
        Spacer(Modifier.width(12.dp))
        Column(Modifier.weight(1f)) {
            Row(verticalAlignment = Alignment.CenterVertically) {
                Text(name, color = Ink, fontSize = 14.5.sp, fontWeight = FontWeight.Bold, modifier = Modifier.weight(1f))
                Text("PING · ${chrome("storyIntro.now", "지금", "now")}", color = Muted, fontSize = 11.sp)
            }
            Text(text, color = Ink, fontSize = 14.5.sp, lineHeight = 20.sp, modifier = Modifier.padding(top = 4.dp))
        }
    }
}

// ─────────────────────────── 2. 채팅 ───────────────────────────

@Composable
private fun ChatLayer(ui: PhotoChatUi, name: String, avatar: String?, reduced: Boolean, canStart: Boolean, onSkip: () -> Unit, onBack: () -> Unit) {
    val picking = ui.sheet != null
    val dim by animateFloatAsState(if (picking) 0.55f else 1f, tween(300), label = "chat-dim")
    Column(Modifier.fillMaxSize().background(ChatBg)) {
        Column(Modifier.fillMaxWidth().background(Color.White).statusBarsPadding()) {
            Row(Modifier.fillMaxWidth().height(54.dp).padding(start = 4.dp, end = 14.dp), verticalAlignment = Alignment.CenterVertically) {
                IconButton(onClick = onBack) { Icon(Icons.Default.ArrowBack, LocaleStore.text("뒤로가기", "Back"), tint = Ink) }
                Avatar(avatar, 30.dp, bordered = true)
                Spacer(Modifier.width(9.dp))
                Text(name, color = Ink, fontSize = 14.sp, fontWeight = FontWeight.Bold, modifier = Modifier.weight(1f))
                // 건너뛰기: 프롤로그의 건너뛰기와 같은 길(통화 시작). 통화할 수 없는 단계면 눌리지 않는다.
                val pill = RoundedCornerShape(20.dp)
                Text(
                    LocaleStore.text("건너뛰기", "Skip"), color = Muted, fontSize = 12.sp, fontWeight = FontWeight.SemiBold,
                    modifier = Modifier.alpha(if (canStart) 1f else 0.4f).clip(pill).background(Color.White).border(1.dp, Line, pill)
                        .clickable(enabled = canStart, onClick = onSkip).padding(horizontal = 12.dp, vertical = 6.dp),
                )
            }
            Box(Modifier.fillMaxWidth().height(1.dp).background(Line))
        }
        // 넘치면 아래 기준으로 쌓이고 위는 잘린다 — 스크롤 없이 최신이 보인다.
        Box(Modifier.weight(1f).fillMaxWidth().clipToBounds().alpha(dim), contentAlignment = Alignment.BottomStart) {
            Column(
                Modifier.fillMaxWidth().wrapContentHeight(Alignment.Bottom, unbounded = true).padding(horizontal = 12.dp, vertical = 10.dp),
                verticalArrangement = Arrangement.spacedBy(7.dp),
            ) {
                ui.items.forEach { item -> key(item.id) { Rise(reduced) { ChatRow(item, avatar, ui, reduced) } } }
                if (ui.typing) Rise(reduced) { TypingDots(reduced) }
                if (ui.peekId != null) Rise(reduced) { PeekHint(name) }
            }
        }
        Box(Modifier.fillMaxWidth()) {
            Column(Modifier.fillMaxWidth().background(Color.White)) {
                Box(Modifier.fillMaxWidth().height(1.dp).background(Line))
                Box(Modifier.fillMaxWidth().navigationBarsPadding().padding(start = 12.dp, end = 12.dp, top = 8.dp, bottom = 18.dp)
                    .height(36.dp).clip(RoundedCornerShape(18.dp)).background(Color(0xFFF7F8FA)))
            }
            ReplySheetHost(ui, name, avatar, reduced, Modifier.align(Alignment.BottomCenter))
        }
    }
}

@Composable
private fun ChatRow(item: ChatItem, avatar: String?, ui: PhotoChatUi, reduced: Boolean) {
    when (item) {
        is SysItem -> Box(Modifier.fillMaxWidth(), contentAlignment = Alignment.Center) {
            Text(item.text, color = Muted, fontSize = 10.5.sp, modifier = Modifier.clip(RoundedCornerShape(20.dp)).background(Color.White)
                .border(1.dp, Line, RoundedCornerShape(20.dp)).padding(horizontal = 10.dp, vertical = 3.dp))
        }
        is HerItem -> Row(verticalAlignment = Alignment.Bottom) {
            HerAvatar(item.id, avatar, ui, reduced)
            Spacer(Modifier.width(7.dp))
            val shape = RoundedCornerShape(18.dp, 18.dp, 18.dp, 4.dp)
            Text(item.text, color = Ink, fontSize = 13.5.sp, lineHeight = 20.sp,
                modifier = Modifier.widthIn(max = 212.dp).clip(shape).background(Color.White).border(1.dp, Line, shape).padding(horizontal = 12.dp, vertical = 8.dp))
            Spacer(Modifier.width(7.dp))
            BubbleTime(item.time)
        }
        is MeItem -> Row(Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.End, verticalAlignment = Alignment.Bottom) {
            BubbleTime(item.time)
            Spacer(Modifier.width(5.dp))
            Text(item.text, color = Color.White, fontSize = 13.5.sp, lineHeight = 20.sp,
                modifier = Modifier.widthIn(max = 212.dp).clip(RoundedCornerShape(18.dp, 18.dp, 4.dp, 18.dp)).background(Me).padding(horizontal = 12.dp, vertical = 8.dp))
        }
        is ThinkItem -> Column(Modifier.fillMaxWidth().padding(top = 4.dp), horizontalAlignment = Alignment.End) {
            Text(LocaleStore.text("속마음", "Inner thought"), color = Color(0xFFE83870), fontSize = 9.5.sp, fontWeight = FontWeight.Bold, modifier = Modifier.padding(end = 4.dp, bottom = 2.dp))
            val shape = RoundedCornerShape(18.dp, 18.dp, 4.dp, 18.dp)
            Text(item.text, color = PinkInk, fontSize = 13.5.sp, lineHeight = 21.sp,
                modifier = Modifier.widthIn(max = 232.dp).clip(shape).background(PinkSoft).border(1.dp, Color(0xFFFFD0DE), shape).padding(horizontal = 12.dp, vertical = 8.dp))
        }
        is PhotoItem -> Row(verticalAlignment = Alignment.Bottom) {
            HerAvatar(item.id, avatar, ui, reduced)
            Spacer(Modifier.width(7.dp))
            val blur by animateDpAsState(if (item.loading) 12.dp else 0.dp, tween(500), label = "shot-blur")
            val zoom by animateFloatAsState(if (item.loading) 1.1f else 1f, tween(500), label = "shot-zoom")
            Box(Modifier.width(168.dp).aspectRatio(4f / 5f).clip(RoundedCornerShape(16.dp)).border(1.dp, Line, RoundedCornerShape(16.dp))
                .onGloballyPositioned { ui.shotBounds = it.boundsInWindow() }, contentAlignment = Alignment.Center) {
                AsyncImage(model = item.url, contentDescription = null, contentScale = ContentScale.Crop, alignment = SceneAlignment,
                    modifier = Modifier.fillMaxSize().scale(zoom).blur(blur))
                if (item.loading) CircularProgressIndicator(Modifier.size(34.dp), color = Color.White, strokeWidth = 3.dp, trackColor = Color.White.copy(alpha = 0.4f))
            }
            Spacer(Modifier.width(7.dp))
            BubbleTime(item.time)
        }
    }
}

/** 말풍선 옆 그녀 원형. 훔쳐보기 대상이면 분홍 테두리로 맥박치고 눌린다. */
@Composable
private fun HerAvatar(id: Int, avatar: String?, ui: PhotoChatUi, reduced: Boolean) {
    if (ui.peekId != id) { Avatar(avatar, 30.dp, bordered = true); return }
    // box-shadow 0 0 0 2px #fff, 0 0 0 4px #FF578A → 50% 지점 7px #FF578A55 · scale 1.08 · 1.1s 반복
    val pulse = rememberInfiniteTransition(label = "peek")
    val raw by pulse.animateFloat(0f, 1f, infiniteRepeatable(tween(550, easing = androidx.compose.animation.core.FastOutSlowInEasing), RepeatMode.Reverse), label = "peek-ring")
    val p = if (reduced) 0f else raw
    val label = chrome("storyIntro.peekHint", "{name}의 프로필 사진을 눌러 보세요", "Tap {name}'s profile photo")
    Box(
        Modifier.size(30.dp)
            .onGloballyPositioned { ui.peekBounds = it.boundsInWindow() }
            .graphicsLayer { scaleX = 1f + 0.08f * p; scaleY = scaleX }
            .drawBehind {
                val r = size.minDimension / 2
                drawCircle(Pink.copy(alpha = 1f - (1f - 0x55 / 255f) * p), radius = r + (4f + 3f * p).dp.toPx())
                drawCircle(Color.White, radius = r + 2.dp.toPx())
            }
            .clip(CircleShape)
            .clickable { ui.peekBounds?.let { ui.peekTap?.complete(it) } }
            .semantics { contentDescription = label },
    ) { Avatar(avatar, 30.dp, bordered = true) }
}

/** 채팅 맨 아래 안내 칩: "{이름}의 프로필 사진을 눌러 보세요". */
@Composable
private fun PeekHint(name: String) {
    val shape = RoundedCornerShape(50)
    Box(Modifier.fillMaxWidth(), contentAlignment = Alignment.Center) {
        Text(
            chrome("storyIntro.peekHint", "{name}의 프로필 사진을 눌러 보세요", "Tap {name}'s profile photo").replace("{name}", name),
            color = PinkInk, fontSize = 11.5.sp, fontWeight = FontWeight.SemiBold,
            modifier = Modifier.clip(shape).background(PinkSoft).border(1.dp, Color(0xFFFFD0DE), shape).padding(horizontal = 12.dp, vertical = 4.dp),
        )
    }
}

/** 원형을 누른 자리에 흰 반투명 원(46)이 0.45s 동안 1.5배로 퍼지며 사라진다. `center` 는 화면(루트) 좌표. */
@Composable
private fun TapRipple(center: Offset, onDone: () -> Unit) {
    val t = remember { Animatable(0f) }
    LaunchedEffect(Unit) { t.animateTo(1f, tween(450, easing = androidx.compose.animation.core.LinearOutSlowInEasing)); onDone() }
    val density = LocalDensity.current
    val half = with(density) { 23.dp.toPx() }
    Box(
        Modifier.offset { IntOffset((center.x - half).roundToInt(), (center.y - half).roundToInt()) }.size(46.dp)
            .graphicsLayer { val s = 0.3f + 1.2f * t.value; scaleX = s; scaleY = s; alpha = 1f - t.value }
            .clip(CircleShape).background(Color.White.copy(alpha = 0.7f)),
    )
}

/**
 * 프로필 사진: 원형 자리에서 화면 전체로 커진다(모서리 원 → 0). 다 커지면 ✕ 와 이름·상태가 나타나고,
 * 그 뒤 아무 데나(✕ 포함) 누르면 닫힌다. reduce motion 에서는 크기 변화 없이 흐려졌다 나타난다.
 */
@Composable
private fun ProfileOverlay(ui: PhotoChatUi, open: ProfileOpen, reduced: Boolean) {
    val density = LocalDensity.current
    val t = ui.profileT.value
    val root = ui.rootBounds
    val chromeAlpha by animateFloatAsState(if (ui.profileFull) 1f else 0f, tween(250, delayMillis = if (ui.profileFull && !reduced) 350 else 0), label = "profile-ui")
    val box = if (reduced) Modifier.fillMaxSize().alpha(t) else {
        val from = open.from
        val x = (from.left - root.left) * (1 - t)
        val y = (from.top - root.top) * (1 - t)
        val w = from.width + (root.width - from.width) * t
        val h = from.height + (root.height - from.height) * t
        val radius = minOf(from.width, from.height) / 2f * (1 - t)
        Modifier.offset { IntOffset(x.roundToInt(), y.roundToInt()) }
            .size(with(density) { w.toDp() }, with(density) { h.toDp() })
            .clip(RoundedCornerShape(with(density) { radius.toDp() }))
    }
    Box(
        box.background(Color(0xFF1B1B1F))
            .clickable(indication = null, interactionSource = remember { MutableInteractionSource() }) { ui.profileClose?.complete(Unit) },
    ) {
        AsyncImage(model = open.image, contentDescription = null, contentScale = ContentScale.Crop, alignment = FaceAlignment, modifier = Modifier.fillMaxSize())
        if (chromeAlpha > 0f) Box(Modifier.fillMaxSize().alpha(chromeAlpha)) {
            val close = chrome("storyIntro.close", "닫기", "Close")
            Box(
                Modifier.align(Alignment.TopStart).statusBarsPadding().padding(10.dp).size(40.dp).clip(CircleShape)
                    .background(Color.Black.copy(alpha = 0.4f))
                    .clickable { ui.profileClose?.complete(Unit) }
                    .semantics { contentDescription = close },
                contentAlignment = Alignment.Center,
            ) { Text("✕", color = Color.White, fontSize = 18.sp) }
            Column(
                Modifier.align(Alignment.BottomCenter).fillMaxWidth()
                    .background(Brush.verticalGradient(0f to Color.Transparent, 0.5f to Color.Black.copy(alpha = 0.8f)))
                    .navigationBarsPadding().padding(start = 22.dp, end = 22.dp, top = 28.dp, bottom = 48.dp),
                horizontalAlignment = Alignment.CenterHorizontally,
            ) {
                Text(open.name, color = Color.White, fontSize = 20.sp, fontWeight = FontWeight.SemiBold, textAlign = TextAlign.Center)
                open.status?.takeIf { it.isNotBlank() }?.let {
                    Text(it, color = Color(0xFFDDDDDD), fontSize = 14.sp, textAlign = TextAlign.Center, modifier = Modifier.padding(top = 6.dp))
                }
            }
        }
    }
}

@Composable
private fun BubbleTime(time: String) {
    if (time.isNotEmpty()) Text(time, color = TimeInk, fontSize = 9.sp,
        modifier = Modifier.clip(RoundedCornerShape(6.dp)).background(Color.White.copy(alpha = 0.85f)).padding(horizontal = 4.dp, vertical = 1.dp))
}

@Composable
private fun TypingDots(reduced: Boolean) {
    val blink = rememberInfiniteTransition(label = "typing")
    Row(Modifier.padding(start = 37.dp).clip(RoundedCornerShape(18.dp)).background(Color.White).border(1.dp, Line, RoundedCornerShape(18.dp))
        .padding(horizontal = 12.dp, vertical = 10.dp), horizontalArrangement = Arrangement.spacedBy(4.dp)) {
        repeat(3) { i ->
            val a by blink.animateFloat(1f, 1f, infiniteRepeatable(keyframes { durationMillis = 1000; 0.25f at 500 }, initialStartOffset = StartOffset(150 * i)), label = "dot$i")
            Box(Modifier.size(5.dp).alpha(if (reduced) 1f else a).clip(CircleShape).background(Color(0xFF9AA1A9)))
        }
    }
}

/** 새 말풍선이 살짝 올라오며 나타난다(0.45s). */
@Composable
private fun Rise(reduced: Boolean, delayMs: Int = 0, content: @Composable () -> Unit) {
    val v = remember { Animatable(if (reduced) 1f else 0f) }
    LaunchedEffect(Unit) { v.animateTo(1f, tween(450, delayMillis = delayMs)) }
    Box(Modifier.graphicsLayer { alpha = v.value; translationY = (1 - v.value) * 8.dp.toPx() }) { content() }
}

// ─────────────────────────── 답장 시트 ───────────────────────────

@Composable
private fun ReplySheetHost(ui: PhotoChatUi, name: String, avatar: String?, reduced: Boolean, modifier: Modifier = Modifier) {
    var shown by remember { mutableStateOf<DokiRepository.StageIntroPanel?>(null) }
    ui.sheet?.let { shown = it }
    AnimatedVisibility(
        visible = ui.sheet != null, modifier = modifier,
        enter = slideInVertically(if (reduced) snap() else tween(450, easing = EaseOut)) { it },
        exit = slideOutVertically(if (reduced) snap() else tween(300)) { it },
    ) {
        shown?.let { ReplySheet(it, ui, name, avatar, reduced) }
    }
}

@Composable
private fun ReplySheet(panel: DokiRepository.StageIntroPanel, ui: PhotoChatUi, name: String, avatar: String?, reduced: Boolean) {
    val shape = RoundedCornerShape(topStart = 22.dp, topEnd = 22.dp)
    Column(
        Modifier.fillMaxWidth().shadow(18.dp, shape, ambientColor = Ink.copy(alpha = 0.12f), spotColor = Ink.copy(alpha = 0.12f))
            .clip(shape).background(Brush.verticalGradient(listOf(Color(0xFFFFF5F2), Color(0xFFF8F0FF))))
            .clickable(indication = null, interactionSource = remember { MutableInteractionSource() }) {}
            .navigationBarsPadding().padding(start = 12.dp, end = 12.dp, top = 8.dp, bottom = 16.dp),
        verticalArrangement = Arrangement.spacedBy(8.dp),
    ) {
        Box(Modifier.align(Alignment.CenterHorizontally).padding(bottom = 2.dp).size(36.dp, 4.dp).clip(RoundedCornerShape(2.dp)).background(Color(0xFFDFE3E8)))
        Row(Modifier.padding(2.dp), verticalAlignment = Alignment.CenterVertically) {
            val title = ui.sheetTitle
            if (title != null) Text(title, color = Ink, fontSize = 13.sp, fontWeight = FontWeight.Bold)
            else {
                Avatar(avatar, 24.dp)
                Spacer(Modifier.width(8.dp))
                Text(chrome("storyIntro.replyTo", "{name}에게 보낼 말", "Reply to {name}").replace("{name}", name), color = Ink, fontSize = 13.sp, fontWeight = FontWeight.Bold)
            }
        }
        panel.choices.forEachIndexed { index, choice ->
            Rise(reduced, delayMs = 120 + index * 90) {
                val chosen = ui.chosen == index
                val dimmed = ui.chosen != null && !chosen
                val soft = if (index % 2 == 0) listOf(Color(0xFFFFE5D9), Color(0xFFFFD9EA)) else listOf(Color(0xFFEDE1FF), Color(0xFFFFE4EF))
                val bg = if (chosen) Brush.horizontalGradient(listOf(Color(0xFFFF6F8E), Color(0xFFB665D9))) else Brush.horizontalGradient(soft)
                val fg = if (chosen) Color.White else Color(0xFF4B294C)
                val fade by animateFloatAsState(if (dimmed) 0.35f else 1f, tween(200), label = "opt-dim")
                val press by animateFloatAsState(if (chosen) 1.04f else 1f, tween(220), label = "opt-scale")
                Row(
                    Modifier.fillMaxWidth().scale(press).alpha(fade).clip(RoundedCornerShape(16.dp))
                        .background(bg).border(1.dp, if (chosen) Color.White else Color.White.copy(alpha = 0.85f), RoundedCornerShape(16.dp))
                        .clickable(enabled = ui.chosen == null) { ui.choiceTap?.complete(index) }
                        .padding(start = 13.dp, end = 12.dp, top = 12.dp, bottom = 12.dp),
                    verticalAlignment = Alignment.CenterVertically,
                ) {
                    Text(if (chosen) "✦" else "✧", color = if (chosen) Color.White else Color(0xFFD15D93), fontSize = 22.sp)
                    Spacer(Modifier.width(11.dp))
                    Text(choice.text, color = fg, fontSize = 14.sp, lineHeight = 20.sp, fontWeight = FontWeight.SemiBold, modifier = Modifier.weight(1f))
                    Spacer(Modifier.width(8.dp))
                    Text(chrome("storyIntro.send", "보내기", "Send"), color = Color.White, fontSize = 11.5.sp, fontWeight = FontWeight.Bold,
                        modifier = Modifier.alpha(if (chosen) 1f else 0f))
                }
            }
        }
    }
}

// ─────────────────────────── 3·4·5. 장면 ───────────────────────────

@Composable
private fun SceneLayer(ui: PhotoChatUi, name: String, avatar: String?, canStart: Boolean, lockedNotice: String?, reduced: Boolean, onStart: () -> Unit) {
    var rootSize by remember { mutableStateOf(Size.Zero) }
    var rootPos by remember { mutableStateOf(Offset.Zero) }
    Box(Modifier.fillMaxSize().darkStage().onGloballyPositioned { rootSize = Size(it.size.width.toFloat(), it.size.height.toFloat()); rootPos = it.positionInWindow() }) {
        // 사진에는 어떤 효과도 얹지 않는다 — 어둡게·흐리게 금지.
        Crossfade(targetState = ui.sceneImage, animationSpec = tween(ui.sceneFadeMs), label = "scene-photo") { url ->
            AsyncImage(model = url, contentDescription = null, contentScale = ContentScale.Crop, alignment = SceneAlignment, modifier = Modifier.fillMaxSize())
        }
        // 건너뛰기는 어느 화면에서나 상단에 있다(프롤로그·채팅과 같은 길). 사진 위라 흐린 바탕을 깐다.
        if (canStart) Text(
            LocaleStore.text("건너뛰기", "Skip"), color = Color.White.copy(alpha = 0.8f), fontSize = 11.sp,
            modifier = Modifier.align(Alignment.TopEnd).statusBarsPadding().padding(14.dp)
                .clip(RoundedCornerShape(20.dp)).background(Color(0x400C0D10))
                .border(1.dp, Color.White.copy(alpha = 0.2f), RoundedCornerShape(20.dp))
                .clickable(onClick = onStart).padding(horizontal = 12.dp, vertical = 6.dp),
        )
        // 자막: 평소엔 하단에서 64 위. 마지막 대사는 버튼(하단 22 + 높이 52) 윗변에서 30 위.
        Box(
            Modifier.fillMaxSize().navigationBarsPadding().padding(horizontal = 22.dp)
                .padding(bottom = if (ui.ending) StartPillBottom + StartPillHeight + 30.dp else 64.dp),
            contentAlignment = Alignment.BottomCenter,
        ) {
            Box(Modifier.fillMaxWidth().heightIn(min = 84.dp), contentAlignment = Alignment.BottomCenter) {
                // 흐려질 때만 0.6s(웹 transition). 새 자막은 흐림 없이 바로 또렷하게 — 웹처럼.
                val captionAlpha by animateFloatAsState(if (ui.captionOut) 0f else 1f, tween(if (ui.captionOut && !reduced) 600 else 0), label = "caption")
                if (ui.caption.isNotEmpty()) {
                    val shown = if (ui.captionQuoted) "“${ui.caption}”" else ui.caption
                    Caption(shown, ui.captionBig, ui.sceneImage, rootSize, rootPos, Modifier.alpha(captionAlpha))
                }
            }
        }
        AnimatedVisibility(
            ui.showAccept,
            modifier = Modifier.align(Alignment.BottomCenter).navigationBarsPadding().padding(start = 16.dp, end = 16.dp, bottom = StartPillBottom),
            enter = if (reduced) fadeIn(snap()) else slideInVertically(tween(600, easing = EaseOut)) { it } + fadeIn(tween(400)),
        ) {
            StartTalkPill(canStart, lockedNotice, reduced, onStart)
        }
        // 장면 중의 CHOICE 도 같은 답장 시트.
        ReplySheetHost(ui, name, avatar, reduced, Modifier.align(Alignment.BottomCenter))
    }
}

/** 자막: 글자 뒤에만 작고 반투명한 흐린 바탕. 사진 전체를 가리지 않는다. */
@Composable
private fun Caption(text: String, big: Boolean, backdrop: String?, rootSize: Size, rootPos: Offset, modifier: Modifier) {
    var pillPos by remember { mutableStateOf(Offset.Zero) }
    val shape = RoundedCornerShape(14.dp)
    val blurOk = Build.VERSION.SDK_INT >= Build.VERSION_CODES.S
    Box(modifier.onGloballyPositioned { pillPos = it.positionInWindow() }.clip(shape)) {
        // 배경 흐림 10: 같은 사진을 같은 자리에 깔고 흐린다(Compose 에는 backdrop-filter 가 없다).
        if (blurOk && backdrop != null && rootSize.width > 0) {
            AsyncImage(
                model = backdrop, contentDescription = null, contentScale = ContentScale.Crop, alignment = SceneAlignment,
                modifier = Modifier.matchParentSize().layout { measurable, constraints ->
                    val placeable = measurable.measure(Constraints.fixed(rootSize.width.roundToInt(), rootSize.height.roundToInt()))
                    layout(constraints.maxWidth, constraints.maxHeight) {
                        placeable.place((rootPos.x - pillPos.x).roundToInt(), (rootPos.y - pillPos.y).roundToInt())
                    }
                }.blur(10.dp),
            )
        }
        Text(
            text, textAlign = TextAlign.Center,
            style = TextStyle(
                color = Color.White, fontSize = if (big) 17.sp else 15.5.sp, lineHeight = if (big) 27.sp else 25.5.sp,
                fontWeight = if (big) FontWeight.Bold else FontWeight.SemiBold, letterSpacing = (-0.2).sp,
                shadow = Shadow(Color.Black.copy(alpha = 0.6f), Offset(0f, 2f), 4f),
            ),
            modifier = Modifier.background(Color(0xFF0C0D10).copy(alpha = if (blurOk) 0.35f else 0.5f))
                .padding(horizontal = 14.dp, vertical = 8.dp)
                .semantics { contentDescription = text },
        )
    }
}

private val StartPillHeight = 52.dp
private val StartPillBottom = 22.dp

/** 마지막: 화면 아래 분홍 "대화 시작하기" 알약. 잠김·클리어면 같은 자리에 지금의 안내 문구. */
@Composable
private fun StartTalkPill(canStart: Boolean, lockedNotice: String?, reduced: Boolean, onStart: () -> Unit) {
    val shape = RoundedCornerShape(50)
    if (!canStart) {
        Box(Modifier.fillMaxWidth().height(StartPillHeight).clip(shape).background(Color(0xFF0C0D10).copy(alpha = 0.55f)), contentAlignment = Alignment.Center) {
            Text(lockedNotice.orEmpty(), color = Color.White.copy(alpha = 0.9f), fontSize = 14.sp, fontWeight = FontWeight.SemiBold, textAlign = TextAlign.Center,
                modifier = Modifier.padding(horizontal = 18.dp))
        }
        return
    }
    // 분홍 그림자가 1.8s 주기로 은은하게 숨 쉰다.
    val breath = rememberInfiniteTransition(label = "start-breath")
    val raw by breath.animateFloat(0f, 1f, infiniteRepeatable(tween(900, easing = androidx.compose.animation.core.FastOutSlowInEasing), RepeatMode.Reverse), label = "breath")
    val b = if (reduced) 0.4f else raw
    val label = chrome("storyIntro.startTalk", "대화 시작하기", "Start talking")
    Row(
        Modifier.fillMaxWidth().height(StartPillHeight)
            .drawBehind {
                val paint = Paint().asFrameworkPaint().apply {
                    isAntiAlias = true
                    color = Pink.toArgb()
                    setShadowLayer((12 + 10 * b).dp.toPx(), 0f, 6.dp.toPx(), Pink.copy(alpha = 0.3f + 0.25f * b).toArgb())
                }
                val r = size.height / 2
                drawIntoCanvas { it.nativeCanvas.drawRoundRect(0f, 0f, size.width, size.height, r, r, paint) }
            }
            .clip(shape).background(Pink).clickable(onClick = onStart)
            .semantics { contentDescription = label },
        horizontalArrangement = Arrangement.Center, verticalAlignment = Alignment.CenterVertically,
    ) {
        Box(Modifier.size(26.dp).clip(CircleShape).background(Color.White.copy(alpha = 0.25f)), contentAlignment = Alignment.Center) {
            Icon(Icons.Default.PlayArrow, null, tint = Color.White, modifier = Modifier.size(16.dp))
        }
        Spacer(Modifier.width(9.dp))
        Text(label, color = Color.White, fontSize = 15.sp, fontWeight = FontWeight.Bold)
    }
}

@Composable
private fun Avatar(url: String?, size: androidx.compose.ui.unit.Dp, bordered: Boolean = false) {
    AsyncImage(
        model = url, contentDescription = null, contentScale = ContentScale.Crop, alignment = FaceAlignment,
        modifier = Modifier.size(size).clip(CircleShape).background(Line).then(if (bordered) Modifier.border(1.dp, Line, CircleShape) else Modifier),
    )
}
