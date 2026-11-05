package com.dokilabs.android

import android.annotation.SuppressLint
import android.app.Activity
import android.content.ActivityNotFoundException
import android.content.Context
import android.content.ContextWrapper
import android.content.Intent
import android.net.Uri
import android.webkit.CookieManager
import android.webkit.WebResourceRequest
import android.webkit.WebView
import android.webkit.WebViewClient
import android.widget.Toast
import androidx.activity.compose.BackHandler
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.statusBarsPadding
import androidx.compose.foundation.layout.navigationBarsPadding
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.automirrored.filled.ArrowBack
import androidx.compose.material.icons.automirrored.filled.OpenInNew
import androidx.compose.material.icons.filled.ChevronRight
import androidx.compose.material.icons.filled.Info
import androidx.compose.material.icons.filled.Redeem
import androidx.compose.material3.Icon
import androidx.compose.material3.IconButton
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.DisposableEffect
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.compose.ui.viewinterop.AndroidView
import androidx.lifecycle.Lifecycle
import androidx.lifecycle.LifecycleEventObserver
import androidx.lifecycle.compose.LocalLifecycleOwner
import com.dokilabs.android.data.LocaleStore
import com.dokilabs.android.data.Offerwall
import com.dokilabs.android.data.OfferwallProvider
import com.dokilabs.android.data.RemoteConfig
import com.dokilabs.android.network.DokiRepository
import com.dokilabs.android.ui.DokiColors
import kotlinx.coroutines.launch
import kotlinx.coroutines.sync.Mutex
import kotlinx.coroutines.sync.withLock

/*
 * 무료 크레딧 충전소(오퍼월) — MY 의 입구 카드와 전체 화면. 웹 `OfferwallEntry`·`OfferwallPage` 와 같은 동작이다.
 *
 * 서버가 충전소를 하나라도 내려줄 때만 MY 에 입구가 선다(빈 목록 = 꺼짐, 기존 화면 그대로).
 * `tnk` 충전소는 WebView 가 아니라 TNK 공식 SDK 의 오퍼월 화면(별도 Activity)으로 연다([TnkOfferwall]).
 * 크레딧 지급은 광고 네트워크 → 서버 콜백이다. 앱은 돌아왔을 때(충전소를 닫거나, 밖에서 연 앱·브라우저에서
 * 돌아오거나, 화면을 떠날 때) `/members/me` 로 잔액을 다시 읽고, 늘었으면 알린다.
 */

// 서버 문구표(ui.copy)에 있으면 그 글자가 이긴다 — 재심사 없이 문구를 바꾼다(구독 화면 purchaseText 와 같은 규칙).
internal fun offerwallText(ko: String, en: String, ja: String, hi: String, es: String) =
    RemoteConfig.current.copy(ko, LocaleStore.language()) ?: when (LocaleStore.language()) {
        "ko" -> ko
        "ja" -> ja
        "hi" -> hi
        "es" -> es
        else -> en
    }

private fun offerwallTitle() = offerwallText("무료 크레딧 충전소", "Free credit station", "無料クレジットステーション", "मुफ़्त क्रेडिट स्टेशन", "Estación de créditos gratis")

/** 잔액이 늘었으면 "+N 크레딧을 받았어요" 토스트. 화면을 떠난 뒤에도 뜨도록 앱 컨텍스트로 띄운다. */
internal fun showOfferwallEarned(context: Context, earned: Int) {
    if (earned <= 0) return
    Toast.makeText(
        context.applicationContext,
        offerwallText("+{n} 크레딧을 받았어요", "+{n} credits received", "+{n}クレジットを受け取りました", "+{n} क्रेडिट मिल गए", "+{n} créditos recibidos")
            .replace("{n}", earned.toString()),
        Toast.LENGTH_SHORT,
    ).show()
}

