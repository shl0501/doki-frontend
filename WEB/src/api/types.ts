/**
 * backend2 wire 타입. **snake_case 를 그대로 둔다.**
 *
 * camelCase 로 옮기는 변환 계층을 두면 필드가 하나 늘 때마다 두 곳을 고쳐야 하고,
 * 오타가 나면 `undefined` 로 조용히 흘러 화면에서야 드러난다. 화면이 wire 이름을
 * 직접 읽으면 서버 문서와 코드가 1:1 이라 그 표면이 사라진다.
 *
 * 각 타입 옆의 주석은 iOS `Services/*.swift` 의 대응 구조체다.
 */

/* ------------------------------- auth ------------------------------- */

/** AuthAPI.AuthMember */
export interface AuthMember {
  id: number
  email: string | null
  nickname: string | null
  birth_date: string | null
  gender: string | null
}

/** AuthAPI.GoogleAuthResponse — guest/google/kakao/apple/refresh 가 모두 같은 모양이다. */
export interface AuthSession {
  access_token: string
  /**
   * 액세스 토큰(7일)이 만료됐을 때 세션을 이어 줄 열쇠(14일, 회전식).
   * 서버가 안 실으면 없다 — 그때는 만료 시 재로그인뿐이다(iOS 와 동일).
   */
  refresh_token?: string | null
  is_new_user: boolean
  member: AuthMember
}

/* ------------------------------ explore ----------------------------- */

/** ExploreAPI.ExploreCharacter */
export interface ExploreCharacter {
  id: number
  /** "ALL"(기본) | "ADULT". 성인 캐릭터는 웹에서 인증 전 흐림 처리한다. */
  audience_rating?: string
  name: string | null
  handle: string | null
  gender: string | null
  age: string | null
  job: string | null
  height: string | null
  description: string | null
  hobby: string | null
  likes: string | null
  tmi: string | null
  profile_video_url: string | null
  profile_photo_url: string | null
  /** 카드용 축소 이미지. 구버전 서버에서는 없으므로 원본으로 폴백한다. */
  profile_photo_thumbnail_url?: string | null
  /** 화질 변형 {이름: URL}. 서버가 안 주면 없다. */
  variants?: Record<string, string>
  tags?: string[]
  /** 이 회원과의 관계 단계. 서버가 실을 때만 온다(0은 "아직 없음"과 구분 못 하므로 무시). */
  stage?: number | null
  /** 통화 가능 여부. 없으면 true (iOS ExploreAPI 기본값). */
  call_enabled?: boolean | null
}

export interface ExploreResponse {
  characters: ExploreCharacter[]
  next_cursor: string | null
}

/* ----------------------------- character ---------------------------- */

/**
 * CharacterProfileAPI.StageIntroPage — 통화에 들어가기 전 넘겨 읽는 소개 한 장.
 * 서버가 장 단위로 내려준다(문구만 고치는 일이 앱 배포를 기다리지 않게). 비어 있으면 `story` 로 떨어진다.
 */
export interface StageIntroPage {
  page: number
  title: string
  /** 제목 아래 한 줄. 없는 장이 더 많다. */
  body?: string | null
  /** 이 장에 깔 사진. c81d6ec 이후 웹·iOS 모두 읽지 않는다 — 배경은 시트가 영상 한 벌만 깐다. 서버 계약이라 필드는 남긴다. */
  image?: string | null
}

/**
 * CharacterProfileAPI.StageIntroPanel — 웹툰 인트로의 패널 한 칸(독백·사진·전환).
 * 앱은 순서대로 그리는 렌더러다 — **모르는 `type` 은 조용히 건너뛴다**. 서버가 종류를
 * 늘려도(예: VIDEO) 구버전 앱이 깨지지 않게 하는 계약이라, 여기서 좁은 유니언으로 막지 않는다.
 */
export interface StageIntroChoice {
  id: string
  text: string
  response: string
  response_type?: string
}

