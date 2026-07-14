# dokilabs 디자인 시스템 (iOS → Android 이식용 스펙)

이 문서는 **SwiftUI(iOS) 구현을 진실의 원천**으로 삼아, Android(Jetpack Compose 권장)에서
최대한 동일한 화면을 만들기 위한 **디자인 토큰 + 컴포넌트 규격**을 정리한 것이다.

- 값의 원본: `frontend/IOS/dokilabs/Theme/AppTheme.swift`, 각 `Views/*.swift`
- 폰트 크기·간격·모서리 값은 **pt(=Android dp 로 1:1 매핑)** 단위다. (iOS pt ≈ Android dp)
- 색상은 sRGB. hex 병기.

---

## 1. 디자인 토큰

### 1.1 색상 (AppTheme.swift)

| 토큰 | HEX | 용도 | Compose |
|---|---|---|---|
| `background` | `#F8F9FB` | 앱 기본 배경 | `Color(0xFFF8F9FB)` |
| `surface` | `#FFFFFF` | 카드/시트/바 표면 | `Color.White` |
| `primaryText` | `#07080A` | 본문/제목 텍스트, 강조 채움 | `Color(0xFF07080A)` |
| `secondaryText` | `#7C8590` | 보조 텍스트, 아이콘 비활성 | `Color(0xFF7C8590)` |
| `border` | `#E8EDF0` | 카드/버튼 테두리, 구분선 | `Color(0xFFE8EDF0)` |
| `mutedFill` | `#F7F8FA` | 아이콘 배경, 입력 필드 채움 | `Color(0xFFF7F8FA)` |
| `accentBlue` | `#2478FF` | 내 채팅 버블, 전송 버튼 | `Color(0xFF2478FF)` |
| `callGreen` | `#33A885` | 통화 CTA, 통화중 메시지 | `Color(0xFF33A885)` |
| `callGreenDark` | `#268A6E` | 통화 CTA 그라데이션 끝 | `Color(0xFF268A6E)` |
| `callViolet` | `#8566F0` | 통화 배너 그라데이션 시작 | `Color(0xFF8566F0)` |
| `callVioletDark` | `#6B52D1` | 통화 배너 그라데이션 끝 | `Color(0xFF6B52D1)` |
| `urgentRed` | `#6B1213` | 로그아웃 등 파괴적 액션 텍스트 | `Color(0xFF6B1213)` |
| `hangUpRed` | `#FF3B30` | 통화 종료 버튼 | `Color(0xFFFF3B30)` |
| 카카오 옐로우 | `#FEE500` | 카카오 로그인 버튼 | `Color(0xFFFEE500)` |
| 좋아요 핑크 | 시스템 `.pink` ≈ `#FF2D55` | 하트/좋아요 | `Color(0xFFFF2D55)` |

**다크/온-이미지 표면**: 이미지·영상 위 요소는 반투명 흑/백을 쓴다.
- 어두운 칩/버튼 배경: `black @ 0.30~0.35`
- 밝은 테두리: `white @ 0.2~0.7`
- 텍스트: `white`, 보조는 `white @ 0.6~0.85`

### 1.2 타이포그래피

iOS는 시스템 폰트(**SF Pro**)를 쓴다. `Font.app(size, weight)` = `.system(size:weight:)`.
→ **Android 매핑**: 기본 시스템 폰트(**Roboto**) 또는 Pretendard 같은 한글 친화 폰트. 크기(sp)·weight 동일.

| weight (iOS) | Compose FontWeight |
|---|---|
| `.regular` | `Normal (400)` |
| `.medium` | `Medium (500)` |
| `.semibold` | `SemiBold (600)` |
| `.bold` | `Bold (700)` |

**실제 사용 스케일** (자주 쓰는 값):

| 크기(pt/sp) | weight | 쓰임 |
|---|---|---|
| 40 | bold | 로그인 브랜드 로고 |
| 26~28 | bold | 화면 타이틀(통화), 스와이프 이름 |
| 22 | bold | 프로필 이름, 플랜 화면 헤드라인 |
| 18 | bold | 섹션 강조(게시글 헤더 등) |
| 15~16 | bold/semibold | 섹션 제목, 주요 버튼 라벨 |
| 14 | regular/semibold | 본문, 채팅 텍스트, 메뉴 |
| 13 | regular/semibold | 보조 버튼, 태그라인 |
| 11~12 | medium/semibold | 캡션, 배지, 하단바 라벨 |
| 8 | semibold | 하단바 탭 라벨 |

