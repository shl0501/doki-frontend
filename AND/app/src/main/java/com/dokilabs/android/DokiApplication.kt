package com.dokilabs.android

import android.app.Application
import com.kakao.sdk.common.KakaoSdk
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.SupervisorJob

/**
 * 앱이 뜰 때 한 번 도는 자리.
 *
 * 카카오 SDK 는 화면보다 먼저 준비돼 있어야 한다. 로그인 버튼을 누른 뒤에 초기화하면
 * 첫 시도만 실패하는, 재현하기 어려운 버그가 된다.
 */
class DokiApplication : Application(), coil.ImageLoaderFactory {
    override fun newImageLoader(): coil.ImageLoader = coil.ImageLoader.Builder(this)
        .components { add(coil.decode.VideoFrameDecoder.Factory()) }
        .build()

    /** Activity 재생성 뒤에도 설정 동기화 같은 짧은 백그라운드 작업을 끝낸다. */
    val applicationScope = CoroutineScope(SupervisorJob() + Dispatchers.IO)

    override fun onCreate() {
        super.onCreate()
        Track.init(this)
        com.dokilabs.android.auth.MemberSessionPersistence.initialize(this)?.let {
            com.dokilabs.android.network.DokiSession.restore(it)
        }
        com.dokilabs.android.push.PushRegistration.initialize(this, applicationScope)
        // 지난번 받은 서버 설정을 먼저 올린다. 새 값은 첫 화면이 받는다(DokiApp).
        com.dokilabs.android.data.RemoteConfig.init(this)
        com.dokilabs.android.data.ContentLock.init(this)
        // 화면 모드(라이트·다크)는 첫 화면보다 먼저 읽어야 첫 프레임이 다른 색으로 깜빡이지 않는다.
        com.dokilabs.android.ui.ThemeStore.init(this)
        // 키가 없으면(local.properties 미설정) 초기화하지 않는다 — 앱은 정상 실행되고
        // 카카오 로그인만 비활성된다. iOS `AppConfig.kakaoNativeAppKey` 와 같은 규칙이다.
        BuildConfig.KAKAO_NATIVE_APP_KEY.takeIf { it.isNotBlank() }?.let { key ->
            KakaoSdk.init(this, key)
        }
    }
}
