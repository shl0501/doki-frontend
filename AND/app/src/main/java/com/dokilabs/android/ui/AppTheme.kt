package com.dokilabs.android.ui

import androidx.compose.foundation.isSystemInDarkTheme
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.lightColorScheme
import androidx.compose.runtime.Composable
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.TextUnit
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp

object DokiColors {
    val Background = Color(0xFFF8F9FB)
    val Surface = Color.White
    val PrimaryText = Color(0xFF07080A)
    val SecondaryText = Color(0xFF7C8590)
    val Border = Color(0xFFE8EDF0)
    val MutedFill = Color(0xFFF7F8FA)
    val AccentBlue = Color(0xFF2478FF)
    val CallGreen = Color(0xFF33A885)
    val CallGreenDark = Color(0xFF268A6E)
    val CallViolet = Color(0xFF8566F0)
    val CallVioletDark = Color(0xFF6B52D1)
    val UrgentRed = Color(0xFF6B1213)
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
    val RomancePinkSoft = Color(0xFFFFE6EE)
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
     * 읽을 틈이 없다. 상한 15초를 넘기면 회선 없이 통화로 넘어간다(자막은 그대로 온다).
     */
    // 한 통화의 턴 제한은 서버 설정(`game.call_turn_limit`)으로 옮겼다 — RemoteConfigValues.callTurnLimit.

    const val CONNECT_MIN_WAIT_MS = 2500L
    const val CONNECT_MAX_WAIT_MS = 15_000L
    /** 여자친구는 다른 단계 대기 영상까지 받으므로 더 기다린다(iOS `girlfriendWait`). */
    const val CONNECT_GIRLFRIEND_MEDIA_WAIT_MS = 40_000L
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
    background = DokiColors.Background,
    surface = DokiColors.Surface,
    onPrimary = Color.White,
    onSecondary = Color.White,
    onBackground = DokiColors.PrimaryText,
    onSurface = DokiColors.PrimaryText,
)

@Composable
fun DokiTheme(content: @Composable () -> Unit) {
    isSystemInDarkTheme()
    MaterialTheme(
        colorScheme = DokiLightScheme,
        content = content,
    )
}
