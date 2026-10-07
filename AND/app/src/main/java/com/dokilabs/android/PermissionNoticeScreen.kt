package com.dokilabs.android

import android.content.Context
import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.verticalScroll
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.filled.Close
import androidx.compose.material.icons.filled.Mic
import androidx.compose.material.icons.filled.Notifications
import androidx.compose.material3.Button
import androidx.compose.material3.ButtonDefaults
import androidx.compose.material3.ExperimentalMaterial3Api
import androidx.compose.material3.Icon
import androidx.compose.material3.IconButton
import androidx.compose.material3.ModalBottomSheet
import androidx.compose.material3.Text
import androidx.compose.material3.rememberModalBottomSheetState
import androidx.compose.runtime.Composable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.LocalConfiguration
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.vector.ImageVector
import androidx.compose.ui.semantics.heading
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import com.dokilabs.android.data.LocaleStore
import com.dokilabs.android.ui.DokiColors

/** 첫 실행에는 용도만 안내한다. 실제 권한 요청은 해당 기능의 조작 시점에 한다. */
internal object PermissionNotice {
    private const val PREFS = "dokilabs_permission_notice"
    private const val SHOWN = "shown"

    fun wasShown(context: Context): Boolean =
        context.getSharedPreferences(PREFS, Context.MODE_PRIVATE).getBoolean(SHOWN, false)

    fun markShown(context: Context) {
        context.getSharedPreferences(PREFS, Context.MODE_PRIVATE).edit().putBoolean(SHOWN, true).apply()
    }
}

private data class PermissionNoticeItem(val icon: ImageVector, val title: String, val reason: String)

@OptIn(ExperimentalMaterial3Api::class)
@Composable
internal fun PermissionNoticeScreen(onFinish: () -> Unit) {
    val items = listOf(
        PermissionNoticeItem(
            Icons.Filled.Mic,
            LocaleStore.text("마이크", "Microphone"),
            LocaleStore.text(
                "영상통화에서 말로 대화할 때 사용해요. 녹음은 저장하지 않아요.",
                "Used when you talk by voice in video calls. Recordings are not saved.",
            ),
        ),
        PermissionNoticeItem(
            Icons.Filled.Notifications,
            LocaleStore.text("알림", "Notifications"),
            LocaleStore.text(
                "모닝콜과 캐릭터의 새 소식을 알려 드려요.",
                "We'll notify you of morning calls and news from characters.",
            ),
        ),
    )

    ModalBottomSheet(
        onDismissRequest = onFinish,
        sheetState = rememberModalBottomSheetState(skipPartiallyExpanded = true),
        containerColor = DokiColors.Background,
        shape = RoundedCornerShape(topStart = 28.dp, topEnd = 28.dp),
    ) {
        Column(
            Modifier.fillMaxWidth()
                .heightIn(max = LocalConfiguration.current.screenHeightDp.dp * 0.85f)
                .padding(horizontal = 24.dp).padding(bottom = 20.dp),
            verticalArrangement = Arrangement.spacedBy(16.dp),
        ) {
            Row(Modifier.fillMaxWidth(), verticalAlignment = Alignment.CenterVertically) {
                Text(
                    LocaleStore.text("앱 접근권한 안내", "App permissions"),
                    modifier = Modifier.weight(1f).semantics { heading() },
                    color = DokiColors.PrimaryText,
                    fontSize = 20.sp,
                    fontWeight = FontWeight.Bold,
                )
                IconButton(onClick = onFinish) {
                    Icon(Icons.Filled.Close, LocaleStore.text("닫기", "Close"), tint = DokiColors.SecondaryText)
                }
            }
            Column(
                Modifier.weight(1f, fill = false).verticalScroll(rememberScrollState()),
                verticalArrangement = Arrangement.spacedBy(16.dp),
            ) {
                Text(
                    LocaleStore.text(
                        "마이크·알림은 선택 권한이에요. 필요한 기능을 사용할 때 요청할게요.",
                        "Microphone and notifications are optional. We'll ask when you use a feature that needs them.",
                    ),
                    color = DokiColors.SecondaryText,
                    fontSize = 14.sp,
                    lineHeight = 21.sp,
                )
                items.forEach { item ->
                    Row(
                        Modifier.fillMaxWidth().semantics(mergeDescendants = true) {},
                        horizontalArrangement = Arrangement.spacedBy(12.dp),
                        verticalAlignment = Alignment.Top,
                    ) {
                        Icon(
                            item.icon, contentDescription = null,
                            tint = DokiColors.RomancePinkAction,
                            modifier = Modifier.size(38.dp)
                                .background(DokiColors.RomancePinkSoft, CircleShape).padding(10.dp),
                        )
                        Column(Modifier.weight(1f), verticalArrangement = Arrangement.spacedBy(4.dp)) {
                            Text(item.title, color = DokiColors.PrimaryText, fontSize = 14.sp, fontWeight = FontWeight.SemiBold)
                            Text(item.reason, color = DokiColors.SecondaryText, fontSize = 12.sp, lineHeight = 18.sp)
                        }
                    }
                }
                Text(
                    LocaleStore.text("권한은 언제든 기기 설정에서 바꿀 수 있어요.", "You can change permissions anytime in your device settings."),
                    color = DokiColors.SecondaryText,
                    fontSize = 12.sp,
                )
            }
            Button(
                onClick = onFinish,
                modifier = Modifier.fillMaxWidth().heightIn(min = 50.dp),
                shape = RoundedCornerShape(28.dp),
                colors = ButtonDefaults.buttonColors(containerColor = DokiColors.RomancePinkAction, contentColor = Color.White),
            ) {
                Text(LocaleStore.text("확인", "OK"), fontSize = 16.sp, fontWeight = FontWeight.SemiBold)
            }
        }
    }
}
