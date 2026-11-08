/**
 * iOS 소스에 흩어져 있는 상수를 한곳에 모은다.
 * 값을 바꿀 일이 있으면 iOS 쪽 원본도 같이 봐야 하므로 출처를 함께 적는다.
 */

/**
 * 아래 게임 규칙·가격은 서버 app_config(`game.*`/`price.*`)가 원본이다 — 여기 값은
 * **원격 설정 폴백**이다. 읽는 쪽은 `stores/remoteConfigStore` 의 게터를 쓴다.
 */

/**
 * 결제 기능 스위치 (iOS AppConfig.paymentsEnabled / AND DokiConfig.PAYMENTS_ENABLED 와 같은 값).
 *
 * false 면 플랜 배너·충전 시트·결제 메뉴를 한꺼번에 감추는 긴급 중단 스위치다.
 * 웹은 PortOne V2 연동 화면이 있으므로 true. 실제 주문 확정은 서버가 담당한다.
 * 런타임 `/config.json` 키로 두지 않은 이유: 허용목록과 배포 레포까지 건드려야 하고, 세 앱이 같은
 * 빌드타임 상수를 쓰는 편이 어긋날 일이 없다.
 */
export const PAYMENTS_ENABLED = true

/**
 * 웹사이트 접속 중단(2026-11-08). true 면 약관·개인정보처리방침·계정 삭제 안내만 열고 나머지 주소는
 * 모두 안내 화면 한 장을 보인다 — 스토어 등록 URL(`/terms`·`/privacy`·`/account-deletion`)은 살아 있어야 한다.
 * 다시 열 때는 false 로 바꿔 배포한다. 앱(iOS·안드로이드)과 서버 API 는 영향이 없다.
 */
export const WEB_CLOSED = true

/** `WEB_CLOSED` 동안에도 여는 주소. */
export const WEB_CLOSED_OPEN_PATHS = ['/terms', '/privacy', '/account-deletion']

/**
 * 현재 로컬 backend2에는 크레딧 결제 API만 있고 구독 API는 없다.
 * 존재하지 않는 `/subscriptions/*`를 호출하는 화면을 노출하지 않는다.
 */
export const SUBSCRIPTIONS_ENABLED = false

/** 모닝콜은 서버 예약·청구 API가 생기기 전까지 무료 로컬 일정으로 유지한다. */
export const MORNING_CALL_PAYMENTS_ENABLED = false

/** 한 통화의 턴 제한 (CallMission.turnLimit ← game.call_turn_limit, fallback 10) */
export const MAX_TURNS = 10

/** 엣지 스와이프 뒤로가기 (ContentView: minimumDistance 25, startX<30, dx>70, |dy|<90, easeInOut 0.22) */
export const EDGE_BACK_START_X = 30
export const EDGE_BACK_MIN_DISTANCE = 25
export const EDGE_BACK_MIN_DX = 70
export const EDGE_BACK_MAX_DY = 90
export const EDGE_BACK_ANIM_MS = 220

/** 통화 대기·발화·감정·행동 영상의 재생 속도. */
export const CALL_VIDEO_RATE = 1.25

/**
 * 여자친구 단계 번호는 원격 설정 `game.girlfriend_stage` 가 원본이다 — 폴백과 파서는
 * `domain/remoteConfigValues.ts`, 읽는 쪽은 `useGirlfriendStage()`/`remoteConfig.girlfriendStage()`.
 */

/**
 * 관계 단계 이름 (RelationshipStage.names)의 번역 키. 한국어 값은 `locale.ko.ts` 에 있다.
 * 캐릭터가 화면에 있으면 서버 카탈로그(`stages[].label`)가 우선이고, 이 값은 폴백·랜딩 문구다.
 */
export const STAGE_NAME_KEYS = ['stage.name.acquainting', 'stage.name.flirting', 'stage.name.girlfriend'] as const

/** 채팅 잠금 토스트(번역 키) (SwipeView / ProfileView) */
export const CHAT_LOCKED_TOAST = 'chat.lockedToast'
export const TOAST_DURATION_MS = 2200

/**
 * 연결 화면 대기 (CallConnectingView: minimumWait 2.5s / maximumWait 10s).
 * 상한은 회선·영상 합쳐 10초이고 여자친구도 같다 — 다른 단계 영상은 통화에 들어간 뒤 배경 줄이 받는다.
 */
export const CONNECT_MIN_WAIT_MS = 2500
export const CONNECT_MAX_WAIT_MS = 10_000
export const CONNECT_DOTS_INTERVAL_MS = 450

/** 스와이프 커밋 임계 (SwipeView: width * 0.22, 플릭 예측은 1.8배) */
export const SWIPE_COMMIT_RATIO = 0.22
export const SWIPE_FLICK_MULTIPLIER = 1.8

