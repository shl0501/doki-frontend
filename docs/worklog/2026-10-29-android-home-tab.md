# 안드로이드 홈 탭 (원격 스위치)

## 무엇을 바꿨나
안드로이드에 홈 탭(배너·캐릭터 소개 칩/목록·넘겨보며 찾기)을 `android.home_enabled` 스위치 뒤에 넣었다 — 4368300 (feat/android-home, 미푸시).

## 왜
탐색은 한 명씩만 보여 훑어볼 수 없다. 확정 시안 G1~G4·E5 대로 홈을 첫 탭으로 두고 넘겨보기는 버튼으로 연다.
서버(api-svc 배너·칩·목록)를 나란히 만드는 중이라, 서버가 준비되기 전에는 기존 사용자의 첫 화면을 바꾸지 않도록 기본 꺼짐.

## 지금 진행 중인 것
- api-svc: `GET /api/v1/home/banners`, `GET /api/v1/characters/categories`, `GET /api/v1/characters?category=`(tagline·age·job·badge) — 별도 세션이 작업 중(api-svc-character-categories). 앱은 계약대로 짰고 실서버로는 아직 안 돌려 봤다.
- 공용 설정 키 `android.home_enabled` 를 서버 공개 설정에 추가해야 켤 수 있다.

## 다음 세션이 알아야 할 것
- 되돌리기: `android.home_enabled` 를 false(또는 삭제). 앱은 지난번 받은 설정으로 시작하므로 끈 뒤 **다음 실행**부터 탐색 첫 탭으로 돌아간다(실행 중 받은 값이 바뀌면 탭 자리만 맞춘다).
- 켜져 있을 때 `AppScreen.Explore` 는 탭이 아니라 홈에서 연 전체 화면(바 없음, 닫기 = 홈)이다. `selectTab(NavTab.Explore)` 는 홈으로 간다.
- 홈 상태(`HomeFeedState`)는 DokiApp 에 들려 있어 프로필을 다녀와도 스크롤·목록이 남는다. 세션이 바뀌면 다시 받는다.
- 공지 빨간 점은 넣지 않았다 — 서버에 읽음 기록이 없다.
