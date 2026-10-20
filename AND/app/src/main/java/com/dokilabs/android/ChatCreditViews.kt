package com.dokilabs.android

import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.Button
import androidx.compose.material3.ButtonDefaults
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import com.dokilabs.android.data.LocaleStore
import com.dokilabs.android.network.CreditShortfall
import com.dokilabs.android.ui.DokiColors

/*
 * 채팅방 메시지 크레딧(2026-10-21 대표 지시). 여자친구 채팅방에서 보내는 메시지 한 개마다 서버가
 * `price.chat_message_cost` 를 받는다. 모자라면 `messages:stream`(과 옛 `/messages`)이 402
 * `INSUFFICIENT_CREDIT` 이고 메시지는 남지 않는다 — 화면은 보내려던 글을 입력창에 그대로 두고 충전을 권한다.
 */

/** 안내에 쓸 메시지 한 개 가격. 서버가 402 에 실어 준 필요량이 먼저, 없으면 원격 설정 값. 둘 다 없으면 null. */
internal fun chatMessagePrice(shortfall: CreditShortfall?, configured: Int): Int? =
    shortfall?.required?.takeIf { it > 0 } ?: configured.takeIf { it > 0 }

/** 입력창 옆 작은 안내 "메시지 1개 N크레딧". */
internal fun chatMessagePriceLabel(price: Int): String =
    LocaleStore.text("메시지 1개 {n}크레딧", "{n} credits per message").replace("{n}", price.toString())

/** 402 안내 "크레딧이 부족해요 · 메시지 1개에 N크레딧". 가격을 모르면 앞부분만. */
internal fun chatCreditShortLabel(price: Int?): String =
    if (price != null) {
        LocaleStore.text("크레딧이 부족해요 · 메시지 1개에 {n}크레딧", "Not enough credits · {n} credits per message")
            .replace("{n}", price.toString())
    } else {
        LocaleStore.text("크레딧이 부족해요", "Not enough credits")
    }

/**
 * 메시지 전송이 크레딧 부족으로 막혔다. 입력창 바로 위에 띄운다.
 * 충전을 열 수 없는 빌드면([onTopUp] null) 안내만 한다 — 눌러도 아무 일 없는 버튼을 두지 않는다.
 */
@Composable
internal fun ChatCreditShortBanner(price: Int?, onTopUp: (() -> Unit)?) {
    Row(
        Modifier
            .fillMaxWidth()
            .padding(horizontal = 12.dp, vertical = 6.dp)
            .clip(RoundedCornerShape(14.dp))
            .background(DokiColors.RomancePinkSoft)
            .padding(horizontal = 14.dp, vertical = 8.dp),
        verticalAlignment = Alignment.CenterVertically,
        horizontalArrangement = Arrangement.spacedBy(10.dp),
    ) {
        Text(
            chatCreditShortLabel(price),
            color = DokiColors.PrimaryText,
            fontSize = 13.sp,
            modifier = Modifier.weight(1f),
        )
        if (onTopUp != null) {
            Button(
                onClick = onTopUp,
                colors = ButtonDefaults.buttonColors(containerColor = DokiColors.RomancePinkAction),
            ) { Text(LocaleStore.text("충전하기", "Top up"), fontWeight = FontWeight.SemiBold, fontSize = 13.sp) }
        }
    }
}

/** 입력창 위 오른쪽 끝의 "메시지 1개 N크레딧". */
@Composable
internal fun ChatMessagePriceHint(price: Int) {
    Text(
        chatMessagePriceLabel(price),
        color = DokiColors.SecondaryText,
        fontSize = 11.sp,
        textAlign = TextAlign.End,
        modifier = Modifier.fillMaxWidth().padding(horizontal = 18.dp).padding(top = 4.dp),
    )
}
