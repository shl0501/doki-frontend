# Server-Authoritative Stage Unlock iOS Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** iOS 앱의 모든 통화 스테이지 잠금 판단을 `GET /api/v1/characters/{id}`의 `stages[].unlocked`로 통일하고, 성공 직후와 재진입 후 모두 서버가 해금한 다음 단계를 표시합니다.

**Architecture:** `CallStageCatalog`를 서버 DTO와 화면 모델 사이의 유일한 변환 경계로 추가합니다. 스테이지 선택 화면, 여자친구 자동 장소 선택, 통화 중 옷장, 성공 결과의 다음 단계가 모두 새 카탈로그를 사용하며, API 조회나 카탈로그 검증이 실패하면 로컬 `RelationshipStage`로 잠금 상태를 추측하지 않습니다.

**Tech Stack:** Swift 6, SwiftUI, Foundation URLSession, XCTest, Xcode 26.6, iOS 26.5 Simulator

**Spec:** `../specs/2026-08-31-server-authoritative-stage-unlock-design.md`

## Global Constraints

- 실행을 시작할 때 `superpowers:using-git-worktrees`를 사용하여 최신 `frontend/origin/main`에서 깨끗한 작업 공간을 만듭니다.
- 계획 작성 시 확인한 iOS 기준 커밋은 `90eb32a`이며, 실행 시 원격 기준이 바뀌었다면 관련 파일의 로컬 계산 경로를 다시 검색합니다.
- 현재 기본 체크아웃의 말풍선 문장 분할 변경은 보존하며, 이 스테이지 작업에 섞거나 덮어쓰지 않습니다.
- 서버 `stages[].unlocked`만 잠금 판단의 정본으로 사용합니다.
- `available_stages`는 호환성 검사용으로만 읽으며, 불일치할 때에도 `stages[].unlocked`를 우선합니다.
- `RelationshipStage`는 관계 뱃지, 여자친구 여부, 대화 말투 캐시로만 유지합니다.
- `detail.stages`가 비어 있거나 단계 번호가 중복되면 통화를 차단하고 다시 시도 경로를 제공합니다.
- 음성 재생은 이번 E2E 완료 조건에서 제외합니다. 영상과 서버가 보낸 텍스트가 정상적으로 표시되면 음성이 더미이거나 음소거 상태여도 통과로 판단합니다.
- 단계 카드의 시각 디자인과 결과 화면의 기존 문구는 유지합니다.

---

## File Map

- `IOS/dokilabs/Models/CallStage.swift`는 서버에서 변환된 한 단계의 화면 상태만 보유하며 `CallStage.all(for:)`를 제거합니다.
- `IOS/dokilabs/Models/CallStageCatalog.swift`는 서버 DTO 검증, 정렬, 클리어 표시, 첫 플레이 단계, 다음 플레이 단계 조회를 담당합니다.
- `IOS/dokilabs/Services/CharacterProfileAPI.swift`는 캐시를 우회하는 최신 프로필 요청을 생성합니다.
- `IOS/dokilabs/Views/CallStagePickerView.swift`는 로딩·성공·실패 상태를 관리하고 한 번의 프로필 응답으로 카드와 미디어를 구성합니다.
- `IOS/dokilabs/ContentView.swift`는 여자친구 자동 선택과 연결 화면의 로컬 폴백을 제거합니다.
- `IOS/dokilabs/Views/VideoCallView.swift`는 성공 후 서버 재조회와 옷장 단계 변환에 카탈로그를 사용합니다.
- `IOS/dokilabsTests/CallStageTests.swift`는 `CallStageCatalog` 계약 테스트로 전환합니다.
- `IOS/dokilabsTests/CharacterProfileAPITests.swift`는 요청 캐시 정책과 인증 헤더를 검증합니다.

### Task 1: 서버 DTO를 검증하는 `CallStageCatalog`를 추가합니다

**Files:**

- Modify: `IOS/dokilabs/Models/CallStage.swift:8-52`
- Create: `IOS/dokilabs/Models/CallStageCatalog.swift`
- Modify: `IOS/dokilabsTests/CallStageTests.swift:1-60`

**Interfaces:**

- Consumes: `CharacterProfileDetail.stage`와 `[CallStageOption]`을 사용합니다.
- Produces: `CallStageCatalog.init(validating:) throws`, `firstPlayable`, `nextPlayable(after:)`, `stage(index:)`를 제공합니다.
- Produces: `CallStage.previousName`은 현재 서버 카탈로그에서 바로 앞선 관계 단계의 `label`을 보유합니다.

- [ ] **Step 1: 기존 로컬 계산 테스트를 서버 계약 테스트로 교체합니다**

`CallStageTests.swift`의 `CallStage.all(for:)` 테스트를 제거하고, 아래 JSON 기반 테스트 헬퍼와 첫 두 테스트를 작성합니다. 이 시점에는 `CallStageCatalog`가 없으므로 빌드가 실패해야 합니다.

