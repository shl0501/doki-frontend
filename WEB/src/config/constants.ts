/**
 * iOS 소스에 흩어져 있는 상수를 한곳에 모은다.
 * 값을 바꿀 일이 있으면 iOS 쪽 원본도 같이 봐야 하므로 출처를 함께 적는다.
 */

/** 한 통화의 턴 제한 (VideoCallView.maxTurns) */
export const MAX_TURNS = 10

/** 고백이 열리는 최소 소모 턴 (VideoCallView.confessAfterTurns) */
export const CONFESS_AFTER_TURNS = 1

/** 재도전 비용 = 통화 1회 비용 (VideoCallView.retryCreditCost / ProfileView.callCreditCost) */
export const RETRY_CREDIT_COST = 100
export const CALL_CREDIT_COST = 100

/** 클립 배속 — 10초짜리 감정 클립이 늘어져 보여서 (VideoCallView.clipRate) */
export const CLIP_RATE = 1.35

/** 여자친구 단계 번호 (RelationshipStage.girlfriend) */
export const GIRLFRIEND_STAGE = 3

/** 관계 단계 이름 (RelationshipStage.names) — 문구 그대로 */
export const STAGE_NAMES = ['알아가는 중', '썸타는 중', '여자친구'] as const

/** 고백 문장 (VideoCallView.confess) */
export const CONFESS_LINE = '사실 계속 생각했어. 나랑 만나줄래?'

/** 채팅 잠금 토스트 (SwipeView / ProfileView) */
export const CHAT_LOCKED_TOAST = '여자친구가 되면 채팅할 수 있어요'
export const TOAST_DURATION_MS = 2200

/** 연결 화면 대기 (CallConnectingView) */
export const CONNECT_MIN_WAIT_MS = 2500
export const CONNECT_MAX_WAIT_MS = 6000
export const CONNECT_DOTS_INTERVAL_MS = 450
export const CONNECT_CACHE_POLL_MS = 200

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

/** 발화 감지 (SpeechActivity.swift) */
export const SPEECH_TICK_MS = 50
export const SPEECH_HANGOVER_MS = 250
export const SPEECH_EXPECT_WINDOW_MS = 8_000
export const SPEECH_BRIDGE_POLL_MS = 200
export const SPEECH_BUFFER_LEAD_MS = 600
/** RMS 문턱 — 무음 구간의 바닥 잡음보다 확실히 위. */
export const SPEECH_RMS_THRESHOLD = 0.012

/** TTS 음성 세트 (VideoCallView.streamSpeech — iOS 하드코딩) */
export const VOICE_SET = '1-ai'

/** 행동 카드 가격표 (VideoCallView.priceFor) */
export const ACTION_PRICE_TIERS = [100, 200, 300, 500, 800, 1000]

/** 행동 클립을 트는 지연 — 시트가 다 내려간 뒤 (VideoCallView) */
export const ACTION_PLAY_DELAY_MS = 350
