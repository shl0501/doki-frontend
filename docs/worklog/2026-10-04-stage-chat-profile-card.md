# 2026-10-04 만남 전 이야기(카톡 화면)·프로필 카드

## 무엇을 바꿨나

- 다른 세션이 `frontend-story-romance` 에 커밋하지 않고 두었던 만남 전 이야기 렌더러
  (표지 → 도입 → 연락·선택·사진 → 도착)를 main 위로 옮겼다. WEB·iOS·Android.
- 프로필 카드 뒷면("프로필 소개")에 기본 정보와 "가까워지면 알게 되는 이야기"(TMI)를 더했다.
  WEB `ProfileFlipCard`, iOS `ProfileView.ProfileFlipCard`, Android `ProfileIntroCard`.
- 데브 미리보기 `/dev/stage-intro` 에 윤채린 3단계와 프로필 카드 미리보기를 더했다.

커밋 해시는 PR 본문에 있다(브랜치 `feat/chaerin-stage-chat-profile`). 서버 짝은
api-svc 의 같은 이름 브랜치와 `docs/worklog/2026-10-04-stage-chat-profile-card.md`.

## 왜

- 화면 내용은 전부 서버가 준다. 앱은 `intro_panels` 를 순서대로 그리고, 프로필 카드는
  서버가 준 칸만 그린다. 내용을 바꾸려고 앱을 다시 낼 필요가 없게 하려는 것이다.
- 화면의 고정 문구(버튼·섹션 제목)만 앱이 번역한다(ko·en·ja). 이야기와 신상의 언어는
  서버가 계정의 콘텐츠 언어로 골라 준다.
- 잠긴 TMI 는 서버가 문장을 주지 않는다. 앱은 "스테이지 N 완료 시 공개" 자리만 그린다.

## 지금 진행 중인 것

- iOS·Android 는 빌드와 단위 테스트만 통과했다. **화면을 띄워 보지 않았다.**
- 스토어에 올라간 앱에는 이 렌더러가 없다. 새 빌드를 올려야 앱에서 선택지·도착이 보인다.
- `frontend-story-romance` 작업 트리는 그대로 두었다(내용은 이 브랜치로 옮겨졌다).

## 다음 세션이 알아야 할 것

- **배포 순서: 이 PR 이 먼저, api-svc 가 나중.** 서버가 먼저 나가면 지금 웹이 새 패널
  타입을 건너뛰고 독백과 사진만 그린다(깨지지는 않는다).
- 데브 미리보기의 샘플(`stageIntroSamples.ts`, `profileCardSamples.ts`)은 api-svc 묶음
  파일에서 뽑은 복사본이다. 실서비스 내용의 정본이 아니다.
- 웹 단위 테스트는 이 맥(Node 20)에서 못 돌린다(`.ts` 를 직접 import). CI 에서 돈다.
- Android 단위 테스트용으로 `org.json:json` 을 testImplementation 에 더했다
  (android.jar 의 org.json 은 JVM 테스트에서 스텁이다).
