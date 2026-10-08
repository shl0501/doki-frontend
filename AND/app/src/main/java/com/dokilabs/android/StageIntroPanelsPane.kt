package com.dokilabs.android

import androidx.compose.animation.core.animateFloatAsState
import androidx.compose.animation.core.tween
import androidx.compose.foundation.clickable
import androidx.compose.foundation.interaction.MutableInteractionSource
import androidx.compose.foundation.background
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.items
import androidx.compose.foundation.lazy.rememberLazyListState
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.BorderStroke
import androidx.compose.ui.graphics.graphicsLayer
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.filled.Close
import androidx.compose.material3.*
import androidx.compose.runtime.*
import androidx.compose.ui.Modifier
import androidx.compose.ui.Alignment
import androidx.compose.ui.draw.alpha
import androidx.compose.ui.draw.blur
import androidx.compose.ui.draw.clip
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.input.nestedscroll.NestedScrollConnection
import androidx.compose.ui.input.nestedscroll.NestedScrollSource
import androidx.compose.ui.input.nestedscroll.nestedScroll
import androidx.compose.ui.layout.onSizeChanged
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.layout.ContentScale
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.compose.ui.window.Dialog
import androidx.compose.ui.window.DialogProperties
import androidx.lifecycle.Lifecycle
import androidx.lifecycle.compose.LocalLifecycleOwner
import coil.compose.AsyncImage
import com.dokilabs.android.data.LocaleStore
import com.dokilabs.android.network.DokiRepository
import kotlinx.coroutines.delay
import kotlinx.coroutines.launch

private val StoryGreen = Color(0xFF202A23)
private val StoryText = Color(0xFFDCE5D2)
private val StoryMuted = Color(0xFF8DA779)
private val CoverInk = Color(0xFF0C0D10)
private val CoverPink = Color(0xFFFF578A)
private fun text(ko: String, en: String) = LocaleStore.text(ko, en)

internal fun availableIntroPanels(panels: List<DokiRepository.StageIntroPanel>, selected: Map<Int, String>): List<DokiRepository.StageIntroPanel> {
    val result = mutableListOf<DokiRepository.StageIntroPanel>()
    for (panel in panels.sortedBy { it.no }) {
        if (panel.type !in setOf("MONOLOGUE", "PHOTO", "TRANSITION", "MESSAGE", "CHOICE", "ARRIVAL")) continue
        if (panel.type == "CHOICE" && panel.choices.size < 2) continue
        result += panel
        if (panel.type == "CHOICE" && panel.choices.none { it.id == selected[panel.no] }) break
    }
    return result
}

