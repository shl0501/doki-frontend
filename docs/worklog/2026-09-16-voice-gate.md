# 2026-09-16 · 통화 음성 입력 — 손가락을 판정기로 바꾼다

## 무엇을 바꿨나

받아쓰기 구간을 **사람이 버튼으로 여닫던 것**을, 소리를 보고 스스로 판정하는
`VoiceGate` 가 대신 여닫게 했다. 마이크 버튼은 음소거가 됐다.

```
새 파일   IOS/dokilabs/Services/MicActivity.swift   입력 소리 크기 계측 (원자 정수 하나)
          IOS/dokilabs/Services/VoiceGate.swift     여닫이 판정 + 콜백
수정      IOS/dokilabs/Services/CallAudioDevice.swift  입력 탭에서 크기를 잰다
          IOS/dokilabs/Views/VideoCallView.swift       배선 · 자동 전송 · 버튼 의미 교체
머지      origin/feat/webrtc-stt-ios → main            (회선 쪽 구현을 가져왔다)
```

## 왜

요청은 "항상 듣고, 몇 초 조용하면 자동 전송, 마이크 버튼은 음소거" 였다.

그런데 기존 구현(`feat/webrtc-stt-ios`, 9/5)이 **일부러** 항상-열림을 피했고 그
근거가 코드에 적혀 있었다.

> 늘 받아쓰면 옆사람 말이나 TV 소리가 한 턴을 먹는데, 한 통화가 열 턴뿐이라 그 한 번이
> 판을 끝낸다. 요금도 통화 시간만큼 나간다.

그 근거는 버릴 것이 아니다. 그래서 **회선은 그대로 두고 손가락만 대체**했다. 구간은
여전히 실제 발화 동안에만 열리므로 요금과 소음 노출은 예전과 같고, 사용자는 누르지
않는다. 소음뿐이던 구간은 빈 자막으로 끝나고, 빈 자막은 전송하지 않는다.

## 어떻게 — 세 부품

```
CallAudioDevice 입력 탭 (실시간 스레드)
   └ 크기를 재어 MicActivity 에 정수로 남긴다
VoiceGate (메인, 0.1초마다)
   └ 창의 최대값을 읽어 문턱·시간만 따진다 → onOpen / onClose
VideoCallView
   └ onOpen  → voice.setDictating(true)    구간 열림
     onClose → voice.setDictating(false)   구간 닫힘
     onTranscript(final) → autoSendDictation()
```

### 오디오 스레드에 아무것도 얹지 않는다

크기 재기는 실시간 스레드에서 돌지만 하는 일은 포인터 산술과 곱셈뿐이고, 밖으로
나가는 것은 **원자 정수 하나**다. 문턱 판단은 전부 메인에서 한다. `SpeechActivity`
(스피커 쪽)가 이미 쓰던 규율을 그대로 따랐다 — `MicActivity` 는 그 짝이다.

### "최근 최대값" 인 이유

마지막 값 하나만 남기면 0.1초 사이에 지나간 봉우리를 놓친다. 말은 짧은 봉우리로
시작하는 일이 잦아 그 한 번을 놓치면 문이 늦게 열린다. 그래서 **읽을 때 비우는
최대값**이다.

### 크기를 `recording` 과 무관하게 재는 이유 — 닭이 먼저인 문제

`deliver()` 는 `guard recording` 으로 WebRTC 전송을 막는데, 그 앞에서 잰다.
구간이 열려야만 잰다면 문을 열 판단을 할 수 없어 영원히 안 열린다.

### 여닫이가 비대칭

열 때는 즉시, 닫을 때는 1.8초 기다린다. 말에는 단어 사이 빈틈이 있어 대칭으로 하면
문장 하나가 여러 토막으로 잘린다.

### 에코 방어

