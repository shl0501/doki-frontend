/**
 * iOS 소스에 흩어져 있는 상수를 한곳에 모은다.
 * 값을 바꿀 일이 있으면 iOS 쪽 원본도 같이 봐야 하므로 출처를 함께 적는다.
 */

/**
 * 아래 게임 규칙·가격은 서버 app_config(`game.*`/`price.*`)가 원본이다 — 여기 값은
 * **원격 설정 폴백**이다. 읽는 쪽은 `stores/remoteConfigStore` 의 게터를 쓴다.
 */

/** 한 통화의 턴 제한 (CallMission.turnLimit ← game.call_turn_limit, fallback 10) */
export const MAX_TURNS = 10

/** 고백이 열리는 최소 소모 턴 (VideoCallView.confessAfterTurns ← game.confess_after_turns, fallback 1) */
export const CONFESS_AFTER_TURNS = 1

/** 재도전 비용·통화 1회 비용 — price.call_retry_cost / price.call_credit_cost (iOS 폴백 0). */
export const RETRY_CREDIT_COST = 100
export const CALL_CREDIT_COST = 100

/** 엣지 스와이프 뒤로가기 (ContentView: minimumDistance 25, startX<30, dx>70, |dy|<90, easeInOut 0.22) */
export const EDGE_BACK_START_X = 30
export const EDGE_BACK_MIN_DISTANCE = 25
export const EDGE_BACK_MIN_DX = 70
export const EDGE_BACK_MAX_DY = 90
export const EDGE_BACK_ANIM_MS = 220

/** 클립 배속 — 10초짜리 감정 클립이 늘어져 보여서 (VideoCallView.clipRate) */
export const CLIP_RATE = 1.4

/** 여자친구 단계 번호 (RelationshipStage.girlfriend) */
export const GIRLFRIEND_STAGE = 3

/** 관계 단계 이름 (RelationshipStage.names) — 문구 그대로 */
export const STAGE_NAMES = ['알아가는 중', '썸타는 중', '여자친구'] as const

/** 채팅 잠금 토스트 (SwipeView / ProfileView) */
export const CHAT_LOCKED_TOAST = '여자친구가 되면 채팅할 수 있어요'
export const TOAST_DURATION_MS = 2200

/** 연결 화면 대기 (CallConnectingView: minimumWait 2.5s / maximumWait 15s / girlfriendWait 40s) */
export const CONNECT_MIN_WAIT_MS = 2500
export const CONNECT_MAX_WAIT_MS = 15_000
export const CONNECT_GIRLFRIEND_MAX_WAIT_MS = 40_000
export const CONNECT_DOTS_INTERVAL_MS = 450

/** 스와이프 커밋 임계 (SwipeView: width * 0.22, 플릭 예측은 1.8배) */
export const SWIPE_COMMIT_RATIO = 0.22
export const SWIPE_FLICK_MULTIPLIER = 1.8

/** 더블탭 판정 (300ms 이내 · 30px 이내) */
export const DOUBLE_TAP_MS = 300
export const DOUBLE_TAP_SLOP_PX = 30

/** 숏츠 한 장 크기 (ShortsStore.pageSize) */
export const SHORTS_PAGE_SIZE = 12

/** 탐색 노출 순서 — 이서연(2) → 이하은(5) → 서지안(8) (SwipeView.preferredOrder) */
export const EXPLORE_PREFERRED_ORDER = [2, 5, 8]

/** 모닝콜 (MorningCall.swift) */
export const MORNING_CALL_MONTHLY_PRICE = 4900
export const MORNING_CALL_DEFAULT_HOUR = 7
export const MORNING_CALL_DEFAULT_MINUTE = 0

/** 잠긴 사진 블러 반경 (ChatViews.photoBubble) */
export const LOCKED_PHOTO_BLUR_PX = 22

/** 요청 타임아웃 */
export const DEFAULT_TIMEOUT_MS = 15_000
export const SEND_MESSAGE_TIMEOUT_MS = 60_000
export const FOLLOWUP_CLIP_TIMEOUT_MS = 8_000
/** 통화 종료 정산 (CallSessionAPI.end) — 실측 15.7s 라 60s */
export const CALL_END_TIMEOUT_MS = 60_000
/** 프로필 조회 (CharacterProfileAPI) — 카탈로그가 실려 항상 새로 받는다 */
export const CHARACTER_PROFILE_TIMEOUT_MS = 15_000

/** 발화 감지 (SpeechActivity.swift) */
export const SPEECH_TICK_MS = 50
export const SPEECH_HANGOVER_MS = 250
export const SPEECH_EXPECT_WINDOW_MS = 8_000
export const SPEECH_BUFFER_LEAD_MS = 600
/** 게이트웨이 busy 폴링 (VideoCallView.lipTicker: 200ms 마다 GET /api/sessions, timeout 2s, 남은 시간 0.4/0) */
export const GATEWAY_BUSY_POLL_MS = 200
export const GATEWAY_BUSY_TIMEOUT_MS = 2_000
export const GATEWAY_BUSY_REMAINING_S = 0.4
/** 끼어들기 flush (VideoCallView.stopSpeech: POST /api/session/{id}/flush, timeout 3s) */
export const GATEWAY_FLUSH_TIMEOUT_MS = 3_000
/** RMS 문턱 — 무음 구간의 바닥 잡음보다 확실히 위. */
export const SPEECH_RMS_THRESHOLD = 0.012

/** speaking 클립 컷 판정 — 무음이 이만큼 이어지면 발화가 끝난 것 (VideoCallView.speechGapTolerance) */
export const SPEECH_GAP_TOLERANCE_MS = 800

/** 턴 소진 시 마지막 응답 후 결과까지 기다리는 시간 (VideoCallView.finishIfTurnsExhausted) */
export const TURN_RESULT_DELAY_MS = 2200

/** 자막 페이서 (StreamTextPacer.swift) — 글자 단위 8자/초, 220자 넘게 밀리면 최대 2배 가속 */
export const PACER_BASE_RATE_CPS = 8
export const PACER_CATCHUP_BACKLOG = 220
export const PACER_DRAIN_POLL_MS = 50

/** 문장 종결부호는 `domain/dialogueSentenceBuffer.ts` 의 SENTENCE_ENDERS(`. ! ? … ~`)가 든다. */

/** 스트림 연결 타임아웃 (ConversationStreamAPI) */
export const STREAM_CONNECT_TIMEOUT_MS = 30_000

/** TTS 음성 세트 (VideoCallView.streamSpeech — iOS 하드코딩) */
export const VOICE_SET = '1-ai'

/** 행동 카드 가격은 서버 app_config(price.call_action_cost) 단일값 — `usePrice('call_action_cost')`. */

/** 행동 클립을 트는 지연 — 시트가 다 내려간 뒤 (VideoCallView) */
export const ACTION_PLAY_DELAY_MS = 350
