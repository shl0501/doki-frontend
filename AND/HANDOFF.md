# dokilabs Android Handoff

> **위치**: 이 프로젝트는 `frontend/AND` 에 있다(2026-09-05 이전에는 `~/Desktop/dokilabs-and`).
> iOS(`frontend/IOS`)·WEB(`frontend/WEB`) 과 한 레포에 있어야 iOS 가 바뀔 때 같이 따라갈 수 있다.
>
> **로컬 준비물**: `local.properties`(`sdk.dir=...`)는 기기마다 달라 커밋하지 않는다.
> 새로 받은 곳에서는 직접 만들어야 한다.

## Goal

`/Users/leesanghyeon/Desktop/dokilabs-ios-2/frontend/IOS`의 SwiftUI iOS 앱을 기반으로, 비어 있던 `frontend/AND`에 Android 네이티브 앱을 구성한다.

현재 방향은 Kotlin + Jetpack Compose 앱이다. iOS 코드를 그대로 복사하는 것이 아니라, iOS의 디자인 토큰/모델/화면 흐름/리소스를 Android 구조로 포팅 중이다.

## Current State

생성된 Android 프로젝트:

- Gradle wrapper: `gradlew`, `gradlew.bat`, `gradle/wrapper/*`
- Gradle files: `settings.gradle`, `build.gradle`, `app/build.gradle`, `gradle.properties`, `local.properties`
- Android app module: `app/`
- Package: `com.dokilabs.android`
- Main activity: `app/src/main/java/com/dokilabs/android/MainActivity.kt`

포팅한 주요 코드:

- `app/src/main/java/com/dokilabs/android/ui/AppTheme.kt`
  - iOS `AppTheme.swift` / `DESIGN.md` 기반 색상, 타이포그래피 토큰
- `app/src/main/java/com/dokilabs/android/data/Models.kt`
  - iOS `Models.swift` 기반 Character/Post/Shorts/Chat/Plan/CallStage 모델
  - 로컬 샘플 캐릭터/게시글/숏츠/채팅 fixture 제거 완료
- `app/src/main/java/com/dokilabs/android/network/DokiApiClient.kt`
  - OkHttp 기반 API client
  - Android emulator -> host API 접근용 `10.0.2.2` 처리
  - 백엔드 `Invalid host header` 회피를 위해 `Host: 127.0.0.1:{port}` 보정
- `app/src/main/java/com/dokilabs/android/network/DokiRepository.kt`
  - iOS API 흐름 기반 Android repository
  - 게스트 로그인, 탐색, 탐색 스와이프 기록, 팔로우/언팔로우, 숏츠, 숏츠 좋아요, 대화 목록, 대화 이력/전송, 팔로잉 목록, 좋아요한 숏츠/갤러리 목록 연결
  - 최신 iOS 기준 내 정보, 공지사항, 운영 설정, 약관, 차단 목록, 신고/차단 API 연결