캐릭터가 말하는 동안에는 여는 문턱을 `500 → 1800` 으로 올린다. 스피커 잔향이 문을
열면 캐릭터의 말이 사용자 발화로 둔갑해 전송된다. `.voiceChat` 모드의 AEC 가 걸러
주지만 완전하지 않아 한 겹 더 뒀다. **이미 열려 있으면 올리지 않는다** — 끼어들기는
살아 있어야 한다.

## 자동 전송을 하지 않는 세 경우

```
빈 자막          소음뿐이던 구간. 오류가 아니므로 조용히 넘긴다
0.35초 미만      기침·부딪힘
입력창에 글이 있음  반쯤 친 문장이 제멋대로 나가면 안 된다 → 뒤에 붙이기만 한다
```

보낼 때는 기존 `sendMessage()` 를 그대로 탄다. 게스트 한도 같은 문지기가 자판으로
칠 때와 똑같이 걸려야 하기 때문이다.

## 손잡이 (VoiceGate.swift 상단)

```
openLevel                          500    여는 크기 (int16 RMS)
openLevelWhileCharacterSpeaks     1800    캐릭터가 말하는 동안
silenceToClose                     1.8s   이만큼 조용하면 닫는다
minSpeech                         0.35s   이보다 짧으면 전송 안 함
maxSpeech                           45s   한 구간 상한
tick                               0.1s   판정 주기
```

단위는 **int16 RMS** 다. 무음 바닥은 100 밑, 말소리는 2000~8000 언저리라 그 사이에
뒀다. 탭이 float32 를 주면 `noteInputLevel` 이 32767 을 곱해 같은 눈금으로 맞춘다 —
문턱 상수를 한 벌만 쓰기 위해서다.

## 다음 세션이 알아야 할 것

### 2026-09-16 후속 진단 — 권한과 화면 계측

새 설치에서 마이크 권한을 명시적으로 요청한 뒤에만 `beginListening()`을 호출하도록
바꿨다. 통합 로그가 잡히지 않는 환경에서도 고장 지점을 가를 수 있도록 통화 화면에
임시로 `MIC tap / peak / OPEN|CLOSED`를 표시한다. `tap=0`이면 캡처 경로,
`tap>0 peak=0`이면 무음 입력, peak가 오르는데 CLOSED면 문턱 문제다. 정상 동작 확인
후 이 진단 문구를 제거한다.

진단 빌드를 처음 설치할 때 로컬 `Secrets.xcconfig` 없이 빌드해 `GIDClientID`가 빈
앱으로 기존 설치본을 덮어썼고, `AppConfig.swift`의 설정 검증에서 시작 즉시
`SIGTRAP`이 났다. STT 변경의 크래시는 아니었다. 기존 정상 DerivedData 앱 번들의
로컬 빌드 설정을 재사용해 다시 빌드·설치했고, 번들의 `GIDClientID`가 채워진 것과
재실행 뒤 치명 로그가 없는 것을 확인했다. 이후 진단 빌드도 반드시 로컬 비밀 설정을
포함해야 한다.

### 운영에 가려면 게이트웨이 짝도 머지해야 한다

받아쓰기는 `streaming-gateway` 가 한다. 그 구현은 `feat/webrtc-stt` 브랜치에 있고
**아직 main 에 없다.** 로컬 게이트웨이 체크아웃이 그 브랜치라 시뮬 검증은 되지만,
운영 반영은 그쪽 머지·배포가 함께 필요하다.

### 남은 UI — 받아쓰기 패널의 "다시 / 넣기"

자동 전송이 붙으면서 그 두 버튼은 대부분 뜨지 않는다(확정 자막이 바로 전송되고
`dictated` 가 비워진다). 입력창에 친 글이 있을 때만 "넣기" 경로로 들어간다.
지워도 되는지는 써 보고 정하는 게 낫다 — 지금은 수동 보정 수단으로 남겨 뒀다.

### 시뮬레이터의 한계