```swift
import XCTest
@testable import dokilabs

final class CallStageTests: XCTestCase {
    override func setUp() {
        super.setUp()
        RelationshipStage.clear()
    }

    override func tearDown() {
        RelationshipStage.clear()
        super.tearDown()
    }

    func testCatalogCopiesServerUnlockFlagsInsteadOfRelationshipCache() throws {
        RelationshipStage.apply(characterID: "1", stage: 3)
        let detail = try makeDetail(stage: 0, options: [
            option(1, "알아가는 중", "relationship", true),
            option(2, "썸타는 중", "relationship", false),
        ])

        let catalog = try CallStageCatalog(validating: detail)

        XCTAssertEqual(catalog.stages.map(\.isUnlocked), [true, false])
        XCTAssertEqual(catalog.stages.map(\.isCleared), [false, false])
    }

    func testClearedStageMakesServerUnlockedNextStageFirstPlayable() throws {
        let detail = try makeDetail(stage: 1, options: [
            option(1, "알아가는 중", "relationship", true),
            option(2, "썸타는 중", "relationship", true),
            option(3, "여자친구", "relationship", false),
        ])

        let catalog = try CallStageCatalog(validating: detail)

        XCTAssertTrue(catalog.stage(index: 1)!.isCleared)
        XCTAssertEqual(catalog.firstPlayable?.index, 2)
        XCTAssertEqual(catalog.stage(index: 2)?.previousName, "알아가는 중")
    }

    private func option(
        _ index: Int,
        _ label: String,
        _ kind: String,
        _ unlocked: Bool
    ) -> [String: Any] {
        [
            "index": index,
            "label": label,
            "kind": kind,
            "unlocked": unlocked,
        ]
    }

    private func makeDetail(
        stage: Int,
        options: [[String: Any]],
        availableStages: [Int] = []
    ) throws -> CharacterProfileDetail {
        let data = try JSONSerialization.data(withJSONObject: [
            "id": 1,
            "stage": stage,
            "available_stages": availableStages,
            "stages": options,
        ])
        return try JSONDecoder().decode(CharacterProfileDetail.self, from: data)
    }
}
```

- [ ] **Step 2: 새 테스트가 예상대로 컴파일 실패하는지 확인합니다**

Run: `xcodebuild test -project IOS/dokilabs.xcodeproj -scheme dokilabs -destination 'platform=iOS Simulator,id=F63107A0-0B7C-4015-A984-3576DED74914' -only-testing:dokilabsTests/CallStageTests`

Expected: `Cannot find 'CallStageCatalog' in scope` 오류로 실패합니다.

- [ ] **Step 3: `CallStage`에서 로컬 잠금 계산을 제거합니다**

`CallStage.swift`를 다음 책임만 남기도록 변경합니다. `previousName`이 더 이상 `RelationshipStage.names`를 참조하지 않으며, `CallStage.all(for:)` 확장은 완전히 삭제합니다.

```swift
import Foundation

struct CallStage: Identifiable, Equatable {
    let index: Int
    let name: String
    let isUnlocked: Bool
    let isCleared: Bool
    let previousName: String?

    var isPlayable: Bool { isUnlocked && !isCleared }
    var id: Int { index }
    var badge: String { "STAGE \(index)" }
}
```

- [ ] **Step 4: `CallStageCatalog` 구현을 추가합니다**

새 파일 `IOS/dokilabs/Models/CallStageCatalog.swift`를 다음 내용으로 만듭니다.

```swift
import Foundation

enum CallStageCatalogError: Error, Equatable {
    case emptyStages
    case duplicateIndex(Int)
}

struct CallStageCatalog: Equatable {
    let stages: [CallStage]

    init(validating detail: CharacterProfileDetail) throws {
        guard !detail.stages.isEmpty else {
            throw CallStageCatalogError.emptyStages
        }

        var seen = Set<Int>()
        for option in detail.stages {
            guard seen.insert(option.index).inserted else {
                throw CallStageCatalogError.duplicateIndex(option.index)
            }
        }

        var previousRelationshipName: String?
        stages = detail.stages
            .sorted { $0.index < $1.index }
            .map { option in
                let stage = CallStage(
                    index: option.index,
                    name: option.label,
                    isUnlocked: option.unlocked,
                    isCleared: !option.isBonus && option.index <= detail.stage,
                    previousName: previousRelationshipName
                )
                if !option.isBonus {
                    previousRelationshipName = option.label
                }
                return stage
            }
    }

    var firstPlayable: CallStage? {
        stages.first(where: \.isPlayable)
    }

    func nextPlayable(after index: Int) -> CallStage? {
        stages.first { $0.index > index && $0.isPlayable }
    }

    func stage(index: Int) -> CallStage? {
        stages.first { $0.index == index }
    }
}
```

- [ ] **Step 5: 보너스, 비정상 카탈로그, 잠긴 단계 건너뛰기 테스트를 추가합니다**

`CallStageTests`에 다음 테스트를 추가합니다.

