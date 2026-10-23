package com.dokilabs.android

import android.annotation.SuppressLint
import android.content.ActivityNotFoundException
import android.content.Context
import android.content.Intent
import android.graphics.Bitmap
import android.net.Uri
import android.os.Bundle
import android.webkit.CookieManager
import android.webkit.WebResourceRequest
import android.webkit.WebSettings
import android.webkit.WebView
import android.webkit.WebViewClient
import android.widget.Toast
import androidx.activity.ComponentActivity
import androidx.activity.OnBackPressedCallback
import androidx.activity.compose.setContent
import androidx.activity.enableEdgeToEdge
import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.imePadding
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.systemBarsPadding
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.filled.Close
import androidx.compose.material3.CircularProgressIndicator
import androidx.compose.material3.Icon
import androidx.compose.material3.Text
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableIntStateOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.compose.ui.viewinterop.AndroidView
import androidx.lifecycle.lifecycleScope
import com.dokilabs.android.data.IdentityConfirmResult
import com.dokilabs.android.data.IdentityVerificationRoute
import com.dokilabs.android.data.IdentityVerificationRoute.Step
import com.dokilabs.android.data.LocaleStore
import com.dokilabs.android.data.RemoteConfig
import com.dokilabs.android.network.DokiRepository
import com.dokilabs.android.network.DokiSession
import com.dokilabs.android.ui.DokiColors
import com.dokilabs.android.ui.DokiTheme
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.launch
import kotlinx.coroutines.withContext

/**
 * 앱 안 본인인증 결과를 화면들에 알린다. 인증이 끝날 때마다 [completions] 가 하나 오르고,
 * 본인인증 카드·성인 잠금·특별행동 목록이 이 값을 키로 다시 읽는다.
 */
object IdentityVerificationFlow {
    var completions by mutableIntStateOf(0)
        private set

    internal fun markVerified() {
        completions += 1
    }

    /** 해외 "18세 이상" 확인 창을 띄울지. MainActivity 가 그리고 닫는다. */
    var selfDeclarePending by mutableStateOf(false)

    /**
     * 성인 잠금을 여는 진입점. 서버가 이 접속에 맞는 방법(`adult_gate`)을 알려 준다(2026-10-24).
     * 국내는 앱 안 본인인증(KCP), 해외는 "18세 이상입니다" 확인만 — 해외 휴대폰은 KCP 를 통과할 수 없다.
     * 상태를 못 읽으면 예전처럼 본인인증으로 보낸다.
     */
    fun open(context: Context) {
        if (!DokiSession.isMember) {
            Toast.makeText(
                context,
                LocaleStore.text("로그인한 뒤 이용할 수 있어요.", "Sign in to continue."),
                Toast.LENGTH_SHORT,
            ).show()
            return
        }
        val scope = (context.applicationContext as DokiApplication).applicationScope
        scope.launch {
            val status = DokiRepository().loadIdentityStatus()
            withContext(Dispatchers.Main) {
                when {
                    status == null -> startIdentityVerification(context)
                    status.adultGate == null -> markVerified()
                    status.adultGate == "self_declare" -> selfDeclarePending = true
                    status.adultGate == "blocked" -> Toast.makeText(
                        context,
                        LocaleStore.text("이 지역에서는 이용할 수 없어요.", "This isn't available in your region."),
                        Toast.LENGTH_SHORT,
                    ).show()
                    status.adultGate == "underage" -> Toast.makeText(
                        context,
                        LocaleStore.text("이 계정으로는 열 수 없어요", "This can't be opened with this account"),
                        Toast.LENGTH_SHORT,
                    ).show()
                    else -> startIdentityVerification(context)
                }
            }
        }
    }

    /**
     * 앱 안 본인인증(KCP). 서버 설정(`android.identity_verification`)이 꺼져 있으면 아무것도 하지 않는다 —
     * 심사 중인 빌드에서 인증으로 보내는 길이 보이지 않게 기본은 꺼 두고, 켤 때 앱을 다시 배포하지
     * 않도록 진입점은 늘 들고 있는다.
     */
    fun startIdentityVerification(context: Context) {
        if (!RemoteConfig.current.identityVerificationEnabled) return
        runCatching { context.startActivity(Intent(context, IdentityVerificationActivity::class.java)) }
    }
}

/**
 * 휴대폰 본인인증(KCP) — 앱 안 WebView.
 *
 * 외부 브라우저로 나가지 않는다. 서버 페이지(`/api/v1/identity/app-verify`)가 동의 체크와 포트원
 * 본인인증창을 맡고, 이 화면은 약속된 두 주소를 가로채 자기 토큰으로 서버를 부른다
 * ([IdentityVerificationRoute]). 페이지에는 토큰을 넘기지 않는다.
 *
 * PASS·통신사 앱은 `intent:` 주소로 열린다. 한국 PG 창은 WebView 가 그 주소를 직접 열지 못하므로
 * [Intent.parseUri] 로 밖에 넘기고, 앱이 없으면 `browser_fallback_url` 이나 스토어로 보낸다.
 */
