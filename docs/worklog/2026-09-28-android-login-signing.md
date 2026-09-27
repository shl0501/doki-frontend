# Android Play 설치본 로그인 오류

## 확인한 증거

- 사용자 실기기 사진: Kakao `Android keyHash validation failed.`
- Google: 이미 기기에 있는 계정인데 앱은 계정이 없다고 안내하고 계정 추가로 보냄.
- `GoogleLogin.kt`가 `NoCredentialException`을 계정 부재로 단정하고 있었음.
- Play Console에서 공개 배포 인증서 다운로드, SHA-256이 Console의 Digital Asset Links 인증서와 일치함.

## 등록할 공개 인증서 지문

Package: `com.dokilabs.android`

- Play SHA-1: `EC:3C:F2:67:8C:6B:44:B4:86:2B:A9:CF:03:69:F1:8B:85:2F:D7:6D`
- Play SHA-256: `E0:98:87:16:67:43:3E:63:9A:39:52:0B:C9:57:65:BA:3F:6D:C5:85:80:16:D1:FF:48:19:A1:92:7C:EE:81:59`
- Kakao key hash (SHA-1 bytes → Base64): `7DzyZ4xrRLSGK6nPA2nxi4Uv120=`

업로드 키와 Play 배포 서명은 다르다. 기존 개발용 키를 지우지 말고 배포 서명을 추가해야 한다.

## 코드 수정 / 검증

- 명시적 Google 로그인 버튼에 `GetSignInWithGoogleOption` 사용.
- 인증 정보 조회 실패를 계정 부재로 단정하던 모달 및 강제 계정 추가 동선 제거.
- 코루틴 취소 전파 유지.
- `:app:assembleDebug` 성공, `git diff --check` 통과.
- 아직 Play 업데이트로 배포하지 않음. 실제 기기 Google 로그인 성공은 미확인.

## 남은 설정 / 확인

- 사용자가 올바른 Kakao 계정으로 전환함. `dokilabs` (1511245)의 `android key`가 Android local.properties의 Native App Key와 일치하는 것을 비공개 비교로 확인함.
- 기존 해시 3개에 Play 배포용 해시가 누락된 것을 확인. 3개 모두 유지하고 위 Play 해시만 추가하여 저장함. 새로고침 후 Android 키 수정 화면을 다시 열어 해시 4개와 패키지명 유지 확인 완료.
- 앱 Web client ID가 Google Cloud `dokilabs` 프로젝트 번호와 일치함. 기존 `dokilabs-android-play`는 ED:74:54:96:... 개발용 인증서였음. 기존 항목을 유지하고 실제 Play SHA-1로 `dokilabs-android-play-signing` 생성 완료.
- 요청받은 설치 계정을 Google OAuth 테스트 사용자로 추가함.
- 설정 변경 후 실제 Play 설치본 Kakao/Google 로그인 재확인 필요. Google 배포 서명 누락 설정을 수정했으며 실제 기기 재검증은 남음.

## 근거

- https://developers.kakao.com/docs/ko/android/getting-started
- https://developer.android.com/identity/sign-in/credential-manager-siwg-implementation