```swift
func testUnlockedBonusIsPlayableButNeverMarkedCleared() throws {
    let detail = try makeDetail(stage: 3, options: [
        option(1, "알아가는 중", "relationship", true),
        option(2, "썸타는 중", "relationship", true),
        option(3, "여자친구", "relationship", true),
        option(4, "특전", "bonus", true),
    ])

    let bonus = try CallStageCatalog(validating: detail).stage(index: 4)

    XCTAssertEqual(bonus?.previousName, "여자친구")
    XCTAssertEqual(bonus?.isCleared, false)
    XCTAssertEqual(bonus?.isPlayable, true)
}

func testCatalogRejectsEmptyAndDuplicateStages() throws {
    let empty = try makeDetail(stage: 0, options: [])
    XCTAssertThrowsError(try CallStageCatalog(validating: empty)) {
        XCTAssertEqual($0 as? CallStageCatalogError, .emptyStages)
    }

    let duplicate = try makeDetail(stage: 0, options: [
        option(1, "첫 번째", "relationship", true),
        option(1, "중복", "relationship", true),
    ])
    XCTAssertThrowsError(try CallStageCatalog(validating: duplicate)) {
        XCTAssertEqual($0 as? CallStageCatalogError, .duplicateIndex(1))
    }
}

func testNextPlayableNeverReturnsServerLockedStage() throws {
    let detail = try makeDetail(stage: 1, options: [
        option(1, "알아가는 중", "relationship", true),
        option(2, "썸타는 중", "relationship", false),
        option(3, "여자친구", "relationship", true),
    ])

    let catalog = try CallStageCatalog(validating: detail)

    XCTAssertEqual(catalog.nextPlayable(after: 1)?.index, 3)
    XCTAssertFalse(catalog.stage(index: 2)!.isPlayable)
}
```

- [ ] **Step 6: 카탈로그 테스트를 실행합니다**

Run: `xcodebuild test -project IOS/dokilabs.xcodeproj -scheme dokilabs -destination 'platform=iOS Simulator,id=F63107A0-0B7C-4015-A984-3576DED74914' -only-testing:dokilabsTests/CallStageTests`

Expected: `CallStageTests` 전체가 통과합니다.

- [ ] **Step 7: 모델 경계 커밋을 만듭니다**

```bash
git add IOS/dokilabs/Models/CallStage.swift IOS/dokilabs/Models/CallStageCatalog.swift IOS/dokilabsTests/CallStageTests.swift
git commit -m "refactor: derive call stages from server catalog"
```

### Task 2: 캐시를 우회하는 캐릭터 상세 요청을 보장합니다

**Files:**

- Modify: `IOS/dokilabs/Services/CharacterProfileAPI.swift:119-138`
- Create: `IOS/dokilabsTests/CharacterProfileAPITests.swift`

**Interfaces:**

- Produces: `CharacterProfileAPI.makeRequest(baseURL:characterID:accessToken:) -> URLRequest`를 테스트 가능한 내부 인터페이스로 제공합니다.
- Preserves: 기존 호출부는 `CharacterProfileAPI.fetch(characterID:)`를 그대로 사용합니다.

- [ ] **Step 1: 최신 조회 요청 계약 테스트를 작성합니다**

`IOS/dokilabsTests/CharacterProfileAPITests.swift`를 다음 내용으로 추가합니다.

```swift
import XCTest
@testable import dokilabs

final class CharacterProfileAPITests: XCTestCase {
    func testRequestBypassesLocalCacheAndCarriesAuthentication() throws {
        let baseURL = try XCTUnwrap(URL(string: "http://127.0.0.1:8000"))

        let request = CharacterProfileAPI.makeRequest(
            baseURL: baseURL,
            characterID: 7,
            accessToken: "access-token"
        )

        XCTAssertEqual(request.url?.absoluteString, "http://127.0.0.1:8000/api/v1/characters/7")
        XCTAssertEqual(request.httpMethod, "GET")
        XCTAssertEqual(request.cachePolicy, .reloadIgnoringLocalCacheData)
        XCTAssertEqual(request.value(forHTTPHeaderField: "Cache-Control"), "no-cache")
        XCTAssertEqual(
            request.value(forHTTPHeaderField: "Authorization"),
            "Bearer access-token"
        )
    }
}
```

- [ ] **Step 2: 요청 생성 함수가 없어 테스트가 실패하는지 확인합니다**

Run: `xcodebuild test -project IOS/dokilabs.xcodeproj -scheme dokilabs -destination 'platform=iOS Simulator,id=F63107A0-0B7C-4015-A984-3576DED74914' -only-testing:dokilabsTests/CharacterProfileAPITests`

Expected: `CharacterProfileAPI`에 `makeRequest`가 없다는 컴파일 오류로 실패합니다.

- [ ] **Step 3: 요청 생성과 실행을 분리합니다**

`CharacterProfileAPI`를 아래 형태로 변경합니다.

