# 서버 정본 기반 스테이지 해금 설계

**상태:** 승인됨

**작성일:** 2026-08-31

**대상 저장소:** `backend-deprecated`, `frontend`

## 배경

현재 통화 스테이지의 잠금 여부를 서버와 iOS 앱이 각각 계산한다. 서버의 캐릭터 상세 API는 `stages[].unlocked`를 내려주지만, 스테이지 선택 화면은 이 값을 사용하지 않고 `RelationshipStage` 캐시를 바탕으로 `CallStage.all(for:)`를 호출한다.

이 구조에는 두 가지 문제가 있다.

1. `member_character.stage`는 마지막으로 클리어한 관계 스테이지를 뜻하지만, 서버와 클라이언트가 모두 해당 숫자까지만 해금된 것으로 계산한다. 1단계를 성공해 `stage=1`이 되더라도 2단계가 잠긴 상태로 남는다.
2. 통화 성공 후 앱이 로컬 관계 캐시만 갱신하므로, 결과 화면을 닫고 다시 들어가는 경로와 결과 화면에서 바로 다음 단계로 가는 경로가 서로 다른 계산 결과를 사용할 수 있다.

통화 시작 시 서버는 `mission_stage = current_stage + 1`로 도전 단계를 정하고, 성공 시 `stage`를 `mission_stage`까지 올린다. 따라서 `stage`의 의미는 현재 도전할 단계가 아니라 마지막으로 클리어한 단계이다.

## 목표

- 서버의 `GET /api/v1/characters/{character_id}` 응답에 포함된 `stages[].unlocked`를 모든 스테이지 잠금 판단의 단일 정본으로 사용한다.
- 1단계 성공 후 결과 화면의 버튼을 누르지 않고 나갔다가 다시 들어가도 2단계가 해금되어 있어야 한다.
- 결과 화면에서 바로 다음 단계로 가는 경로도 동일한 서버 응답을 사용해야 한다.
- API 조회 실패 시 클라이언트가 관계 캐시로 잠금 상태를 추측하지 않아야 한다.
- 기존 관계 뱃지, 여자친구 여부, 대화 말투에 사용되는 `RelationshipStage`의 역할은 유지한다.

## 비목표

- 관계 단계 저장 구조나 `member_character.stage`의 의미를 변경하지 않는다.
- 통화 성공 판정과 chat-svc 정산 로직을 변경하지 않는다.
- 단계 카드의 시각 디자인과 결과 화면의 카피를 개편하지 않는다.
- 모든 캐릭터 진행 정보를 관리하는 전역 상태 저장소를 새로 만들지 않는다.
- 스테이지가 없는 캐릭터에게 임의의 로컬 스테이지를 생성하지 않는다.

## 서버 계약

### 단계 의미

- `stage=0`은 아직 어떤 관계 스테이지도 클리어하지 않은 상태이다.
- `stage=1`은 1단계를 클리어한 상태이다.
- `stage=2`는 2단계까지 클리어한 상태이다.
- `stage=3`은 모든 관계 스테이지를 클리어한 상태이며 여자친구 상태이다.

### 해금 계산

서버는 캐릭터의 실제 콘텐츠 카탈로그에 존재하는 `stage_options`만 대상으로 다음 규칙을 적용한다.

관계 스테이지의 해금 조건은 다음과 같다.

```text
unlocked = option.index <= min(stage + 1, relationship_top)
```

이 규칙에 따라 관계 스테이지의 결과는 다음과 같아야 한다.

| 현재 stage | 클리어한 단계 | 해금된 관계 스테이지 |
|---|---|---|
| 0 | 없음 | 1 |
| 1 | 1 | 1, 2 |
| 2 | 1, 2 | 1, 2, 3 |
| 3 | 1, 2, 3 | 1, 2, 3 |

보너스 스테이지의 해금 조건은 다음과 같다.

```text
unlocked = stage >= relationship_top
```

`relationship_top`은 해당 캐릭터의 관계 스테이지 중 가장 높은 번호이다. 중간 관계 스테이지의 콘텐츠 세트가 없으면 다음 번호를 임의로 건너뛰지 않는다. 이 경우 서버 응답에 플레이 가능한 다음 단계가 없을 수 있으며, 클라이언트는 이를 그대로 표시해야 한다.

### 응답 일관성

- `stages`에는 실제 콘텐츠 세트가 있는 단계만 포함한다.
- `stages[].unlocked`는 인증된 회원의 진행 상태를 반영한다.
- `available_stages`는 호환성을 위해 유지하며, `stages` 중 `unlocked=true`인 단계 번호와 일치해야 한다.
- 인증이 없거나 회원 진행을 확인할 수 없으면 서버는 비로그인 계약에 따라 1단계만 해금한다.

## 클라이언트 모델 경계

`CallStage`는 서버 응답을 화면 표현에 맞게 바꾸는 값 객체로 유지한다. 다만 잠금 여부를 계산하지 않고 서버 값을 복사해야 한다.

서버 응답을 화면 모델로 변환하는 작은 `CallStageCatalog` 경계를 둔다.

