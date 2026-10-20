package com.dokilabs.android

import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.interaction.MutableInteractionSource
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.widthIn
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.filled.Lock
import androidx.compose.material3.AlertDialog
import androidx.compose.material3.Button
import androidx.compose.material3.ButtonDefaults
import androidx.compose.material3.CircularProgressIndicator
import androidx.compose.material3.Icon
import androidx.compose.material3.OutlinedButton
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.runtime.Composable
import androidx.compose.runtime.remember
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import com.dokilabs.android.data.LocaleStore
import com.dokilabs.android.network.CreditShortfall
import com.dokilabs.android.ui.DokiColors

/*
 * 통화 크레딧 화면 조각(2026-10-21 크레딧 계약). 통화 화면 함수가 DEX 메서드 한도에 닿아 있어
 * 그림은 여기에 따로 둔다 — 통화 화면은 상태와 콜백만 넘긴다.
 */

/** "1분 N크레딧"(여자친구 통화 머리 아래 작게). */
internal fun perMinuteLabel(perMinute: Int): String =
    LocaleStore.text("1분 {n}크레딧", "{n} credits/min").replace("{n}", perMinute.toString())

/**
 * 통화 시작이 크레딧 부족(402)으로 막혔다. 새 통화는 만들어지지 않았다.
 * 충전을 열 수 없으면([canTopUp] false) 안내만 하고 나가게 한다 — 눌러도 아무 일 없는 버튼을 두지 않는다.
 */
@Composable
internal fun CallStartCreditDialog(
    shortfall: CreditShortfall,
    canTopUp: Boolean,
    onTopUp: () -> Unit,
    onLeave: () -> Unit,
) {
    val required = shortfall.required
    AlertDialog(
        onDismissRequest = {},
        title = { Text(LocaleStore.text("크레딧이 부족해요", "Not enough credits")) },
        text = {
            Text(
                if (required != null) {
                    LocaleStore.text("통화를 시작하려면 크레딧이 더 필요해요. (필요 {n})", "You need more credits to start this call. (Needs {n})")
                        .replace("{n}", required.toString())
                } else {
                    LocaleStore.text("통화를 시작하려면 크레딧이 더 필요해요.", "You need more credits to start this call.")
                },
            )
        },
        confirmButton = {
            if (canTopUp) Button(onClick = onTopUp) { Text(LocaleStore.text("크레딧 충전하기", "Top up credits")) }
        },
        dismissButton = {
            OutlinedButton(onClick = onLeave) { Text(LocaleStore.text("나가기", "Leave")) }
        },
    )
}

/**
 * 여자친구 통화 중 크레딧이 떨어졌다. 통화 화면 전체를 덮어 입력·버튼을 막는다.
 *
 * [perMinute] 가 0 이면(가격을 모르거나 판매를 안 보이는 빌드) 가격 줄은 뺀다.
 * [busy] 는 충전 뒤 tick 을 다시 부르는 중. [message] 는 그 결과(아직 모자람·망 오류).
 */