```swift
enum CharacterProfileAPI {
    static func makeRequest(
        baseURL: URL = AppConfig.apiBaseURL,
        characterID: Int,
        accessToken: String? = TokenStore.accessToken
    ) -> URLRequest {
        var request = URLRequest(
            url: baseURL.appending(path: "/api/v1/characters/\(characterID)"),
            cachePolicy: .reloadIgnoringLocalCacheData,
            timeoutInterval: 15
        )
        request.httpMethod = "GET"
        request.setValue("no-cache", forHTTPHeaderField: "Cache-Control")
        if let accessToken {
            request.setValue("Bearer \(accessToken)", forHTTPHeaderField: "Authorization")
        }
        return request
    }

    static func fetch(characterID: Int) async throws -> CharacterProfileDetail {
        let request = makeRequest(characterID: characterID)
        let (data, response) = try await URLSession.shared.data(for: request)
        guard let http = response as? HTTPURLResponse,
              (200..<300).contains(http.statusCode) else {
            throw URLError(.badServerResponse)
        }
        return try JSONDecoder().decode(CharacterProfileDetail.self, from: data)
    }
}
```

- [ ] **Step 4: API 요청 테스트를 실행합니다**

Run: `xcodebuild test -project IOS/dokilabs.xcodeproj -scheme dokilabs -destination 'platform=iOS Simulator,id=F63107A0-0B7C-4015-A984-3576DED74914' -only-testing:dokilabsTests/CharacterProfileAPITests`

Expected: 요청 URL, 캐시 정책, `Cache-Control`, 인증 헤더 단언이 모두 통과합니다.

- [ ] **Step 5: API 요청 커밋을 만듭니다**

```bash
git add IOS/dokilabs/Services/CharacterProfileAPI.swift IOS/dokilabsTests/CharacterProfileAPITests.swift
git commit -m "fix: always refresh character stage catalog"
```

### Task 3: 스테이지 선택 화면을 서버 카탈로그 생명주기로 전환합니다

**Files:**

- Modify: `IOS/dokilabs/Views/CallStagePickerView.swift:11-105,316-479`

**Interfaces:**

- Consumes: `CharacterProfileAPI.fetch(characterID:)`와 `CallStageCatalog.init(validating:)`를 사용합니다.
- Produces: 화면 진입마다 새 카탈로그를 조회하고, 실패 시 카드와 통화 버튼 대신 다시 시도 화면을 표시합니다.

- [ ] **Step 1: 생성자에서 `CallStage.all(for:)`를 제거합니다**

저장 프로퍼티 `private let stages`를 삭제하고 다음 상태와 계산 프로퍼티를 추가합니다. 생성자는 `character`, `onBack`, `onStart`만 대입하며 초기 스테이지를 계산하지 않습니다.

```swift
@State private var catalog: CallStageCatalog?
@State private var loadFailed = false
@State private var reloadID = 0

private var stages: [CallStage] { catalog?.stages ?? [] }

init(
    character: Character,
    onBack: @escaping () -> Void,
    onStart: @escaping (CallStage) -> Void
) {
    self.character = character
    self.onBack = onBack
    self.onStart = onStart
}
```

- [ ] **Step 2: 로딩·실패·카탈로그 화면을 명시적으로 분기합니다**

기존 `body`의 `VStack`을 `loadedContent`로 옮기고, `body`를 다음 구조로 변경합니다. 기존 `.sheet`는 바깥 `Group`에 유지합니다.

```swift
var body: some View {
    Group {
        if catalog != nil {
            loadedContent
        } else if loadFailed {
            failureContent
        } else {
            loadingContent
        }
    }
    .background(AppTheme.background)
    .task(id: "\(character.id)-\(reloadID)") {
        await loadCatalog()
    }
    .sheet(item: $storyStage) { stage in
        CallStorylineSheet(
            character: character,
            stage: stage,
            serverStory: stageStories[stage.index],
            onStart: {
                storyStage = nil
                onStart(stage)
            }
        )
        .presentationDetents([.large])
        .presentationDragIndicator(.visible)
        .preferredColorScheme(.dark)
    }
}

private var loadingContent: some View {
    VStack(spacing: 16) {
        ProgressView()
        Text("스테이지를 불러오는 중이에요")
            .font(.app(14, weight: .semibold))
            .foregroundStyle(AppTheme.secondaryText)
    }
    .frame(maxWidth: .infinity, maxHeight: .infinity)
}

private var failureContent: some View {
    VStack(spacing: 16) {
        Text("스테이지를 불러오지 못했어요")
            .font(.app(18, weight: .bold))
        Button("다시 시도") {
            reloadID += 1
        }
        .buttonStyle(.borderedProminent)
    }
    .frame(maxWidth: .infinity, maxHeight: .infinity)
}
```

- [ ] **Step 3: 한 번의 프로필 응답으로 카탈로그와 미디어를 적용합니다**

기존 `loadArtwork()`를 `loadCatalog()`와 `applyArtwork(from:challenge:)`로 교체합니다. `available_stages` 불일치는 로그만 남기고 화면 잠금에는 사용하지 않습니다.

