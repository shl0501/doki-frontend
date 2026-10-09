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

## 지금 진행 중인 것

없음. PR 리뷰 대기.

## 다음 세션이 알아야 할 것

- **iOS 백그라운드/잠금 화면에서는 푸시 알림 한 번만 진동한다.** 일반 알림은 반복 진동을
  못 한다. 계속 울리려면 (1) iOS 26 AlarmKit 으로 서버 예약을 기기 알람에 미러링하거나
  (2) PushKit VoIP + CallKit 으로 전화처럼 울려야 한다. 둘 다 서버 발송 경로와 심사 정책을
  건드리는 큰 일이라 이번엔 하지 않았다.
- **Android 알림 채널 id 를 `morning_calls` → `morning_calls_ringing` 으로 바꿨다.** 채널의
  진동 패턴은 만든 뒤 바꿀 수 없어서다. 옛 채널은 `createChannel` 에서 지운다. 되돌릴 때
  채널 id 를 옛 값으로 돌리면 사용자가 그 채널에 걸어 둔 설정(무음 등)이 다시 살아난다.
- 배경은 기기 로컬이라 다른 기기에서는 기본 배경이다. 서버에 저장하려면 api-svc 에
  필드(예: 해금한 캐릭터 사진 media id)를 추가해야 한다.
- Android 는 `USE_FULL_SCREEN_INTENT` 를 쓰지 않는다 — 잠금 화면에서 수신 화면을
  자동으로 띄우지는 않고, 알림이 계속 울리다 사용자가 열면 수신 화면이 뜬다.