트래킹(자간): 기본 0. "게시글" 헤더만 `tracking 1.5`.

### 1.3 간격 / 레이아웃

- **화면 좌우 패딩**: 기본 `20` (리스트/설정), 카드 내부 `16~18`.
- **요소 간 세로 간격**: 섹션 `16~24`, 카드 내 `10~14`, 인접 요소 `8~12`.
- **버튼 아이콘-텍스트 간격**: `6~10`.
- 안전영역(SafeArea): iOS는 상단 노치/다이내믹 아일랜드, 하단 홈 인디케이터 존중.
  Android는 `WindowInsets`(statusBars/navigationBars)로 대응. 몰입 화면(숏츠/탐색/통화/로그인)은
  **상단까지 꽉 채움**(iOS `ignoresSafeArea(.top)`) → Android는 edge-to-edge + 콘텐츠에 top inset 패딩.

### 1.4 모서리 반경 (Corner Radius)

| 값(dp) | 쓰임 |
|---|---|
| Capsule(=높이/2) | 버튼(로그인/CTA/필터/칩), 아바타 원 |
| 26 | 프로필 플립 카드, 통화중 큰 요소 |
| 20 | 플랜 카드 |
| 18 | 카드(설정 크레딧/팔로잉), 멤버십 배너, 채팅 버블 |
| 16 | 리스트 로우 카드, 설정 메뉴 행, 충전 시트 카드 |
| 12 | 숏츠 썸네일, 하단바 아이콘 pill(내부) |
| 10 | 하단바 활성 아이콘 배경 |

### 1.5 그림자 / 엘리베이션

iOS 그림자 → Android는 `Modifier.shadow(elevation, shape)` 또는 커스텀. 대략 매핑:

| iOS shadow | 용도 | Android 근사 |
|---|---|---|
| `black 0.07, radius 10, y 4` | 하단바, 카드 | elevation 3~4dp |
| `callGreen 0.28, radius 12, y 4` | 통화 CTA | 컬러 그림자(ambient tint) 또는 elevation 6 + 톤 |
| `black 0.3~0.45, radius 8~12` | 온-이미지 아이콘/텍스트 가독성 | 반투명 배경 + 소프트 섀도우 |
| `pink 0.5, radius 8` | 날아가는 하트 | 생략 가능 |

### 1.6 그라데이션

- **통화 CTA(`callButtonGradient`)**: `#33A885 → #268A6E`, topLeading→bottomTrailing.
- **통화 배너(`callBannerGradient`)**: `#8566F0 → #6B52D1`, topLeading→bottomTrailing.
- **멤버십 배너**: `hsl` 보라 `Color(hue0.78,sat0.62,bri0.72) → Color(hue0.62,sat0.7,bri0.62)`.
- **온-이미지 하단 가독성 오버레이**: 세로 LinearGradient `clear → black 0.55~0.94`.
- **하트 버스트**: `#FF73A3 → #F32160` 계열 세로.

---

## 2. 공통 컴포넌트 스펙

### 2.1 버튼

**Primary CTA (영상통화하기)** — `ProfileView`
- 높이 `52`, Capsule, 배경 `callButtonGradient`, 텍스트 white 16 bold, 아이콘 `video.fill`.
- 테두리 `white 0.25, 1`, 그림자 `callGreen 0.28`.

**소셜 로그인 버튼** — `LoginView`
- 높이 `54`, Capsule, 풀폭. 아이콘 17 semibold + 라벨 15 semibold, 간격 10.
- 카카오: 배경 `#FEE500`, 텍스트 `black 0.85`.
- Google: 배경 white, 텍스트 `black 0.8`.
- Apple: 배경 black, 텍스트 white, 테두리 `white 0.3, 1`.

**보조/컴팩트 버튼(채팅하기 등)**
- 높이 `32~40`, Capsule, 배경 `mutedFill` 또는 `white 0.12~0.2`(온이미지), 텍스트 11~14 semibold.

**아이콘 원형 버튼(하트/채팅/뒤로/자막/마이크)**
- 지름 `44~54`, Circle. 온-이미지: 배경 `black 0.3~0.35` + 테두리 `white 0.5~0.7`.
- 하트(팔로우): 기본 지름 54, 활성 시 핑크 채움 + 핑크 테두리/그림자.
- 통화 종료: 지름 44~64, 배경 `hangUpRed`, 아이콘 `phone.down.fill`.

