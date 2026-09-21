# 추천 답변 클라이언트 계약

WEB·iOS·Android는 확정된 캐릭터 응답 뒤 추천 답변 세 개를 요청한다. 오프닝뿐 아니라 일반 응답과
영상통화 FREE_CHAT도 같은 경로를 쓴다. 모델 호출과 점수 기준은 chat-svc가 소유하며,
클라이언트는 api-svc의 기존 turnId로만 접근한다.

## 요청과 표시

`POST /api/v1/conversations/{character_ref}/turns/{turn_id}/reply-suggestions`에 `{}`를 보낸다.
클라이언트가 runId나 기준 턴 번호를 지정하지 않는다. 같은 턴의 확정 알림이 반복되어도
POST는 한 번만 시작한다. 202 `generating` 또는 전송 결과 유실 시 같은 경로의 GET으로 확인한다.
총 조회 예산은 3초이며 서버의 `retryAfterMs`를 존중한다. GET은 생성하지 않는다.

`ready`이고 서로 다른 항목 세 개가 있을 때만 표시한다. 응답의 turnId가 현재 요청과 다르거나,
조회 시작 이후 새 입력·화면 전환·통화 종료가 발생했거나, 시간 예산이 지났으면 버린다.
`disabled`, `stale`, `unavailable` 및 구 서버의 404는 추천 영역만 숨긴다. 추천 장애로 캐릭터
대화를 재전송하거나 오프닝을 다시 생성하지 않는다. 인증은 기존 토큰 갱신 경로를 사용한다.

추천을 누르면 입력창에 문구를 넣는다. 자동으로 전송하지 않으며 사용자가 편집할 수 있다.
새 입력을 보내는 순간 이전 추천과 진행 중 조회를 취소한다. 추천을 기다리는 동안에도
직접 입력할 수 있다. 통화의 음성 재생 종료를 추천 요청의 선행 조건으로 삼지 않는다.

## 코드 위치

- WEB: `WEB/src/api/replySuggestionsApi.ts`, `WEB/src/domain/replySuggestionState.ts`,
  `WEB/src/hooks/useReplySuggestions.ts`, 채팅·통화 화면.
- iOS: `IOS/dokilabs/Services/ConversationStreamAPI.swift`, `ConversationTurnStream.swift`,
  `ChatViews.swift`, `VideoCallView.swift`.
- Android: `AND/app/src/main/java/com/dokilabs/android/network/DokiApiClient.kt`,
  `DokiRepository.kt`, `MainActivity.kt`의 채팅·통화 화면.

서버 기능 플래그의 기본값은 꺼짐이다. 과거 콘텐츠로 pin된 run에는 추천 role이 없으므로
`disabled`가 정상이다. 검증 환경에서 양쪽 서비스 플래그와 새 콘텐츠를 준비하고 새 run으로
오프닝·다음 턴·전송 직후 숨김·화면 이탈·통화 종료·느린 응답을 확인한다. 실제 품질과 지연
목표 충족 여부는 모델 표본 평가로 별도 확인한다.