/** MY 탭 "무료로 크레딧 받기" 입구. 출석 체크 카드 바로 아래에 선다. 다른 MY 카드와 같은 모양이다. */
@Composable
internal fun OfferwallEntryCard(onClick: () -> Unit) {
    val shape = RoundedCornerShape(18.dp)
    Row(
        Modifier.fillMaxWidth().clip(shape)
            .background(DokiColors.Surface)
            .border(1.dp, DokiColors.Border, shape)
            .clickable(onClick = onClick).padding(16.dp),
        verticalAlignment = Alignment.CenterVertically,
        horizontalArrangement = Arrangement.spacedBy(12.dp),
    ) {
        Box(Modifier.size(40.dp).clip(CircleShape).background(DokiColors.CreditOrange), contentAlignment = Alignment.Center) {
            Icon(Icons.Default.Redeem, contentDescription = null, tint = Color.White, modifier = Modifier.size(20.dp))
        }
        Column(Modifier.weight(1f), verticalArrangement = Arrangement.spacedBy(2.dp)) {
            Text(offerwallText("무료로 크레딧 받기", "Get free credits", "無料でクレジットをもらう", "मुफ़्त क्रेडिट पाएँ", "Consigue créditos gratis"),
                color = DokiColors.PrimaryText, fontSize = 15.sp, fontWeight = FontWeight.Bold)
            Text(offerwallText("간단한 미션을 하고 크레딧을 받아요", "Complete simple missions to earn credits", "かんたんなミッションでクレジットがもらえます", "आसान मिशन पूरे करें और क्रेडिट पाएँ", "Completa misiones sencillas y gana créditos"),
                color = DokiColors.SecondaryText, fontSize = 12.sp)
        }
        Icon(Icons.Default.ChevronRight, contentDescription = null, tint = DokiColors.SecondaryText, modifier = Modifier.size(20.dp))
    }
}

/**
 * 충전소 전체 화면. 충전소가 하나면 바로 열고, 여럿이면 목록부터 보인다.
 *
 * 기기 뒤로가기는 WebView 기록 → (여럿이면) 목록 → 화면 닫기 순서다. 이 BackHandler 가 바깥(앱 루트)의
 * 것보다 나중에 등록되므로 먼저 받는다.
 *
 * @param onClose 화면을 떠날 때. 마지막으로 읽은 잔액을 넘긴다 — 바깥에서 다시 읽어 늘었으면 알린다
 *   (이 화면의 코루틴은 떠나는 순간 취소되므로).
 */
