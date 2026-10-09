# 통화 연결 화면 영상 받기 — 10초 상한·고른 단계 우선·취소 시 정지 (2026-10-10)

## 무엇을 바꿨나

`fix(call): 연결 화면 영상 받기를 10초 상한·한 줄로 정리` — 브랜치 `fix/call-connect-prefetch`
(커밋 해시는 `git log --oneline -1 fix/call-connect-prefetch`).

| | Android | iOS | WEB |
|---|---|---|---|
| 연결 상한 | 15s/여친 40s → 회선·영상 합쳐 10s | 15s/40s → 10s (회선도 10s 에서 끊고 넘어감) | 15s/40s → 10s (회선도 race) |
| 여자친구 | 연결 화면은 고른 단계만, 다른 단계는 통화 중 배경 줄(단계별 대기 1편 먼저) | 동일(이미 VideoCallView 가 다른 단계를 배경 줄에 붙임) | 동일 — VideoCallPage 에 다른 단계 대기 영상 배경 받기를 새로 붙임 |
| 스테이지 모드 시작 시점 | 이미 스토리 시작(표지 넘김) 때 시작 — 그대로, 단 시트가 닫혀도 줄이 이어지게 | 이미 스토리 시작 때 시작 — 변경 없음 | 이미 스토리 시작(onBegin) 때 시작 — 변경 없음 |
| 취소 | 줄 정지 + 받던 한 편 CacheWriter.cancel | stopDraining + 받던 URLSession 취소, 취소 뒤 통화로 넘어가던 버그 막음 | stopDraining + 받던 fetch abort |
| 중복 받기 | `CallMediaPrefetcher` 한 줄(prioritize/append/replace) | `appendDraining` — 연결 화면 남은 것 뒤에 통화 화면 것을 붙임 | `appendDraining` 동일 |

## 왜

- 연결 화면이 최대 15~40초 서 있었다. 사용자 요청: 최대 10초.
- 여자친구는 다른 단계 대기 영상까지 연결 화면에서 받느라 고른 단계 영상이 늦었다.
- Android: 연결 화면이 `CoroutineScope(Dispatchers.IO)` 로 띄운 작업은 취소해도 끝까지 받았고,
  통화 화면의 배경 받기와 같은 URL 을 동시에 받았다.
- iOS: 연결 화면 루프가 Task 취소를 보지 않아, 취소 뒤에도 마감까지 받고 `onConnected()` 를 불러
  통화 화면으로 넘어갈 수 있었다(취소가 무시됨). 마감은 편 사이에서만 재서 큰 한 편이면 넘겼다.
- iOS/WEB: 연결 화면이 남긴 것을 통화 화면의 `startDraining` 이 갈아 끼워 버렸다.

## 지금 진행 중인 것

없음. 실기기 확인은 안 했다(앱 실행은 사용자 몫).

## 다음 세션이 알아야 할 것

- Android 통화 영상 받기는 이제 `media/CallMediaPrefetcher` 한 곳뿐이다. 통화 관련 화면에서
  `ShortsMediaCache.prefetch` 를 직접 루프로 돌리지 말 것 — 다시 중복·취소 누락이 생긴다.
  - 스토리 시작: `replace`, 연결 화면: `prioritize` + `awaitSettled`, 통화 진입: `append`,
    갈아입기: `replace`, 취소·통화 종료: `stop`.
- iOS/WEB 통화 첫 진입은 `appendDraining`(이어 붙이기), 갈아입기는 여전히 `startDraining`(갈아 끼우기).
- 되돌리기: 이 커밋 하나를 revert 하면 된다. 서버·스키마 변경 없음.
- WEB 테스트(`npm test`)는 Node 22+ 가 필요하다(.ts import). 이 기기 기본 Node 20 에서는 35건이
  `ERR_UNKNOWN_FILE_EXTENSION` 으로 실패한다 — `npx -y node@24 --test "src/**/*.test.js"` 로 돌렸다.
