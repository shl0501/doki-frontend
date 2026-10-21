package com.dokilabs.android.update

import android.app.Activity
import android.content.Context
import android.util.Log
import androidx.activity.ComponentActivity
import androidx.activity.result.ActivityResultLauncher
import androidx.activity.result.IntentSenderRequest
import androidx.activity.result.contract.ActivityResultContracts
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.setValue
import com.dokilabs.android.data.InAppUpdateAction
import com.dokilabs.android.data.InAppUpdatePolicy
import com.google.android.play.core.appupdate.AppUpdateInfo
import com.google.android.play.core.appupdate.AppUpdateManager
import com.google.android.play.core.appupdate.AppUpdateManagerFactory
import com.google.android.play.core.appupdate.AppUpdateOptions
import com.google.android.play.core.install.InstallStateUpdatedListener
import com.google.android.play.core.install.model.AppUpdateType
import com.google.android.play.core.install.model.InstallStatus
import com.google.android.play.core.install.model.UpdateAvailability
import com.google.android.play.core.ktx.requestAppUpdateInfo

/*
 * Google Play 인앱 업데이트.
 *
 * - 강제 조건(설치 버전 < app.min_version)이면 IMMEDIATE(전체 화면)를 띄운다. 못 띄우거나 사용자가 닫으면
 *   뒤에 깔린 강제 업데이트 화면(Play 스토어 링크)이 그대로 남는다.
 * - 아니면 FLEXIBLE — Play 대화상자로 묻고 백그라운드로 받는다. 다 받으면 [downloaded] 가 켜지고
 *   화면이 "업데이트가 준비됐어요 · 다시 시작" 배너를 띄운다 → [completeUpdate].
 *
 * Play 에서 설치한 빌드에서만 동작한다. 디버그·사이드로드 빌드는 Play 가 오류를 내거나 업데이트 없음이라고
 * 하므로 잡아서 로그만 남기고 아무것도 안 한다.
 */
object InAppUpdates {
    private const val TAG = "InAppUpdates"
    private const val PREFS = "dokilabs.in_app_update"
    private const val KEY_PROMPTED_VERSION = "last_prompted_version_code"
    private const val KEY_PROMPTED_AT = "last_prompted_at"

    /** 유연 업데이트를 다 받아 설치(재시작)만 남았다. Compose 가 읽고 배너를 띄운다. */
    var downloaded: Boolean by mutableStateOf(false)
        private set

    private var manager: AppUpdateManager? = null
    private var launcher: ActivityResultLauncher<IntentSenderRequest>? = null
    private var appContext: Context? = null

    /** 이 프로세스에서 IMMEDIATE 를 띄웠다. onResume 에서 이어 띄울지 판단한다. */
    @Volatile private var immediateStarted = false
    /** 유연 안내는 앱이 뜬 뒤 한 번만 Play 에 묻는다. */
    @Volatile private var flexibleChecked = false
    @Volatile private var immediateChecked = false

    private val installListener = InstallStateUpdatedListener { state ->
        when (state.installStatus()) {
            InstallStatus.DOWNLOADED -> downloaded = true
            InstallStatus.INSTALLED, InstallStatus.FAILED, InstallStatus.CANCELED -> unregisterListener()
            else -> Unit
        }
    }
    private var listening = false

    /** MainActivity.onCreate 에서 부른다. 결과 런처는 STARTED 전에 등록해야 한다. */
    fun attach(activity: ComponentActivity) {
        appContext = activity.applicationContext
        manager = runCatching { AppUpdateManagerFactory.create(activity.applicationContext) }
            .onFailure { Log.w(TAG, "AppUpdateManager unavailable", it) }
            .getOrNull()
        launcher = activity.registerForActivityResult(ActivityResultContracts.StartIntentSenderForResult()) { result ->
            if (result.resultCode != Activity.RESULT_OK) {
                // IMMEDIATE 를 닫았거나 실패했다. 강제 조건이면 뒤의 강제 화면이 남아 Play 링크로 보낸다.
                Log.i(TAG, "update flow result=${result.resultCode}")
            }
        }
    }

    /** MainActivity.onDestroy. 설치 리스너는 앱 컨텍스트에 붙어 있어 회전 뒤에도 다운로드 완료를 받도록 둔다. */
    fun detach() {
        launcher = null
    }