@Composable
internal fun OfferwallScreen(
    repository: DokiRepository,
    providers: List<OfferwallProvider>,
    onClose: (lastBalance: Int?) -> Unit,
) {
    val context = LocalContext.current
    val scope = rememberCoroutineScope()
    // WebView 로 연 충전소. TNK 는 SDK 화면으로 열리므로 여기에 들어오지 않는다.
    var opened by remember { mutableStateOf(providers.singleOrNull()?.takeUnless(Offerwall::opensWithTnkSdk)) }
    var webView by remember { mutableStateOf<WebView?>(null) }
    // 처음 읽은 뒤로 늘었는지 비교할 기준. 알릴 때마다 새 값으로 옮긴다(같은 증가를 두 번 알리지 않는다).
    var baseline by remember { mutableStateOf<Int?>(null) }
    val refreshLock = remember { Mutex() }
    // TNK 오퍼월 화면을 띄우는 중이거나 띄워 둔 상태. 돌아오는 ON_RESUME 에서 내린다.
    var tnkLaunching by remember { mutableStateOf(false) }
    var tnkShowing by remember { mutableStateOf(false) }

    fun refreshBalance() {
        scope.launch {
            refreshLock.withLock {
                val balance = repository.loadMemberProfile()?.creditBalance ?: return@withLock
                showOfferwallEarned(context, Offerwall.earnedCredits(baseline, balance))
                baseline = balance
            }
        }
    }

    /**
     * TNK 오퍼월 화면을 띄운다. 회원 번호를 `setUserName` 에 넣어야 서버 콜백이 누구에게 줄지 안다 — 그래서
     * `/members/me` 를 먼저 읽는다(같은 응답으로 잔액 기준도 잡는다). 회원을 모르거나 SDK 가 실패하면 알리고,
     * 충전소가 TNK 하나뿐이면 이 화면도 닫는다(빈 화면에 남지 않게).
     */
    fun openTnk(provider: OfferwallProvider) {
        if (tnkLaunching || tnkShowing) return
        tnkLaunching = true
        scope.launch {
            val profile = refreshLock.withLock {
                repository.loadMemberProfile()?.also { if (baseline == null) baseline = it.creditBalance }
            }
            val userName = Offerwall.tnkUserName(profile?.id)
            val activity = context.findActivity()
            val shown = userName != null && activity != null && TnkOfferwall.open(activity, userName, provider.title)
            tnkLaunching = false
            if (shown) {
                tnkShowing = true
            } else {
                Toast.makeText(
                    context,
                    offerwallText("충전소를 열지 못했어요. 잠시 후 다시 시도해 주세요.", "Couldn't open the station. Please try again shortly.", "ステーションを開けませんでした。しばらくしてからもう一度お試しください。", "स्टेशन नहीं खुल सका। थोड़ी देर बाद फिर कोशिश करें।", "No se pudo abrir la estación. Inténtalo de nuevo en un momento."),
                    Toast.LENGTH_SHORT,
                ).show()
                if (providers.size == 1) onClose(baseline)
            }
        }
    }

    fun openProvider(provider: OfferwallProvider) {
        if (Offerwall.opensWithTnkSdk(provider)) openTnk(provider) else opened = provider
    }

    // 충전소가 TNK 하나뿐이면 들어오자마자 TNK 화면을 띄운다(WebView 하나뿐일 때 바로 여는 것과 같다).
    LaunchedEffect(Unit) {
        providers.singleOrNull()?.takeIf(Offerwall::opensWithTnkSdk)?.let(::openTnk)
    }

    // 화면에 들어올 때(첫 ON_RESUME)와, 밖에서 연 앱·브라우저·TNK 화면에서 돌아올 때 잔액을 다시 읽는다.
    val lifecycleOwner = LocalLifecycleOwner.current
    DisposableEffect(lifecycleOwner) {
        val observer = LifecycleEventObserver { _, event ->
            if (event != Lifecycle.Event.ON_RESUME) return@LifecycleEventObserver
            if (tnkShowing) {
                tnkShowing = false
                // TNK 하나뿐이면 목록으로 돌아올 곳이 없다. 닫으면 바깥(onClose)이 잔액을 다시 읽고 늘었으면 알린다.
                if (providers.size == 1) onClose(baseline) else refreshBalance()
            } else {
                refreshBalance()
            }
        }
        lifecycleOwner.lifecycle.addObserver(observer)
        onDispose { lifecycleOwner.lifecycle.removeObserver(observer) }
    }

    fun closeProvider() {
        if (providers.size > 1) {
            opened = null
            webView = null
            // 충전소를 닫고 목록으로 돌아오면 다시 읽는다.
            refreshBalance()
        } else {
            onClose(baseline)
        }
    }

    BackHandler {
        val view = webView
        when {
            opened != null && view != null && view.canGoBack() -> view.goBack()
            opened != null -> closeProvider()
            else -> onClose(baseline)
        }
    }

    val current = opened
    Column(Modifier.fillMaxSize().background(DokiColors.Background).statusBarsPadding().navigationBarsPadding()) {
        OfferwallTopBar(
            title = current?.title ?: offerwallTitle(),
            onBack = { if (current != null) closeProvider() else onClose(baseline) },
            externalUrl = current?.url,
        )
        if (current != null) {
            androidx.compose.runtime.key(current.provider) {
                AndroidView(
                    factory = { ctx -> createOfferwallWebView(ctx, current.url).also { webView = it } },
                    onRelease = { view ->
                        view.stopLoading()
                        view.destroy()
                    },
                    modifier = Modifier.fillMaxSize(),
                )
            }
        } else {
            OfferwallProviderList(providers, onOpen = ::openProvider)
        }
    }
}

