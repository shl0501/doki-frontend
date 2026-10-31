package com.dokilabs.android.ui

import android.content.Context
import androidx.compose.foundation.isSystemInDarkTheme
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.darkColorScheme
import androidx.compose.material3.lightColorScheme
import androidx.compose.runtime.Composable
import androidx.compose.runtime.SideEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.setValue
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.TextUnit
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp

/** 사용자가 고른 화면 모드. [System] 은 폰 설정(다크 모드)을 따른다. */
enum class ThemeMode(val key: String) {
    System("system"),
    Light("light"),
    Dark("dark"),
    ;

    companion object {
        fun fromKey(key: String?): ThemeMode? = entries.firstOrNull { it.key == key }
    }
}

/**
 * 화면 모드(시스템·라이트·다크)를 들고 있는 곳.
 *
 * 값은 Compose 스냅샷 상태라 [DokiColors] 의 중립색을 읽은 화면은 모드가 바뀌면 저절로
 * 다시 그린다 — 호출부(`DokiColors.Background` 등 수백 곳)를 하나도 고치지 않으려고 고른 방식이다.
 *
 * 기본값은 **라이트**다. 시스템 따르기를 기본으로 두면 폰이 다크인 기존 사용자가 업데이트
 * 한 번에 화면이 뒤집혀 보인다 — 직접 고른 사람만 바뀌게 한다.
 */
object ThemeStore {
    private const val PREFS = "dokilabs.preferences"
    private const val KEY = "theme_mode"

    var mode by mutableStateOf(ThemeMode.Light)
        private set

    /** 폰이 다크 모드인가. [DokiTheme] 이 구성(Configuration)에서 읽어 넣는다. */
    private var systemDark by mutableStateOf(false)

    /** 지금 다크 팔레트로 그리는가. */
    val isDark: Boolean
        get() = when (mode) {
            ThemeMode.Dark -> true
            ThemeMode.Light -> false
            ThemeMode.System -> systemDark
        }

    /** 앱이 뜰 때 한 번. 첫 프레임부터 고른 모드로 그려야 깜빡이지 않는다. */
    fun init(context: Context) {
        val prefs = context.getSharedPreferences(PREFS, Context.MODE_PRIVATE)
        mode = ThemeMode.fromKey(prefs.getString(KEY, null)) ?: ThemeMode.Light
        systemDark = context.resources.configuration.uiMode and
            android.content.res.Configuration.UI_MODE_NIGHT_MASK == android.content.res.Configuration.UI_MODE_NIGHT_YES
    }

    fun set(context: Context, value: ThemeMode) {
        context.getSharedPreferences(PREFS, Context.MODE_PRIVATE).edit().putString(KEY, value.key).apply()
        mode = value
    }

    internal fun updateSystemDark(value: Boolean) {
        if (systemDark != value) systemDark = value
    }
}

/**
 * 라이트·다크 두 벌의 중립색. 강조색(분홍·주황·보라 등)은 두 모드에서 같은 값을 쓰고,
 * 밝은 배경을 전제로 고른 몇 색([DokiColors.UrgentRed]·[DokiColors.RomancePinkSoft])만 다크 값을 따로 둔다.
 */
private data class DokiNeutrals(
    val background: Color,
    val surface: Color,
    val primaryText: Color,
    val secondaryText: Color,
    val border: Color,
    val mutedFill: Color,
    val urgentRed: Color,
    val romancePinkSoft: Color,
)

private val LightNeutrals = DokiNeutrals(
    background = Color(0xFFF8F9FB),
    surface = Color.White,
    primaryText = Color(0xFF07080A),
    secondaryText = Color(0xFF7C8590),
    border = Color(0xFFE8EDF0),
    mutedFill = Color(0xFFF7F8FA),
    urgentRed = Color(0xFF6B1213),
    romancePinkSoft = Color(0xFFFFE6EE),
)

/*
 * 다크 값. 순수 검정(#000) 대신 살짝 뜬 검정을 배경으로 두고 카드(Surface)를 한 단계 밝게 해
 * 라이트에서 흰 카드가 회색 배경 위에 떠 보이던 층을 그대로 살린다. 보조 글씨는 다크 배경에서
 * 4.5:1 이상 나오도록 라이트보다 밝다.
 */
private val DarkNeutrals = DokiNeutrals(
    background = Color(0xFF0F1013),
    surface = Color(0xFF1B1D21),
    primaryText = Color(0xFFF2F4F6),
    secondaryText = Color(0xFF959DA7),
    border = Color(0xFF2C2F35),
    mutedFill = Color(0xFF24272C),
    // 라이트의 짙은 적갈색은 검은 배경에서 읽히지 않는다.
    urgentRed = Color(0xFFFF6B66),
    romancePinkSoft = Color(0xFF3A1E29),
)