export interface StageIntroPresentation {
  title: string
  subtitle: string
  relationship: string
  place: string
  time: string
  prologue_panel_nos: number[]
  /** "photo_chat" 이면 사진 채팅 화면(docs/specs/2026-10-05-stage-photo-chat.md). 없거나 모르는 값이면 기존 화면. */
  layout?: 'photo_chat' | (string & {}) | null
  /** photo_chat 마지막에 그녀가 처음 건네는 한마디. 없으면 건너뛴다. */
  ending_line?: string | null
  /** photo_chat 연출 속도(ms). 명세의 기본값을 키별로 덮는다 — 모르는 키는 무시. */
  timing?: Record<string, number> | null
}

export interface StageIntroPanel {
  no: number
  /** MONOLOGUE(속마음 말풍선) · PHOTO(사진+캡션) · TRANSITION(전환 라인). 늘어날 수 있다. */
  type: string
  /** 독백·전환의 본문, 사진의 캡션. 줄바꿈 `\n` 포함. */
  text?: string | null
  image?: string | null
  presentation?: StageIntroPresentation | null
  choices?: StageIntroChoice[] | null
  label?: string | null
  action_text?: string | null
  /**
   * PHOTO 에만 온다 — 이 사진이 그녀의 카톡 프로필 사진이라는 표시(docs/specs/2026-10-14-stage-intro-tuning.md §3).
   * 있으면 photo_chat 채팅방에서 프로필 원형을 눌러 크게 보는 장면이 되고, 장면 사진 목록에는 들어가지 않는다.
   */
  profile?: StageIntroProfile | null
}

export interface StageIntroProfile {
  name: string
  status?: string | null
}

/** CharacterProfileAPI.CallStageOption — 서버가 내려주는 스테이지 카드 한 장. */
export interface CallStageOption {
  index: number
  label: string | null
  /** "relationship"(1..3) | "bonus"(4+). 없으면 relationship 으로 읽는다. */
  kind?: string | null
  unlocked?: boolean | null
  preview_url?: string | null
  photo_url?: string | null
  story?: string | null
  // `opening`/`opening_audio` 는 더 이상 읽지 않는다 — 첫 마디는 텍스트·소리 모두 대화 스트림
  // (`opening:stream` 의 output_ready) 으로 온다. 구버전 서버가 내려줘도 무시한다.
  /** 넘겨 읽는 소개. 비어 있으면 `story` 로 떨어진다(구버전 서버는 키 자체가 없다). */
  intro?: StageIntroPage[] | null
  /** 웹툰 인트로(독백+사진). 있으면 `intro` 대신 이걸 그린다 — 서버가 채우는 순간 전환된다. */
  intro_panels?: StageIntroPanel[] | null
}

/** 가까워지며 알게 되는 TMI 한 줄. 잠긴 줄은 `text` 없이 자리만 온다. */
export interface ProfileTmiItem {
  text?: string | null
  /** 이 단계에 닿아야 열린다(0=처음부터). */
  reveal_stage?: number
  locked?: boolean
}