@Composable
internal fun StageIntroPanelsPane(panels: List<DokiRepository.StageIntroPanel>, characterName: String, isActive: Boolean = true, onProgress: (Boolean) -> Unit) {
    var selected by remember(panels) { mutableStateOf<Map<Int, String>>(emptyMap()) }
    var typed by remember(panels) { mutableStateOf<Map<String, Int>>(emptyMap()) }
    var loadedPhotos by remember(panels) { mutableStateOf<Set<Int>>(emptySet()) }
    var delivered by remember(panels) { mutableIntStateOf(1) }
    var paused by remember(panels) { mutableStateOf(false) }
    var follows by remember(panels) { mutableStateOf(true) }
    var zoom by remember { mutableStateOf<DokiRepository.StageIntroPanel?>(null) }
    var pressedChoice by remember(panels) { mutableStateOf<String?>(null) }
    val choiceScope = rememberCoroutineScope()
    val known = remember(panels) { panels.sortedBy { it.no }.filter { it.type in setOf("MONOLOGUE", "PHOTO", "TRANSITION", "MESSAGE", "CHOICE", "ARRIVAL") && (it.type != "CHOICE" || it.choices.size >= 2) } }
    val available = remember(panels, selected) { availableIntroPanels(panels, selected) }
    val interactive = known.any { it.type in setOf("MESSAGE", "CHOICE", "ARRIVAL") }
    val visible = if (interactive) available.take(delivered) else available
    val last = visible.lastOrNull()
    val response = if (last?.type == "CHOICE") last.choices.firstOrNull { it.id == selected[last.no] } else null
    // 대화 화면의 글은 전부 한 글자씩 써진다 — 상대 메시지·내 생각·상황 설명·선택의 반응.
    val activeText = when {
        !interactive || last == null -> null
        last.type == "MESSAGE" -> "message-${last.no}" to last.text.orEmpty()
        last.type == "MONOLOGUE" -> "thought-${last.no}" to last.text.orEmpty()
        last.type == "TRANSITION" -> "context-${last.no}" to last.text.orEmpty()
        response != null -> "response-${last.no}" to response.response
        else -> null
    }
    // 써진 글자 수. 지나간 패널은 typed 에 끝까지 남아 있어 전문이 보인다.
    fun typedCount(key: String, value: String) = typed[key] ?: if (interactive) 0 else value.codePointCount(0, value.length)
    val cursor = activeText?.let { typed[it.first] ?: 0 } ?: 0
    val length = activeText?.second?.let { it.codePointCount(0, it.length) } ?: 0
    val typing = activeText != null && cursor < length
    val ready = visible.size == known.size && !typing && known.all { it.type != "CHOICE" || it.choices.any { c -> c.id == selected[it.no] } }
    val listState = rememberLazyListState()
    var viewportHeight by remember { mutableIntStateOf(550) }
    val density = LocalDensity.current
    val photoHeight = with(density) { viewportHeight.toDp() - 140.dp }.coerceAtLeast(150.dp)
    val notify by rememberUpdatedState(onProgress)
    val lifecycle = LocalLifecycleOwner.current.lifecycle
    val drag = remember {
        object : NestedScrollConnection {
            override fun onPreScroll(available: Offset, source: NestedScrollSource): Offset {
                if (source == NestedScrollSource.UserInput && available.y > 0) follows = false
                return Offset.Zero
            }
        }
    }
    LaunchedEffect(panels) { listState.scrollToItem(0); notify(false) }
    LaunchedEffect(activeText, cursor, paused, isActive) {
        if (!isActive || paused || activeText == null || !typing) return@LaunchedEffect
        delay(if (cursor == 0) 80L else (1800L / length.coerceAtLeast(1)).coerceIn(14L, STORY_TYPE_MS))
        while (!lifecycle.currentState.isAtLeast(Lifecycle.State.RESUMED)) delay(50)
        typed = typed + (activeText.first to (cursor + 1).coerceAtMost(length))
    }
    LaunchedEffect(panels, available.size, delivered, paused, isActive, typing, loadedPhotos) {
        if (!isActive || !interactive || paused || typing || delivered >= available.size) return@LaunchedEffect
        if (last?.type == "PHOTO" && last.no !in loadedPhotos) {
            delay(5000); loadedPhotos = loadedPhotos + last.no; return@LaunchedEffect
        }
        var remaining = when (last?.type) {
            "PHOTO" -> 850
            // 글은 써지는 동안 이미 읽힌다. 다 써진 뒤에는 짧게만 머문다.
            "MONOLOGUE", "TRANSITION" -> 550
            else -> 500
        }
        while (remaining > 0) {
            val quantum = remaining.coerceAtMost(50)
            delay(quantum.toLong())
            if (lifecycle.currentState.isAtLeast(Lifecycle.State.RESUMED)) remaining -= quantum
        }
        delivered += 1
    }
    LaunchedEffect(visible.size, selected) {
        if (follows && visible.isNotEmpty()) listState.animateScrollToItem(if (last?.type == "PHOTO") visible.lastIndex else visible.size)
    }
    LaunchedEffect(typed) { if (follows && typing) listState.scrollToItem(visible.size) }
    LaunchedEffect(panels, ready, isActive) {
        if (isActive && ready) notify(true)
    }
    Column(Modifier.fillMaxSize().background(if (interactive) StoryGreen else Color.Transparent)) {
        if (interactive) Row(Modifier.fillMaxWidth().padding(horizontal = 22.dp), verticalAlignment = Alignment.CenterVertically) {
            Text(if (known.any { it.type == "MESSAGE" }) text("약속 전 연락", "Before we meet") else text("첫 인사 전 · 나의 시선", "Before the first hello"), fontSize = 11.sp, color = StoryMuted, modifier = Modifier.weight(1f))
            TextButton(onClick = { paused = !paused }, modifier = Modifier.semantics { contentDescription = if (paused) text("계속 보기", "Continue story") else text("잠시 멈춤", "Pause story") }) { Text(if (paused) "▷" else "Ⅱ", color = StoryMuted, fontSize = 18.sp) }
        }
        LazyColumn(state = listState, modifier = Modifier.weight(1f).fillMaxWidth().onSizeChanged { viewportHeight = it.height }.nestedScroll(drag), contentPadding = PaddingValues(20.dp), verticalArrangement = Arrangement.spacedBy(28.dp)) {
            items(visible, key = { it.no }) { panel ->
                Box(Modifier.fillMaxWidth(), contentAlignment = Alignment.Center) {
                    Column(Modifier.widthIn(max = 520.dp)) {
                        when (panel.type) {
                            "PHOTO" -> Column(Modifier.fillMaxWidth().clip(RoundedCornerShape(18.dp)).background(Color.White.copy(alpha = 0.06f))) {
                                if (interactive) Text("${text("그날의 장면", "Scene")} · ${known.count { it.type == "PHOTO" && it.no <= panel.no }} / ${known.count { it.type == "PHOTO" }}", color = StoryMuted, fontSize = 9.sp, modifier = Modifier.padding(13.dp))
                                Surface(onClick = { zoom = panel }, color = Color.Transparent) {
                                    val photoAlpha by animateFloatAsState(if (panel.no in loadedPhotos) 1f else 0f, tween(700), label = "story-photo")
                                    AsyncImage(model = panel.image, contentDescription = panel.text, onSuccess = { loadedPhotos = loadedPhotos + panel.no }, onError = { loadedPhotos = loadedPhotos + panel.no }, contentScale = ContentScale.Fit, modifier = Modifier.fillMaxWidth().heightIn(max = photoHeight).aspectRatio(4f / 5f).alpha(photoAlpha))
                                }
                                panel.text?.let { Text(it, fontSize = 14.sp, lineHeight = 25.sp, color = Color(0xFFD3DEC9), modifier = Modifier.padding(14.dp)) }
                            }
                            "MESSAGE" -> StoryMessage(panel.text.orEmpty(), characterName, typed["message-${panel.no}"] ?: 0)
                            "CHOICE" -> {
                                val answer = panel.choices.firstOrNull { it.id == selected[panel.no] }
                                if (answer != null) {
                                    Column(Modifier.fillMaxWidth(), verticalArrangement = Arrangement.spacedBy(17.dp)) {
                                        Text(answer.text, fontSize = 14.sp, lineHeight = 24.sp, color = Color(0xFF451F3D), modifier = Modifier.align(Alignment.End).clip(RoundedCornerShape(15.dp)).background(Color(0xFFFFCFBA)).padding(14.dp))
                                        if (answer.responseType == "MONOLOGUE") StoryThought(answer.response, typedCount("response-${panel.no}", answer.response)) else StoryMessage(answer.response, characterName, typed["response-${panel.no}"] ?: 0)
                                    }
                                } else Column(verticalArrangement = Arrangement.spacedBy(9.dp)) {
                                    Text(panel.text.orEmpty(), color = StoryText, fontSize = 13.sp)
                                    panel.choices.forEach { choice ->
                                        val key = "${panel.no}-${choice.id}"
                                        val pressed = pressedChoice == key
                                        val scale by animateFloatAsState(if (pressed) 1.025f else 1f, tween(180), label = "story-choice-pop")
                                        OutlinedButton(onClick = {
                                            if (selected[panel.no] == null && pressedChoice == null) {
                                                pressedChoice = key
                                                choiceScope.launch {
                                                    delay(210)
                                                    if (pressedChoice == key) { follows = true; selected = selected + (panel.no to choice.id); pressedChoice = null }
                                                }
                                            }
                                        }, modifier = Modifier.fillMaxWidth().heightIn(min = 56.dp).graphicsLayer { scaleX = scale; scaleY = scale }, shape = RoundedCornerShape(15.dp), border = BorderStroke(if (pressed) 2.dp else 1.dp, Color.White.copy(alpha = if (pressed) 0.95f else 0.6f)), colors = ButtonDefaults.outlinedButtonColors(containerColor = if (pressed) Color(0xFFFFD1BE) else Color(0xFFF6E9F6), contentColor = Color(0xFF51274B))) {
                                            Text(if (pressed) "✦" else "✧", color = Color(0xFFDE785F), fontSize = 20.sp)
                                            Spacer(Modifier.width(10.dp))
                                            Text(choice.text, fontSize = 15.sp, lineHeight = 27.sp, fontWeight = FontWeight.SemiBold, textAlign = TextAlign.Start, modifier = Modifier.weight(1f))
                                            Text("↗", color = Color(0xFFB35C84))
                                        }
                                    }
                                }
                            }
                            "ARRIVAL" -> Column(Modifier.fillMaxWidth().clip(RoundedCornerShape(13.dp)).background(Color.White.copy(alpha = 0.04f)).padding(25.dp), horizontalAlignment = Alignment.CenterHorizontally) {
                                Text(panel.label.orEmpty(), fontSize = 11.sp, color = StoryMuted)
                                Text(text("이제, 같은 자리에서", "Now, in the same place"), fontSize = 16.sp, color = StoryText, modifier = Modifier.padding(top = 13.dp))
                            }
                            "TRANSITION" -> Column(Modifier.fillMaxWidth().padding(vertical = 20.dp).clip(RoundedCornerShape(13.dp)).background(Color.White.copy(alpha = 0.08f)).padding(21.dp), verticalArrangement = Arrangement.spacedBy(12.dp)) {
                                Text(text("상황 설명", "Scene context"), color = Color(0xFFC3D3B6), fontSize = 11.sp, fontWeight = FontWeight.SemiBold)
                                Text(typedPrefix(panel.text.orEmpty(), typedCount("context-${panel.no}", panel.text.orEmpty())), color = StoryText, fontSize = 17.sp, lineHeight = 31.sp,
                                    modifier = Modifier.semantics { contentDescription = panel.text.orEmpty() })
                            }
                            else -> StoryThought(panel.text.orEmpty(), typedCount("thought-${panel.no}", panel.text.orEmpty()))
                        }
                    }
                }
            }
            item(key = "story-end") { Spacer(Modifier.fillMaxWidth().height(2.dp)) }
        }
    }
    zoom?.let { photo ->
        Dialog(onDismissRequest = { zoom = null }, properties = DialogProperties(usePlatformDefaultWidth = false)) {
            Box(Modifier.fillMaxSize().background(Color(0xFF142219))) {
                Column(Modifier.fillMaxSize().padding(24.dp), verticalArrangement = Arrangement.Center, horizontalAlignment = Alignment.CenterHorizontally) {
                    AsyncImage(model = photo.image, contentDescription = photo.text, contentScale = ContentScale.Fit, modifier = Modifier.fillMaxWidth().weight(1f))
                    Text(photo.text.orEmpty(), color = StoryText, fontSize = 12.sp, lineHeight = 22.sp, textAlign = TextAlign.Center, modifier = Modifier.padding(vertical = 20.dp))
                }
                IconButton(onClick = { zoom = null }, modifier = Modifier.align(Alignment.TopEnd).padding(12.dp)) { Icon(Icons.Default.Close, text("닫기", "Close"), tint = Color.White) }
            }
        }
    }
}
@Composable private fun StoryMessage(value: String, sender: String, count: Int) {
    val shown = if (count == 0 && value.isNotEmpty()) "…" else value.substring(0, value.offsetByCodePoints(0, count.coerceAtMost(value.codePointCount(0, value.length))))
    Column(Modifier.fillMaxWidth(), verticalArrangement = Arrangement.spacedBy(8.dp)) {
        Text(sender, color = Color(0xFFC3D3B6), fontSize = 12.sp)
        Text(shown, color = Color(0xFFF0F4EB), fontSize = 16.sp, lineHeight = 29.sp,
            modifier = Modifier.semantics { contentDescription = value }.clip(RoundedCornerShape(16.dp)).background(Color(0xFF394B37)).padding(17.dp))
    }
}
/** 한 글자가 써지는 간격(ms). 대화가 '줄줄줄' 써지는 속도다. 웹·iOS 와 같다. */
private const val STORY_TYPE_MS = 30L

