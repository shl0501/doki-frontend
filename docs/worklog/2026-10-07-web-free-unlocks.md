# 웹 무료 개방 — 프론트(WEB)

## 무엇을 바꿨나
웹에서 유료 "너에게만"을 여자친구 전에도 사게 하고, 특별행동(비공개 제외)·채팅 사진을 무료로 열며,
하루 한도(429)와 통화 밖 텍스트 채팅 막힘(403)을 화면에 반영했다 — `c3ce592` (branch `feat/web-free-unlocks`).

## 왜
api-svc 웹 무료 개방(같은 날 병행 작업)이 웹 요청에 가격 0·단계 없는 상품·하루 한도를 준다. 예전 화면은
가격 0 을 "없는 가격"으로 읽어(falsy) 확인창에서 멈췄고, 429 를 스트림 러너가 재시도한 뒤 코드 문자열을 띄웠다.

## 지금 진행 중인 것
- 백엔드 계약은 병행 중이라 응답 모양 일부는 가정이다: 429 `detail.{code,kind,limit,used}`, 사진 해금
  `POST /api/v1/characters/{id}/photos/{photo_id}/unlock` 에 `expected_credit_price: 0` + `Idempotency-Key`,
  특별행동은 기존 `special-clips/{asset_ref}/purchase` 에 0.
- 무료 "너에게만"(상품 없음) 글은 여전히 여자친구 안내로 간다 — 서버가 이것도 열어 주면 원본이 와서 바로 뷰어로 간다.

## 다음 세션이 알아야 할 것
- 웹 채팅방(`/chat/:id`)은 이제 읽기 전용 기록이다. 보내기·첫 마디·추천 답변 코드는 지웠다. 되살리려면 이 커밋 이전
  `ChatRoomPage.tsx` 를 보라.
- `StreamError.isFinalRefusal` 코드는 재시도·레거시 폴백을 건너뛴다. 새 "재시도 무의미" 코드는
  `domain/webDailyLimit.ts` 의 `isFinalTurnRefusal` 에 더한다.
- 하루 대화 한도에 걸리면 통화는 `leaveForLater`(미션 판은 열어 둠, 여자친구 자유 통화는 abandon)로 나간다.
- 되돌리기: `git revert c3ce592`.