/** CharacterProfileAPI.CharacterProfileDetail */
export interface CharacterProfileDetail {
  id: number
  name: string | null
  handle: string | null
  gender: string | null
  age: string | null
  job: string | null
  height: string | null
  description: string | null
  hobby: string | null
  likes: string | null
  tmi: string | null
  // 프로필 카드 항목. 구버전 서버는 키 자체가 없다.
  mbti?: string | null
  favorite_foods?: string | null
  favorite_drink?: string | null
  dislikes?: string | null
  ideal_date?: string | null
  everyday_habit?: string | null
  /** 단계별로 열리는 TMI. 비어 있으면 `tmi` 한 줄로 떨어진다. */
  tmi_items?: ProfileTmiItem[]
  /** 이 응답의 신상·만남 전 이야기를 고른 콘텐츠 언어. */
  content_locale?: string
  gallery_count?: number
  is_following?: boolean | null
  profile_photo_url: string | null
  profile_video_url: string | null
  /** 관계 단계별 미리보기 영상(ADR-0016). 키는 "1"·"2"·"3". */
  stage_preview_urls?: Record<string, string>
  stage?: number
  /** 이 캐릭터가 실제 제공하는 스테이지 번호 목록. 없으면 1..3 으로 읽는다. */
  available_stages?: number[]
  /** 스테이지 카드 상세(사진·스토리·잠금). 없으면 로컬 폴백으로 그린다. */
  stages?: CallStageOption[]
  /** 통화 가능 여부. 없으면 true (iOS CharacterProfileAPI 기본값). */
  call_enabled?: boolean | null
  /**
   * 이 캐릭터와 통화할 수 있는 콘텐츠 언어(목소리와 대화 콘텐츠가 다 있는 언어). 지금 언어가 없으면
   * 통화 시작이 409 `VOICE_LANGUAGE_NOT_AVAILABLE` 이라 연결 전에 같은 안내를 띄운다.
   * null·없음이면 언어로 막지 않는다(구버전 서버 포함).
   */
  call_locales?: string[] | null
}

/* ------------------------------ gallery ----------------------------- */

/** GalleryAPI.GalleryPost */
export interface GalleryPost {
  id: number
  /** "ALL"(기본) | "ADULT" — 항목 단위 등급. 웹에서 인증 전 흐림 처리한다. */
  audience_rating?: string
  caption: string | null
  media_urls?: string[]
  /** media_urls 와 같은 순서의 "image" | "video". 없으면 전부 이미지. */
  media_types?: string[]
  thumb_urls?: string[]
  like_count?: number
  liked?: boolean
  created_at?: string | null
  /** 서버에 아직 없는 필드. 없으면 전체 공개로 읽는다(잠긴 탭에 가두지 않는다). */
  visibility?: 'public' | 'girlfriend'
  /** 유료 콘텐츠인가. 사야 열린다(크레딧). */
  is_paid?: boolean
  /** 유료인데 아직 안 샀다. 원본 주소는 비어 오고 미리보기는 흐린 사본이다. */
  locked?: boolean
  /** 살 때 쓰는 상품. 없으면 지금은 살 수 없다. */
  product_id?: number | null
  /** 서버가 가격을 바꿨으면 구매가 409 로 막힌다 — 본 가격 그대로 사게 한다. */
  price_version?: number | null
  unlock_cost?: number | null
}

export interface GalleryListResponse {
  items: GalleryPost[]
  next_cursor: string | null
}

/* ------------------------------ shorts ------------------------------ */

/** ShortsAPI.ShortsFeedItem */
export interface ShortsFeedItem {
  id: number
  /** "ALL"(기본) | "ADULT" — 항목 단위 등급. 웹에서 인증 전 흐림 처리한다. */
  audience_rating?: string
  character_id?: number
  character_name: string | null
  handle: string | null
  profile_photo_url: string | null
  caption: string | null
  sound: string | null
  video_url: string | null
  thumbnail_url: string | null
  variants?: Record<string, string>
  like_count?: number
  comment_count?: number
  liked?: boolean
  created_at?: string | null
  /** "video"(기본) | "image" — 사진 쇼츠는 재생기 대신 그림으로 그린다. */
  media_type?: string | null
  /** 원본 크기. 격자 칸 비율에 쓴다. 서버가 모르면 세로(9:16)로 본다. */
  width?: number | null
  height?: number | null
  /** 유료 콘텐츠인가. 사야 열린다(크레딧). */
  is_paid?: boolean
  /** 유료인데 아직 안 샀다. 원본 주소는 비어 오고 미리보기는 흐린 사본이다. */
  locked?: boolean
  /** 살 때 쓰는 상품. 없으면 지금은 살 수 없다. */
  product_id?: number | null
  /** 서버가 가격을 바꿨으면 구매가 409 로 막힌다 — 본 가격 그대로 사게 한다. */
  price_version?: number | null
  unlock_cost?: number | null
}

