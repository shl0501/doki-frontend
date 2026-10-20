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

## iOS 크레딧 인앱결제

iOS 충전 화면은 StoreKit 2 소모성 상품을 사용한다. 상품 ID는 서버의 `/api/v1/credits/packages`에서 받고 가격은 App Store가 돌려준 현지 가격을 보여 준다. 구매 전 `/api/v1/payments/iap/apple/status`로 판매 스위치와 Apple 검증 설정을 확인하고 회원별 `appAccountToken`을 거래에 싣는다. 서버가 크레딧 지급을 확인한 뒤에만 거래를 완료한다.

지급 요청에 실패한 거래는 앱 실행·로그인·복귀 때 재전송하고 충전 화면에서 수동으로 다시 시도할 수 있다. `dokilabs IAP Local` 스킴은 로컬 상품 미리보기용이며 실제 크레딧을 지급하지 않는다. 실제 Sandbox 구매와 서버 지급·중복 방지·환불 회수는 TestFlight 또는 개발 서명 기기에서 검증한다.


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

## Android 네이티브 라이브러리 페이지 정렬 검증

카메라 관찰 기능의 ONNX Runtime은 16KB 정렬 JNI 브리지를 포함한 1.22.0을 사용한다.
`AND/observation/consumer-rules.pro`는 JNI가 이름으로 찾는 Java 클래스와 메서드를 R8에서 보존한다.
네이티브 의존성을 변경할 때 최종 APK와 AAB의 64비트 ELF LOAD 세그먼트를 확인한다.

```sh
cd AND
python3 tools/check-native-page-alignment.py app/build/outputs/apk/release/app-release.apk
python3 tools/check-native-page-alignment.py app/build/outputs/bundle/release/app-release.aab
```

이 검사는 ELF 정렬만 확인한다. APK ZIP 정렬은 Android SDK의
`zipalign -c -P 16 -v 4 <APK>`로 별도 확인하고, 실제 16KB 페이지 기기에서의 실행 검증도 진행한다.

릴리스 JNI 연동은 Play 결제·AI 호출·권한 요청 없이 독립 실행기로 확인한다.
기본 AndroidX 테스트 실행기는 최적화된 앱에서 제거된 의존성을 참조할 수 있으므로,
릴리스 smoke 검사에는 테스트 APK에만 들어가는 플랫폼 Instrumentation 실행기를 사용한다.
검사 목적으로 프로덕션 AndroidX 클래스 보존 규칙을 추가하지 않는다.

```sh
cd AND
./gradlew -PinstrumentationBuildType=release \
  -PinstrumentationRunner=com.dokilabs.android.NativeSmokeInstrumentation \
  :app:assembleReleaseAndroidTest
adb -s <QA_DEVICE> install -r app/build/outputs/apk/release/app-release.apk
adb -s <QA_DEVICE> install -r app/build/outputs/apk/androidTest/release/app-release-androidTest.apk
adb -s <QA_DEVICE> shell am instrument -w \
  com.dokilabs.android.test/com.dokilabs.android.NativeSmokeInstrumentation
```

결과의 `nativeRoundTrip=passed`를 확인한다. 앱과 테스트 APK의 서명이 같아야 한다.
전체 계측 테스트에는 통화 진입 시나리오도 있으므로 이 검사에서 전체 테스트를 실행하지 않는다.