@Composable
internal fun CallCreditExhaustedOverlay(
    perMinute: Int,
    canTopUp: Boolean,
    busy: Boolean,
    message: String?,
    onTopUp: () -> Unit,
    onRetry: () -> Unit,
    onEndCall: () -> Unit,
) {
    Box(
        Modifier
            .fillMaxSize()
            .background(Color.Black.copy(alpha = 0.78f))
            // 아래 입력줄·버튼에 손이 닿지 않게 막의 빈 곳에서 터치를 삼킨다.
            .clickable(interactionSource = remember { MutableInteractionSource() }, indication = null) {},
        contentAlignment = Alignment.Center,
    ) {
        Column(
            Modifier.widthIn(max = 320.dp).padding(horizontal = 28.dp),
            horizontalAlignment = Alignment.CenterHorizontally,
            verticalArrangement = Arrangement.spacedBy(10.dp),
        ) {
            Box(
                Modifier.size(56.dp).background(Color.White.copy(alpha = 0.1f), CircleShape),
                contentAlignment = Alignment.Center,
            ) {
                Icon(Icons.Default.Lock, null, tint = DokiColors.RomancePink, modifier = Modifier.size(24.dp))
            }
            Text(
                LocaleStore.text("크레딧이 모두 소진됐어요", "You've run out of credits"),
                color = Color.White, fontSize = 18.sp, fontWeight = FontWeight.Bold, textAlign = TextAlign.Center,
            )
            if (perMinute > 0) {
                Text(
                    LocaleStore.text("1분에 {n}크레딧", "{n} credits per minute").replace("{n}", perMinute.toString()),
                    color = Color.White.copy(alpha = 0.7f), fontSize = 13.sp, textAlign = TextAlign.Center,
                )
            }
            Text(
                if (canTopUp) LocaleStore.text("충전하면 통화를 이어갈 수 있어요.", "Top up to keep the call going.")
                else LocaleStore.text("크레딧이 생기면 통화를 이어갈 수 있어요.", "You can continue once you have credits."),
                color = Color.White.copy(alpha = 0.6f), fontSize = 12.sp, textAlign = TextAlign.Center,
            )
            message?.let {
                Text(it, color = Color(0xFFFF9B8F), fontSize = 12.sp, textAlign = TextAlign.Center)
            }
            Spacer(Modifier.height(6.dp))
            if (canTopUp) {
                Button(
                    onClick = onTopUp,
                    enabled = !busy,
                    colors = ButtonDefaults.buttonColors(containerColor = DokiColors.RomancePink),
                    modifier = Modifier.fillMaxWidth(),
                ) { Text(LocaleStore.text("크레딧 충전하기", "Top up credits"), fontWeight = FontWeight.Bold) }
            }
            OutlinedButton(onClick = onEndCall, enabled = !busy, modifier = Modifier.fillMaxWidth()) {
                Text(LocaleStore.text("통화 종료", "End call"), color = Color.White)
            }
            // 다른 곳(웹·다른 기기)에서 충전했을 수도 있다. 다시 확인하는 길을 남긴다.
            if (busy) {
                CircularProgressIndicator(color = Color.White, strokeWidth = 2.dp, modifier = Modifier.size(22.dp))
            } else {
                TextButton(onClick = onRetry) {
                    Text(LocaleStore.text("다시 시도", "Retry"), color = Color.White.copy(alpha = 0.75f), fontSize = 13.sp)
                }
            }
        }
    }
}

/**
 * 여자친구 전이라 특별행동 시트 전체가 잠겼다(서버 `locked_reason: "girlfriend_required"`).
 * 탭·목록 대신 시트 가운데에 큰 자물쇠를 세운다. 눌러도 아무 일도 하지 않는다.
 */
@Composable
internal fun CallActionsGirlfriendLock(modifier: Modifier = Modifier) {
    Column(
        modifier.fillMaxSize().padding(horizontal = 32.dp),
        horizontalAlignment = Alignment.CenterHorizontally,
        verticalArrangement = Arrangement.Center,
    ) {
        Box(
            Modifier.size(96.dp).background(Color.White.copy(alpha = 0.06f), CircleShape),
            contentAlignment = Alignment.Center,
        ) {
            Icon(Icons.Default.Lock, null, tint = Color(0xFFB59CFF), modifier = Modifier.size(44.dp))
        }
        Spacer(Modifier.height(18.dp))
        Text(
            LocaleStore.text("여자친구가 되면 특별 행동이 열려요", "Special actions unlock once she's your girlfriend"),
            color = Color.White, fontSize = 17.sp, fontWeight = FontWeight.Bold, textAlign = TextAlign.Center,
        )
        Spacer(Modifier.height(8.dp))
        Text(
            LocaleStore.text("스테이지를 모두 깨고 여자친구가 되어 보세요.", "Clear every stage to become her girlfriend."),
            color = Color.White.copy(alpha = 0.5f), fontSize = 12.sp, textAlign = TextAlign.Center,
        )
    }
}