private fun typedPrefix(value: String, count: Int): String =
    value.substring(0, value.offsetByCodePoints(0, count.coerceIn(0, value.codePointCount(0, value.length))))

@Composable private fun StoryThought(value: String, count: Int = Int.MAX_VALUE) {
    Column(Modifier.fillMaxWidth().padding(vertical = 8.dp).clip(RoundedCornerShape(13.dp)).background(Color(0xFFEBE7DA)).padding(21.dp), verticalArrangement = Arrangement.spacedBy(12.dp)) {
        Text(text("나의 독백", "My inner voice"), color = Color(0xFF637553), fontSize = 11.sp, fontWeight = FontWeight.SemiBold)
        Text(typedPrefix(value, count), color = Color(0xFF33432E), fontSize = 17.sp, lineHeight = 31.sp,
            modifier = Modifier.semantics { contentDescription = value })
    }
}
@Composable internal fun StoryArrivalPanel(panel: DokiRepository.StageIntroPanel, photo: String?) {
    Box(Modifier.fillMaxSize().clickable(indication = null, interactionSource = remember { MutableInteractionSource() }) {}, contentAlignment = Alignment.Center) {
        AsyncImage(model = photo, contentDescription = null, contentScale = ContentScale.Crop, modifier = Modifier.fillMaxSize().blur(4.dp))
        Box(Modifier.fillMaxSize().background(Color(0xFF142419).copy(alpha = 0.9f)))
        Column(Modifier.padding(30.dp), horizontalAlignment = Alignment.CenterHorizontally, verticalArrangement = Arrangement.spacedBy(25.dp)) {
            Text(panel.label.orEmpty(), fontSize = 12.sp, color = StoryMuted)
            Text(panel.text.orEmpty(), fontSize = 22.sp, lineHeight = 40.sp, color = StoryText, textAlign = TextAlign.Center)
            Text(text("이제, 같은 자리에서", "Now, in the same place"), fontSize = 12.sp, color = StoryMuted)
        }
    }
}

