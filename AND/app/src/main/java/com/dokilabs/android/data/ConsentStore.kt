package com.dokilabs.android.data

import android.content.Context

/**
 * 약관 동의 기록. iOS `ConsentStore` 대응.
 *
 * 실제 동의 증빙의 원본은 서버 `/api/v1/members/me/consent` 이다. 이 저장소는 앱 시작 때
 * 같은 화면이 잠깐 다시 뜨지 않게 하는 기기 캐시일 뿐이며, 서버 저장 성공 뒤에만 갱신한다.
 *
 * 회원 번호별로 나눠 저장한다. 한 기기를 여러 계정이 쓰면 앞사람의 동의가 뒷사람의
 * 동의로 읽히면 안 된다.
 */
class ConsentStore(context: Context) {
    private val prefs = context.getSharedPreferences("doki.consent", Context.MODE_PRIVATE)

    /** 이 회원이 **현재 버전**에 동의했는가. */
    fun hasConsented(memberId: Int, serverVersion: Int): Boolean =
        prefs.getInt(key(memberId), 0) >= serverVersion && serverVersion > 0

    fun save(memberId: Int, serverVersion: Int, marketing: Boolean) {
        prefs.edit()
            .putInt(key(memberId), serverVersion)
            .putBoolean("marketing.$memberId", marketing)
            .apply()
    }

    fun marketingOptIn(memberId: Int): Boolean = prefs.getBoolean("marketing.$memberId", false)

    private fun key(memberId: Int) = "version.$memberId"
}

/** 동의 항목 하나. iOS `ConsentItem.all` 과 같은 목록이다. */
data class ConsentItem(
    val id: String,
    val title: String,
    val isRequired: Boolean,
    /** 본문을 열어 볼 약관. 나이 확인처럼 문서가 없는 항목은 null. */
    val documentTitle: String?,
) {
    companion object {
        val all = listOf(
            ConsentItem("age", "만 16세 이상입니다", true, null),
            ConsentItem("tos", "서비스 이용약관 동의", true, "서비스 이용약관"),
            ConsentItem("privacy", "개인정보 수집·이용 동의", true, "개인정보 수집·이용 동의"),
            ConsentItem("marketing", "광고성 정보 앱 푸시 수신 동의", false, "광고성 정보 앱 푸시 수신 동의"),
        )
    }
}
