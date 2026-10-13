# 모닝콜 요일 선택 · 수신 화면 배경 · 계속 진동 (iOS·Android)

## 무엇을 바꿨나

모닝콜 시트에 반복 요일과 수신 화면 배경을 넣고, 울리는 동안 계속 진동하게 했다.
커밋은 `feat/morning-call-weekdays-bg-vibration` 브랜치의 기능 커밋을 본다.

## 왜

- **요일**: 서버(api-svc)는 처음부터 `weekdays`(0=월…6=일)와 `weekdays_mask` 를 받고
  다음 발송 시각도 요일로 계산한다(`app/services/morning_call/timing.py`). 앱만
  `[0..6]` 을 고정으로 보내고 있었다. 그래서 **서버·마이그레이션 변경 없이** 앱에서 고르게만 했다.
- **배경**: 앨범 사진을 기기에만 저장한다. 개인 사진을 서버로 올리지 않고, 배경은 그
  폰에서 울릴 때만 쓰이기 때문. 회원 id 별 폴더에 둬서 계정을 바꾸면 남의 사진이 안 보인다.
  - iOS: `Application Support/morningCallBackgrounds/<member>/<character>.jpg`
  - Android: `filesDir/morning_call_backgrounds/<jwt sub>/<character>.jpg`
- **진동**
  - Android: 알림에 `FLAG_INSISTENT` + 반복 패턴(0.8초 진동/0.6초 쉼). 열거나 만료될
    때까지 계속 울린다. 앱 안 수신 화면은 반복 파형을 걸고 상태가 바뀌면 `cancel()`.
  - iOS: 앱이 앞에 있을 때 수신 화면이 시스템 진동(`kSystemSoundID_Vibrate`)을 1.2초마다
    되풀이한다(예전엔 약한 햅틱 2.5초 간격).

### 2차 (같은 PR): iOS AlarmKit · Android 잠금 화면 수신 화면

- **iOS AlarmKit** (`Services/MorningCallAlarms.swift`). 배포 타깃이 26.5 라 버전 분기는 없다.
  - 서버 예약(시각·요일)을 기기 알람으로 똑같이 건다. 앱 시작·로그인(`MorningCallStore.refresh`),
    신청·변경·해지(`mutate`) 때마다 서버 목록으로 다시 맞춘다. 로그아웃(`AuthManager.signOut`)은 전부 지운다.
  - 권한은 **신청할 때만** 묻는다. 거부면 시트에 안내하고 푸시만 쓴다.
  - 서버 예약 시간대 ≠ 기기 시간대면 알람을 걸지 않는다(서버는 예약한 시간대로 보낸다).
  - 알람의 '받기'(`AnswerMorningCallIntent`, 앱을 연다) → 알림 센터에 이미 온 모닝콜 푸시나
    90초 안에 올 푸시를 찾아 수신 화면을 연다. 수신 화면이 뜨면 울리는 알람을 `stop` 한다.
  - 앱이 앞에 있을 때 같은 캐릭터 푸시가 오면 배너·소리 없이 수신 화면을 바로 연다.
  - 캐릭터 이름은 서버 목록에 없어서, 이 기기에서 신청·변경할 때 받은 이름을 기록에 둔다.
    기록이 없으면 제목은 "모닝콜이 왔어요".
- **Android full-screen intent** (`push/MorningCallRingActivity.kt`)
  - 알림에 `setFullScreenIntent` → 잠금 화면 위에 수신 화면(showWhenLocked/turnScreenOn).
    Android 14+ 에서 `canUseFullScreenIntent()` 가 false 면 걸지 않고 계속 울리는 알림만 남는다.
    모닝콜 화면에 '전체 화면 알림 허용' 설정 바로가기를 둔다.
  - 잠금 화면에서는 울리고 거절만 한다. '수신' → 잠금 해제 요청 → MainActivity 로 넘겨
    자동 수락(`MorningCallInbox.takeAnswer`). 통화 연결은 MainActivity 만 한다.

### 3차 (같은 PR): 알람·푸시 소리 겹침 해소 + 다른 기기 일정 변경 반영 (2026-10-12)

짝 PR: api-svc `feat/morning-call-device-alarm` (마이그레이션 136, `PUT /api/v1/me/morning-call-alarms`).

