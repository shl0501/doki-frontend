package com.dokilabs.android

import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.aspectRatio
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.navigationBarsPadding
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.filled.Lock
import androidx.compose.material.icons.filled.LockOpen
import androidx.compose.material.icons.filled.PlayArrow
import androidx.compose.material3.Button
import androidx.compose.material3.ButtonDefaults
import androidx.compose.material3.CircularProgressIndicator
import androidx.compose.material3.ExperimentalMaterial3Api
import androidx.compose.material3.Icon
import androidx.compose.material3.ModalBottomSheet
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.material3.rememberModalBottomSheetState
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.blur
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.layout.ContentScale
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import coil.compose.AsyncImage
import com.dokilabs.android.data.LocaleStore
import com.dokilabs.android.data.PaidOffer
import com.dokilabs.android.data.PurchaseFailure
import com.dokilabs.android.data.purchaseFailureOf
import com.dokilabs.android.network.DokiRepository
import com.dokilabs.android.network.DokiSession
import com.dokilabs.android.ui.DokiColors
import com.dokilabs.android.data.RemoteConfig
import com.dokilabs.android.data.StorePolicy
import kotlinx.coroutines.CancellationException
import kotlinx.coroutines.launch
import java.util.UUID

/*
 * 유료 콘텐츠 잠금막과 구매 시트. 웹 `PaidLockOverlay`·`PaidContentSheet` 와 같은 결이다.
 *
 * 무엇이 유료인지·얼마인지는 서버 필드([PaidOffer])만 본다. 밑에 깔리는 그림은 서버가 준
 * **흐린 사본**이라 막을 걷어도 원본이 아니다 — 이 막은 무엇을 사는지와 사는 길을 보여 주는 안내다.
 */

private fun t(ko: String, en: String) = LocaleStore.text(ko, en)

/** 격자 칸 위에 얹는 자물쇠·가격 칩. 누르기는 칸이 받는다. */
@Composable
internal fun PaidLockChip(price: Int, modifier: Modifier = Modifier) {
    Row(
        modifier
            .clip(CircleShape)
            .background(Color.Black.copy(alpha = 0.6f))
            .border(1.dp, Color.White.copy(alpha = 0.25f), CircleShape)
            .padding(horizontal = 7.dp, vertical = 3.dp),
        verticalAlignment = Alignment.CenterVertically,
        horizontalArrangement = Arrangement.spacedBy(3.dp),
    ) {
        Icon(Icons.Default.Lock, null, tint = Color.White, modifier = Modifier.size(10.dp))
        Text("$price", color = Color.White, fontSize = 11.sp, fontWeight = FontWeight.Bold)
    }
}

/** 재생기 한가운데의 잠금막. [onBuy] 를 누르면 구매 시트가 뜬다. */
@Composable
internal fun PaidLockOverlay(price: Int, onBuy: () -> Unit, modifier: Modifier = Modifier) {
    Column(
        modifier
            .clip(RoundedCornerShape(20.dp))
            .background(Color.Black.copy(alpha = 0.55f))
            .padding(horizontal = 22.dp, vertical = 20.dp),
        horizontalAlignment = Alignment.CenterHorizontally,
        verticalArrangement = Arrangement.spacedBy(8.dp),
    ) {
        Box(
            Modifier.size(44.dp).clip(CircleShape).background(Color.White.copy(alpha = 0.16f)),
            contentAlignment = Alignment.Center,
        ) {
            Icon(Icons.Default.Lock, null, tint = Color.White, modifier = Modifier.size(22.dp))
        }
        Text(t("유료 콘텐츠예요", "Premium content"), color = Color.White, fontSize = 16.sp, fontWeight = FontWeight.Bold)
        Text(
            t("한 번 구매하면 계속 볼 수 있어요", "Buy once, watch anytime"),
            color = Color.White.copy(alpha = 0.7f),
            fontSize = 12.sp,
            textAlign = TextAlign.Center,
        )
        Button(
            onClick = onBuy,
            shape = CircleShape,
            colors = ButtonDefaults.buttonColors(containerColor = DokiColors.RomancePink),
            modifier = Modifier.padding(top = 4.dp).height(42.dp),
        ) {
            Text("$price " + t("크레딧으로 보기", "credits to view"), color = Color.White, fontSize = 14.sp, fontWeight = FontWeight.Bold)
        }
    }
}

/**
 * 구매 시트. 무엇을 사는지(흐린 미리보기·캐릭터), 얼마인지, 사고 나면 얼마가 남는지를 한 화면에 둔다.
 *
 * 숏츠와 게시글은 같은 콘텐츠라 한 번 사면 양쪽이 같이 열린다(서버가 숏츠 권한으로 판단).
 * 구매 키는 시트를 열 때 한 번 만든다 — 같은 시트에서 다시 눌러도 한 번만 산다.
 *
 * 충전할 수 없는 동안([StorePolicy.canTopUp] false — Play 결제가 없는 빌드)에는 충전 버튼을 세우지 않는다.
 * 이 시트 자체는 판매가 켜졌을 때([StorePolicy.sellsDigitalGoods])만 열린다.
 * 크레딧은 무료로도 받을 수 있어서 가격과 구매 버튼은 그대로 둔다.
 */