**필터/세그먼트(전체/팔로잉)** — `ShortsView`
- 캡슐 트랙 배경 `black 0.35`, 내부 패딩 4. 각 탭 높이 32, 좌우 패딩 14.
- 선택: 배경 `white 0.25` Capsule, 텍스트 white / 비선택 `white 0.6`. 13 semibold.

### 2.2 하단 네비게이션 바 — `SharedComponents.CustomBottomBar`
- 4탭: 탐색 / 숏츠 / 통화 / MY. 아이콘 위, 라벨(8 semibold) 아래, 세로 간격 3.
- 아이콘 프레임 `34×26`, 활성 시 배경 `RoundedRect(10)` (탐색/숏츠/MY=primaryText, 통화=callGreen), 아이콘 white / 비활성 secondaryText.
- 바 컨테이너: 배경 surface, 모서리 `18`, 테두리 `border 1`, 내부 패딩 h8·v5, 그림자 `black 0.07 r10 y4`.
- 바깥 패딩: h16, top6/bottom6, 배경 background.
- **아이콘 매핑**: 탐색=compass/explore, 숏츠=play_rectangle, 통화=videocam, MY=person.
- **숨김 조건**: 몰입/상세 화면(탐색·숏츠플레이어·통화·프로필·채팅방·플랜 등)에서는 바 미표시.

### 2.3 카드 / 리스트 로우
- 표준 카드: 배경 surface, 모서리 16~18, 테두리 `border 1`, 내부 패딩 16~18.
- 리스트 로우(설정 메뉴): 좌측 원형 아이콘(40, 배경 mutedFill) + 제목14 semibold/부제12 + 우측 chevron(12).

### 2.4 아바타
- 원형. 크기: 하단바/리스트 32~40, 팔로잉/추천 64, 프로필 헤더 72.
- 테두리 `white 0.6, 2~2.5`(온이미지) 또는 `primaryText 0.12, 2`.
- 온라인 점: 지름 12~13 초록, 배경색 테두리 2.

### 2.5 채팅 버블 + 통화 구분선 — `ChatViews.ChatRoomView`
- 버블 모서리 `18`, 패딩 h14·v10, 최대폭 260.
- 내 메시지: 우측 정렬, 배경 `accentBlue`, 텍스트 white.
- 상대 메시지: 좌측(아바타32), 배경 surface + 테두리 `border 1`, 텍스트 primaryText.
- **통화중 메시지(식별)**: 상단에 `video.fill + "영상통화"`(callGreen 9 bold) 라벨,
  버블은 내=`callGreen`, 상대=`callGreen 0.14` + 테두리 `callGreen 0.35`.
- **통화 시작/종료 구분선**: `─── 📞 23:45 통화 종료 ───` (가운데 정렬, 양옆 1px border 라인, 텍스트 secondaryText 11 semibold, 아이콘 `phone.fill` 9).

### 2.6 하트 버스트 애니메이션 — `SharedComponents.HeartBurstEffect`
- 트리거(좋아요/더블탭) 시 **① 중앙 큰 하트**가 팝인 → 우상단으로 비행하며 페이드아웃(keyframe: scale 0.2→1.25→0.35, offset 0→(+220,−380), opacity 1→0, ~0.9s),
  **② 작은 하트 8~11개**가 하단우측에서 위로 흩날림(각자 랜덤 크기/회전/궤적, easeOut ~0.9~1.5s).
- Android: `Animatable`/`AnimationSpec`(keyframes)로 동일 구현. 아이콘 `favorite`(filled).
- ⚠️ **진입 시 자동재생 금지** — 실제 좋아요 때만 생성.

---

## 3. 아이콘 매핑 (SF Symbols → Material Symbols)

| 화면 요소 | SF Symbol | Material Symbol |
|---|---|---|
| 뒤로가기 | `chevron.left` | `arrow_back_ios` / `chevron_left` |
| 하트/좋아요 | `heart` / `heart.fill` | `favorite_border` / `favorite` |
| 영상통화 | `video.fill` | `videocam` |
| 채팅 | `message.fill` | `chat_bubble` |
| 통화 종료 | `phone.down.fill` | `call_end` |
| 마이크 | `mic` / `mic.fill` | `mic_none` / `mic` |
| 자막 | `captions.bubble(.fill)` | `closed_caption` |
| 소리/음소거 | `speaker.wave.2.fill` / `speaker.slash.fill` | `volume_up` / `volume_off` |
| 재생 | `play.fill` / `play.rectangle.fill` | `play_arrow` / `smart_display` |
| 프로필 | `person.fill` / `person.text.rectangle.fill` | `person` / `badge` |
| 크레딧/번개 | `bolt.fill` | `bolt` |
| 멤버십 | `crown.fill` | `workspace_premium` |
| 설정 | `gearshape` | `settings` |
| 그리드(게시글) | `square.grid.2x2.fill` | `grid_view` |
| 추천/반짝 | `sparkles` | `auto_awesome` |
| 새로고침/뒤집기 | `arrow.trianglehead.2.clockwise.rotate.90` | `flip_camera_android` / `autorenew` |
| 검색 | `magnifyingglass` | `search` |