    /** 앱이 뜬 뒤(설정 준비·통화 아님) 부른다. 강제 조건이면 IMMEDIATE, 아니면 유연 안내를 검토한다. */
    suspend fun check(forceRequired: Boolean, flexibleEnabled: Boolean) {
        if (forceRequired) {
            if (immediateChecked) return
            immediateChecked = true
        } else {
            if (flexibleChecked) return
            flexibleChecked = true
        }
        val manager = manager ?: return
        val info = try {
            manager.requestAppUpdateInfo()
        } catch (failure: Exception) {
            // Play 에서 설치하지 않은 빌드(디버그·사이드로드)는 여기서 끝난다.
            Log.i(TAG, "appUpdateInfo unavailable: ${failure.message}")
            return
        }
        if (info.installStatus() == InstallStatus.DOWNLOADED) {
            downloaded = true
            return
        }
        val prefs = appContext?.getSharedPreferences(PREFS, Context.MODE_PRIVATE)
        val action = InAppUpdatePolicy.decide(
            forceRequired = forceRequired,
            updateAvailable = info.updateAvailability() == UpdateAvailability.UPDATE_AVAILABLE,
            immediateAllowed = info.isUpdateTypeAllowed(AppUpdateType.IMMEDIATE),
            flexibleAllowed = info.isUpdateTypeAllowed(AppUpdateType.FLEXIBLE),
            flexibleEnabled = flexibleEnabled,
            availableVersionCode = info.availableVersionCode(),
            lastPromptedVersionCode = prefs?.takeIf { it.contains(KEY_PROMPTED_VERSION) }?.getInt(KEY_PROMPTED_VERSION, 0),
            lastPromptedAt = prefs?.getLong(KEY_PROMPTED_AT, 0L) ?: 0L,
            now = System.currentTimeMillis(),
        )
        when (action) {
            InAppUpdateAction.Immediate -> startImmediate(manager, info)
            InAppUpdateAction.Flexible -> {
                prefs?.edit()
                    ?.putInt(KEY_PROMPTED_VERSION, info.availableVersionCode())
                    ?.putLong(KEY_PROMPTED_AT, System.currentTimeMillis())
                    ?.apply()
                startFlexible(manager, info)
            }
            InAppUpdateAction.None -> Unit
        }
    }

    /** MainActivity.onResume. 진행 중인 IMMEDIATE 를 이어 띄우고, 다 받아 둔 유연 업데이트를 알린다. */
    fun onResume(forceRequired: Boolean) {
        val manager = manager ?: return
        runCatching {
            manager.appUpdateInfo
                .addOnSuccessListener { info ->
                    if (info.installStatus() == InstallStatus.DOWNLOADED) downloaded = true
                    val inProgress = info.updateAvailability() == UpdateAvailability.DEVELOPER_TRIGGERED_UPDATE_IN_PROGRESS
                    if (InAppUpdatePolicy.shouldResumeImmediate(inProgress, immediateStarted, forceRequired)) {
                        startImmediate(manager, info)
                    }
                }
                .addOnFailureListener { Log.i(TAG, "resume check failed: ${it.message}") }
        }.onFailure { Log.i(TAG, "resume check failed: ${it.message}") }
    }

    /** 배너의 "다시 시작". Play 가 설치하고 앱을 다시 띄운다. */
    fun completeUpdate() {
        val manager = manager ?: return
        runCatching { manager.completeUpdate() }.onFailure { Log.w(TAG, "completeUpdate failed", it) }
    }

    private fun startImmediate(manager: AppUpdateManager, info: AppUpdateInfo) {
        val launcher = launcher ?: return
        runCatching {
            manager.startUpdateFlowForResult(info, launcher, AppUpdateOptions.newBuilder(AppUpdateType.IMMEDIATE).build())
        }.onSuccess { started ->
            if (started) immediateStarted = true
        }.onFailure { Log.w(TAG, "IMMEDIATE update failed to start", it) }
    }

    private fun startFlexible(manager: AppUpdateManager, info: AppUpdateInfo) {
        val launcher = launcher ?: return
        if (!listening) {
            runCatching { manager.registerListener(installListener) }.onSuccess { listening = true }
        }
        runCatching {
            manager.startUpdateFlowForResult(info, launcher, AppUpdateOptions.newBuilder(AppUpdateType.FLEXIBLE).build())
        }.onFailure {
            Log.w(TAG, "FLEXIBLE update failed to start", it)
            unregisterListener()
        }
    }

    private fun unregisterListener() {
        if (!listening) return
        runCatching { manager?.unregisterListener(installListener) }
        listening = false
    }
}
