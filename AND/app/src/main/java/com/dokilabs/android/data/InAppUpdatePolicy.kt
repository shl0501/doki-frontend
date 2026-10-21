package com.dokilabs.android.data

/*
 * Play 인앱 업데이트를 **언제, 어떤 방식으로** 띄울지 정하는 순수 함수. Play 라이브러리에 닿지 않아
 * JVM 단위 테스트로 돌린다. 실제 호출은 [com.dokilabs.android.update.InAppUpdates] 가 한다.
 *
 *   강제 조건(설치 버전 < app.min_version) + IMMEDIATE 허용  → IMMEDIATE(전체 화면 업데이트)
 *   강제 조건인데 IMMEDIATE 불가                              → 아무것도 안 함(뒤에 깔린 강제 화면이 Play 링크로 보낸다)
 *   강제 조건 아님 + FLEXIBLE 허용 + 스위치 켜짐 + 오늘 이 버전 안 물어봄 → FLEXIBLE(백그라운드로 받기)
 */
enum class InAppUpdateAction { None, Immediate, Flexible }

object InAppUpdatePolicy {
    /** 같은 새 버전을 다시 물어보기까지 기다리는 시간. 하루에 한 번. */
    const val PROMPT_INTERVAL_MS: Long = 24L * 60 * 60 * 1000

    /**
     * @param forceRequired 설치 버전이 최소 지원 버전보다 낮다(강제 게이트가 막는 상태).
     * @param updateAvailable Play 가 UPDATE_AVAILABLE 이라고 했다.
     * @param flexibleEnabled 서버 스위치 `android.in_app_update_enabled`.
     * @param availableVersionCode Play 에 올라간 새 버전의 versionCode.
     * @param lastPromptedVersionCode 마지막으로 유연 안내를 띄운 새 버전(없으면 null).
     * @param lastPromptedAt 그때 시각(ms).
     */
    fun decide(
        forceRequired: Boolean,
        updateAvailable: Boolean,
        immediateAllowed: Boolean,
        flexibleAllowed: Boolean,
        flexibleEnabled: Boolean,
        availableVersionCode: Int,
        lastPromptedVersionCode: Int?,
        lastPromptedAt: Long,
        now: Long,
    ): InAppUpdateAction {
        if (!updateAvailable) return InAppUpdateAction.None
        if (forceRequired) return if (immediateAllowed) InAppUpdateAction.Immediate else InAppUpdateAction.None
        if (!flexibleEnabled || !flexibleAllowed) return InAppUpdateAction.None
        return if (shouldPromptFlexible(availableVersionCode, lastPromptedVersionCode, lastPromptedAt, now)) {
            InAppUpdateAction.Flexible
        } else {
            InAppUpdateAction.None
        }
    }

    /**
     * 새 버전 하나당 하루에 한 번만 묻는다. 다른(더 새) 버전이 올라오면 바로 다시 묻는다.
     * 시계가 뒤로 갔으면(now < lastPromptedAt) 하루가 지난 것으로 보지 않는다 — 계속 막지도 않게 그때는 묻는다.
     */
    fun shouldPromptFlexible(
        availableVersionCode: Int,
        lastPromptedVersionCode: Int?,
        lastPromptedAt: Long,
        now: Long,
    ): Boolean {
        if (lastPromptedVersionCode != availableVersionCode) return true
        if (now < lastPromptedAt) return true
        return now - lastPromptedAt >= PROMPT_INTERVAL_MS
    }

    /**
     * onResume 에서 IMMEDIATE 를 다시 이어 띄울지. Play 가 "개발자가 시작한 업데이트가 진행 중"이라고 하고,
     * 그게 우리가 띄운 IMMEDIATE 이거나 지금도 강제 조건이면 이어 간다. 유연 다운로드 진행 중에는 띄우지 않는다.
     */
    fun shouldResumeImmediate(
        developerTriggeredInProgress: Boolean,
        immediateStarted: Boolean,
        forceRequired: Boolean,
    ): Boolean = developerTriggeredInProgress && (immediateStarted || forceRequired)
}
