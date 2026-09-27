# 공식 로그인 로고 적용 · 2026-09-28

사용자 요청에 따라 직접 그린 아이콘 대신 공급자 원본 리소스를 사용한다.

## 출처 및 변환

- Google: https://developers.google.com/identity/branding-guidelines?hl=en
  - 원본: https://developers.google.com/static/identity/images/g-logo.png
  - 공식 페이지의 최신 그라데이션 G PNG. 200×204 원본을 수정 없이 iOS/Android/WEB에 복사. 20pt/dp/px 영역에 비율 유지하여 표시.
  - SHA-256: `d1ce9c2af0b10a7333abc99bc706f9a6a199e5b65bf3e3009624f076b8638e6a`
- Kakao: https://developers.kakao.com/tool/resource/login
  - 원본: https://developers.kakao.com/tool/images/resource/preview/login-complete-ko.svg
  - 다운로드한 공식 SVG의 심볼 path·fill을 그대로 사용. 버튼 배경/라벨만 제외하고 viewBox로 심볼 영역 분리. Android VectorDrawable은 같은 path와 좌표 이동만 사용한다.
- Apple: https://developer.apple.com/documentation/authenticationservices/asauthorizationappleidbutton
  - iOS `ASAuthorizationAppleIDButton(type: .continue, style: .black)` 공식 컴포넌트 사용. Apple이 로고·현지화 문구·간격을 렌더링한다.
  - 클릭은 기존 AppleSignInCoordinator 인증 흐름에 연결. 로딩 중 비활성화 유지.
  - Android/웹에는 기존 Apple 로그인 기능이 없어 새 인증 기능이나 작동하지 않는 버튼을 추가하지 않았다.

## 검증

- Android assembleDebug, iOS Simulator Debug xcodebuild, WEB production build 모두 성공.
- 기존 로그인 세션을 건드리지 않고 별도 브라우저 context에서 웹 모바일 로고 로딩/크기 확인.
- 소셜 로그인 요청/로그아웃/회원탈퇴 없이 UI와 빌드만 검증.
- 로그인 배경의 android.resource URI가 공용 영상 캐시의 HTTP 데이터 소스로 전달되지 않도록 DefaultDataSource 래퍼도 적용. 로컬 리소스는 기본 리더, 원격 영상은 캐시 사용.
- 아직 스토어·웹 배포하지 않음.