class IdentityVerificationActivity : ComponentActivity() {
    private val repository by lazy { DokiRepository() }
    private val apiBase = BuildConfig.API_BASE_URL
    private var webView: WebView? = null
    private var busy by mutableStateOf(false)

    /** 같은 결과 주소가 shouldOverrideUrlLoading·onPageStarted 로 두 번 와도 한 번만 처리한다. */
    private val handled = mutableSetOf<String>()

    override fun attachBaseContext(newBase: Context) {
        super.attachBaseContext(LocaleStore.wrap(newBase))
    }

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        enableEdgeToEdge()
        onBackPressedDispatcher.addCallback(this, object : OnBackPressedCallback(true) {
            override fun handleOnBackPressed() {
                val view = webView
                when {
                    busy -> Unit
                    view != null && view.canGoBack() -> view.goBack()
                    else -> finish()
                }
            }
        })
        setContent {
            DokiTheme {
                Column(
                    Modifier
                        .fillMaxSize()
                        .background(DokiColors.Background)
                        .systemBarsPadding()
                        .imePadding(),
                ) {
                    Row(
                        Modifier.fillMaxWidth().height(52.dp).padding(horizontal = 8.dp),
                        verticalAlignment = Alignment.CenterVertically,
                    ) {
                        Box(
                            Modifier.size(40.dp).clip(CircleShape).clickable(enabled = !busy) { finish() },
                            contentAlignment = Alignment.Center,
                        ) {
                            Icon(Icons.Default.Close, LocaleStore.text("닫기", "Close"), tint = DokiColors.PrimaryText)
                        }
                        Text(
                            LocaleStore.text("본인인증", "Identity verification"),
                            color = DokiColors.PrimaryText,
                            fontSize = 17.sp,
                            fontWeight = FontWeight.Bold,
                            modifier = Modifier.padding(start = 4.dp),
                        )
                    }
                    Box(Modifier.fillMaxWidth().weight(1f)) {
                        AndroidView(
                            factory = { context -> createWebView(context).also { webView = it } },
                            modifier = Modifier.fillMaxSize(),
                        )
                        if (busy) {
                            Box(
                                Modifier.fillMaxSize().background(Color.Black.copy(alpha = 0.25f)).clickable(enabled = false) {},
                                contentAlignment = Alignment.Center,
                            ) { CircularProgressIndicator(color = DokiColors.AccentBlue) }
                        }
                    }
                }
            }
        }
    }

    override fun onDestroy() {
        webView?.apply {
            stopLoading()
            destroy()
        }
        webView = null
        super.onDestroy()
    }

    @SuppressLint("SetJavaScriptEnabled")
    private fun createWebView(context: Context): WebView = WebView(context).apply {
        settings.javaScriptEnabled = true
        settings.domStorageEnabled = true
        settings.javaScriptCanOpenWindowsAutomatically = true
        // KCP·포트원 창이 window.open 을 써도 새 창 대신 이 WebView 에서 이어 열리게 한다.
        settings.setSupportMultipleWindows(false)
        settings.mixedContentMode = WebSettings.MIXED_CONTENT_COMPATIBILITY_MODE
        CookieManager.getInstance().setAcceptCookie(true)
        CookieManager.getInstance().setAcceptThirdPartyCookies(this, true)
        webViewClient = object : WebViewClient() {
            override fun shouldOverrideUrlLoading(view: WebView, request: WebResourceRequest): Boolean =
                route(request.url.toString())

            // POST 응답의 리다이렉트처럼 shouldOverrideUrlLoading 을 거치지 않는 탐색도 있다.
            override fun onPageStarted(view: WebView, url: String, favicon: Bitmap?) {
                val step = IdentityVerificationRoute.classify(url, apiBase)
                if (step is Step.Consent || step is Step.Done) {
                    view.stopLoading()
                    route(url)
                    return
                }
                super.onPageStarted(view, url, favicon)
            }
        }
        loadUrl(IdentityVerificationRoute.pageUrl(apiBase))
    }

    /** @return true 면 WebView 가 이 주소를 열지 않는다. */
    private fun route(url: String): Boolean = when (val step = IdentityVerificationRoute.classify(url, apiBase)) {
        Step.Load -> false
        is Step.External -> {
            openExternal(step.url)
            true
        }
        is Step.Consent -> {
            if (handled.add(url)) recordConsentThenStart(step.identityVerificationId)
            true
        }
        is Step.Done -> {
            if (handled.add(url)) finishVerification(step)
            true
        }
    }

    private fun recordConsentThenStart(identityVerificationId: String) {
        busy = true
        lifecycleScope.launch {
            val recorded = repository.recordIdentityConsent(identityVerificationId)
            busy = false
            if (recorded) {
                webView?.loadUrl(IdentityVerificationRoute.startUrl(apiBase, identityVerificationId))
            } else {
                toast(LocaleStore.text("동의를 저장하지 못했어요. 잠시 후 다시 시도해 주세요.", "Couldn't save your consent. Please try again shortly."))
                handled.clear()
                webView?.loadUrl(IdentityVerificationRoute.pageUrl(apiBase))
            }
        }
    }

    private fun finishVerification(step: Step.Done) {
        when (step.code) {
            null -> Unit
            // 페이지의 [취소]·채널 미설정 안내의 [닫기]. 사용자가 이미 이유를 봤다.
            "USER_CANCEL", "IDENTITY_UNAVAILABLE" -> {
                finish()
                return
            }
            else -> {
                toast(
                    step.message?.let { LocaleStore.text("본인인증이 완료되지 않았어요", "Identity verification wasn't completed") + "\n" + it }
                        ?: LocaleStore.text("본인인증이 완료되지 않았어요.", "Identity verification wasn't completed."),
                )
                finish()
                return
            }
        }
        val id = step.identityVerificationId
        if (id == null) {
            toast(LocaleStore.text("본인인증 결과를 확인하지 못했어요. 잠시 후 다시 시도해 주세요.", "Couldn't confirm the verification result. Please try again shortly."))
            finish()
            return
        }
        busy = true
        lifecycleScope.launch {
            when (val result = repository.confirmIdentityVerification(id)) {
                is IdentityConfirmResult.Verified -> {
                    IdentityVerificationFlow.markVerified()
                    val message = buildString {
                        append(LocaleStore.text("본인인증이 완료됐어요", "Identity verified"))
                        if (!result.isAdult) {
                            append("\n")
                            // 나이 숫자·등급 문구는 쓰지 않는다(대표 지시 2026-10-21).
                            append(LocaleStore.text("이 계정으로는 열 수 없는 콘텐츠가 있어요.", "Some content can't be opened with this account."))
                        }
                        if (result.bonusCredits > 0) {
                            append("\n")
                            append(
                                LocaleStore.text("사전신청 보너스 {n} 크레딧이 지급됐어요", "{n} pre-registration bonus credits added")
                                    .replace("{n}", result.bonusCredits.toString()),
                            )
                        }
                    }
                    toast(message)
                }
                is IdentityConfirmResult.Failed -> toast(result.message)
            }
            busy = false
            finish()
        }
    }

    private fun openExternal(url: String) {
        if (url.startsWith("intent:", ignoreCase = true)) {
            val intent = runCatching { Intent.parseUri(url, Intent.URI_INTENT_SCHEME) }.getOrNull() ?: return
            // 밖에서 온 intent 주소다. 우리 앱의 비공개 화면을 겨누지 못하게 막는다.
            intent.addCategory(Intent.CATEGORY_BROWSABLE)
            intent.component = null
            intent.selector = null
            try {
                startActivity(intent)
            } catch (_: ActivityNotFoundException) {
                val fallback = intent.getStringExtra("browser_fallback_url")
                when {
                    !fallback.isNullOrBlank() -> webView?.loadUrl(fallback)
                    !intent.`package`.isNullOrBlank() -> openStore(intent.`package`!!)
                    else -> toast(LocaleStore.text("인증 앱을 열지 못했어요.", "Couldn't open the verification app."))
                }
            }
            return
        }
        try {
            startActivity(Intent(Intent.ACTION_VIEW, Uri.parse(url)).addCategory(Intent.CATEGORY_BROWSABLE))
        } catch (_: ActivityNotFoundException) {
            val scheme = url.substringBefore(':')
            if (scheme.equals("market", ignoreCase = true)) return
            toast(LocaleStore.text("인증 앱을 열지 못했어요.", "Couldn't open the verification app."))
        }
    }

    private fun openStore(packageName: String) {
        runCatching {
            startActivity(Intent(Intent.ACTION_VIEW, Uri.parse("market://details?id=$packageName")))
        }.onFailure {
            toast(LocaleStore.text("인증 앱을 열지 못했어요.", "Couldn't open the verification app."))
        }
    }

    private fun toast(message: String) {
        Toast.makeText(applicationContext, message, Toast.LENGTH_LONG).show()
    }
}