private val neutrals: DokiNeutrals get() = if (ThemeStore.isDark) DarkNeutrals else LightNeutrals

object DokiColors {
    /*
     * 아래 중립색은 화면 모드에 따라 값이 바뀐다(getter). 사진·영상 위에 그리는 어두운 화면
     * (탐색·숏츠·통화·프로필)은 이 토큰이 아니라 Color.White/Black 리터럴을 쓰므로 모드와
     * 상관없이 그대로 어둡다.
     */
    val Background: Color get() = neutrals.background
    val Surface: Color get() = neutrals.surface
    val PrimaryText: Color get() = neutrals.primaryText
    val SecondaryText: Color get() = neutrals.secondaryText
    val Border: Color get() = neutrals.border
    val MutedFill: Color get() = neutrals.mutedFill
    val AccentBlue = Color(0xFF2478FF)
    val CallGreen = Color(0xFF33A885)
    val CallGreenDark = Color(0xFF268A6E)
    val CallViolet = Color(0xFF8566F0)
    val CallVioletDark = Color(0xFF6B52D1)
    val UrgentRed: Color get() = neutrals.urgentRed
    val HangUpRed = Color(0xFFFF3B30)
    val KakaoYellow = Color(0xFFFEE500)
    /**
     * 좋아요 하트에 쓰는 분홍. iOS 가 시스템 `.pink` 를 쓰는 자리와 같다
     * (쇼츠 좋아요, 채팅방 나가기).
     */
    val LikePink = Color(0xFFFF2D55)

    /**
     * 관계(여자친구·미션·스테이지)에 쓰는 분홍. 좋아요 분홍과 **다른 색**이다 —
     * 하나는 콘텐츠에 대한 반응이고 하나는 상대와의 관계라, 같은 색이면 구분이 사라진다.
     * iOS `AppTheme.romancePink`.
     */
    val RomancePink = Color(0xFFFF578A)
    /** 이전 이름을 참조하는 화면도 같은 프라이머리를 보게 하는 호환 별칭. */
    val RomanceRose = RomancePink
    val RomancePinkDark = Color(0xFFE83870)
    /**
     * 누르는 자리에 쓰는 진한 분홍(하단 바의 고른 탭). 밝은 배경 위 작은 글씨에서
     * [RomancePink] 는 대비가 모자라서 iOS 가 따로 둔 값이다. iOS `AppTheme.romancePinkAction`.
     */
    val RomancePinkAction = Color(0xFFD92364)
    val RomancePinkSoft: Color get() = neutrals.romancePinkSoft
    /** 하트 버스트 중앙 하트 (웹 --romance). */
    val Romance = Color(0xFFFF5789)
    /** 흩날리는 작은 하트 (웹 --romance-soft). */
    val RomanceSoft = Color(0xFFFF6194)

    /** 도전 중(아직 여자친구가 아닌 상대). iOS `ChatViews.challenge`. */
    val ChallengeOrange = Color(0xFFFF852E)

    /**
     * 모닝콜. 새벽 하늘 톤이라 통화 초록이 아니라 주황·산호색을 쓴다 —
     * MY 탭에서 멤버십 배너(보라)와 나란히 서므로 겹치지 않는 색을 골랐다.
     * iOS `MorningCall.gradient` / `MorningCall.tint` 를 RGB 로 옮긴 값이다.
     */
    val MorningCallStart = Color(0xFFFAA94B)
    val MorningCallEnd = Color(0xFFE05A48)
    val MorningCallTint = Color(0xFFF27E3D)

    /** 크레딧(번개). iOS 는 시스템 orange 를 쓴다. */
    val CreditOrange = Color(0xFFFF9500)

    /** 멤버십 배너. iOS `SettingsView.membershipBanner` 의 보라 그라데이션. */
    val MembershipStart = Color(0xFF9346B8)
    val MembershipEnd = Color(0xFF2F4E9E)

    /** 일반 통화·관계 CTA는 그라데이션 없이 서비스 프라이머리 한 색을 쓴다. */
    val CallButtonGradient = Brush.linearGradient(listOf(RomancePink, RomancePink))
    val MorningCallGradient = Brush.linearGradient(listOf(MorningCallStart, MorningCallEnd))
    val MembershipGradient = Brush.linearGradient(listOf(MembershipStart, MembershipEnd))
    val CallBannerGradient = Brush.linearGradient(listOf(CallViolet, CallVioletDark))
}

/**
 * 앱 전역 설정.
 *
 * iOS `AppConfig` 와 같은 값을 들고 있어야 두 앱이 같은 화면을 보여 준다.
 */
