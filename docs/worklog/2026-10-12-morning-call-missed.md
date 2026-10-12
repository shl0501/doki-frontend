# 2026-10-12 부재중 모닝콜 (4차)

## 무엇을 바꿨나

받을 수 있는 시간(서버 `MORNING_CALL_EXPIRY_SECONDS`)을 2분 → 30초로 줄이고, 그 안에 받지 않은
회차는 서버가 울렸던 기기에 부재중 푸시(`type: morning_call_missed`)를 한 번 보낸다. 짝 서버 변경은
api-svc 브랜치 `feat/morning-call-missed`.

- Android: data message `morning_call_missed` → 울리던 알림(`morning-call` 태그)을 걷고,
  `MorningCallInbox.finish` 로 잠금 화면 수신 화면·앱 안 수신 대화상자를 닫은 뒤, 새 채널
  `morning_calls_missed`(기본 중요도·소리·진동 없음)에 부재중 알림을 띄운다. 누르면 앱만 연다.
- iOS: 서버가 aps.alert(소리 없음) + `content-available` 로 보낸다. 같은 `apns-collapse-id` 라
  울리던 회차 알림 자리가 부재중으로 바뀐다. 앱이 깨어나면(백그라운드·앞) 울리는 AlarmKit 알람을
  멈추고 수신 화면을 닫는다. 카테고리 `MORNING_CALL_MISSED`(동작 없음).
- iOS 안전망: 앱이 앞으로 올 때 `MorningCallAlarms.stopStale()` 이 알람 시각 + 30초가 지났는데
  아직 울리는 알람을 멈춘다.

## 왜

- 전화처럼 30초만 울리고, 놓친 건 기록으로 남기려는 요청(2026-10-12).
- iOS 기기 알람은 앱이 멈추지 않으면 만료 뒤에도 울린다. 부재중 푸시로 앱을 깨워 멈춘다.

## 지금 진행 중인 것

- 서버 PR 은 아직 열지 않았다(api-svc `feat/morning-call-missed`). 서버 배포 전에는 부재중 푸시가
  오지 않고, 만료도 예전처럼 2분이다.

## 다음 세션이 알아야 할 것

- iOS 가 content-available 로 앱을 깨워 줄지는 보장되지 않는다. 못 깨면 잠금 화면 알람은 시스템이
  끌 때까지 울릴 수 있고, 앱으로 돌아올 때 `stopStale` 이 멈춘다.
- `stopStale` 의 30초는 서버 기본값과 맞춘 상수다. 서버 값을 바꾸면 같이 바꾼다.
- 부재중 알림을 눌러 해당 캐릭터 화면으로 가는 라우팅은 없다(앱만 연다).
- 실기기 확인 필요: Android 부재중 알림·울리던 알림 정리, iOS 잠금 화면 알람 정지.