시뮬은 스피커→마이크 되먹임이 없어 **에코 방어 문턱이 검증되지 않는다.**
`openLevelWhileCharacterSpeaks` 는 실기기에서만 판가름 난다. 증상별 처방:

```
캐릭터 말하는 중에 내 말이 안 잡힌다   → 이 값을 내린다
캐릭터 목소리가 저 혼자 전송된다       → 이 값을 올린다
```

## 2026-09-17 · 실행 중 크래시 — 캡처 탭 중복 설치

- 크래시 위치는 `CallAudioDevice.installCaptureTap()`의 `installTap(onBus: 0)`이었다.
  AVFAudio가 Objective-C 예외를 던져 WebRTC worker thread에서 `SIGABRT`로 종료됐다.
- `beginMonitoring()`이 VAD용 입력 탭을 설치해 캡처 엔진을 돌리는 동안,
  `initializeRecording()`도 같은 bus 0 탭을 제거·재설치했다. 두 함수는 각각 메인과
  WebRTC worker에서 올 수 있는데 상태와 AVAudioEngine 조작에 직렬화가 없었다.
- 재생 전용 `engine`의 구성 변경 콜백도 별도 `captureEngine`의 탭을 재설치하고 있었다.
  서로 다른 엔진인데 함께 탭이 사라진다는 전제가 잘못됐다.
- 수정: VAD와 WebRTC가 입력 탭 하나를 공유한다. `captureTapInstalled`로 설치 여부를
  추적하고, 설치·제거·캡처 엔진 시작/종료를 `NSRecursiveLock`으로 직렬화했다. 재생
  엔진 구성 변경 시 캡처 탭을 건드리는 코드와 실행 중인 캡처 엔진에 `start()`를 다시
  호출하는 경로도 제거했다.

### 죽은 코드를 하나 지웠다

`toggleDictation()` — 버튼이 음소거가 되면서 부르는 곳이 없어졌다.
## 04:20 통화 시작 오류 — 만료 인증 재시도 누락

- 화면 관측: 오류 팝업이 뜬 시점에 `MIC tap 0 · peak 0 · CLOSED`였다. VoiceGate가
  실패한 것이 아니라, 그보다 앞선 `CallSessionAPI.start`가 실패해 VoiceGate를 아직
  시작하지 않은 상태다.
- 서버 검증: 화면의 캐릭터는 이서연(ID 2)이며, 새 게스트 토큰으로
  `POST /api/v1/conversations/2/calls`를 호출하면 `201`, 테스트 판 abandon은 `204`였다.
  API와 캐릭터 통화 설정은 정상이다.
- 원인: 대화 API에는 있던 `401 → GuestSession.refresh() → 1회 재시도`가
  `CallSessionAPI`에만 빠져 있었다. 오래 남은 시뮬레이터 인증이 만료되면 실제 이유를
  버리고 `badServerResponse`로 바꿔 모든 실패를 같은 팝업으로 보였다.
- 수정: 통화 POST도 401에서 세션을 갱신하고 한 번 재시도한다. 재시도 후에도 실패하면
  서버의 문자열 `detail` 또는 HTTP 상태별 메시지를 화면에 보여 준다. 토큰 값은 로그에
  남기지 않고 경로와 상태 코드만 `AuthLog`에 기록한다.
## 04:36 재실패 — 최신 빌드가 아닌 산출물을 설치한 실수

- `xcodebuild`가 실제로 갱신한 산출물은 DerivedData의 `dokilabs-aays...` 아래였지만,
  설치 명령은 설정값을 참고했던 예전 `dokilabs-gxred...` 경로를 계속 가리켰다.
- 그 결과 소스와 최신 빌드는 `6149b98`을 포함했어도 시뮬레이터에는 9월 4일 구버전이
  설치됐다. 구버전 바이너리에는 ASCII 진단 문자열 `Call session POST`도 없었다.