@OptIn(ExperimentalMaterial3Api::class)
@Composable
internal fun PaidContentSheet(
    offer: PaidOffer,
    previewUrl: String?,
    characterName: String,
    characterPhotoUrl: String?,
    isVideo: Boolean,
    repository: DokiRepository,
    onDismiss: () -> Unit,
    /** 산 뒤 — 부모가 원본 주소를 다시 받아 연다. */
    onPurchased: () -> Unit,
    /** 게스트 — 로그인 화면으로. */
    onLogin: () -> Unit,
    /** 본인인증이 필요하다(서버 403 IDENTITY_VERIFICATION_REQUIRED). */
    onVerifyIdentity: () -> Unit,
    /** 충전하러 간다. 결제가 붙은 뒤에만 불린다. */
    onRecharge: () -> Unit = {},
    /** 서버 가격이 바뀌었다(409). 부모가 항목을 다시 받으면 새 가격으로 시트가 다시 선다. */
    onPriceChanged: () -> Unit = {},
) {
    val isMember = DokiSession.isMember
    val purchaseKey = remember(offer) { UUID.randomUUID().toString() }
    var balance by remember(offer) { mutableStateOf<Int?>(null) }
    var buying by remember(offer) { mutableStateOf(false) }
    // 실패는 시트가 떠 있는 동안 남긴다 — 가격이 바뀌어 새 상품이 와도 "가격이 바뀌었어요"는 보여야 한다.
    var failure by remember { mutableStateOf<PurchaseFailure?>(null) }
    /** 가격이 바뀌었다고 거절당한 상품. 새 가격([offer])이 오면 다시 살 수 있다. */
    var rejectedOffer by remember { mutableStateOf<PaidOffer?>(null) }
    val scope = rememberCoroutineScope()

    LaunchedEffect(offer, isMember) {
        if (isMember) balance = repository.loadMemberProfile()?.creditBalance
    }

    val short = balance?.let { it < offer.price } == true
    val after = balance?.let { it - offer.price }

    fun buy() {
        if (buying) return
        buying = true
        failure = null
        scope.launch {
            try {
                val left = repository.purchaseProduct(offer, purchaseKey)
                left?.let { balance = it }
                onPurchased()
            } catch (error: CancellationException) {
                throw error
            } catch (error: Exception) {
                val next = purchaseFailureOf(error.message)
                if (next is PurchaseFailure.Verify && RemoteConfig.current.identityVerificationEnabled) {
                    onDismiss()
                    onVerifyIdentity()
                    return@launch
                }
                if (next is PurchaseFailure.Insufficient) next.available?.let { balance = it }
                failure = next
                if (next is PurchaseFailure.PriceChanged) {
                    rejectedOffer = offer
                    onPriceChanged()
                }
            } finally {
                buying = false
            }
        }
    }

    val failureText = when (val current = failure) {
        null -> null
        is PurchaseFailure.Insufficient ->
            if (StorePolicy.canTopUp) t("크레딧이 부족해요. 충전한 뒤 다시 구매해 주세요.", "Not enough credits. Top up and try again.")
            else t("크레딧이 부족해요.", "Not enough credits.")
        PurchaseFailure.Minor -> t("이 콘텐츠는 구매할 수 없어요.", "This content can't be purchased.")
        PurchaseFailure.PriceChanged -> t("가격이 바뀌었어요. 닫고 다시 열어 주세요.", "The price changed. Close and open it again.")
        PurchaseFailure.Login -> t("로그인이 필요해요.", "Please sign in.")
        PurchaseFailure.Verify, PurchaseFailure.Other -> t("구매하지 못했어요. 잠시 후 다시 시도해 주세요.", "Couldn't complete the purchase. Please try again.")
    }

    ModalBottomSheet(
        onDismissRequest = { if (!buying) onDismiss() },
        sheetState = rememberModalBottomSheetState(skipPartiallyExpanded = true),
        containerColor = Color(0xFF16181D),
    ) {
        Column(
            Modifier.fillMaxWidth().navigationBarsPadding().padding(horizontal = 22.dp).padding(bottom = 16.dp),
            horizontalAlignment = Alignment.CenterHorizontally,
            verticalArrangement = Arrangement.spacedBy(12.dp),
        ) {
            Box(
                Modifier.width(150.dp).aspectRatio(3f / 4f).clip(RoundedCornerShape(16.dp)).background(Color(0xFF2A2730)),
                contentAlignment = Alignment.Center,
            ) {
                if (!previewUrl.isNullOrBlank()) {
                    // 서버가 이미 흐린 사본을 준다. 혹시 원본이 와도 새지 않게 한 겹 더 흐린다.
                    AsyncImage(
                        model = previewUrl,
                        contentDescription = null,
                        contentScale = ContentScale.Crop,
                        modifier = Modifier.fillMaxSize().blur(8.dp),
                    )
                }
                Box(
                    Modifier.size(44.dp).clip(CircleShape).background(Color.Black.copy(alpha = 0.45f)),
                    contentAlignment = Alignment.Center,
                ) {
                    Icon(if (isVideo) Icons.Default.PlayArrow else Icons.Default.Lock, null, tint = Color.White, modifier = Modifier.size(22.dp))
                }
            }
            Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                AsyncImage(
                    model = characterPhotoUrl,
                    contentDescription = null,
                    contentScale = ContentScale.Crop,
                    modifier = Modifier.size(26.dp).clip(CircleShape).background(Color.White.copy(alpha = 0.12f)),
                )
                Text(characterName, color = Color.White.copy(alpha = 0.85f), fontSize = 13.sp, fontWeight = FontWeight.SemiBold)
            }
            Text(
                if (isVideo) t("이 영상을 구매할까요?", "Buy this video?") else t("이 게시물을 구매할까요?", "Buy this post?"),
                color = Color.White, fontSize = 19.sp, fontWeight = FontWeight.Bold,
            )
            Text(
                t("구매하면 숏츠와 프로필 게시물에서 모두 열려요.\n한 번 구매하면 다시 차감되지 않아요.", "Unlocks in both Shorts and the profile post.\nYou're only charged once."),
                color = Color.White.copy(alpha = 0.6f), fontSize = 12.sp, textAlign = TextAlign.Center,
            )
            Column(
                Modifier.fillMaxWidth().clip(RoundedCornerShape(14.dp)).background(Color.White.copy(alpha = 0.06f)).padding(14.dp),
                verticalArrangement = Arrangement.spacedBy(8.dp),
            ) {
                LedgerRow(t("가격", "Price"), "${offer.price}", highlight = true)
                if (isMember) {
                    LedgerRow(t("보유 크레딧", "Your credits"), balance?.toString() ?: "—")
                    LedgerRow(t("구매 후", "After purchase"), after?.toString() ?: "—", warn = short)
                }
            }
            failureText?.let {
                Text(it, color = Color(0xFFFF8A8A), fontSize = 13.sp, textAlign = TextAlign.Center)
            }
            val insufficient = short || failure is PurchaseFailure.Insufficient
            when {
                !isMember -> PrimaryButton(t("로그인하고 구매하기", "Sign in to buy"), onClick = { onDismiss(); onLogin() })
                insufficient && StorePolicy.canTopUp ->
                    PrimaryButton(t("크레딧 충전하기", "Top up credits"), onClick = { onDismiss(); onRecharge() })
                // 결제가 없으면 충전하러 보낼 곳이 없다. 모자란 채로 누르면 서버가 402 로 거절할 뿐이다.
                insufficient -> Unit
                else -> PrimaryButton(
                    "${offer.price} " + t("크레딧으로 구매", "credits · Buy"),
                    enabled = !buying && balance != null && failure !is PurchaseFailure.Minor && rejectedOffer != offer,
                    loading = buying,
                    onClick = ::buy,
                )
            }
            TextButton(onClick = { if (!buying) onDismiss() }) {
                Text(t("나중에", "Later"), color = Color.White.copy(alpha = 0.55f), fontSize = 14.sp)
            }
        }
    }
}