- `app/src/main/java/com/dokilabs/android/MainActivity.kt`
  - Compose 단일 상태 머신 방식으로 화면 구성
  - 로그인, 탐색, 검색, 검색 결과, 스와이프형 탐색 카드, 숏츠 3열 그리드, 숏츠 전체화면 플레이어, 통화 목록, 채팅방, 프로필, MY, 팔로잉 전체보기, 플랜, 모닝콜, 통화 단계 선택, 연결 화면, 영상통화 화면 포함
  - 탐색은 최신 iOS처럼 풀스크린 미디어 위에 하단 바가 떠 있는 구조로 동작한다. CTA 영역에 하단 바 높이만큼 여백을 둬 서로 겹치지 않는다.
  - 탐색 스와이프는 현재 카드와 다음 카드 2장을 겹쳐 두고, 드래그 중 뒤 카드가 커지며 올라오는 방식으로 수정했다.
  - 원격 영상은 Android 기본 `VideoView` 대신 Media3 ExoPlayer `PlayerView`로 렌더링한다. `texture_view` 기반 `PlayerView` XML을 사용해 에뮬레이터 스크린샷에서 영상이 검게 캡처되던 문제까지 해결했다.
  - 탐색은 앞 카드만 재생하고 뒤 카드는 준비/대기 상태로 둬서 iOS처럼 불필요한 동시 재생을 줄였다.
  - 하단 바는 iOS `CustomBottomBar` 구조에 맞춰 34x26 아이콘 캡슐, 8sp 라벨, 18dp 라운드 컨테이너로 맞췄다. 탐색에서는 오버레이로 표시하고 프로필/채팅방/숏츠 플레이어/통화 화면에서는 숨긴다.
  - 통화 탭은 iOS `ChatListView`처럼 여자친구/도전 중 세그먼트와 빈 상태를 사용한다. 서버 대화가 0개면 탭 없이 빈 상태만 표시한다.
  - MY 탭은 iOS `SettingsView`에 맞춰 헤더, 크레딧 칩, 프리미엄 배너, 모닝콜 티저, 관심 캐릭터, 좋아요한 숏츠/게시물, 설정 행으로 구성했다.
  - 프로필은 iOS `ProfileView`처럼 거의 한 화면 높이의 히어로, 좌상단 뒤로 버튼, 하단 이름/나이/직업, 팔로우 하트, 잠긴 채팅 버튼, `프로필 소개` 카드 오버레이, 3단계 관계 사다리, 통화 CTA, `게시물 / 너에게만` 탭으로 재구성했다.
  - 프로필 진입 시 `/api/v1/characters/{id}`, `/api/v1/characters/{id}/gallery`, `/api/v1/shorts?character_id={id}`를 호출해 캐릭터 상세/갤러리/캐릭터별 숏츠로 교체한다. 실패 시 기존 탐색 데이터로 폴백하되 전체 게시물을 섞지 않는다.
  - 관계 판정은 iOS `RelationshipStage.girlfriend == 3` 기준에 맞춰 `stage >= 3`일 때만 여자친구/채팅 해금으로 본다.
  - 탐색 정보 패널은 iOS처럼 캐릭터 설명 문단을 제거하고 이름 행 우측 하트, 나이/직업, 통화 CTA, 채팅/프로필 버튼 순서로 맞췄다.
  - 설정은 알림 권한, 계정 상태, 차단 목록, 공지 목록/상세, 앱 정보, 서버 약관 하위 화면까지 연결했다.
  - 프로필 우상단 관리 메뉴에서 캐릭터 신고와 차단을 실행할 수 있다.
  - 게스트 진입 상태는 앱 재시작 후에도 유지하며 설정에서 로그인 화면으로 돌아갈 수 있다.
  - API 데이터만 사용. 실패/빈 응답 시 local sample media fallback 없이 빈 상태 표시

로컬 미디어 리소스:

- 포팅해뒀던 샘플 이미지/영상은 제거했다.
- 화면은 API가 내려주는 `profile_photo_url`, `profile_video_url`, `thumbnail_url`, `video_url`, `variants` 기반으로만 미디어를 렌더링한다.
- URL이 비어 있거나 API 응답이 비면 로컬 사진/영상 fallback 없이 빈 상태/중립 배경을 보여준다.

원본 위치:

- iOS app: `/Users/leesanghyeon/Desktop/dokilabs-ios-2/frontend/IOS/dokilabs`
- Design spec: `/Users/leesanghyeon/Desktop/dokilabs-ios-2/frontend/DESIGN.md`

## Build Status

`./gradlew assembleDebug`, `./gradlew testDebugUnitTest`, APK 설치/실행 성공 확인 완료.

마지막 성공 출력:

- `:app:compileDebugKotlin`
- `:app:compileDebugJavaWithJavac`
- `:app:dexBuilderDebug`
- `:app:packageDebug`
- `:app:assembleDebug`
- `:app:installDebug`
- `BUILD SUCCESSFUL in 16s`

생성 APK:

- `app/build/outputs/apk/debug/app-debug.apk`

실행 확인:

