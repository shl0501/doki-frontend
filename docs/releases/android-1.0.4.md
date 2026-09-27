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

2026-09-28 Play Console의 기존 Alpha 트랙(활성 1.0.1 / code 2)에 1.0.4 / code 5 AAB를 업로드했다. 버전 중복 및 서명 오류 없이 처리되었고, 한국어 출시 노트와 함께 전체 출시(100%)로 저장했다. 스토어 아이콘도 사용자 제공 원본의 512px 크롭본으로 교체했다.

앱 업데이트와 스토어 아이콘 변경 두 건에 대해 검토 전송을 완료했고, Console에서 **검토 중인 변경사항** 상태를 확인했다. 관리형 게시가 꺼져 있어 승인 시 자동 게시된다. 아직 승인·테스터 배포 완료를 확인한 것은 아니다.

- Console에서 확인한 연속 테스트 참여: 12명 / 11일. 프로덕션 신청 조건은 아직 미충족.
- 업로드 경고 2개: 가독화 파일 없음, 네이티브 디버그 기호 없음. 차단 오류 없음. release minifyEnabled=false이므로 R8 매핑 파일은 생성되지 않는다.
- 지원 기기 수 감소 없음.
- 제출 증거: 저장소 상위 `artifacts/android-release-1.0.4/play-review-submitted.png`.
- 업로드 AAB SHA256: `8005d87aaa4320361c40907cd6ac55d0704e0c336b4411ec746921bf695cc532`.
- 도플리 업데이트 이력 반영은 아직 확인하지 않음.