@Composable
private fun LedgerRow(label: String, value: String, highlight: Boolean = false, warn: Boolean = false) {
    Row(Modifier.fillMaxWidth(), verticalAlignment = Alignment.CenterVertically) {
        Text(label, color = Color.White.copy(alpha = 0.6f), fontSize = 13.sp, modifier = Modifier.weight(1f))
        Text(
            value,
            color = when {
                warn -> Color(0xFFFF8A8A)
                highlight -> DokiColors.RomancePink
                else -> Color.White
            },
            fontSize = 14.sp,
            fontWeight = FontWeight.Bold,
        )
    }
}

@Composable
private fun PrimaryButton(text: String, onClick: () -> Unit, enabled: Boolean = true, loading: Boolean = false) {
    Button(
        onClick = onClick,
        enabled = enabled,
        shape = RoundedCornerShape(14.dp),
        colors = ButtonDefaults.buttonColors(containerColor = DokiColors.RomancePink),
        modifier = Modifier.fillMaxWidth().height(50.dp),
    ) {
        if (loading) {
            CircularProgressIndicator(color = Color.White, strokeWidth = 2.dp, modifier = Modifier.size(18.dp))
            Spacer(Modifier.width(8.dp))
        } else {
            Icon(Icons.Default.LockOpen, null, tint = Color.White, modifier = Modifier.size(17.dp))
            Spacer(Modifier.width(6.dp))
        }
        Text(text, color = Color.White, fontSize = 15.sp, fontWeight = FontWeight.Bold)
    }
}