- AVD: `doki_pixel`
- Device: `emulator-5554`
- `./gradlew installDebug` 성공
- `adb shell am start -n com.dokilabs.android/.MainActivity` 성공
- 로그인 화면 표시 확인
- `게스트로 둘러보기` 탭 후 탐색 화면 표시 확인
- 탐색은 하단 바 없이 풀스크린 표시 확인
- 탐색 영상 Media3 `PlayerView`/`TextureView` bounds `[0,0][1080,2400]` 확인
- 탐색 스와이프 후 다음 캐릭터 카드로 전환 확인
- 탐색 좌상단 뒤로 버튼 후 숏츠 화면 복귀 및 하단 바 표시 확인
- 숏츠 탭 진입 시 iOS처럼 3열 썸네일 그리드 표시 확인
- 숏츠 그리드 타일 탭 시 전체화면 플레이어 진입 및 영상 재생 확인
- 탐색 캡처 `/tmp/doki-explore-final.png`에서 API 원격 영상이 검은 화면 없이 렌더링되는 것 확인
- 프로필 화면 히어로, `프로필 소개` 버튼, 소개 카드 앞면/뒷면, 관계 사다리, `게시물 / 너에게만` 탭 표시 확인
- 프로필 캡처 `/tmp/doki-profile-final.png`에서 피드 탭이 화면 안에 들어오고 원격 영상이 정상 렌더링되는 것 확인
- 하단 바 캡처 `/tmp/doki-bottom-final.png`에서 iOS형 하단 고정 바와 3열 숏츠 그리드 표시 확인
- 프로필 진입 후 캐릭터별 숏츠 API 호출 확인
- Media3 전환 후 `No content provider`/`FileNotFoundException` 원격 비디오 로그 미발생 확인
- MY 탭 iOS형 헤더/멤버십/모닝콜/좋아요 섹션 및 하단 바 표시 확인
- 통화 탭 서버 대화 0개 상태에서 iOS형 빈 상태 및 하단 바 표시 확인
- API 연결 확인
  - 실제 API host port: `8000`
  - Android `API_BASE_URL`: `http://10.0.2.2:8000`
  - `DokiRepository` logcat 확인:
    - `guest session ready`
    - `explore loaded count=7`
    - `shorts loaded count=12`
    - `conversations loaded count=0`
    - `following loaded count=0`
    - `liked shorts loaded count=0`
    - `liked gallery loaded count=0`
  - 탐색 화면에서 서버 응답 캐릭터/미디어 표시 확인

실행 중 관찰된 환경 이슈:

- 첫 실행 직후 에뮬레이터에서 `System UI isn't responding` 다이얼로그가 떴다.
- 로그상 `com.dokilabs.android` 크래시가 아니라 `com.android.systemui` ANR이었다.
- `Wait` 선택 후 앱은 정상 표시/동작했다.
- 처음 Android `API_BASE_URL`이 `http://10.0.2.2:8080`으로 잡혀 있었지만, host `8080`은 Adminer였다.
- 실제 API는 host `8000`에서 응답한다.
- `10.0.2.2:8000` 요청은 백엔드가 `Host` 헤더를 보고 `Invalid host header`를 반환했으므로 client에서 `Host: 127.0.0.1:8000`으로 보정했다.

남은 빌드 경고:

- `MainActivity.kt` 일부 Material icon이 deprecated 처리됨
  - `Icons.Filled.ArrowBack`, `Icons.Filled.VolumeUp`, `Icons.Filled.Send`
  - 빌드는 성공하므로 기능상 blocker는 아님

## Gradle / Environment Notes

처음에는 `dokilabs-and`가 빈 폴더였고 git repo도 아니었다.

JDK:

- 시스템 Java Runtime은 잡히지 않았다.
- Android Studio 내장 JBR이 있음:
  - `/Applications/Android Studio.app/Contents/jbr/Contents/Home/bin/java`
- `gradlew`에 fallback을 추가했다:
  - `JAVA_HOME`이 비어 있고 Android Studio JBR이 있으면 그 경로를 export

SDK:

- `local.properties` 추가:
  - `sdk.dir=/Users/leesanghyeon/Library/Android/sdk`

Gradle/AGP:

