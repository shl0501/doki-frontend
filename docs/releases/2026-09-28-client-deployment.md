# 2026-09-28 클라이언트 배포

## 소스

- 메인 변경 커밋: `972ddbec801172d3f8c39d8c3f3f6a6b650ac871`
- 다른 세션의 미추적 prototype/tools 파일 및 로컬 Android debug 서버 설정은 커밋하지 않았다.
- 실제 스토리 데이터는 변경하지 않았다. 새 스토리는 docs/prototypes의 HTML/JSON 제안만 포함한다.

## 웹

- frontend CI/lint/typecheck/build/publish 성공: https://github.com/sm-doki-labs/frontend/actions/runs/36347848986
- dev manifest PR #278 자동 반영 및 배포 성공: https://github.com/sm-doki-labs/deployments/actions/runs/36347930877
- https://dev.dokilabs.com 에서 공식 Google PNG 원본 해시 일치, 로그인 화면의 Google/Kakao 로고 20×20 로딩 확인.

## Android

- 1.0.5 (6) / 기존 Alpha 비공개 테스트 / 테스터 100% 대상으로 검토 전송 완료.
- Play 게시 개요에서 ‘검토 중인 변경사항’, ‘비공개 테스트 - Alpha’, ‘6 (1.0.5)’ 확인.
- 관리형 게시 사용 중지 상태로 승인 후 자동 게시. 확인 시점 사전 빠른 검사 중이므로 테스터 설치 가능 상태라고 주장하지 않는다.
- 신규 설치 28.4MB, 업데이트 10.8MB. 지원 기기 감소 0.
- 비차단 경고: 난독화 매핑 파일 없음, 네이티브 디버그 기호 없음. 배포 차단 오류 없음.
- 제출 증거: 워크스페이스 artifacts/android-release-1.0.5/play-review-submitted.png

## iOS

- 1.1 (7) / Apple Distribution 서명으로 Release archive 성공.
- Release에서 디버그 전용 prepareConfessionSuccessDemo를 참조하던 기존 오류 수정. DEBUG 컴파일 조건으로 데모 진입을 한정하고 Release는 실제 통화 시작으로 연결.
- TestFlight 업로드 결과는 아래에 기록.