```swift
private func loadCatalog() async {
    loadFailed = false
    catalog = nil
    clipURLs = [:]
    photoURLs = [:]
    stageStories = [:]

    do {
        guard let cid = Int(character.id) else { throw URLError(.badURL) }
        let detail = try await CharacterProfileAPI.fetch(characterID: cid)
        let loaded = try CallStageCatalog(validating: detail)
        guard !Task.isCancelled else { return }

        let authoritative = loaded.stages.filter(\.isUnlocked).map(\.index)
        if authoritative != detail.availableStages.sorted() {
            AppTrace.send(
                "스테이지 계약 불일치 cid=\(cid) stages=\(authoritative) available=\(detail.availableStages)"
            )
        }

        RelationshipStage.apply(characterID: character.id, stage: detail.stage)
        catalog = loaded
        let start = loaded.firstPlayable
            ?? loaded.stages.last(where: \.isUnlocked)
            ?? loaded.stages.first
        centeredID = start?.id
        scrollID = start?.id
        applyArtwork(from: detail, challenge: start)
    } catch {
        guard !Task.isCancelled else { return }
        loadFailed = true
        AppTrace.record(error, context: "스테이지 카탈로그 cid=\(character.id)")
    }
}

private func applyArtwork(
    from detail: CharacterProfileDetail,
    challenge: CallStage?
) {
    posterURL = detail.photoURL
    stageStories = Dictionary(
        uniqueKeysWithValues: detail.stages.compactMap { option in
            option.story.map { (option.index, $0) }
        }
    )
    photoURLs = Dictionary(
        uniqueKeysWithValues: detail.stages.compactMap { option in
            option.photo.map { (option.index, $0) }
        }
    )

    var urls: [Int: URL] = [:]
    if let challenge,
       let url = detail.stagePreviewURL(stage: challenge.index) {
        urls[challenge.index] = url
    }
    clipURLs = urls
    CallMediaCache.shared.prefetch(Array(urls.values)) {
        cacheGeneration += 1
    }
}
```

- [ ] **Step 4: 화면 재배치가 서버 선택값을 유지하도록 정리합니다**

기존 `Self.startStage(in:)` 함수와 이를 호출하는 `.onAppear`를 삭제합니다. `loadedContent`의 `.onAppear`에서는 `centeredID`가 있을 때만 해당 카드로 스크롤하고, `selected`, CTA, 잠금 문구는 새 `stages` 계산 프로퍼티를 그대로 사용합니다.

- [ ] **Step 5: 로컬 계산 참조가 사라졌는지 확인합니다**

Run: `rg -n "CallStage\.all|startStage\(in:" IOS/dokilabs/Views/CallStagePickerView.swift`

Expected: 출력이 비어 있습니다.

- [ ] **Step 6: 앱과 단위 테스트를 빌드합니다**

Run: `xcodebuild test -project IOS/dokilabs.xcodeproj -scheme dokilabs -destination 'platform=iOS Simulator,id=F63107A0-0B7C-4015-A984-3576DED74914' -only-testing:dokilabsTests/CallStageTests -only-testing:dokilabsTests/CharacterProfileAPITests`

Expected: 앱이 컴파일되고 두 테스트 클래스가 통과합니다.

- [ ] **Step 7: 선택 화면 커밋을 만듭니다**

```bash
git add IOS/dokilabs/Views/CallStagePickerView.swift
git commit -m "fix: load stage picker from server catalog"
```

### Task 4: 앱 진입 경로의 로컬 단계 폴백을 제거합니다

**Files:**

- Modify: `IOS/dokilabs/ContentView.swift:13-16,163-178,217-246`

**Interfaces:**

- Consumes: `CallStageCatalog.stage(index:)`와 서버가 해금한 단계 목록을 사용합니다.
- Produces: 여자친구 자동 장소 선택 실패 시 현재 화면에 머물며 다시 시도할 수 있는 경고를 표시합니다.

- [ ] **Step 1: 여자친구 자동 선택 실패 상태를 추가합니다**

`ContentView` 상태에 다음 값을 추가하고, 루트 뷰에 경고를 연결합니다.

```swift
@State private var showCallEntryError = false
```

```swift
.alert("통화를 준비하지 못했어요", isPresented: $showCallEntryError) {
    Button("다시 시도") {
        openVideoCall(chatRoomCharacter)
    }
    Button("닫기", role: .cancel) {}
} message: {
    Text("서버에서 스테이지 정보를 다시 불러와 주세요.")
}
```

- [ ] **Step 2: 연결 화면의 `CallStage.all` 폴백을 제거합니다**

`.callConnecting` 분기를 다음처럼 바꿉니다. 선택값이 유실되면 임의의 1단계를 만들지 않고 서버 조회가 있는 선택 화면으로 돌아갑니다.

```swift
case .callConnecting:
    if let callStage {
        CallConnectingView(
            character: chatRoomCharacter,
            stage: callStage,
            onConnected: { screen = .videoCall },
            onCancel: { screen = .callStagePicker }
        )
        .id("connect-\(chatRoomCharacter.id)-\(callStage.index)")
    } else {
        CallStagePickerView(
            character: chatRoomCharacter,
            onBack: { screen = callStageReturnScreen },
            onStart: { stage in beginConnecting(chatRoomCharacter, stage: stage) }
        )
    }
```

- [ ] **Step 3: 여자친구 자동 선택을 서버 카탈로그로 변환합니다**

`openVideoCall` 시작 시 `callStage = nil`로 이전 값을 지우고, 여자친구 분기의 `Task`를 다음 코드로 교체합니다.

