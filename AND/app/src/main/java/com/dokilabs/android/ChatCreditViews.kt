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
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import com.dokilabs.android.data.LocaleStore
import com.dokilabs.android.ui.DokiColors

/*
 * 채팅방 메시지 크레딧(2026-10-21 대표 지시). 여자친구 채팅방에서 보내는 메시지 한 개마다 서버가
 * `price.chat_message_cost` 를 받는다. 모자라면 `messages:stream`(과 옛 `/messages`)이 402
 * `INSUFFICIENT_CREDIT` 이고 메시지는 남지 않는다 — 화면은 보내려던 글을 입력창에 그대로 두고 충전을 권한다.
 */

/**
 * 메시지 전송이 크레딧 부족으로 막혔다. 입력창 바로 위에 띄운다.
 * 충전을 열 수 없는 빌드면([onTopUp] null) 안내만 한다 — 눌러도 아무 일 없는 버튼을 두지 않는다.
 */
@Composable
internal fun ChatCreditShortBanner(onTopUp: (() -> Unit)?) {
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
            LocaleStore.text("크레딧이 부족해요", "Not enough credits"),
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