---

## 4. 화면별 노트

- **로그인**: 캐릭터 이미지 풀블리드 + 하단 그라데이션, 브랜드(40 bold)+태그라인, 소셜버튼 3(카카오/구글/애플)+게스트+약관.
- **탐색(스와이프)**: 상단까지 사진 꽉 참, 좌상단 뒤로가기 원형, 하단바 없음. 이름(28)+영상통화 CTA+채팅/프로필 보조.
- **숏츠**: 세로 페이징 풀스크린, 상단 필터(전체/팔로잉), 우측 아이콘(좋아요→소리→통화 CTA), 좌하단 프로필+캡션.
- **통화(목록)**: 타이틀 "통화"(26 bold)+부제, 수신 배너(보라 그라데이션), 최근 대화 리스트.
- **채팅방**: 헤더(아바타+이름+영상통화 캡슐+⋯), 메시지(버블/통화구분선/통화메시지), 하단 입력+빠른요청칩.
- **영상통화**: 풀스크린 영상, 상단(뒤로/이름/통화종료), 하단 입력바 좌측에 자막·마이크, 마이크=말하기 시작/끝 표시("말하는 중").
- **프로필**: 패럴랙스 커버, 아바타72+하트/채팅 아이콘, 이름22, "프로필 소개" 버튼(→3D 플립카드 345×560), 영상통화 CTA, 게시글 그리드(살짝 프리뷰).
- **MY**: 헤더(아바타+이름+크레딧 칩+설정), 멤버십 배너, 좋아요한 캐릭터(가로+전체보기), 좋아요한 숏츠(가로 9:16+전체보기), 메뉴(무료크레딧/결제내역/고객문의).
- **플랜**: 무료/라이트/프리미엄 카드(선택 라디오, 배지, `⚡매일 N` 칩, 체크 혜택), 하단 CTA.

---

## 5. Android(Compose) 이식 가이드

- **색/타이포**: 위 토큰을 `Color`/`Typography`로 정의(디자인 토큰 파일 1개). 한글 폰트는 Pretendard 권장.
- **Capsule** = `RoundedCornerShape(percent = 50)` 또는 `CircleShape`(정사각/원).
- **그림자**: `Modifier.shadow(elevation, shape, ambientColor/spotColor)`. 컬러 섀도우는 spotColor로.
- **그라데이션**: `Brush.linearGradient(colors, start=TopLeft, end=BottomRight)`.
- **Safe area / edge-to-edge**: `enableEdgeToEdge()` + `WindowInsets.statusBars/navigationBars` padding.
  몰입 화면은 배경만 edge-to-edge, 컨트롤은 inset 패딩.
- **애니메이션**: 하트 버스트=`Animatable`+keyframes, 플립=`graphicsLayer{ rotationY }`,
  숏츠 페이징=`VerticalPager`, symbolEffect(bounce)=간단한 scale 스프링.
- **네비게이션**: iOS는 단일 `screen` enum 상태 머신(`ContentView`). Android는 Navigation-Compose 또는 동일하게 상태 기반.
- **소셜 로그인**: 카카오=Kakao Android SDK, 구글=Credential Manager, 애플=서버 OIDC. 백엔드 엔드포인트(`/api/v1/auth/{provider}`)는 공용.

---

## 6. 한계 / 주의

- 이 문서는 **값의 스냅샷**이다. SwiftUI 코드가 바뀌면 여기도 갱신해야 파리티 유지.
- 시스템 폰트가 iOS(SF Pro) ↔ Android(Roboto)로 달라 **자간/줄바꿈이 미세하게** 다를 수 있음 → 동일 폰트(Pretendard 등) 쓰면 최소화.
- SF Symbol과 Material Symbol은 형태가 100% 같지 않음 → 핵심 아이콘은 커스텀 벡터로 맞추면 파리티↑.
- 애니메이션 타이밍/이징은 근사치. 필요 시 각 View 파일의 duration/keyframe 값을 직접 참조.
