package com.dokilabs.android.call

import android.content.Context
import com.dokilabs.android.data.RemoteConfig
import kotlinx.coroutines.CoroutineScope

/**
 * 통화 음성 회선. 화면은 이것만 본다 — 소리가 WebRTC 로 오든 WebSocket 으로 오든 같다.
 *
 * - [WsVoiceSession]: WebSocket 하나로 음성·마이크·ctrl 을 주고받는다(기본).
 * - [RtcVoiceSession]: 예전 WebRTC 회선. 원격 설정으로 되돌릴 때만 쓴다.
 *
 * 둘 다 `clientId` 를 게이트웨이에 등록하고, 대화 턴의 `tts_client_id` 로 그 값을 실어 보내면
 * 서버 사슬(api → chat-svc → voice-svc)이 이 회선으로 목소리를 흘려보낸다.
 */
interface CallVoice {
    /** 이 회선의 이름. 대화 턴의 `tts_client_id` 가 된다. 세션보다 오래 산다. */
    val clientId: String

    /** 소리가 오갈 수 있는 상태인가. 아니면 화면은 자막만으로 진행한다. */
    val isConnected: Boolean

    /** 마이크를 실어 보내는가. 권한이 없으면 false — 대화는 글로 이어진다. */
    val hasMicrophone: Boolean

    /** 캐릭터 목소리가 실제로 나오는가(입 모양 영상 전환). */
    val speech: SpeechActivity

    /** 받아쓴 문장이 갱신될 때마다 메인 스레드에서 불린다. (문장, 확정 여부, 검토 필요) */
    var onTranscript: ((String, Boolean, Boolean) -> Unit)?

    /** 받아쓰기가 실패했다. 화면에 보여도 되는 문장이 온다. */
    var onTranscriptError: ((String) -> Unit)?

    /** [close] 를 불렀다. 닫힌 회선은 다시 열리지 않는다 — 새로 만들어야 한다. */
    val isClosed: Boolean

    /** 회선을 연다. 소리가 오갈 수 있게 되면 true. */
    suspend fun connect(): Boolean

    fun setAsrLanguage(language: String?)

    /** 받아쓰기 구간을 여닫는다. 회선은 통화 내내 열려 있고 받아쓰기는 이 구간에만 돈다. */
    fun setDictating(on: Boolean)

    /** 받는 소리를 끈다/켠다. 끼어들 때 끄고, 새 턴이 접수되면 켠다. */
    fun setRemoteMuted(muted: Boolean)

    /** 캐릭터가 하던 말을 끊는다(사용자가 끼어들 때). */
    fun flush()

    fun close()
}

/** 원격 설정 `call.voice_transport` 로 회선 종류를 고른다. 통화마다 새로 읽는다. */
object CallVoices {
    fun create(context: Context, scope: CoroutineScope): CallVoice =
        when (RemoteConfig.current.callVoiceTransport) {
            "webrtc" -> RtcVoiceSession(context, scope)
            else -> WsVoiceSession(context, scope)
        }
}
