## 레포지토리 구조

```
frontend/
├─ IOS/    SwiftUI 앱 — 화면과 흐름의 진실의 원천
├─ AND/    Kotlin + Compose 앱 (iOS 를 보고 옮긴다)
├─ WEB/    React + Vite 웹 클라이언트
└─ docs/   설계 메모, 심사 대응 문서
```

`DESIGN.md` 는 iOS 를 기준으로 정리한 디자인 토큰·컴포넌트 규격이다. AND/WEB 은 이 문서와
iOS 코드를 함께 보고 맞춘다 — **서로를 보고 베끼지 않는다.** 사본을 사본으로 옮기면 원본의
실수까지 함께 옮겨진다(실제로 대화 이력 정렬 버그가 iOS→WEB→AND 로 그렇게 퍼졌다).

API 동작(정렬·페이지네이션·게스트 정책)은 세 클라이언트 모두 **서버 응답을 직접 확인하고**
맞춘다. iOS 코드가 정답이 아닐 수 있다.

추천 답변의 API·조회 취소·입력창 선택 계약은 [클라이언트 문서](docs/reply-suggestions.md)를 따른다.


## Android 릴리스 최적화 검증

릴리스는 R8 코드 축소·최적화·난독화와 리소스 축소를 사용한다. 디버그 빌드는 기존 설정을
유지한다. 카카오 모델 및 Retrofit 서비스 규칙은 `AND/app/proguard-rules.pro`에 있고,
WebRTC의 JNI 클래스는 라이브러리가 배포하는 consumer 규칙으로 보존된다.

```sh
cd AND
./gradlew :app:bundleRelease :app:assembleRelease :app:testReleaseUnitTest
```

최적화된 릴리스 APK를 기기에 설치하여 앱 시작과 화면 이동을 확인한다. 실제 Play 설치에서
로그인 및 Sandbox 결제·서버 지급도 별도로 검증해야 한다. 단위 테스트 통과나 SDK 초기화만으로
로그인·구매 흐름의 검증을 대신하지 않는다.

별도 테스트 APK에서 최적화된 앱의 SDK 클래스를 직접 호출하면 R8가 인라인하거나 제거한
심볼을 참조해 테스트 자체가 실패할 수 있다. 이를 피하려고 프로덕션 앱에 테스트용 보존 규칙을
추가하지 않는다. 릴리스 검증은 실제 앱의 기능 진입점을 통해 수행한다.

릴리스 파일과 함께 `app/build/outputs/mapping/release/mapping.txt`를 보관한다.
매핑은 AAB에도 자동 포함되므로 임의 파일을 기존 빌드에 대신 올리지 않는다.

Play Console에서 이미 게시한 빌드의 DEX 파일은 교체할 수 없으므로, 최적화 수정은 새 버전에
포함하여 출시한 뒤 해당 버전의 DEX 최적화 상태를 확인한다.