@Composable
private fun OfferwallTopBar(title: String, onBack: () -> Unit, externalUrl: String?) {
    val context = LocalContext.current
    Row(Modifier.fillMaxWidth().padding(vertical = 6.dp), verticalAlignment = Alignment.CenterVertically) {
        IconButton(onClick = onBack) {
            Icon(Icons.AutoMirrored.Filled.ArrowBack, LocaleStore.text("뒤로", "Back"), tint = DokiColors.PrimaryText)
        }
        Text(title, color = DokiColors.PrimaryText, fontSize = 17.sp, fontWeight = FontWeight.Bold,
            maxLines = 1, overflow = TextOverflow.Ellipsis, modifier = Modifier.weight(1f))
        if (externalUrl != null) {
            Row(
                Modifier.padding(end = 12.dp).clip(CircleShape)
                    .clickable { openOfferwallExternally(context, externalUrl) }
                    .padding(horizontal = 10.dp, vertical = 8.dp),
                verticalAlignment = Alignment.CenterVertically,
                horizontalArrangement = Arrangement.spacedBy(4.dp),
            ) {
                Icon(Icons.AutoMirrored.Filled.OpenInNew, contentDescription = null, tint = DokiColors.AccentBlue, modifier = Modifier.size(14.dp))
                Text(offerwallText("브라우저로 열기", "Open in browser", "ブラウザで開く", "ब्राउज़र में खोलें", "Abrir en el navegador"),
                    color = DokiColors.AccentBlue, fontSize = 13.sp, fontWeight = FontWeight.SemiBold)
            }
        } else {
            Spacer(Modifier.width(48.dp))
        }
    }
}

@Composable
private fun OfferwallProviderList(providers: List<OfferwallProvider>, onOpen: (OfferwallProvider) -> Unit) {
    Column(Modifier.fillMaxWidth().padding(horizontal = 20.dp), verticalArrangement = Arrangement.spacedBy(12.dp)) {
        Row(
            Modifier.fillMaxWidth().clip(RoundedCornerShape(14.dp)).background(DokiColors.Surface).padding(14.dp),
            horizontalArrangement = Arrangement.spacedBy(10.dp),
        ) {
            Icon(Icons.Default.Info, contentDescription = null, tint = DokiColors.SecondaryText, modifier = Modifier.size(18.dp))
            Text(
                offerwallText(
                    "미션을 마치면 크레딧이 지급돼요. 지급까지 몇 분 걸릴 수 있고, 미션 조건은 충전소마다 달라요.",
                    "Credits are added when you finish a mission. It can take a few minutes, and mission requirements vary by station.",
                    "ミッションを完了するとクレジットが付与されます。付与まで数分かかる場合があり、ミッション条件はステーションごとに異なります。",
                    "मिशन पूरा होने पर क्रेडिट मिलते हैं। इसमें कुछ मिनट लग सकते हैं, और मिशन की शर्तें हर स्टेशन पर अलग होती हैं।",
                    "Los créditos se añaden al completar una misión. Puede tardar unos minutos y las condiciones cambian según la estación.",
                ),
                color = DokiColors.SecondaryText, fontSize = 13.sp,
            )
        }
        providers.forEach { provider ->
            val shape = RoundedCornerShape(18.dp)
            Row(
                Modifier.fillMaxWidth().clip(shape).background(DokiColors.Surface).border(1.dp, DokiColors.Border, shape)
                    .clickable { onOpen(provider) }.padding(16.dp),
                verticalAlignment = Alignment.CenterVertically,
                horizontalArrangement = Arrangement.spacedBy(12.dp),
            ) {
                Box(Modifier.size(40.dp).clip(CircleShape).background(DokiColors.CreditOrange), contentAlignment = Alignment.Center) {
                    Icon(Icons.Default.Redeem, contentDescription = null, tint = Color.White, modifier = Modifier.size(20.dp))
                }
                Column(Modifier.weight(1f), verticalArrangement = Arrangement.spacedBy(2.dp)) {
                    Text(provider.title, color = DokiColors.PrimaryText, fontSize = 15.sp, fontWeight = FontWeight.Bold,
                        maxLines = 1, overflow = TextOverflow.Ellipsis)
                    Text(offerwallText("미션 보고 크레딧 받기", "View missions and earn credits", "ミッションを見てクレジットをもらう", "मिशन देखें और क्रेडिट पाएँ", "Ver misiones y ganar créditos"),
                        color = DokiColors.SecondaryText, fontSize = 12.sp)
                }
                Icon(Icons.Default.ChevronRight, contentDescription = null, tint = DokiColors.SecondaryText, modifier = Modifier.size(20.dp))
            }
        }
    }
}