```swift
struct CallStageCatalog: Equatable {
    let stages: [CallStage]

    init(validating detail: CharacterProfileDetail) throws

    var firstPlayable: CallStage? { get }
    func nextPlayable(after index: Int) -> CallStage?
    func stage(index: Int) -> CallStage?
}
```

검증 실패는 `CallStageCatalogError.emptyStages` 또는 `CallStageCatalogError.duplicateIndex(Int)`로 구분한다. 화면은 두 오류를 모두 서버 카탈로그를 사용할 수 없는 상태로 처리하고 다시 시도 동작을 제공한다.

각 `CallStage`는 다음 규칙으로 만들어야 한다.

- `index`는 `CallStageOption.index`를 사용한다.
- `name`은 `CallStageOption.label`을 사용한다.
- `isUnlocked`는 `CallStageOption.unlocked`를 그대로 사용한다.
- 관계 스테이지의 `isCleared`는 `option.index <= detail.stage`로 정한다.
- 보너스 스테이지는 관계 진행의 클리어 표시 대상이 아니므로 `isCleared=false`로 둔다.
- `isPlayable`은 기존과 같이 `isUnlocked && !isCleared`를 사용한다.

`RelationshipStage`는 관계 뱃지, 여자친구 여부, 대화 말투를 위한 캐시로만 사용한다. `CallStage.all(for:)`와 같이 잠금을 계산하는 API는 제거하거나 잠금 판단 경로에서 완전히 제외한다.

## 스테이지 선택 화면 데이터 흐름

`CallStagePickerView`는 생성 시점에 로컬 단계 배열을 확정하지 않는다. 화면 진입 시 다음 순서로 서버 카탈로그를 불러온다.

1. 로딩 상태로 진입하고 통화 시작 버튼을 비활성화한다.
2. 인증 토큰을 포함해 `CharacterProfileAPI.fetch(characterID:)`를 새로 호출한다.
3. `detail.stages`가 비어 있지 않으면 `CallStageCatalog`를 만든다.
4. 서버 카탈로그의 `firstPlayable`을 가운데 카드로 선택한다. 플레이 가능한 단계가 없으면 마지막으로 해금된 단계를 선택하되 통화 버튼은 비활성화한다.
5. 같은 응답에서 이야기, 사진, 미리보기 영상을 구성한다.

캐릭터 상세 응답은 진행 상태에 민감하므로 iOS 요청은 로컬 URL 캐시를 무시하고 서버에 재검증해야 한다. 화면을 다시 열 때마다 새 `.task(id: character.id)`가 실행되어야 한다.

`detail.stages`가 비어 있거나 요청이 실패하면 로컬 계산으로 돌아가지 않는다. 화면은 단계 카드 대신 오류 안내와 다시 시도 동작을 제공한다. 이 실패 상태에서는 통화를 시작할 수 없다.

## 통화 성공 후 데이터 흐름

성공 종료 후에는 다음 순서로 상태를 갱신한다.

1. `POST /api/v1/calls/{call_id}/end` 응답의 `stage`를 기존 `RelationshipStage` 캐시에 반영한다.
2. 성공 결과가 확정된 뒤 캐릭터 상세 API를 새로 조회한다.
3. 새 응답으로 `CallStageCatalog`를 만들고, 방금 도전한 단계 뒤의 `nextPlayable`을 찾는다.
4. 결과 화면의 다음 단계 버튼은 이 서버 기반 `nextPlayable`이 있을 때만 노출한다.
5. 새 조회가 실패하면 다음 단계 버튼을 임의로 만들지 않는다. 사용자는 결과 화면을 닫은 뒤 스테이지 선택 화면의 재시도를 통해 다시 조회할 수 있다.

결과 화면에서 다음 단계 버튼을 누르지 않고 나가도 문제없다. 다음에 스테이지 선택 화면이 열릴 때 서버 카탈로그를 다시 조회하므로 새 해금 상태가 반영된다.

## 다른 소비 경로

스테이지 잠금을 계산하는 다음 경로도 같은 서버 카탈로그로 통일한다.

- 여자친구 상태에서 임의의 통화 장소를 고르는 `ContentView.openVideoCall`은 `detail.availableStages`로 번호를 고른 뒤 같은 응답의 `stages`에서 `CallStage`를 찾는다.
- 통화 중 의상을 바꾸는 `VideoCallView.changeStage`는 `wardrobe`의 `CallStageOption`을 사용하며 `CallStage.all(for:)`를 호출하지 않는다.
- 결과 화면의 다음 단계 계산은 `VideoCallView.nextStage`의 로컬 계산을 제거하고 성공 후 새로 조회한 서버 카탈로그를 사용한다.
- 잠긴 이유에 표시하는 이전 단계 이름은 `RelationshipStage.names`가 아니라 현재 서버 카탈로그에서 앞선 관계 단계의 `label`을 사용한다.

## 실패 처리

### 캐릭터 상세 조회 실패

- 스테이지 선택 화면은 실패를 명시하고 다시 시도 버튼을 제공한다.
- 로컬 관계 캐시를 이용해 잠금을 추측하지 않는다.
- 기존 카탈로그가 화면에 표시된 뒤 새로고침이 실패한 경우에도 통화 시작 직전의 서버 검증 결과만 사용한다. 새 화면 진입에서는 이전 화면 상태를 재사용하지 않는다.