/** 더블탭 판정 (300ms 이내 · 30px 이내) */
export const DOUBLE_TAP_MS = 300
export const DOUBLE_TAP_SLOP_PX = 30

/** 숏츠 한 장 크기 (ShortsStore.pageSize) */
export const SHORTS_PAGE_SIZE = 12

/** 숏츠 격자 (ShortsView: 3열 masonry, gap 1.5, 인셋 0, 높이 0.82, 비율 [0.45,1.6], 기본 9:16) */
export const SHORTS_GRID_COLUMNS = 3
export const SHORTS_GRID_GAP_PX = 1.5
export const SHORTS_TILE_HEIGHT_SCALE = 0.82
export const SHORTS_ASPECT_CLAMP: [number, number] = [0.45, 1.6]
export const SHORTS_DEFAULT_ASPECT = 9 / 16
/** 무한 순환 트리거 — 격자 끝 6칸 앞 / 플레이어 끝 2편 안 (ShortsView cycles) */
export const SHORTS_GRID_TAIL_TILES = 6
export const SHORTS_PLAYER_TAIL_PAGES = 2
/** 웹 전용 가드 — DOM 이 무한히 자라지 않게(README 웹 차이) */
export const SHORTS_MAX_CYCLES = 20
export const SHORTS_RENDER_WINDOW = 2
/** 다음 편 예열 — 2초 뒤(ShortsView.prefetchAhead) */
export const SHORTS_PREFETCH_DELAY_MS = 2000
/** 세로 판정 비율 — h/w ≥ 1.6 이면 꽉 채우고 아니면 통째로 (LoopingVideoPlayerView.adaptiveGravity) */
export const SHORTS_TALL_RATIO = 1.6
/** 게스트 벽 등장 (ShortsView easeOut 0.2) */
export const GUEST_WALL_FADE_MS = 200

/** 카드 날아가기 transitionend 미발화 대비 여유 */
export const SWIPE_FLYOUT_FALLBACK_MS = 120

/** 썸네일 첫 프레임 추출 재시도 (VideoThumbnailView: 4회, 1/2/4/8s) */
export const THUMB_RETRY_ATTEMPTS = 4
export const THUMB_RETRY_BASE_MS = 1000

/** 롱프레스 (채팅 버블 신고 — iOS contextMenu) */
export const LONG_PRESS_MS = 500
export const LONG_PRESS_SLOP_PX = 10

/** 탐색 노출 순서는 원격 설정 `explore.preferred_order` 가 원본이다 — `useExplorePreferredOrder()`. */

/** 모닝콜 (MorningCall.swift) */
export const MORNING_CALL_MONTHLY_PRICE = 4900
export const MORNING_CALL_DEFAULT_HOUR = 7
export const MORNING_CALL_DEFAULT_MINUTE = 0

/** 요청 타임아웃 */
export const DEFAULT_TIMEOUT_MS = 15_000
export const FOLLOWUP_CLIP_TIMEOUT_MS = 8_000
/** 통화 종료 정산 (CallSessionAPI.end) — 실측 15.7s 라 60s */
export const CALL_END_TIMEOUT_MS = 60_000
/** 프로필 조회 (CharacterProfileAPI) — 카탈로그가 실려 항상 새로 받는다 */
export const CHARACTER_PROFILE_TIMEOUT_MS = 15_000
/** 다시 듣기 — 목록 + wav 조각을 받는 상한. 조각이 몇 백 KB 라 기본 15초로는 빠듯하다. */
export const VOICE_REPLAY_TIMEOUT_MS = 20_000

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

/**
 * 턴 소진 시 마지막 응답 후 "결과를 볼까요" 팝업까지 기다리는 시간 (VideoCallView.finishIfTurnsExhausted).
 * 예전엔 2.2초 뒤 저절로 결과로 넘어갔다 — 마지막 대사를 곱씹을 틈도, 막판에 고백할 틈도 없었다.
 * 넘어가는 순간은 사용자가 누른다.
 */
export const TURN_WRAPUP_PROMPT_DELAY_MS = 5000

/** 자막 페이서 (StreamTextPacer.swift) — 글자 단위 20자/초, 220자 넘게 밀리면 최대 2배 가속 */
export const PACER_BASE_RATE_CPS = 20
export const PACER_CATCHUP_BACKLOG = 220
export const PACER_DRAIN_POLL_MS = 50

/** 문장 종결부호는 `domain/dialogueSentenceBuffer.ts` 의 SENTENCE_ENDERS(`. ! ? … ~`)가 든다. */

/** 스트림 연결 타임아웃 (ConversationStreamAPI) */
export const STREAM_CONNECT_TIMEOUT_MS = 30_000

/** 행동 카드 가격은 서버 app_config(price.call_action_cost) 단일값 — `usePrice('call_action_cost')`. */