export interface ShortsListResponse {
  shorts: ShortsFeedItem[]
  next_cursor: string | null
  /** 게스트에게 목록을 잘라 준 경우 true. */
  guest_limited?: boolean | null
}

/* ------------------------------ follow ------------------------------ */

/** FollowAPI.Row */
export interface FollowRow {
  id: number
  name: string | null
  handle: string | null
  description: string | null
  profile_photo_url: string | null
  stage: number
}

export interface FollowListResponse {
  characters: FollowRow[]
}

/* ------------------------------ member ------------------------------ */

/** MemberAPI.MemberMe */
export interface MemberMe {
  id: number
  email: string | null
  nickname: string | null
  /** "yyyy-MM-dd". 가입 프로필에서 받는다. */
  birth_date?: string | null
  /** "female" | "male" | "other" 등 서버 문자열 그대로. */
  gender?: string | null
  preferred_locale?: 'ko-KR' | 'en-US' | 'ja-JP' | 'hi-IN' | 'es-ES' | null
  content_locale?: import('../i18n/contentLocale').ContentLocale
  credit_balance: number
  following_count: number
}

/** MemberAPI.updateProfile 요청 본문. 빈 필드는 보내지 않는다. */
export interface MemberProfileUpdate {
  nickname?: string
  birth_date?: string
  gender?: string
}

export interface MemberPreferencesUpdate {
  preferred_locale: 'ko-KR' | 'en-US' | 'ja-JP' | 'hi-IN' | 'es-ES'
}

/* ------------------------------- likes ------------------------------ */

/** LikesAPI.LikedShort */
export interface LikedShort {
  id: number
  character_id: number
  character_name: string | null
  caption: string | null
  thumb_url: string | null
}

/** LikesAPI.LikedGalleryMedia */
export interface LikedGalleryMedia {
  gallery_id: number
  character_id: number
  is_video: boolean
  thumb_url: string | null
  url: string | null
}

/* --------------------------- conversation --------------------------- */

/**
 * ConversationAPI.ChatPhoto — locked 면 url 은 null 이다(원본 주소는 서버가 주지 않는다).
 * 대신 서버가 만든 흐린 사본이 preview_url 로 온다. 사본이 없으면 그것도 null.
 */
export interface ChatPhoto {
  message_id: number
  photo_id: number
  url: string | null
  preview_url?: string | null
  title: string | null
  locked: boolean
  unlock_cost: number | null
}

/** POST /api/v1/characters/{id}/photos/{photo_id}/unlock — 해금한 사진의 원본 주소. */
export interface ChatPhotoUnlockResponse {
  photo_id: number
  already_unlocked: boolean
  spent_credit: number
  balance: number
  url: string | null
}

/** ConversationAPI.ReplyItem */
export interface ReplyItem {
  message_id: number
  reply: string
}

/** ConversationAPI.PlaybackClip — 레거시 재생 계획. 지금 엔진은 쓰지 않는다. */
export interface PlaybackClip {
  clip_key: string
  url: string | null
  reverse_url: string | null
  title: string | null
  mood: string | null
  mood_from: string | null
}

/** ConversationAPI.PlaybackPlan */
export interface PlaybackPlan {
  mood: string
  reaction: PlaybackClip | null
  speaking: PlaybackClip | null
  followup: PlaybackClip | null
}

/** ConversationAPI.SendMessageResponse */
export interface SendMessageResponse {
  replies: ReplyItem[]
  room_id: number
  model: string
  playback: PlaybackPlan | null
  photo: ChatPhoto | null
  /** 캐릭터 음성 mp3. WebRTC 회선이 열려 있으면 서버가 만들지 않아 빈 값이다. */
  audio_url: string | null
}