```swift
Task {
    do {
        guard let cid = Int(character.id) else { throw URLError(.badURL) }
        let detail = try await CharacterProfileAPI.fetch(characterID: cid)
        let catalog = try CallStageCatalog(validating: detail)
        let unlocked = catalog.stages.filter(\.isUnlocked).map(\.index)
        guard let index = LastCallStage.pick(character.id, from: unlocked),
              let stage = catalog.stage(index: index),
              stage.isUnlocked else {
            throw URLError(.resourceUnavailable)
        }
        RelationshipStage.apply(characterID: character.id, stage: detail.stage)
        beginConnecting(character, stage: stage)
    } catch {
        showCallEntryError = true
        AppTrace.record(error, context: "통화 진입 카탈로그 cid=\(character.id)")
    }
}
```

- [ ] **Step 4: `ContentView`에 로컬 잠금 계산이 남지 않았는지 확인합니다**

Run: `rg -n "CallStage\.all" IOS/dokilabs/ContentView.swift`

Expected: 출력이 비어 있습니다.

- [ ] **Step 5: 앱 진입 경로 커밋을 만듭니다**

```bash
git add IOS/dokilabs/ContentView.swift
git commit -m "fix: fail closed when call stage catalog is unavailable"
```

### Task 5: 성공 결과와 통화 중 옷장을 서버 카탈로그로 통일합니다

**Files:**

- Modify: `IOS/dokilabs/Views/VideoCallView.swift:20-35,302-328,763-870,1182-1220`

**Interfaces:**

- Consumes: 종료 응답의 `missionStage`, `stage`와 새 `CharacterProfileDetail`을 사용합니다.
- Produces: `nextStageAfterSuccess: CallStage?`는 성공 후 새 서버 카탈로그의 `nextPlayable(after:)` 결과만 보유합니다.
- Produces: `wardrobeCatalog: CallStageCatalog?`는 `changeStage(to:)`에서 서버가 제공한 단계만 찾습니다.

- [ ] **Step 1: 로컬 `nextStage` 계산을 상태 기반 서버 결과로 교체합니다**

기존 계산 프로퍼티 `nextStage`를 삭제하고 다음 상태를 추가합니다.

```swift
@State private var nextStageAfterSuccess: CallStage?
@State private var wardrobeCatalog: CallStageCatalog?
```

`CallResultView` 전달값과 콜백을 다음처럼 바꿉니다.

```swift
nextStageName: nextStageAfterSuccess?.name,
onNextStage: {
    guard let next = nextStageAfterSuccess else { return }
    result = nil
    onNextStage(next)
},
```

- [ ] **Step 2: 성공 결과 직후 서버 카탈로그를 새로 조회합니다**

`finishConversation()`에서 종료 API 응답을 처리할 때 `nextStageAfterSuccess = nil`로 초기화하고, `settle(cleared:)` 호출 뒤 성공인 경우 아래 함수를 기다립니다.

```swift
let completedStage = outcome.missionStage ?? activeStage?.index ?? 0
nextStageAfterSuccess = nil
settle(cleared: cleared)
if cleared {
    await refreshNextStage(after: completedStage)
}
```

같은 뷰에 다음 함수를 추가합니다. 결과 화면은 종료 응답을 받자마자 표시되고, 서버 재조회가 성공한 경우에만 다음 단계 버튼이 나타납니다.

```swift
private func refreshNextStage(after completedStage: Int) async {
    do {
        guard let cid = Int(character.id) else { throw URLError(.badURL) }
        let detail = try await CharacterProfileAPI.fetch(characterID: cid)
        let catalog = try CallStageCatalog(validating: detail)
        RelationshipStage.apply(characterID: character.id, stage: detail.stage)
        nextStageAfterSuccess = catalog.nextPlayable(after: completedStage)
    } catch {
        nextStageAfterSuccess = nil
        AppTrace.record(error, context: "다음 스테이지 새로고침 cid=\(character.id)")
    }
}
```

`restartConversation()` 시작부에도 `nextStageAfterSuccess = nil`을 추가하여 이전 성공 결과가 재도전에 남지 않게 합니다.

- [ ] **Step 3: 옷장 조회의 구버전 로컬 폴백을 제거합니다**

`loadWardrobe()`를 다음처럼 변경합니다.

```swift
private func loadWardrobe() async {
    do {
        guard let cid = Int(character.id) else { throw URLError(.badURL) }
        let detail = try await CharacterProfileAPI.fetch(characterID: cid)
        let catalog = try CallStageCatalog(validating: detail)
        wardrobe = detail.stages
        wardrobeCatalog = catalog
    } catch {
        wardrobe = []
        wardrobeCatalog = nil
        AppTrace.record(error, context: "통화 옷장 카탈로그 cid=\(character.id)")
    }
}
```

- [ ] **Step 4: 옷장 선택에서 `CallStage.all`을 제거합니다**

`changeStage(to:)`의 guard를 다음처럼 바꿉니다.

```swift
guard index != activeStage?.index,
      let cid = Int(character.id),
      let option = wardrobe.first(where: { $0.index == index }),
      option.unlocked,
      let next = wardrobeCatalog?.stage(index: index)
else { return }
```

