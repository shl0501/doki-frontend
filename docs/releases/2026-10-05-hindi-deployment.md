# Hindi Deployment — 2026-10-05

## Scope

사용자의 배포 요청에 따라 힌디어 화면·약관 지원을 기존 `dev.dokilabs.com`, TestFlight, Android Alpha 경로에 반영한다. 캐릭터 대화·스토리 본문·음성의 콘텐츠 언어는 이번 범위에 포함하지 않는다.

## Server

- 소스 PR: https://github.com/sm-doki-labs/api-svc/pull/64
- main 커밋: `c9c2cbc8f056a567fe5b07b5231cc84ff525cdf0`
- CI: https://github.com/sm-doki-labs/api-svc/actions/runs/37266478425 — 2432 passed, 80 skipped. 관련 PostgreSQL 검증 84개도 별도로 통과했다.
- CD: https://github.com/sm-doki-labs/deployments/actions/runs/37267657814 — 성공.
- 실제 공개 API에서 힌디어 약관 8종이 `hi-IN/GLOBAL`로 제공되며 게시 파일의 본문·버전·필수 여부·시행일과 일치한다. `jurisdiction=IN`과 클라이언트 기본 `KR` 모두 확인했다.

## Web

- 소스 PR: https://github.com/sm-doki-labs/frontend/pull/49
- 번역 743개 키, 테스트 137개 통과, 원격 lint·TypeScript CI 통과.
- main 커밋: `27e86c4486d96b9eb68a0947c917028fe22ec8a0`. 서버 롤아웃 성공 이후 PR을 병합하고 웹 배포도 성공했다.

- CD: https://github.com/sm-doki-labs/deployments/actions/runs/37268981226 — 성공.
- 실제 서빙 index가 `index-DvZdQnhQ.js`로 바뀌었고 번역 자산 `LocaleProvider-BL5zqxUw.js`에서 힌디어 선택·설정·최신 이야기 문구를 확인했다.

## iOS

- 1.1 (10), `com.dokilabs.dokilabs`, 기존 Apple Distribution 서명.
- Release archive·App Store Connect 업로드 성공: `Uploaded dokilabs`, `EXPORT SUCCEEDED`, 종료 코드 0.
- 힌디어 리소스가 실제 아카이브에 포함됐고 최신 이야기·본인인증 문구를 확인했다.
- App Store Connect 브라우저 로그인이 만료되어 TestFlight 처리·테스터 제공 상태는 확인하지 못했다. App Store 프로덕션 심사는 제출하지 않았다.
- 기존 Firebase/Google/WebRTC 공급자 프레임워크 dSYM 누락 경고가 있으나 업로드는 성공했다.
- 로그 요약: 작업 공간 `artifacts/ios-hindi-1.1-10/upload-summary.txt`.

## Android

- 1.0.10 (11), `com.dokilabs.android`, 기존 release 서버와 업로드 서명.
- `bundleRelease`·`jarsigner -verify` 성공.
- AAB: 작업 공간 `artifacts/android-hindi-1.0.10/ping-1.0.10-11.aab`.
- SHA256: `a227879aa9133a8807536a27e2ff4325462960a53f402ba6b1455debb24c0586`.
- 기존 Alpha에 출시명과 한국어·영어·힌디어 출시 노트를 저장했다. 아직 번들 업로드·검토 전송은 완료하지 못했다.
- ChatGPT Chrome 확장의 파일 URL 접근 권한이 없어 업로드가 차단됐다. 기본 운영체제 업로드 경로도 사용할 수 없었다. 브라우저 보안 정책이 확장 설정 페이지 접근을 막으므로 사용자가 해당 설정을 직접 켜야 한다.
- 증거: 작업 공간 `artifacts/android-hindi-1.0.10/play-draft.png`.
