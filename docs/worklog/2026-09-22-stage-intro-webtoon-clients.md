# 웹툰 스테이지 인트로 — 웹·iOS·AND 렌더러

## 무엇을 바꿨나

웹 `5be8399`~`2667aec`(렌더러+체감 튜닝), iOS·AND `c005c2e`. 서버 `intro_panels`
(backend2 `feat/stage-intro-panels` 브랜치, 088 마이그레이션)의 클라이언트 절반.

## 왜

통화 전 인트로를 웹툰 형식(독백+사진, 카톡 디자인)으로 전환. **웹 구현이 스펙**이고
iOS(SwiftUI `StageIntroPanelsView`)·AND(Compose `StageIntroPanelsPane`)가 따른다.

공통 스펙: 채팅처럼 아래에서 시작 · 첫 도착 0.3s→0.95s 한 개씩 · 스크롤마다
툭(말풍선 0.18s)/슉(사진 0.34s) · 기존 메시지는 밀려 올라감(웹은 FLIP) · 쿨다운
0.36s + 제스처 누적 90pt(관성 무시) · 사진 사전 로드 · 다 읽어야 시작 버튼 ·
**모르는 panel type 은 건너뛴다**(서버가 형식을 늘려도 재심사 불필요).

## 다음 세션이 알아야 할 것

- 서버가 `intro_panels` 를 안 주면 세 플랫폼 모두 기존 넘김 장 인트로 그대로다.
  전환 스위치는 dev DB 적재(backend2 `scripts/load_stage_intro_panels.py`).
- 웹 데브 미리보기: `npm run dev` 후 `/dev/stage-intro` (개발 빌드 전용, 샘플 내장).
- 웹에서 잡은 함정 셋(iOS·AND 이식 때 참고): flex 자식 shrink 로 사진 카드 짜부라짐,
  스크롤 컨테이너 안 `loading=lazy` 미동작, `aspect-ratio+object-fit:cover` 검은 칠.
- 인트로 원본 사진이 장당 ~2.6MB — 미디어 파이프라인에서 인트로용 리사이즈 필요.
- 콘텐츠 검수 정본: `docs/prototypes/preview-character-lore-stages-webtoon.html`.
