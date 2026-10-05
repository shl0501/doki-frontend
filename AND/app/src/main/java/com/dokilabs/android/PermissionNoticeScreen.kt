package com.dokilabs.android

import android.Manifest
import android.content.Context
import android.os.Build
import androidx.activity.compose.BackHandler
import androidx.activity.compose.rememberLauncherForActivityResult
import androidx.activity.result.contract.ActivityResultContracts
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.safeDrawingPadding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.filled.Mic
import androidx.compose.material.icons.filled.Notifications
import androidx.compose.material3.Button
import androidx.compose.material3.ButtonDefaults
import androidx.compose.material3.HorizontalDivider
import androidx.compose.material3.Icon
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.vector.ImageVector
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import com.dokilabs.android.data.LocaleStore
import com.dokilabs.android.push.PushRegistration
import com.dokilabs.android.ui.DokiColors

/**
 * 앱에 처음 들어온 순간 한 번 보여 주는 "앱 접근권한 안내"(iOS `PermissionNoticeView`).
 *
 * 정보통신망법 제22조의2 는 접근권한을 받을 때 **필수/선택 구분과 필요한 이유**를 알리라고
 * 한다. 시스템 권한 창만으로는 그 두 가지가 안 보이므로, 이 화면이 먼저 알리고 확인을 누르면
 * 시스템 창을 띄운다. 두 권한 모두 선택이다 — 거부해도 앱은 그대로 쓸 수 있다.
 *
 * 여기서 마이크를 허용하지 않았으면, 통화를 걸 때 예전처럼 다시 묻는다(`beginConnecting`).
 * 이 화면은 기기마다 한 번만 뜬다.
 */
internal object PermissionNotice {
    private const val PREFS = "dokilabs_permission_notice"
    private const val SHOWN = "shown"

    fun wasShown(context: Context): Boolean =
        context.getSharedPreferences(PREFS, Context.MODE_PRIVATE).getBoolean(SHOWN, false)

    fun markShown(context: Context) {
        context.getSharedPreferences(PREFS, Context.MODE_PRIVATE).edit().putBoolean(SHOWN, true).apply()
    }

    /** 확인을 눌렀을 때 물을 권한. 알림 권한은 Android 13 부터 따로 묻는다. */
    fun permissionsToRequest(sdkInt: Int = Build.VERSION.SDK_INT): Array<String> =
        if (sdkInt >= 33) {
            arrayOf(Manifest.permission.RECORD_AUDIO, Manifest.permission.POST_NOTIFICATIONS)
        } else {
            arrayOf(Manifest.permission.RECORD_AUDIO)
        }
}

private data class PermissionNoticeItem(val icon: ImageVector, val title: String, val reason: String)

@Composable
internal fun PermissionNoticeScreen(onFinish: () -> Unit) {
    // 시스템 창은 이미 정해진 권한은 다시 띄우지 않는다. 결과와 관계없이 앱으로 들어간다.
    val launcher = rememberLauncherForActivityResult(ActivityResultContracts.RequestMultiplePermissions()) { result ->
        if (result[Manifest.permission.POST_NOTIFICATIONS] == true) PushRegistration.refresh()
        onFinish()
    }
    // 뒤로가기로 건너뛰지 않는다(iOS interactiveDismissDisabled). 확인으로만 닫힌다.
    BackHandler {}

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

    Box(
        Modifier
            .fillMaxSize()
            .background(DokiColors.Background)
            .safeDrawingPadding(),
    ) {
        Column(Modifier.fillMaxSize().padding(horizontal = 24.dp)) {
            Text(
                LocaleStore.text("앱 접근권한 안내", "App permissions"),
                color = DokiColors.PrimaryText,
                fontSize = 26.sp,
                fontWeight = FontWeight.Bold,
                modifier = Modifier.padding(top = 48.dp),
            )
            Text(
                LocaleStore.text(
                    "더 나은 통화를 위해 아래 권한을 사용해요.\n모두 선택 권한이라 허용하지 않아도 앱을 이용할 수 있어요.",
                    "We use the permissions below for a better call experience.\nAll are optional — you can use the app without allowing them.",
                ),
                color = DokiColors.SecondaryText,
                fontSize = 14.sp,
                lineHeight = 21.sp,
                modifier = Modifier.padding(top = 12.dp),
            )
            Text(
                LocaleStore.text("선택 권한", "Optional permissions"),
                color = DokiColors.SecondaryText,
                fontSize = 12.sp,
                fontWeight = FontWeight.SemiBold,
                modifier = Modifier.padding(top = 36.dp, bottom = 10.dp),
            )
            Column(
                Modifier
                    .fillMaxWidth()
                    .background(DokiColors.Surface, RoundedCornerShape(18.dp))
                    .border(1.dp, DokiColors.Border, RoundedCornerShape(18.dp))
                    .padding(horizontal = 18.dp),
            ) {
                items.forEachIndexed { index, item ->
                    Row(
                        Modifier.fillMaxWidth().padding(vertical = 16.dp),
                        horizontalArrangement = Arrangement.spacedBy(14.dp),
                        verticalAlignment = Alignment.Top,
                    ) {
                        Box(
                            Modifier.size(40.dp).background(DokiColors.RomancePinkSoft, CircleShape),
                            contentAlignment = Alignment.Center,
                        ) {
                            Icon(item.icon, contentDescription = null, tint = DokiColors.RomancePinkAction, modifier = Modifier.size(18.dp))
                        }
                        Column(verticalArrangement = Arrangement.spacedBy(4.dp)) {
                            Text(item.title, color = DokiColors.PrimaryText, fontSize = 16.sp, fontWeight = FontWeight.SemiBold)
                            Text(item.reason, color = DokiColors.SecondaryText, fontSize = 13.sp)
                        }
                    }
                    if (index < items.lastIndex) HorizontalDivider(color = DokiColors.Border)
                }
            }
            Text(
                LocaleStore.text("권한은 언제든 기기 설정에서 바꿀 수 있어요.", "You can change permissions anytime in your device settings."),
                color = DokiColors.SecondaryText,
                fontSize = 12.sp,
                modifier = Modifier.padding(top = 14.dp),
            )
            Spacer(Modifier.weight(1f))
            Button(
                onClick = { launcher.launch(PermissionNotice.permissionsToRequest()) },
                modifier = Modifier.fillMaxWidth().height(56.dp).padding(bottom = 0.dp),
                shape = RoundedCornerShape(28.dp),
                colors = ButtonDefaults.buttonColors(containerColor = DokiColors.RomancePinkAction, contentColor = Color.White),
            ) {
                Text(LocaleStore.text("확인", "OK"), fontSize = 17.sp, fontWeight = FontWeight.SemiBold)
            }
            Spacer(Modifier.height(12.dp))
        }
    }
}
