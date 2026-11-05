package com.dokilabs.android

import android.app.Activity
import com.tnkfactory.ad.AdListType
import com.tnkfactory.ad.TnkSession

/*
 * TNK 리워드 오퍼월 SDK 를 부르는 곳은 여기 하나다(공식 가이드 github.com/tnkfactory/android-sdk-rwd).
 *
 * 앱 시작 때는 아무것도 하지 않는다 — 충전소를 열 때만 회원 식별값을 넣고 목록 화면(AdWallActivity)을 띄운다.
 * App ID 는 매니페스트 meta-data(tnkad_app_id)에 있다. 크레딧 지급은 TNK → 서버 콜백(md_user_nm = 회원 번호)이고,
 * 앱은 목록 화면에서 돌아왔을 때 잔액만 다시 읽는다(OfferwallScreen 의 ON_RESUME).
 *
 * 개인정보 수집 동의(setAgreePrivacy)는 부르지 않는다 — 우리 앱이 따로 동의를 받지 않으므로, TNK 오퍼월이
 * 처음 열릴 때 자기 동의 팝업을 띄우게 둔다.
 */
internal object TnkOfferwall {
    /** 메인 스레드에서 부른다. SDK 가 던지면 false(화면이 안 열린 것)로 돌려준다. */
    fun open(activity: Activity, userName: String, title: String): Boolean = runCatching {
        TnkSession.enableLogging(BuildConfig.DEBUG)
        // 16세 이상 앱이다. 13세 미만 대상 서비스가 아니므로 COPPA 는 끈다.
        TnkSession.setCOPPA(activity, false)
        TnkSession.setUserName(activity, userName)
        TnkSession.showAdListByType(activity, title, AdListType.ALL, AdListType.PPI, AdListType.CPS)
    }.isSuccess
}
