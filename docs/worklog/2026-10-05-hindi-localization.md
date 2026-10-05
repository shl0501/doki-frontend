# Hindi Localization

## Scope

기존 영어·일본어와 같은 방식으로 힌디어 UI 언어 `hi-IN`을 추가했다. 프론트엔드는 `frontend`의 `feat/hindi-ui`, 백엔드는 별도 `backend-hindi` 작업 트리의 `feat/hindi-ui`다. 사용자가 이어서 배포를 요청해 원격 게시와 웹·서버 배포 및 iOS TestFlight 업로드를 완료했다. Android는 번들과 Alpha 출시 초안까지 준비했고 파일 접근 권한 설정 때문에 업로드가 남아 있다.

- 웹: 743개 번역 키, 이름·횟수·금액 등의 동적 문구, 문서 미제공 안내, 사업자 정보 라벨.
- iOS: 326개 번역 키로 최신 영어 리소스 전체와 앱 정보·로그인 약관 라벨을 제공한다. SwiftUI 문자열 키로 표시하고 Xcode 리소스에 `hi.lproj`를 포함한다.
- Android: 일본어 번역 사전 전체를 포함한 701개 항목, 동적 통화 종료 문구와 약관 버전 표시.
- 기기 언어 감지, 가입·설정 화면의 हिन्दी 선택, 재실행 복원, 회원 UI 언어 동기화. 가입 언어 선택은 2열로 배치한다.
- 백엔드: `preferred_locale` 허용값과 CHECK 제약 확장. 힌디어 선호가 남아 있으면 downgrade를 거절한다.
- 법적 문서: 기존 main 기준 8종을 `hi-IN/GLOBAL`로 번역하고 시드 파일을 준비했다. 약관 게시 도구에 `--locale hi-IN`을 추가해 다른 언어 게시본을 건드리지 않고 동결할 수 있다.

## Validation

- 웹: 빌드와 137개 테스트 통과. 언어 감지·저장·번역 키 커버리지·네이티브 리소스 커버리지·치환 토큰·줄바꿈을 검증했다.
- iOS: Debug 시뮬레이터 빌드와 문자열 파일 구문 검증 통과. 완성 앱의 `hi.lproj/Localizable.strings`를 확인했다.
- Android: `:app:compileDebugKotlin --offline` 및 서명된 `:app:bundleRelease` 통과.
- 백엔드: 관련 84개 테스트 통과. 별도 임시 PostgreSQL에서 기존 선호 보존, 힌디어 허용, 지원하지 않는 언어 거절, 데이터 손실 방지 downgrade 및 재업그레이드를 검증했다.
- 브라우저: 게스트 설정에서 हिन्दी를 선택하면 메뉴·설정 문구와 페이지 제목이 번역되고 새로고침 뒤에도 유지된다. 좁은 화면에서 가로 넘침이 없고 데바나가리 글자가 표시된다.
- LLMWiki 검증과 agent skill 사본 동기화 검사 통과. 기존 문서 최신성 경고·React lint 경고·네이티브 API deprecation 경고는 남아 있다.

## Follow-up Notes

사용자가 자리를 비운 동안 질문은 보내지 않고 다음 항목을 기록했다.

1. 이번 구현은 화면 번역이다. 캐릭터 대화·스토리·프로필·음성의 힌디어 제공까지 원하는지 복귀 후 확인한다. 기존 `content_locale`은 `ko | en | ja`이며 화면 언어와 별개다. 새 힌디어 Voice나 콘텐츠가 준비됐다고 가정하지 않았다.
2. `backend-api-chat-room`에서 이용약관 v4·결제약관 v3 개정이 진행 중이다. 이번 백엔드는 main의 이용약관 v3·결제약관 v2를 기준으로 한다. 개정 작업 병합 시 힌디어 문서 버전·동의 버전·시행일도 맞춘다. 다른 작업 트리의 파일은 수정하지 않았다.
3. 최신 백엔드 main의 migration 113 뒤에 Hindi migration 114를 연결하고 PostgreSQL 검증을 다시 통과했다.
4. 운영 반영은 백엔드 migration → 힌디어 약관 seed load → 클라이언트 배포 순서다. 힌디어 약관을 제공하지 않는 서버에 먼저 클라이언트를 배포하면 기존 문서 검증 규칙에 따라 힌디어로 가입 동의를 마칠 수 없다.
5. 힌디어 문구는 번역 키와 UI 표시를 검증했다. 출시 전 원어민 검수로 말투와 문맥을 확인할 수 있다.

화면 캡처는 작업 공간의 `artifacts/hindi-settings-web.png`, `artifacts/hindi-settings-mobile.png`에 있다.

## Deployment Integration

배포 요청에 따라 원격 main에 최신 변경을 통합했다. 서버 마이그레이션을 113 뒤의 114로 연결했고 최신 이야기 화면·프로필·결제 UI 번역을 보완했다. iOS 1.1(10), Android 1.0.10(11)을 기존 TestFlight·Alpha 배포 경로로 준비한다.

최종 배포 결과와 남은 Android 업로드 조건은 [Hindi Deployment](../releases/2026-10-05-hindi-deployment.md)에 기록했다.