이후 기존 `liveStage = next`와 클립 교체 흐름은 유지합니다.

- [ ] **Step 5: iOS 전체에서 로컬 단계 생성 경로가 사라졌는지 확인합니다**

Run: `rg -n "CallStage\.all" IOS/dokilabs IOS/dokilabsTests`

Expected: 출력이 비어 있습니다.

- [ ] **Step 6: 카탈로그와 API 테스트를 다시 실행합니다**

Run: `xcodebuild test -project IOS/dokilabs.xcodeproj -scheme dokilabs -destination 'platform=iOS Simulator,id=F63107A0-0B7C-4015-A984-3576DED74914' -only-testing:dokilabsTests/CallStageTests -only-testing:dokilabsTests/CharacterProfileAPITests`

Expected: 두 테스트 클래스가 통과하고 `VideoCallView`가 함께 컴파일됩니다.

- [ ] **Step 7: 결과·옷장 전환 커밋을 만듭니다**

```bash
git add IOS/dokilabs/Views/VideoCallView.swift
git commit -m "fix: refresh next call stage from server"
```

### Task 6: 전체 테스트와 로컬 이미지 기반 시뮬레이터 E2E를 수행합니다

**Files:**

- Verify: `backend-deprecated` 서버 작업 브랜치의 Docker 이미지와 `frontend` iOS 작업 브랜치를 검증합니다.
- Reuse: `/Users/johnhuh619/projects/deployments/local/compose.yaml`과 `/Users/johnhuh619/projects/deployments/local/product-local.sh`를 사용합니다.

**Interfaces:**

- Consumes: 백엔드 계획에서 검증된 `stages[].unlocked` 계약을 사용합니다.
- Produces: 성공 직후 버튼 경로, 결과 화면 이탈 후 재진입 경로, 앱 재실행 경로에 대한 시뮬레이터 증거를 남깁니다.

- [ ] **Step 1: iOS 전체 테스트를 실행합니다**

Run: `xcodebuild test -project IOS/dokilabs.xcodeproj -scheme dokilabs -destination 'platform=iOS Simulator,id=F63107A0-0B7C-4015-A984-3576DED74914' -derivedDataPath /tmp/dokilabs-stage-unlock-tests`

Expected: `dokilabsTests` 전체가 통과합니다.

- [ ] **Step 2: 로컬 통합 환경의 사전 조건과 현재 구성을 확인합니다**

Run: `cd /Users/johnhuh619/projects/deployments/local && ./product-local.sh preflight`

Expected: 비밀값을 출력하지 않고 사전 조건 검사가 통과합니다. `local/compose.yaml`의 `chat-api`에는 `GENERATION_EXECUTION_MODE: inline`과 `RQC_GENERATED_SESSION_OPENING_ENABLED: "true"`가 유지되어 있어야 합니다.

- [ ] **Step 3: 충돌 중인 기본 백엔드 체크아웃을 제외하고 공용 이미지를 빌드합니다**

현재 기본 백엔드 체크아웃에는 충돌이 남아 있으므로 `product-local.sh up`의 전체 `--build`를 사용하지 않습니다. 배포 저장소에서 나머지 로컬 이미지만 먼저 빌드합니다.

Run: `docker compose --file /Users/johnhuh619/projects/deployments/local/compose.yaml --project-directory /Users/johnhuh619/projects/deployments/local build chat-migrate voice-schema gateway`

Expected: `relationship-quest-chat:local`, `dokilabs-voice:local`, `dokilabs-gateway:local` 이미지가 성공적으로 생성됩니다.

- [ ] **Step 4: 서버 작업 공간의 코드를 로컬 API 이미지에 반영하고 전체 서비스를 기동합니다**

백엔드 계획을 실행한 깨끗한 작업 공간에서 다음 명령을 실행합니다.

Run: `docker build -t dokilabs-api:local .`

이어서 빌드 컨텍스트를 다시 읽지 않도록 `--no-build`로 전체 구성을 기동하고 smoke test를 실행합니다.

Run:

```bash
docker compose --file /Users/johnhuh619/projects/deployments/local/compose.yaml --project-directory /Users/johnhuh619/projects/deployments/local up -d --no-build --wait --wait-timeout 900
cd /Users/johnhuh619/projects/deployments/local && ./product-local.sh smoke
```

Expected: API 8000, chat 8010, voice 8787, gateway 8090, web 5173의 health 검사와 무비용 smoke test가 모두 통과합니다.

- [ ] **Step 5: 서버가 앱 테스트 전에 카탈로그 계약을 제공하는지 확인합니다**

Run:

```bash
TOKEN=$(curl -fsS -X POST -H 'Content-Type: application/json' -d '{}' http://127.0.0.1:8000/api/v1/auth/guest | jq -r .access_token)
CHARACTER_ID=$(curl -fsS http://127.0.0.1:8000/api/v1/characters | jq -r '.characters[] | select(.handle == "lee-seoyeon") | .id')
curl -fsS -H "Authorization: Bearer $TOKEN" "http://127.0.0.1:8000/api/v1/characters/$CHARACTER_ID" | jq '{stage, available_stages, stages: [.stages[] | {index, label, kind, unlocked}]}'
```