/** ConversationAPI.ConversationRow */
export interface ConversationRow {
  character_id: number
  character_name: string | null
  handle: string | null
  preview: string | null
  last_message_at: string | null
  urgent: boolean
  profile_photo_url: string | null
  /** 이 회원과 이 캐릭터의 관계 단계(0..3). 서버가 유일한 출처다. */
  stage: number
  /** 정산·포기 전인 열린 통화(api-svc 3ba5ad4). 있으면 그 판은 이어서 할 수 있다. 남은 턴은 `GET /calls/{id}`. */
  active_call?: ActiveCallSummary | null
}

export interface ActiveCallSummary {
  call_id: number
  mission_stage: number | null
  started_at: string | null
}

export interface ConversationListResponse {
  conversations: ConversationRow[]
}

/** ConversationAPI.ConversationMessage */
export interface ConversationMessage {
  id: number
  role: string | null
  message_type: string | null
  content: string | null
  call_id: number | null
  created_at: string | null
  /** message_type === "photo" 인 행에만 채워진다. */
  photo: ChatPhoto | null
}

export interface ConversationMessagesResponse {
  messages: ConversationMessage[]
  next_cursor: string | null
}

/* -------------------------------- call ------------------------------ */

/** CallClipsAPI.CallClip */
export interface CallClip {
  clip_key: string
  url: string
  reverse_url: string | null
  title: string | null
  description: string | null
  mood: string | null
  triggers?: string[]
  mood_from: string | null
  lipsync_manifest_url: string | null
}

/** CallClipsAPI.CallClips — idle 만 무드별 dict(ADR-0014: good/bad). */
export interface CallClips {
  character_id: number
  /** 서버가 실제로 고른 단계. 요청값과 다르면 그 단계 세트가 없다는 뜻이다. */
  stage: number
  idle: Record<string, CallClip[]>
  speaking: CallClip[]
  reaction: CallClip[]
  followup: CallClip[]
}

/** CallActionAPI.CallAction */
export interface CallAction {
  id: number
  label: string
  icon: string | null
  description: string | null
  url: string
  /** 서버가 특별 행동의 구역을 지정하면 클라이언트 추론보다 우선한다. */
  category?: string | null
  /** DB 정본 이름. category는 구 클라이언트 호환 alias다. */
  action_category?: string | null
  access_tier?: 'free' | 'paid' | null
  audience_rating?: 'ALL' | 'ADULT' | null
  /** 단계별 파일 URL에는 s2__ 같은 접두사가 붙을 수 있어 원본 키를 별도로 받는다. */
  clip_key?: string | null
  asset_ref?: string | null
  locked?: boolean
  lock_reason?:
    | 'identity_verification_required'
    | 'adult_required'
    | 'purchase_required'
    | 'platform_restricted'
    // 해외 접속(2026-10-07): 18세 이상 자기 신고 필요 · 이 지역에서는 불가.
    | 'self_declaration_required'
    | 'region_restricted'
    // 여자친구 전에는 특별행동이 전부 잠긴다(2026-10-21). 원본 주소는 오지 않는다.
    | 'girlfriend_required'
    | null
  owned?: boolean
  credit_price?: number | null
}

export interface CallActionPurchase {
  entitlement_id: number
  asset_ref: string
  credit_price: number
  spent_paid_credit: number
  spent_free_credit: number
  balance: number
  paid_credit: number
  free_credit: number
  already_purchased: boolean
  url: string
  locked: false
  owned: true
}

export interface CallActionsResponse {
  character_id: number
  actions: CallAction[]
  count: number
  /** 서버 관계 단계로 판정한 여자친구 여부(2026-10-21). 옛 서버는 보내지 않는다. */
  girlfriend?: boolean
  /** "girlfriend_required" 면 시트 전체가 잠겼다. */
  locked_reason?: 'girlfriend_required' | null
}

/** 특별행동 목록 + 시트 전체 잠금. */
export interface CallActionList {
  actions: CallAction[]
  girlfriend: boolean | null
  lockedReason: string | null
}

/**
 * 여자친구 통화 이용권(2026-10-21 계약). 1분씩 앞으로 산다 — `billed_until` 이 지나기 전에 tick.
 * 여자친구 통화가 아니면 통화 시작 응답의 billing 은 null.
 */
