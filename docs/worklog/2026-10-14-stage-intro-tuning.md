# 만남 전 이야기(photo_chat) 조정 — 프롤로그 즉시 지우기 · 글자 속도 · 프로필 훔쳐보기

## 무엇을 바꿨나
feat/stage-intro-tuning (IOS · AND · WEB 한 PR). 짝 백엔드는 api-svc PR #135(패널 `profile` 칸 · 마이그레이션 140 · 한지우 1단계 데이터).
스펙: `docs/specs/2026-10-14-stage-intro-tuning.md`.

## 왜
사용자가 로컬 체험 화면에서 확인하고 정했다. 그리고 "나중에 백엔드만 바꿔서 고칠 수 있어야 한다 — 재심사 없이".
그래서 속도·지우기 방식은 기본값만 바꾸고 서버 `presentation.timing`(새 키 `erase_char_ms`·`ending_char_ms`)이 덮게 했고,
프로필 훔쳐보기는 PHOTO 패널의 `profile` 데이터가 있을 때만 켜진다.

## 지금 진행 중인 것
- 스토리 검수 중. 수정이 생기면 이 PR(앱)과 api-svc PR #135(데이터)에 계속 쌓는다.
- 그 뒤 "상호작용"(장소 카드 고르기·음성 메시지·전화 수신 등)을 범용 패널 타입으로 추가할 예정 — 한 번의 앱 출시에 몰아서.

## 다음 세션이 알아야 할 것
- 배포 순서: 앱 먼저. 옛 앱은 `profile` 을 모르고 평범한 사진 메시지로 보인다(깨지지는 않음).
- 되돌리기: 서버 timing 에 `erase_char_ms: 14`, `char_ms: 45`, `sub_char_ms: 55`, `ending_char_ms: 60` 을 주면 예전 속도·지우기.
- WEB `npm test` 의 Hindi 리소스 1건 실패는 main 에서부터 있던 것(AND "모닝콜 받기" 힌디어 누락) — 이 PR 무관.
