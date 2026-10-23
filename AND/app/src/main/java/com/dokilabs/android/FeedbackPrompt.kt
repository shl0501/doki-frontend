package com.dokilabs.android

import android.app.Activity
import android.content.Context
import android.content.ContextWrapper
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.filled.Star
import androidx.compose.material.icons.outlined.StarOutline
import androidx.compose.material3.AlertDialog
import androidx.compose.material3.Icon
import androidx.compose.material3.OutlinedTextField
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableIntStateOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import com.dokilabs.android.data.FeedbackStatus
import com.dokilabs.android.data.LocaleStore
import com.dokilabs.android.ui.DokiColors
import com.google.android.play.core.review.ReviewManagerFactory

/**
 * 스테이지 클리어 뒤 앱 안 피드백 창(2026-10-23). 별점 1~5 와 한 줄 의견을 받는다.
 *
 * 보상은 이 피드백에 대해 준다. 스토어 리뷰를 조건으로 걸지 않는다(Play 정책) — 보낸 뒤 높은 별점이면
 * [StoreReview.request] 로 Play 공식 리뷰 창을 따로 띄울 뿐이다.
 */
@Composable
internal fun FeedbackDialog(
    status: FeedbackStatus,
    sending: Boolean,
    onSend: (rating: Int, comment: String) -> Unit,
    onLater: () -> Unit,
) {
    var rating by remember { mutableIntStateOf(0) }
    var comment by remember { mutableStateOf("") }
    AlertDialog(
        onDismissRequest = { if (!sending) onLater() },
        title = { Text(LocaleStore.text("이야기 어땠어요?", "How was the story?")) },
        text = {
            Column(verticalArrangement = Arrangement.spacedBy(12.dp)) {
                if (status.reward > 0) {
                    Text(
                        LocaleStore.text("의견을 남겨 주시면 {n} 크레딧을 드려요", "Share your thoughts and get {n} credits")
                            .replace("{n}", status.reward.toString()),
                        color = DokiColors.SecondaryText,
                        fontSize = 14.sp,
                    )
                }
                Row(Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.Center, verticalAlignment = Alignment.CenterVertically) {
                    for (star in 1..5) {
                        Icon(
                            if (star <= rating) Icons.Default.Star else Icons.Outlined.StarOutline,
                            contentDescription = "$star",
                            tint = DokiColors.CreditOrange,
                            modifier = Modifier.size(40.dp).clickable(enabled = !sending) { rating = star },
                        )
                    }
                }
                OutlinedTextField(
                    value = comment,
                    onValueChange = { if (it.length <= 1000) comment = it },
                    enabled = !sending,
                    placeholder = { Text(LocaleStore.text("한 줄 의견 (선택)", "One-line comment (optional)")) },
                    maxLines = 3,
                    shape = RoundedCornerShape(12.dp),
                    modifier = Modifier.fillMaxWidth(),
                )
            }
        },
        confirmButton = {
            TextButton(onClick = { onSend(rating, comment) }, enabled = rating > 0 && !sending) {
                Text(LocaleStore.text("보내기", "Send"))
            }
        },
        dismissButton = {
            TextButton(onClick = onLater, enabled = !sending) {
                Text(LocaleStore.text("나중에", "Later"))
            }
        },
    )
}

/** Play 공식 인앱 리뷰 창. Play 에서 설치한 빌드에서만 뜨고, 띄울지는 Play 가 정한다(할당량). */
internal object StoreReview {
    fun request(context: Context) {
        val activity = context.findHostActivity() ?: return
        val manager = ReviewManagerFactory.create(activity)
        manager.requestReviewFlow().addOnCompleteListener { task ->
            if (task.isSuccessful) manager.launchReviewFlow(activity, task.result)
        }
    }

    private fun Context.findHostActivity(): Activity? {
        var current: Context? = this
        while (current is ContextWrapper) {
            if (current is Activity) return current
            current = current.baseContext
        }
        return null
    }
}