/** Compose 의 LocalContext 는 감싼 컨텍스트일 수 있다. TNK 는 Activity 로 화면을 띄운다. */
private fun Context.findActivity(): Activity? {
    var current: Context? = this
    while (current is ContextWrapper) {
        if (current is Activity) return current
        current = current.baseContext
    }
    return null
}

@SuppressLint("SetJavaScriptEnabled")
private fun createOfferwallWebView(context: Context, url: String): WebView = WebView(context).apply {
    settings.javaScriptEnabled = true
    settings.domStorageEnabled = true
    settings.javaScriptCanOpenWindowsAutomatically = true
    // window.open·target=_blank 도 새 창 대신 이 WebView 에서 이어 연다.
    settings.setSupportMultipleWindows(false)
    // 충전소는 우리와 다른 도메인이고, 미션 진행·로그인을 자기 쿠키(제3자 포함)로 들고 다닌다.
    CookieManager.getInstance().setAcceptCookie(true)
    CookieManager.getInstance().setAcceptThirdPartyCookies(this, true)
    webViewClient = object : WebViewClient() {
        override fun shouldOverrideUrlLoading(view: WebView, request: WebResourceRequest): Boolean {
            val target = request.url.toString()
            val scheme = request.url.scheme?.lowercase()
            if (scheme == "http" || scheme == "https") return false
            // 앱 설치·스토어(market:, intent:)·전화 같은 주소는 WebView 가 열지 못한다. 시스템에 넘긴다.
            openOfferwallSchemeUrl(context, view, target)
            return true
        }
    }
    loadUrl(url)
}

/** 「브라우저로 열기」. 충전소 주소를 기기 브라우저로 연다. */
private fun openOfferwallExternally(context: Context, url: String) {
    try {
        context.startActivity(Intent(Intent.ACTION_VIEW, Uri.parse(url)).addCategory(Intent.CATEGORY_BROWSABLE))
    } catch (_: ActivityNotFoundException) {
        Toast.makeText(context, offerwallText("브라우저를 열지 못했어요.", "Couldn't open the browser.", "ブラウザを開けませんでした。", "ब्राउज़र नहीं खुल सका।", "No se pudo abrir el navegador."), Toast.LENGTH_SHORT).show()
    }
}

/**
 * http(s) 가 아닌 주소. `intent:` 는 [Intent.parseUri] 로 풀어 넘기고(본인인증 화면과 같은 방어 — 우리 앱의
 * 비공개 화면을 겨누지 못하게 component·selector 를 지운다), 앱이 없으면 `browser_fallback_url` 이나 스토어로 보낸다.
 * 그 밖(market:, tel: 등)은 ACTION_VIEW 로 넘긴다. 받을 앱이 없으면 조용히 넘긴다.
 */
private fun openOfferwallSchemeUrl(context: Context, view: WebView, url: String) {
    if (url.startsWith("intent:", ignoreCase = true)) {
        val intent = runCatching { Intent.parseUri(url, Intent.URI_INTENT_SCHEME) }.getOrNull() ?: return
        intent.addCategory(Intent.CATEGORY_BROWSABLE)
        intent.component = null
        intent.selector = null
        try {
            context.startActivity(intent)
        } catch (_: ActivityNotFoundException) {
            val fallback = intent.getStringExtra("browser_fallback_url")
            val packageName = intent.`package`
            when {
                Offerwall.safeUrl(fallback) != null -> view.loadUrl(fallback!!)
                !packageName.isNullOrBlank() -> runCatching {
                    context.startActivity(Intent(Intent.ACTION_VIEW, Uri.parse("market://details?id=$packageName")))
                }
            }
        }
        return
    }
    runCatching {
        context.startActivity(Intent(Intent.ACTION_VIEW, Uri.parse(url)).addCategory(Intent.CATEGORY_BROWSABLE))
    }
}
