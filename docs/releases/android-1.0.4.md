# Android 1.0.4 비공개 테스트 업데이트

- 홈 화면 표시 이름: `핑 PING`
- 패키지: `com.dokilabs.android`
- versionName: `1.0.4`, versionCode: `5`
- 포함 수정: `7fc1f51`까지의 main (모바일 UI 개선 `ef855c5` 포함)
- 릴리스 노트: [한국어](android-1.0.4-ko.txt)
- 기존 로컬 release 서명 설정으로 AAB 생성. 비밀 값은 기록하지 않음.
- 기존 release 서버 `https://dev.dokilabs.com` 및 gateway/bridge 경로 유지.
- 사용자가 제공한 Ping 사진 아이콘의 단순 크롭 편집본 적용. 생성형 편집 결과는 사용하지 않음.

## 검증 및 배포 범위

숏츠 추가 페이지 로딩, 실패 후 재시도, 뒤로가기 위치 복원과 비율을 실제 시뮬레이터 UI로 검증했다. 자세한 결과는 `docs/worklog/2026-09-28-mobile-shorts-continuity.md` 참고. 마이크 녹음, 로그아웃, 회원탈퇴는 사용자 요청으로 제외했다.

Play Console 업로드 및 테스트 트랙 배포는 아직 수행하지 않았다. 업로드 시 Console의 기존 versionCode와 업로드 인증서 일치를 확인해야 한다. 로컬 버전만으로 Play의 최신 업로드 버전이나 테스터 설치 버전을 확정할 수 없다.
