package com.dokilabs.android

import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.filled.Bolt
import androidx.compose.material.icons.filled.Check
import androidx.compose.material.icons.filled.EventAvailable
import androidx.compose.material3.Button
import androidx.compose.material3.ButtonDefaults
import androidx.compose.material3.CircularProgressIndicator
import androidx.compose.material3.Icon
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import com.dokilabs.android.data.AttendanceStatus
import com.dokilabs.android.data.LocaleStore
import com.dokilabs.android.ui.DokiColors

/**
 * MY 탭 출석 체크 카드(2026-10-21 크레딧 계약 "추가 2"). 크레딧 영역 바로 아래에 선다.
 *
 * 7칸(1~7일차, 칸마다 보상). 받은 칸은 체크, 오늘 칸은 테두리로 강조한다.
 * 미출석이면 [출석하고 N크레딧 받기], 출석했으면 "오늘 출석 완료 · 내일 또 만나요".
 */
@Composable
internal fun AttendanceCard(status: AttendanceStatus, claiming: Boolean, onClaim: () -> Unit) {
    Column(
        Modifier.fillMaxWidth()
            .clip(RoundedCornerShape(18.dp))
            .background(DokiColors.Surface)
            .border(1.dp, DokiColors.Border, RoundedCornerShape(18.dp))
            .padding(16.dp),
        verticalArrangement = Arrangement.spacedBy(12.dp),
    ) {
        Row(verticalAlignment = Alignment.CenterVertically) {
            Icon(Icons.Default.EventAvailable, null, tint = DokiColors.CreditOrange, modifier = Modifier.size(18.dp))
            Spacer(Modifier.width(6.dp))
            Text(LocaleStore.text("출석 체크", "Daily check-in"), color = DokiColors.PrimaryText, fontSize = 15.sp, fontWeight = FontWeight.Bold)
        }
        Row(Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.spacedBy(5.dp)) {
            status.rewards.forEachIndexed { index, reward ->
                val day = index + 1
                AttendanceCell(
                    day = day,
                    reward = reward,
                    claimed = day <= status.claimedThrough,
                    today = day == status.todayDay,
                    modifier = Modifier.weight(1f),
                )
            }
        }
        if (status.checkedToday) {
            Text(
                LocaleStore.text("오늘 출석 완료 · 내일 또 만나요", "Checked in today · See you tomorrow"),
                color = DokiColors.SecondaryText, fontSize = 13.sp, textAlign = TextAlign.Center,
                modifier = Modifier.fillMaxWidth().padding(vertical = 6.dp),
            )
        } else {
            Button(
                onClick = onClaim,
                enabled = !claiming,
                colors = ButtonDefaults.buttonColors(containerColor = DokiColors.RomancePink),
                modifier = Modifier.fillMaxWidth().height(46.dp),
            ) {
                if (claiming) {
                    CircularProgressIndicator(color = Color.White, strokeWidth = 2.dp, modifier = Modifier.size(18.dp))
                } else {
                    Text(
                        LocaleStore.text("출석하고 {n}크레딧 받기", "Check in for {n} credits").replace("{n}", status.todayReward.toString()),
                        fontWeight = FontWeight.Bold,
                    )
                }
            }
        }
    }
}

@Composable
private fun AttendanceCell(day: Int, reward: Int, claimed: Boolean, today: Boolean, modifier: Modifier) {
    val shape = RoundedCornerShape(12.dp)
    Column(
        modifier
            .clip(shape)
            .background(if (claimed) DokiColors.CreditOrange.copy(alpha = 0.16f) else Color.White.copy(alpha = 0.04f))
            .border(if (today) 1.5.dp else 1.dp, if (today) DokiColors.RomancePink else DokiColors.Border, shape)
            .padding(vertical = 8.dp),
        horizontalAlignment = Alignment.CenterHorizontally,
        verticalArrangement = Arrangement.spacedBy(4.dp),
    ) {
        Text(
            LocaleStore.text("{n}일", "Day {n}").replace("{n}", day.toString()),
            color = if (today) DokiColors.RomancePink else DokiColors.SecondaryText,
            fontSize = 10.sp, fontWeight = FontWeight.SemiBold, maxLines = 1,
        )
        Box(Modifier.size(22.dp), contentAlignment = Alignment.Center) {
            if (claimed) {
                Box(Modifier.size(20.dp).clip(CircleShape).background(DokiColors.CreditOrange), contentAlignment = Alignment.Center) {
                    Icon(Icons.Default.Check, LocaleStore.text("받음", "Claimed"), tint = Color.White, modifier = Modifier.size(13.dp))
                }
            } else {
                Icon(Icons.Default.Bolt, null, tint = DokiColors.CreditOrange, modifier = Modifier.size(16.dp))
            }
        }
        Text("$reward", color = DokiColors.PrimaryText, fontSize = 12.sp, fontWeight = FontWeight.Bold, maxLines = 1)
    }
}