export interface CallBillingPayload {
  per_minute: number
  billed_until: string | null
  billed_minutes: number
}

/** POST /api/v1/calls/{id}/tick 200 */
export interface CallTickResponse extends CallBillingPayload {
  credit_balance?: number | null
}

/** CallSessionAPI.Session */
export interface CallStartResponse {
  call_id: number
  mission_stage: number | null
  /**
   * 나갔던 지난 통화로 돌아왔고 그 판에 내 발화가 있다(이어하기, api-svc 3ba5ad4).
   * 참이면 첫 마디를 다시 청하지 않고(서버도 409 OPENING_ALREADY_PLAYED 로 막는다)
   * `GET /calls/{id}` 의 전사를 깐 뒤 입력부터 잇는다. 첫 마디만 듣고 나간 판은 false 다.
   */
  resumed?: boolean
  /** 여자친구 통화의 분 단위 과금. 아니면 null(옛 서버는 필드가 없다). */
  billing?: CallBillingPayload | null
}

/** chat-svc run 전사 한 줄. turn 0 은 캐릭터 첫 마디다. */
export interface CallSessionMessage {
  turn_no: number
  role: 'user' | 'character'
  text: string
}

/** 통화에 묶인 chat-svc run 의 현재 스냅샷. */
export interface CallSession {
  /** ACTIVE | RESOLVING | COMPLETED | ABANDONED (chat-svc 원문) */
  run_status: string
  turns_used: number | null
  /** 0 이면 발화는 못 받고 정산(/end)만 남았다. FREE_CHAT 은 null. */
  turns_remaining: number | null
  turn_limit: number | null
  messages: CallSessionMessage[]
  /** 이 판의 호감도. 이어하기 화면이 게이지를 0 이 아니라 지금 점수로 그린다. 공략도가 없는 판은 null. */
  affinity?: CallSessionAffinity | null
}

/** run 스냅샷의 호감도. 턴 스트림 `assessment_ready.affinity` 와 같은 원장에서 온다. */
export interface CallSessionAffinity {
  score: number
  target: number
  last_turn_no: number | null
  last_turn_total: number | null
  top_category: string | null
}

/** GET /api/v1/calls/{id}. run 이 없거나 chat-svc 를 못 읽으면 session 은 null. */
export interface CallDetailResponse {
  call_id: number
  status: string
  mission_stage: number | null
  session: CallSession | null
}

/** CallSessionAPI.Outcome */
export interface CallEndResponse {
  mission_stage: number | null
  mission_cleared: boolean | null
  /** 종료 후 이 캐릭터와의 현재 단계(0..3). */
  stage: number | null
  /** 서버가 렌더한 결과 영상. 없으면 번들 성공/실패 mp4 로 폴백. */
  result_video_url?: string | null
  /** 결과 카드에 덧붙는 마지막 대사. */
  final_dialogue?: string | null
  reason_codes?: string[] | null
}

/** FollowupClipAPI.Clip */
export interface FollowupClip {
  clip_key: string
  url: string
  title: string | null
}

/** FollowupClipAPI.Pick — kind: "emotion" | "speaking" */
export interface FollowupPick {
  clip: FollowupClip | null
  kind: string
  mood: string | null
}

/* ----------------------------- gateway ------------------------------ */

export interface GatewayIceServer {
  urls: string
  username?: string | null
  credential?: string | null
}

/** RtcVoiceSession.GatewayConfig */
export interface GatewayConfig {
  ice_servers: GatewayIceServer[]
  force_relay: boolean
  instance_url?: string | null
}

export interface GatewaySessionAnswer {
  sdp: string
  type?: string
  session_id: string
  instance_url?: string
}

/** POST /api/v1/products/{id}/purchase */
export interface ProductPurchaseResponse {
  purchase_id: number
  product_id: number
  status: string
  credit_price: number
  balance: number
  unlocked_shorts_ids: number[]
}
