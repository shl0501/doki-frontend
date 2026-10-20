# 웹 통화 크레딧 — 시작 402 · 여자친구 분 단위 과금 · 특별행동 잠금

## 무엇을 바꿨나

- 웹 클라이언트가 2026-10-21 통화 크레딧 계약(스테이지 도전 30크레딧 · 여자친구 통화 1분 30크레딧 ·
  특별행동 잠금/프라이빗 10크레딧)을 따른다 — 브랜치 `feat/web-call-credit` (커밋 해시는 PR 참고).

## 왜

서버(api-svc)가 같은 계약으로 병렬 구현 중이다. 클라이언트는 과금 여부를 판단하지 않고 서버 응답대로
움직인다(웹 무료 규칙 `web.daily_call_replies` / web_free 는 서버가 가른다).

- 통화 시작 402 `INSUFFICIENT_CREDIT` → 일반 "시작 실패" 대신 "크레딧이 부족해요 · 필요 N(보유 M)" +
  [나가기][충전하기]. 충전 시트는 MY 로 나가지 않고 통화 화면 위에서 연다(`RechargeSheet` 재사용).
  충전 성공 시 통화 시작을 다시 부른다.
- 여자친구 통화: 시작 응답 `billing` → `billed_until` 5초 전 `POST /calls/{id}/tick`, 402 아닌 실패는
  15초마다 재시도. tick·턴·첫 마디 중 402 면 "크레딧 소진" 막 — 마이크·받아쓰기 정지, 목소리 flush,
  진행 중 응답 중단(`useCallTurn.halt`), 입력·전송·행동·옷장 비활성. 충전 성공/[다시 시도] → tick 200 이면 막을 걷고 잇는다.
- 스트림 러너는 `INSUFFICIENT_CREDIT` 를 재시도·비스트리밍 폴백하지 않는다(`isFinalTurnRefusal`).
- 특별행동: 응답 최상위 `locked_reason == "girlfriend_required"` 면 시트 전체 잠금. 구매 403
  `GIRLFRIEND_REQUIRED` 도 같은 안내. 카드 표시는 사야 열리는 칸만 가격, 산 프라이빗은 "소장".

## 지금 진행 중인 것

- 서버 PR 이 아직 운영에 없다. 옛 서버는 `billing`·`locked_reason` 을 안 보내므로 이 웹은 예전과
  똑같이 돈다(과금 타이머 없음, 시트 잠금 없음).
- 실제 브라우저 확인 전이다. typecheck·lint·단위 시험·빌드까지만.

## 다음 세션이 알아야 할 것

- 모바일 카드 결제는 KG이니시스가 페이지를 리다이렉트할 수 있다 — 그러면 통화 화면을 떠난다(결제 복귀는
  기존 `/payments/return` 흐름). 서버는 떠나 있는 동안 과금하지 않는다.
- 순수 로직은 `domain/callCredit.ts`·`domain/callActionAccess.ts`(+ `.test.js`). 화면은 `VideoCallPage.tsx`.
- `npm test` 의 keyCoverage 실패 1건(RechargeSheet·PaymentReturnPage 테스트 결제 문구 3개 영어 누락)은
  origin/main 에서도 같은 상태다 — 이 변경과 무관.

## 추가 — 통화 언어에 목소리가 없을 때 (Android b2b2e51 이식)

- 통화 시작 409 `VOICE_LANGUAGE_NOT_AVAILABLE`(`locale`, `available`) → 일반 시작 실패 대신
  "이 언어로는 아직 통화할 수 없어요" + [<언어>(으)로 바꾸고 통화하기][나가기]. 한국어를 먼저 권한다.
- 바꾸기는 설정 화면과 같다: 화면 언어 변경, 회원은 `updatePreferences`(게스트는 `callApi.start` 가 화면 언어로
  대화 언어를 맞춤) 뒤 그 자리에서 통화 시작을 다시 부른다. 해석은 `domain/callVoiceLanguage.ts`.

## 추가 2 — MY 탭 출석 카드

- `GET/POST /api/v1/members/me/attendance`. MY 헤더(크레딧) 바로 아래 `pages/my/AttendanceCard.tsx`.
  7칸(보상·받은 칸 체크·오늘 칸 강조), [출석하고 N크레딧 받기] / "오늘 출석 완료 · 내일 또 만나요",
  받으면 "+N 크레딧" 토스트와 잔액 갱신. enabled=false·GET 실패·게스트면 카드를 그리지 않는다.
- 해석은 `domain/attendance.ts`. 서버가 없거나 옛 서버면(404) 카드가 안 보일 뿐이다.