internal fun storyProloguePanels(panels: List<DokiRepository.StageIntroPanel>): List<DokiRepository.StageIntroPanel> {
    val numbers = panels.firstNotNullOfOrNull { it.presentation }?.prologuePanelNos.orEmpty()
    return numbers.mapNotNull { no -> panels.firstOrNull { it.no == no && it.type == "MONOLOGUE" } }
}
internal fun storyFeedPanels(panels: List<DokiRepository.StageIntroPanel>): List<DokiRepository.StageIntroPanel> {
    val numbers = storyProloguePanels(panels).map { it.no }.toSet()
    return panels.filter { it.no !in numbers }
}

@Composable internal fun StageOpeningPane(
    frame: DokiRepository.StageIntroPresentation, photo: String?, characterName: String, stageNo: Int,
    intro: String?, introIndex: Int, introCount: Int, inner: Boolean, onNext: () -> Unit, onSkip: () -> Unit,
    /** photo_chat 스테이지의 표지: 초록 대신 어두운 바탕 + 분홍 버튼(명세 "0. 표지"). 다른 표지는 false 그대로. */
    pinkCover: Boolean = false,
    /** photo_chat 표지의 배경 영상(소리 없이 반복). 사진이 자리를 지키다 첫 프레임에서 바뀐다. 실패하면 사진. */
    coverVideo: (@Composable (Modifier, () -> Unit) -> Unit)? = null,
    hasCoverVideo: Boolean = false,
) {
    val pink = pinkCover && intro == null
    val context = androidx.compose.ui.platform.LocalContext.current
    val reduced = remember { runCatching { android.provider.Settings.Global.getFloat(context.contentResolver, android.provider.Settings.Global.ANIMATOR_DURATION_SCALE, 1f) == 0f }.getOrDefault(false) }
    var videoFailed by remember { mutableStateOf(false) }
    val ink = if (pink) Color.White else StoryText
    Box(Modifier.fillMaxSize().background(if (pink) CoverInk else StoryGreen).clickable(indication = null, interactionSource = remember { MutableInteractionSource() }) {}) {
        AsyncImage(model = photo, contentDescription = null, contentScale = ContentScale.Crop,
            modifier = Modifier.fillMaxSize().then(if (intro != null) Modifier.blur(7.dp) else Modifier))
        if (pink && hasCoverVideo && coverVideo != null && !reduced && !videoFailed) coverVideo(Modifier.fillMaxSize()) { videoFailed = true }
        Box(Modifier.fillMaxSize().background(androidx.compose.ui.graphics.Brush.verticalGradient(
            if (pink) listOf(Color.Transparent, Color.Transparent, CoverInk.copy(alpha = 0.8f), CoverInk)
            else if (intro == null) listOf(Color(0xFF142719).copy(alpha = 0.15f), Color(0xFF142719).copy(alpha = 0.55f), Color(0xFF142719))
            else listOf(Color(0xFF1C2C21).copy(alpha = 0.93f), Color(0xFF172A1F)))))
        Column(Modifier.fillMaxSize().padding(28.dp), verticalArrangement = Arrangement.spacedBy(14.dp)) {
            if (intro == null) {
                Row(Modifier.fillMaxWidth(), verticalAlignment = Alignment.CenterVertically) {
                    Text(if (pink) androidx.compose.ui.text.buildAnnotatedString {
                        append("ping")
                        pushStyle(androidx.compose.ui.text.SpanStyle(color = CoverPink)); append("."); pop()
                    } else androidx.compose.ui.text.AnnotatedString("ping."), fontSize = 30.sp, color = ink, modifier = Modifier.weight(1f))
                    Text("$characterName · ${stageNo.toString().padStart(2, '0')}", fontSize = 10.sp, color = ink)
                }
                Spacer(Modifier.weight(1f))
                Text(frame.relationship, fontSize = 11.sp, letterSpacing = 2.sp, color = if (pink) Color.White.copy(alpha = 0.75f) else Color(0xFFBBD09E))
                Text(frame.title, fontSize = 31.sp, lineHeight = 43.sp, color = ink, fontWeight = if (pink) FontWeight.Bold else null)
                Text(frame.subtitle, fontSize = 12.sp, lineHeight = 22.sp, color = if (pink) Color.White.copy(alpha = 0.8f) else Color(0xFFB9C7AE), modifier = Modifier.padding(bottom = 14.dp))
            } else {
                Column(Modifier.weight(1f).fillMaxWidth(), verticalArrangement = Arrangement.Center, horizontalAlignment = Alignment.CenterHorizontally) {
                    Text(frame.time, fontSize = 10.sp, letterSpacing = 2.sp, color = StoryMuted)
                    Spacer(Modifier.height(25.dp)); HorizontalDivider(Modifier.width(28.dp), color = StoryMuted.copy(alpha = 0.5f)); Spacer(Modifier.height(25.dp))
                    Text(intro, fontSize = 20.sp, lineHeight = 37.sp, textAlign = TextAlign.Center, color = StoryText)
                    Row(Modifier.padding(top = 32.dp), horizontalArrangement = Arrangement.spacedBy(7.dp)) {
                        repeat(introCount) { i -> Box(Modifier.size(5.dp).clip(androidx.compose.foundation.shape.CircleShape).background(StoryMuted.copy(alpha = if (i <= introIndex) 1f else 0.25f))) }
                    }
                }
            }
            Button(onClick = onNext, modifier = Modifier.fillMaxWidth().heightIn(min = 54.dp), shape = RoundedCornerShape(if (pink) 14.dp else 15.dp),
                colors = if (pink) ButtonDefaults.buttonColors(containerColor = CoverPink, contentColor = Color.White) else ButtonDefaults.buttonColors(containerColor = Color(0xFFBACE9F), contentColor = Color(0xFF24351E))) {
                Text(when {
                    intro == null -> text("이야기 시작하기", "Begin story")
                    introIndex + 1 < introCount -> text("계속 읽기", "Keep reading")
                    inner -> text("그날의 장면 보기", "See the scene")
                    else -> text("도착한 메시지 보기", "See her messages")
                }, modifier = Modifier.weight(1f), fontSize = 14.sp, fontWeight = if (pink) FontWeight.Bold else null)
                Text(if (intro == null && !pink) "↗" else "→", fontSize = 20.sp)
            }
            if (intro != null) TextButton(onClick = onSkip, modifier = Modifier.fillMaxWidth().heightIn(min = 44.dp)) {
                Text(if (inner) text("장면으로 바로 가기", "Go straight to the scene") else text("대화로 바로 가기", "Go straight to messages"), fontSize = 11.sp, color = StoryMuted)
            } else Text(text("그녀와 나 사이, 새로운 한 장면.", "A new scene between us."), fontSize = 10.sp, color = if (pink) Color.White.copy(alpha = 0.5f) else StoryMuted, textAlign = TextAlign.Center, modifier = Modifier.fillMaxWidth())
        }
    }
}
