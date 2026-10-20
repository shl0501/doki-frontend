package com.dokilabs.android.data

import com.dokilabs.android.data.IdentityVerificationRoute.Step
import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Test

class IdentityVerificationRouteTest {
    private val api = "https://dev.dokilabs.com/"
    private val id = "identity0123456789abcdef0123456789abcdef"

    @Test
    fun `page and start urls live on the api host`() {
        assertEquals("https://dev.dokilabs.com/api/v1/identity/app-verify", IdentityVerificationRoute.pageUrl(api))
        assertEquals(
            "https://dev.dokilabs.com/api/v1/identity/app-verify?start=$id",
            IdentityVerificationRoute.startUrl(api, id),
        )
        assertEquals(
            "http://10.0.2.2:8000/api/v1/identity/app-verify",
            IdentityVerificationRoute.pageUrl("http://10.0.2.2:8000"),
        )
    }

    @Test
    fun `consent address is intercepted with the verification id`() {
        val step = IdentityVerificationRoute.classify(
            "https://dev.dokilabs.com/api/v1/identity/app-verify/consent?identityVerificationId=$id",
            api,
        )
        assertEquals(Step.Consent(id), step)
    }

    @Test
    fun `consent with a malformed id is a failure, not a start`() {
        val step = IdentityVerificationRoute.classify(
            "https://dev.dokilabs.com/api/v1/identity/app-verify/consent?identityVerificationId=iv_bad-id",
            api,
        )
        assertEquals(Step.Done(null, "INVALID_ID", null), step)
    }

    @Test
    fun `done address carries the portone redirect result`() {
        assertEquals(
            Step.Done(id, null, null),
            IdentityVerificationRoute.classify(
                "https://dev.dokilabs.com/api/v1/identity/app-verify/done?identityVerificationId=$id",
                api,
            ),
        )
        assertEquals(
            Step.Done(id, "IDENTITY_VERIFICATION_FAILED", "사용자가 취소"),
            IdentityVerificationRoute.classify(
                "https://dev.dokilabs.com/api/v1/identity/app-verify/done?identityVerificationId=$id" +
                    "&code=IDENTITY_VERIFICATION_FAILED&message=%EC%82%AC%EC%9A%A9%EC%9E%90%EA%B0%80+%EC%B7%A8%EC%86%8C",
                api,
            ),
        )
        assertEquals(
            Step.Done(null, "IDENTITY_UNAVAILABLE", null),
            IdentityVerificationRoute.classify(
                "https://dev.dokilabs.com/api/v1/identity/app-verify/done?code=IDENTITY_UNAVAILABLE",
                api,
            ),
        )
    }

    @Test
    fun `same path on another host is not ours`() {
        assertEquals(
            Step.Load,
            IdentityVerificationRoute.classify(
                "https://evil.example.com/api/v1/identity/app-verify/done?identityVerificationId=$id",
                api,
            ),
        )
    }

    @Test
    fun `portone and kcp pages load in the web view`() {
        assertEquals(Step.Load, IdentityVerificationRoute.classify("https://cert.kcp.co.kr/kcp_cert/cert_view.jsp", api))
        assertEquals(Step.Load, IdentityVerificationRoute.classify("https://service.iamport.kr/v2/identity", api))
        assertEquals(Step.Load, IdentityVerificationRoute.classify("https://dev.dokilabs.com/api/v1/identity/app-verify?start=$id", api))
        assertEquals(Step.Load, IdentityVerificationRoute.classify("about:blank", api))
    }

    @Test
    fun `carrier and pass app schemes leave the web view`() {
        val intentUrl = "intent://auth#Intent;scheme=tauthlink;package=com.sktelecom.tauth;end"
        assertEquals(Step.External(intentUrl), IdentityVerificationRoute.classify(intentUrl, api))
        val step = IdentityVerificationRoute.classify("ktauthexternalcall://open", api)
        assertTrue(step is Step.External)
    }

    @Test
    fun `verify failures read the server status`() {
        assertTrue(
            IdentityConfirmResult.failureOf("HTTP 409: {\"detail\":\"이미 사용된 인증입니다.\"}").message.isNotBlank(),
        )
        assertEquals(
            "본인인증 정보를 확인하지 못했습니다.",
            IdentityConfirmResult.failureOf("HTTP 400: {\"detail\":\"본인인증 정보를 확인하지 못했습니다.\"}").message,
        )
    }
}