### 통화 종료 후 재조회 실패

- 통화 결과 자체는 종료 API 응답으로 정상 표시한다.
- 직접 다음 단계로 가는 버튼만 숨긴다.
- `RelationshipStage` 캐시는 종료 응답의 `stage`로 갱신하므로 뱃지와 관계명은 정상적으로 유지한다.

### 서버 계약 위반

- `stages`가 비어 있거나 중복된 `index`가 있으면 카탈로그 생성을 실패시킨다.
- `available_stages`와 `stages[].unlocked`가 불일치하더라도 잠금 판단은 `stages[].unlocked`를 우선한다. 불일치는 진단 로그로 남긴다.
- 서버가 `unlocked=false`인 단계를 다음 단계로 내려주더라도 클라이언트는 시작하지 않는다.

## 테스트 전략

### backend-deprecated

라우트 테스트에서 실제 단계 카탈로그를 구성하고 다음 계약을 검증한다.

- `stage=0`이면 1단계만 해금된다.
- `stage=1`이면 1단계와 2단계가 해금된다.
- `stage=2`이면 1단계부터 3단계까지 해금된다.
- `stage=3`이면 모든 관계 스테이지와 보너스 스테이지가 해금된다.
- 각 응답의 `available_stages`는 `stages`에서 `unlocked=true`인 번호와 일치한다.

통화 생명주기 통합 테스트에서는 다음 순서를 검증한다.

1. `stage=0`인 회원이 통화를 시작하면 `mission_stage=1`이 된다.
2. 통화를 성공으로 종료하면 응답의 `stage=1`이 된다.
3. 직후 캐릭터 상세 API를 조회하면 2단계가 `unlocked=true`로 반환된다.

### frontend

`CallStageCatalog` 단위 테스트에서 다음 동작을 검증한다.

- 로컬 `RelationshipStage` 값과 무관하게 `CallStage.isUnlocked`가 서버 `unlocked`와 일치한다.
- `detail.stage=1`일 때 1단계는 클리어 상태이고, 서버가 해금한 2단계가 첫 플레이 가능 단계가 된다.
- 보너스 스테이지는 서버가 해금한 경우에만 플레이 가능하다.
- 중복 단계 번호와 빈 목록을 거부한다.
- `nextPlayable(after:)`가 서버가 잠근 단계를 건너뛰어 시작하지 않는다.

시뮬레이터 E2E에서는 다음 사용자 경로를 확인한다.

- 1단계 성공 후 결과 화면의 다음 단계 버튼으로 2단계에 진입할 수 있다.
- 1단계 성공 후 결과 화면을 닫고 도전 중인 캐릭터 목록에서 다시 들어가도 2단계가 해금되어 있다.
- 앱을 종료하고 다시 실행한 뒤에도 2단계가 해금되어 있다.
- 캐릭터 상세 API가 실패하면 잠금 상태를 추측하지 않고 재시도 화면이 표시된다.

## 배포 순서

1. `backend-deprecated`의 해금 계산과 계약 테스트를 먼저 배포한다. 기존 앱은 이미 `stages`를 디코딩하지만 선택 화면의 잠금에는 사용하지 않으므로 서버 변경은 하위 호환된다.
2. 서버 응답을 확인한 뒤 iOS 앱을 배포한다.
3. 로컬 배포 이미지로 `backend-deprecated`와 프런트엔드를 다시 띄우고 시뮬레이터 E2E를 수행한다.
4. 로그에서 캐릭터 상세 응답의 `stage`, `stages[].unlocked`, 선택된 `mission_stage`를 한 묶음으로 확인한다.

## 기준선 및 작업 환경

- `backend-deprecated`는 검토 시점에 깨끗한 `main`이며 `origin/main`과 같은 `40aa5e5`다. `45cf1e2` 이후 변경은 마이그레이션 038 보강과 채팅 스트림 SSE 수정이고, 스테이지 해금 계산은 바뀌지 않았다.
- 구현은 변경과 검증을 분리하기 위해 최신 `origin/main`에서 만든 별도 작업 공간에서 시작한다.
- `frontend`는 검토 시점에 `origin/main`과 같은 `51548e0`이며, 말풍선 문장 분할 기능이 이 기준선에 포함되어 있다. 스테이지 작업은 이 동작을 회귀시키지 않아야 한다.

## 완료 기준

- 서버가 스테이지 잠금의 유일한 계산 주체가 된다.
- iOS 스테이지 선택 화면에는 `RelationshipStage` 기반 잠금 계산이 남지 않는다.
- 1단계 성공 직후와 재진입 후 모두 2단계가 해금된다.
- 결과 화면의 다음 단계 버튼과 스테이지 선택 화면이 동일한 서버 카탈로그를 사용한다.
- API 실패 시 잠금 상태를 추측하지 않고 안전하게 통화를 차단한다.
- 서버 계약 테스트, iOS 단위 테스트, 전체 iOS 테스트와 시뮬레이터 E2E가 모두 통과한다.