- 처음 AGP 9.0.1 + Kotlin plugin 조합에서 `Cannot add extension with name 'kotlin'` 충돌 발생
- AGP 8.6.0 + Kotlin 1.9.25로 낮춰 충돌 해결
- wrapper는 `gradle-8.10.2-all.zip`
- 한 번 `foundation-android:1.11.0`, `material3-android:1.4.0` 등 Kotlin 2.1 metadata 기반 Compose artifact가 섞여 `compileDebugKotlin`에서 실패했다.
- 현재는 Kotlin 1.9.25 + Compose compiler 1.5.15에 맞춰 Compose dependencies를 정렬했다.
  - `androidx.compose.ui:ui:1.7.6`
  - `androidx.compose.foundation:foundation:1.7.6`
  - `androidx.compose.material3:material3:1.3.1`
  - `androidx.compose.material:material-icons-extended:1.7.6`

## Commands Already Approved In This Session

시스템 approval prefix로 저장된 것:

- `["./gradlew", "assembleDebug"]`
- `["./gradlew", ":app:dependencies"]`

다른 세션에서는 다시 승인 필요할 수 있다. 사용자가 `--yolo` 모드로 Codex를 실행하면 승인 프롬프트가 줄어들 수 있지만, 현재 세션 내부에서 바꿀 수 있는 설정은 아니다.

## Next Steps

1. 대화/통화 API 연동 확장
   - 현재 대화 목록은 서버가 빈 배열이면 빈 상태 표시
   - 채팅방은 이력을 `GET /api/v1/conversations/{character_id}/messages` 로 받고, 보내기는 `POST /api/v1/conversations/{character_id}/messages:stream` 하나로 한다. UI 검증은 더 필요
2. 프로필 상세 기능 확장
   - 상세/갤러리/캐릭터별 숏츠 API는 연결됐다.
   - `게시물 / 너에게만` 탭 전환과 잠금 안내는 구현됐다.
   - 남은 것은 게시물 상세 뷰어와 갤러리 좋아요 토글이다.
3. 원격 영상 렌더링 고도화
   - 현재 원격 이미지: Coil `AsyncImage`
   - 현재 원격 영상: Media3 ExoPlayer `PlayerView`
   - iOS `StreamingCache` 수준으로 맞추려면 Media3 cache data source 계층 추가 검토
4. deprecated Material icon 경고 정리
   - `Icons.AutoMirrored.Filled.*`로 교체 가능
5. iOS API service들을 Android로 더 세분화 포팅
   - `AuthAPI.swift`
   - `ExploreAPI.swift`
   - `ShortsAPI.swift`
   - `ChatAPI.swift`
   - `CallSessionAPI.swift`
   - `FollowAPI.swift`
   - `LikesAPI.swift`
6. 실제 소셜 로그인 SDK 연동
   - Kakao Android SDK
   - Google Credential Manager
   - Apple OIDC는 서버 연동 방식 확인 필요
7. WebRTC/음성 통화 연동
   - iOS `RtcVoiceSession.swift`, `SpeechActivity.swift`, `CallMediaCache.swift` 참고
   - 현재 Android는 UI/flow skeleton만 있음

## Important Files

- `app/src/main/java/com/dokilabs/android/MainActivity.kt`
- `app/src/main/java/com/dokilabs/android/data/Models.kt`
- `app/src/main/java/com/dokilabs/android/network/DokiApiClient.kt`
- `app/src/main/java/com/dokilabs/android/ui/AppTheme.kt`
- `app/build.gradle`
- `build.gradle`
- `settings.gradle`
- `gradlew`
- `local.properties`

## Caveats

- 서버 API는 탐색/스와이프/팔로우/숏츠/좋아요/대화 일부가 연결됐다. 실패하거나 빈 응답이면 로컬 fallback 없이 빈 상태로 남긴다.
- 관계 단계는 iOS와 동일하게 1 `알아가는 중`, 2 `썸타는 중`, 3 `여자친구`로 취급한다. `stage == 3` 전에는 채팅 버튼이 잠김 상태다.
- 영상 재생은 Media3 ExoPlayer URL 기반이다. iOS의 `StreamingCache` 수준으로 맞추려면 Media3 cache 계층을 추가해야 한다.
- 숏츠 썸네일은 원격 URL을 Coil로 받는다. 첫 진입 직후에는 네트워크 로딩 동안 검은 타일이 잠깐 보일 수 있다.
- Material icons dependency를 사용 중이라 dependency resolution이 계속 중요하다.
- `local.properties`는 로컬 머신 경로를 포함한다. 다른 머신에서는 SDK 경로를 바꿔야 한다.
