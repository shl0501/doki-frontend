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

## 지금 진행 중인 것

없음. PR 리뷰 대기.

## 다음 세션이 알아야 할 것

- **iOS 이중 울림**: 앱이 꺼져 있을 때는 AlarmKit 알람과 서버 푸시(소리 `default`)가 같은
  시각에 함께 온다. 푸시 소리는 한 번이라 알람에 묻히지만 완전히 없애려면
  Notification Service Extension(새 타깃 + App Group) + api-svc 에서 `mutable-content: 1` 이 필요하다.
  이번엔 하지 않았다(api-svc 변경 없음).
- **iOS 알람이 서버보다 늦게 바뀌는 경우**: 다른 기기에서 해지·변경하면 이 기기 알람은 앱을
  다시 열 때까지 예전대로 울린다(받기를 눌러도 푸시가 없어 수신 화면이 안 뜬다).
- AlarmKit 알람 기록: `UserDefaults["morningCall.alarms.v1"]`. 되돌릴 때 이 앱의 알람은
  `MorningCallAlarms.cancelAll()` 로 지운다.
- **Android Play 정책**: `USE_FULL_SCREEN_INTENT` 는 Play Console 에서 용도 신고가 필요하다
  (전화·알람 용도). 신고가 통과 안 되면 Android 14+ 에서는 기본 거부 상태가 된다.
- **Android 알림 채널 id 를 `morning_calls` → `morning_calls_ringing` 으로 바꿨다.** 채널의
  진동 패턴은 만든 뒤 바꿀 수 없어서다. 옛 채널은 `createChannel` 에서 지운다. 되돌릴 때
  채널 id 를 옛 값으로 돌리면 사용자가 그 채널에 걸어 둔 설정(무음 등)이 다시 살아난다.
- 배경은 기기 로컬이라 다른 기기에서는 기본 배경이다. 서버에 저장하려면 api-svc 에
  필드(예: 해금한 캐릭터 사진 media id)를 추가해야 한다.