- 최신 산출물은 04:30 생성 시각과 위 진단 문자열로 식별했다. 설치 후 빌드 산출물과
  시뮬레이터 앱의 `dokilabs.debug.dylib` SHA-256이 동일함을 확인했다.
- 다음 세션은 DerivedData 경로를 하드코딩하지 말고, 해당 빌드의
  `TARGET_BUILD_DIR/WRAPPER_NAME`을 조회하거나 명시적인 `-derivedDataPath`를 사용해야 한다.

## 04:58 STT 미동작 — TURN 포트 고갈과 재접속 횟수 초기화

- 직접 화면에서 통화 진입과 `MIC tap` 증가는 확인됐지만 게이트웨이는 모든 세션이
  `pc_state=connecting`에 머물렀고 `asr_level`은 한 건도 없었다. 따라서 STT는 아직
  동작한 것이 아니었다.
- coturn 로그의 직접 원인은 `create_relay_ioa_sockets: no available ports`였다. 로컬
  릴레이 범위 `49160–49200`의 41개 포트가 모두 사용 중이었다.
- iOS가 remote answer를 적용한 직후 실제 ICE 연결 전인데도 `reconnectAttempts=0`으로
  되돌렸다. 실패할 때마다 백오프가 항상 1초로 재시작되어 TURN 할당을 폭주시켰다.
- 수정: 재접속 횟수는 `RTCPeerConnectionState.connected`가 실제 도착했을 때만 0으로
  만든다. answer 적용 뒤 상태도 `연결됨`이 아니라 `연결 중`으로 유지한다.

## 05:26 실제 화면 녹화 — 음성 경로는 성공, 공급사 크레딧에서 실패

사용자가 남긴 8초 화면 녹화를 1초 단위로 확인했다. `MIC tap`은 계속 증가했고
`peak 143 → 134 → 157 → 166`, `CLOSED → OPEN`이 관측됐다. 게이트웨이의 파일
로그에서도 같은 세션에 `datachannel`, `inbound_track`, `ctrl_in(asr_start/stop)`,
`asr_level`이 모두 남았다. 즉 iOS 마이크 → VoiceGate → WebRTC → 게이트웨이까지는
실제로 동작한다.

자막이 비었던 직접 원인은 OpenAI 전사 요청의 HTTP 429였다. 응답은 조직에 남은
크레딧이 없다고 명시했다. 기존 게이트웨이는 이 오류를 빈 최종 자막으로 바꿔 앱에
보내서, 화면에서는 무음과 장애를 구분할 수 없었다.

그래서 전사 실패는 이제 `asr_error`로 보낸다. 공급사 응답 전문은 숨기고
`quota_exhausted`/`transcription_failed` 코드와 사용자용 문장만 전달한다. iOS는 이를
받으면 VoiceGate를 멈춰 실패 요청 반복을 막고 오류를 화면에 표시한다. 실제 문장
전사는 크레딧이 있는 API 키가 주입돼야 완료된다.

## 12:09 최신 앱 실행 직후 크래시 — 로컬 Secrets 누락

- 최신 STT 빌드를 만들었던 작업 사본에는 gitignored `IOS/Config/Secrets.xcconfig`가
  없었다. 빌드는 성공했지만 시작 시 `GoogleAuthService.configure()`가
  `GIDClientID`를 강제 조회하면서 SIGTRAP으로 종료됐다.
- 다른 정상 작업 사본의 로컬 설정을 값 노출 없이 현재 작업 사본에 복원하고, 번들에
  `GIDClientID`가 실제 치환됐는지 확인한 뒤 다시 빌드·설치했다.
- 재발 방지로 Google 설정 누락을 앱 전체의 시작 크래시로 만들지 않게 했다. 이제 앱은
  정상 실행되고 Google 로그인만 명확한 “설정되지 않음” 오류를 낸다. 탐색·통화·STT는
  로그인 공급자 설정 하나 때문에 같이 죽지 않는다.
