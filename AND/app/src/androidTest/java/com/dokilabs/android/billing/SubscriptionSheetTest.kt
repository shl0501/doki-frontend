package com.dokilabs.android.billing

import androidx.activity.ComponentActivity
import androidx.compose.material3.MaterialTheme
import androidx.compose.runtime.*
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.test.*
import androidx.compose.ui.test.junit4.createAndroidComposeRule
import androidx.compose.ui.unit.Density
import com.dokilabs.android.data.LocaleStore
import org.junit.Assert.assertEquals
import org.junit.Rule
import org.junit.Test

/** Pure presentation fixtures: no repository, billing connection, or purchase is invoked. */
class SubscriptionSheetTest {
    @get:Rule val compose = createAndroidComposeRule<ComponentActivity>()
    private val inactive = SubscriptionStatus(false, 0, 0, null, false)
    private val offer = SubscriptionOffer(SubscriptionPlan("ping_daily", "PING Daily", 10, 180, 300), "₩5,900", 5_900_000_000L, "KRW", true)

    @Test fun purchaseRequiresTermsAndTapInvokesOnlySelectedOffer() {
        var purchased: String? = null
        LocaleStore.set(compose.activity, "en-US")
        compose.setContent {
            var accepted by remember { mutableStateOf(false) }
            MaterialTheme {
                SubscriptionSheet(listOf(offer), emptyList(), 10, 30, false, inactive,
                    termsAvailable = true, termsAccepted = accepted, onTermsAccepted = { accepted = it },
                    onPurchase = { purchased = it.plan.productId }, onRestore = {}, onManage = {}, onTerms = {}, onDismiss = {})
            }
        }
        compose.onNodeWithText("Subscribe for ₩5,900/month").performScrollTo().assertIsNotEnabled()
        compose.onNode(isToggleable()).performScrollTo().performClick()
        compose.onNodeWithText("Subscribe for ₩5,900/month").performScrollTo().assertIsEnabled().performClick()
        compose.runOnIdle { assertEquals("ping_daily", purchased) }
    }

    @Test fun activeSubscriberCannotBuyAgainEvenIfOfferIsMarkedReady() {
        LocaleStore.set(compose.activity, "en-US")
        compose.setContent {
            MaterialTheme {
                SubscriptionSheet(listOf(offer), emptyList(), 10, 30, false, inactive.copy(active = true),
                    termsAvailable = true, termsAccepted = true,
                    onPurchase = { error("Already subscribed") }, onRestore = {}, onManage = {}, onTerms = {}, onDismiss = {})
            }
        }
        compose.onNodeWithText("Already subscribed").performScrollTo().assertIsNotEnabled()
    }

    @Test fun largeKoreanTextStillAllowsScrollingToRestoreAndDismiss() {
        var restored = 0
        var dismissed = 0
        LocaleStore.set(compose.activity, "ko-KR")
        compose.setContent {
            val density = LocalDensity.current.density
            CompositionLocalProvider(LocalDensity provides Density(density, 2f)) {
                MaterialTheme {
                    SubscriptionSheet(listOf(offer), emptyList(), 10, 30, false, inactive,
                        onPurchase = {}, onRestore = { restored++ }, onManage = {}, onTerms = {}, onDismiss = { dismissed++ })
                }
            }
        }
        compose.onNodeWithText("구매 복원").performScrollTo().assertIsDisplayed().performClick()
        compose.onNodeWithText("지금은 넘어가기").performScrollTo().assertIsDisplayed().performClick()
        compose.runOnIdle { assertEquals(1, restored); assertEquals(1, dismissed) }
    }

    @Test fun purchaseTabsSwitchWithoutStartingAPurchaseAndBlockWhileBusy() {
        var selected = false
        var creditsOpened = 0
        LocaleStore.set(compose.activity, "en-US")
        compose.setContent {
            var subscription by remember { mutableStateOf(false) }
            MaterialTheme {
                PurchaseTabs(subscriptionSelected = subscription, enabled = !subscription,
                    onCredits = { creditsOpened++ },
                    onSubscription = { selected = true; subscription = true })
            }
        }
        compose.onNodeWithText("Credit packs").assertIsSelected()
        compose.onNodeWithText("Monthly plans").performClick().assertIsSelected()
        compose.onNodeWithText("Credit packs").assertIsNotEnabled()
        compose.runOnIdle { assertEquals(true, selected); assertEquals(0, creditsOpened) }
    }

    @Test fun subscriptionSheetCanReturnToExistingCreditPacks() {
        var creditsOpened = 0
        LocaleStore.set(compose.activity, "en-US")
        compose.setContent {
            MaterialTheme {
                SubscriptionSheet(listOf(offer), emptyList(), 10, 30, false, inactive,
                    onPurchase = { error("Navigation must not purchase") }, onRestore = {}, onManage = {},
                    onTerms = {}, onDismiss = {}, onCredits = { creditsOpened++ })
            }
        }
        compose.onNodeWithText("Credit packs").performScrollTo().performClick()
        compose.runOnIdle { assertEquals(1, creditsOpened) }
    }
}