object DokiConfig {
    /**
     * 이 빌드에 Play 인앱결제(크레딧 소모성 상품, [com.dokilabs.android.billing.PlayBillingManager])가
     * 붙었는가. 실제로 충전을 열지는 서버 스위치 `payment.iap_enabled` 와 AND 로 정한다
     * ([com.dokilabs.android.data.StorePolicy.canTopUp]) — 문제가 생기면 재심사 없이 서버에서 끈다.
     */
    const val PAYMENTS_ENABLED = true

    /**
     * 플랜(멤버십)·모닝콜 월 요금. 구독 결제가 아직 없다 — 가격만 보이고 결제되지 않으면
     * 스토어 심사에서 '동작하지 않는 기능'으로 걸린다. 구독을 붙이는 날 켠다.
     */
    const val PLANS_ENABLED = false

    /**
     * 통화 연결 화면 대기 (iOS CallConnectingView).
     *
     * 회선이 금방 서도 최소 2.5초는 보여 준다 — 0.3초 만에 지나가면 무슨 일이 일어났는지
     * 읽을 틈이 없다. 상한 10초를 넘기면 회선·영상이 덜 준비됐어도 통화로 넘어간다
     * (자막은 그대로 오고, 못 받은 영상은 통화 화면이 뒤에서 이어 받는다).
     * 여자친구도 같은 10초다 — 다른 단계 영상은 통화에 들어간 뒤 배경 줄에서 받는다.
     */
    // 한 통화의 턴 제한은 서버 설정(`game.call_turn_limit`)으로 옮겼다 — RemoteConfigValues.callTurnLimit.

    const val CONNECT_MIN_WAIT_MS = 2500L
    const val CONNECT_MAX_WAIT_MS = 10_000L
}

/** 화면 밖에서 참조하는 치수. iOS 쪽 상수와 값을 맞춰 둔다. */
object DokiMetrics {
    /**
     * 하단 바가 화면에서 차지하는 높이.
     *
     * 하단 바가 없는 화면(숏츠 플레이어)에서도 이만큼을 비워 둬야 다른 화면과 눈높이가
     * 맞는다. iOS `CustomBottomBar.overlayHeight` 와 같은 값이다.
     */
    val BottomBarOverlayHeight = 50.dp
}

data class DokiTextStyle(val size: TextUnit, val weight: FontWeight = FontWeight.Normal)

object DokiType {
    val Brand = DokiTextStyle(40.sp, FontWeight.Bold)
    val ScreenTitle = DokiTextStyle(26.sp, FontWeight.Bold)
    val ProfileTitle = DokiTextStyle(22.sp, FontWeight.Bold)
    val SectionTitle = DokiTextStyle(16.sp, FontWeight.Bold)
    val Body = DokiTextStyle(14.sp)
    val Button = DokiTextStyle(15.sp, FontWeight.SemiBold)
    val Caption = DokiTextStyle(12.sp, FontWeight.Medium)
    val Tab = DokiTextStyle(11.sp, FontWeight.SemiBold)
}

private val DokiLightScheme = lightColorScheme(
    primary = DokiColors.RomancePink,
    secondary = DokiColors.AccentBlue,
    background = LightNeutrals.background,
    surface = LightNeutrals.surface,
    onPrimary = Color.White,
    onSecondary = Color.White,
    onBackground = LightNeutrals.primaryText,
    onSurface = LightNeutrals.primaryText,
)

/*
 * 기본 대화상자·시트·메뉴(AlertDialog 등 색을 따로 주지 않은 것)가 다크에서 흰 판으로
 * 뜨지 않게 컨테이너 계열을 다크 Surface 로 맞춘다.
 */
private val DokiDarkScheme = darkColorScheme(
    primary = DokiColors.RomancePink,
    secondary = DokiColors.AccentBlue,
    background = DarkNeutrals.background,
    surface = DarkNeutrals.surface,
    surfaceVariant = DarkNeutrals.mutedFill,
    surfaceContainer = DarkNeutrals.surface,
    surfaceContainerHigh = DarkNeutrals.surface,
    surfaceContainerHighest = DarkNeutrals.mutedFill,
    surfaceContainerLow = DarkNeutrals.surface,
    surfaceContainerLowest = DarkNeutrals.background,
    onPrimary = Color.White,
    onSecondary = Color.White,
    onBackground = DarkNeutrals.primaryText,
    onSurface = DarkNeutrals.primaryText,
    onSurfaceVariant = DarkNeutrals.secondaryText,
    outline = DarkNeutrals.border,
    outlineVariant = DarkNeutrals.border,
)

@Composable
fun DokiTheme(content: @Composable () -> Unit) {
    // 폰 설정이 바뀌면(설정 앱에서 다크 전환) 이 값이 바뀌어 다시 그린다.
    val systemDark = isSystemInDarkTheme()
    SideEffect { ThemeStore.updateSystemDark(systemDark) }
    MaterialTheme(
        colorScheme = if (ThemeStore.isDark) DokiDarkScheme else DokiLightScheme,
        content = content,
    )
}