Expected: `stage`가 0인 새 게스트에게 1단계만 `unlocked=true`이며, 출력된 `available_stages`가 같은 번호 목록과 일치합니다.

- [ ] **Step 6: iOS 작업 공간의 앱을 빌드하고 부팅된 시뮬레이터에 설치합니다**

Run:

```bash
xcodebuild build -project IOS/dokilabs.xcodeproj -scheme dokilabs -destination 'platform=iOS Simulator,id=F63107A0-0B7C-4015-A984-3576DED74914' -derivedDataPath /tmp/dokilabs-stage-unlock-app
xcrun simctl install booted /tmp/dokilabs-stage-unlock-app/Build/Products/Debug-iphonesimulator/dokilabs.app
xcrun simctl launch booted com.dokilabs.dokilabs
```

Expected: 앱이 로컬 API `http://127.0.0.1:8000`에 연결되어 실행됩니다.

- [ ] **Step 7: 성공 결과의 다음 단계 버튼 경로를 확인합니다**

`build-ios-apps:ios-debugger-agent`를 사용하여 다음 순서로 화면과 로그를 수집합니다.

1. 새 게스트로 `lee-seoyeon` 캐릭터의 1단계 통화에 진입합니다.
2. 통화 영상과 서버 응답 텍스트가 표시되는지 확인하며, 음성은 음소거하거나 더미 상태로 둡니다.
3. 서버 판정이 성공할 수 있는 대화를 완료하고 성공 결과 화면을 표시합니다.
4. `다음 스테이지로 넘어가기` 버튼과 서버의 2단계 `label`이 표시되는지 확인합니다.
5. 버튼을 눌러 연결 화면이 2단계로 시작되고, 2단계 영상 세트를 요청하는지 확인합니다.

Expected: 앱 로그에는 성공 종료의 `stage=1`, 새 프로필의 2단계 `unlocked=true`, 연결 화면의 `stage=2`가 순서대로 확인됩니다.

- [ ] **Step 8: 결과 화면 이탈 후 재진입과 앱 재실행 경로를 확인합니다**

독립된 새 게스트를 얻기 위해 시뮬레이터를 지우고 같은 앱을 다시 설치한 뒤 다음 순서로 확인합니다.

Run:

```bash
xcrun simctl shutdown F63107A0-0B7C-4015-A984-3576DED74914
xcrun simctl erase F63107A0-0B7C-4015-A984-3576DED74914
xcrun simctl boot F63107A0-0B7C-4015-A984-3576DED74914
xcrun simctl bootstatus F63107A0-0B7C-4015-A984-3576DED74914 -b
xcrun simctl install F63107A0-0B7C-4015-A984-3576DED74914 /tmp/dokilabs-stage-unlock-app/Build/Products/Debug-iphonesimulator/dokilabs.app
xcrun simctl launch F63107A0-0B7C-4015-A984-3576DED74914 com.dokilabs.dokilabs
```

새 앱 데이터로 1단계를 성공시키고, 결과 화면의 다음 단계 버튼을 누르지 않은 채 닫습니다. 도전 중인 캐릭터 목록에서 같은 캐릭터로 다시 들어가 2단계 카드가 해금되고 선택되는지 확인합니다. 이어서 앱을 종료하고 다시 실행한 뒤 같은 화면에서 2단계가 계속 해금되어 있는지 확인합니다.

Expected: 결과 화면 이탈 직후와 앱 재실행 후 모두 서버 재조회가 일어나며, 2단계가 `isUnlocked=true`, `isPlayable=true`로 표시됩니다.

- [ ] **Step 9: API 실패 시 안전 차단 경로를 확인합니다**

앱이 스테이지 선택 화면에 진입하기 직전에 API 컨테이너를 잠시 멈춥니다.

Run: `docker compose --file /Users/johnhuh619/projects/deployments/local/compose.yaml --project-directory /Users/johnhuh619/projects/deployments/local stop api`

Expected: 앱은 로컬 단계 카드를 만들지 않고 `스테이지를 불러오지 못했어요`와 `다시 시도`를 표시하며 통화 시작을 허용하지 않습니다.

API를 다시 시작하고 앱의 `다시 시도`를 누릅니다.

Run: `docker compose --file /Users/johnhuh619/projects/deployments/local/compose.yaml --project-directory /Users/johnhuh619/projects/deployments/local start api`

Expected: 서버 카탈로그가 다시 표시되고, 서버가 해금한 단계에서만 통화 버튼이 활성화됩니다.

- [ ] **Step 10: 최종 증거와 변경 상태를 검토합니다**

Run: `git status --short && git log --oneline --max-count=5`

Expected: 계획된 iOS 파일과 테스트만 커밋되어 있고, 말풍선 변경이나 배포 저장소 파일이 섞이지 않았습니다. 최종 보고에는 전체 테스트 결과, 세 가지 성공 경로의 화면 캡처, API 실패 재시도 화면, 관련 API·앱 로그를 포함합니다.