- **소리 겹침**: AlarmKit 동기화(`MorningCallAlarms.sync`)가 실제로 알람을 건 예약을
  `[{character_id, revision}]` 로 돌려주고, `PushTokenAPI.reportAlarms` 가 서버에 알린다.
  권한이 없으면 `null` 을 보내 소리 푸시를 그대로 받는다. 서버는 알린 기기·예약·버전의 회차 푸시만
  `sound` 없이 `interruption-level: passive` 로 보낸다 — 알림 센터에는 남아 알람의 '받기'가 찾는다.
  - 보고는 토큰 등록과 같은 순서 줄에 선다. 토큰 주인이 바뀌면 서버가 표시를 비우므로 등록이
    성공할 때마다 다시 보낸다. 토큰이 아직 없으면 등록 뒤에 보낸다(서버 404 는 무시).
  - 예약 버전(`revision`)을 `MorningCallAPI.Schedule` 에 추가했다(서버는 원래 내려주고 있었다).
- **다른 기기 일정 변경**: 서버가 표시 있는 기기에 `content-available` 푸시(data
  `type: morning_call_sync`)를 보낸다. `PushAppDelegate` 가 받아 `MorningCallStore.refresh()` →
  알람 재설정 → 재보고. `Info.plist` 에 `UIBackgroundModes: remote-notification` 추가
  (엔타이틀먼트·프로비저닝 변경 없음). **iOS 가 깨워 줄지는 보장되지 않는다**(저전력 모드,
  앱 강제 종료, 시스템 예산) — 최선 노력이다. 안전망으로 앱이 앞으로 올 때마다(`scenePhase == .active`)
  목록을 다시 맞춘다(전에는 콜드 런치·로그인 때만).
- 서버가 옛 버전이라고 보면(이 기기가 아직 새 일정을 모르면) 그 회차는 소리 푸시로 간다.
  어긋날 때 늘 울리는 쪽이다.

## 지금 진행 중인 것

없음. PR 리뷰 대기. 3차는 api-svc PR 과 함께 실기기 확인이 필요하다.

## 다음 세션이 알아야 할 것

- **iOS 이중 울림**: 3차에서 서버가 소리 없이 보내도록 해결(위). api-svc PR 이 배포되기 전에는
  보고 API 가 404 라 예전처럼 겹친다(위험 없음).
- **iOS 알람이 서버보다 늦게 바뀌는 경우**: 3차에서 조용한 동기화 푸시 + 앞으로 올 때 재동기화를
  넣었다. 그래도 iOS 가 앱을 못 깨우고 사용자가 앱을 안 열면 옛 알람이 그대로 울린다
  (받기를 눌러도 푸시가 없어 수신 화면이 안 뜬다). 새 시각의 회차는 서버가 소리 푸시로 보낸다.
- **여행(시간대 변경)**: 알람을 건 뒤 기기 시간대가 바뀌면, 앱을 열기 전까지 서버는 소리 없이
  보내고 알람은 새 현지 시각에 울린다. 앱을 열면 알람을 지우고 `[]` 를 보고해 소리 푸시로 돌아간다.
- AlarmKit 알람 기록: `UserDefaults["morningCall.alarms.v1"]`. 되돌릴 때 이 앱의 알람은
  `MorningCallAlarms.cancelAll()` 로 지운다.
- **Android Play 정책**: `USE_FULL_SCREEN_INTENT` 는 Play Console 에서 용도 신고가 필요하다
  (전화·알람 용도). 신고가 통과 안 되면 Android 14+ 에서는 기본 거부 상태가 된다.
- **Android 알림 채널 id 를 `morning_calls` → `morning_calls_ringing` 으로 바꿨다.** 채널의
  진동 패턴은 만든 뒤 바꿀 수 없어서다. 옛 채널은 `createChannel` 에서 지운다. 되돌릴 때
  채널 id 를 옛 값으로 돌리면 사용자가 그 채널에 걸어 둔 설정(무음 등)이 다시 살아난다.
- 배경은 기기 로컬이라 다른 기기에서는 기본 배경이다. 서버에 저장하려면 api-svc 에
  필드(예: 해금한 캐릭터 사진 media id)를 추가해야 한다.

## 4차: 부재중 모닝콜 (2026-10-12)

받을 수 있는 시간 30초 + 부재중 푸시(`morning_call_missed`) 처리. 자세한 내용은
`docs/worklog/2026-10-12-morning-call-missed.md`.
