# Server-Authoritative Stage Unlock Backend Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** `backend-deprecated`의 캐릭터 상세 API가 통화 성공 직후 다음 관계 스테이지를 해금하는 계약을 회귀 테스트로 고정합니다.

**Architecture:** 최신 `origin/main`에는 `stage + 1` 해금 공식과 보너스 스테이지 규칙이 이미 구현되어 있으므로 운영 코드는 다시 작성하지 않습니다. 실제 콘텐츠 카탈로그를 만드는 공용 테스트 픽스처를 추가하고, 프로필 API 계약 테스트와 통화 종료 후 재조회 통합 테스트가 동일한 서버 동작을 검증하도록 구성합니다.

**Tech Stack:** Python 3.12, FastAPI, SQLAlchemy async, pytest, pytest-asyncio, httpx ASGI transport

**Spec:** `../specs/2026-08-31-server-authoritative-stage-unlock-design.md`

## Global Constraints

- 검토 시점의 `/Users/johnhuh619/projects/backend-deprecated`는 깨끗한 `main`이며 `origin/main`과 같은 `40aa5e5`입니다.
- 실행을 시작할 때 `superpowers:using-git-worktrees`를 사용하여 최신 `origin/main`에서 격리된 작업 공간을 만듭니다.
- `45cf1e2` 이후의 마이그레이션 038 보강과 채팅 스트림 SSE 수정은 스테이지 해금 코드를 변경하지 않았습니다. 실행 시 원격 기준이 다시 바뀌었다면 `app/api/routes/characters.py`의 해금 공식을 먼저 재검토합니다.
- `member_character.stage`는 마지막으로 클리어한 관계 스테이지라는 의미를 유지합니다.
- 관계 스테이지는 `option.index <= min(stage + 1, relationship_top)`일 때 해금합니다.
- 보너스 스테이지는 `stage >= relationship_top`일 때 해금합니다.
- `available_stages`는 `stages`에서 `unlocked=true`인 번호와 항상 일치해야 합니다.
- 이번 작업에서는 데이터베이스 마이그레이션, 음성 서비스, chat-svc 판정 규칙을 변경하지 않습니다.
- 최신 서버 코드가 이미 계약을 만족하므로 새 계약 테스트는 처음부터 통과하는 특성화 테스트입니다. 테스트가 실패하면 운영 코드를 즉시 수정하지 말고 원격 변경과 설계의 차이를 먼저 확인합니다.
- `40aa5e5`의 전체 테스트 기준선은 `463 passed, 8 skipped`입니다. 기존 skip은 `MIGRATION_TEST_DATABASE_URL`이 필요한 PostgreSQL 마이그레이션 테스트이며, 이 계획에서는 새 실패나 새 skip을 만들지 않습니다.

---

## File Map

- `tests/conftest.py`에는 실제 `CharacterStage`와 최소 live `CharacterClip`을 생성하는 `add_call_stage_catalog` 픽스처를 추가합니다.
- `tests/routes/test_character_profile.py`에는 단계별 `stages[].unlocked`, `available_stages`, 비로그인 기본값, 중간 콘텐츠 누락 계약을 검증하는 테스트를 추가합니다.
- `tests/routes/test_conversations_api.py`에는 통화 성공 종료 직후 프로필을 다시 조회하여 2단계 해금을 검증하는 통합 단언을 추가합니다.
- `app/api/routes/characters.py`는 최신 `origin/main`의 공식이 테스트와 다를 때만 수정하며, 정상이라면 변경하지 않습니다.

### Task 1: 캐릭터 상세 API의 스테이지 해금 계약을 고정합니다

**Files:**

- Modify: `tests/conftest.py:1-106`
- Modify: `tests/routes/test_character_profile.py:1-173`
- Verify only: `app/api/routes/characters.py:179-230`

**Interfaces:**

- Produces: pytest fixture `add_call_stage_catalog(character_id: int, stages: tuple[tuple[int, str, str], ...]) -> Awaitable[None]`를 제공합니다.
- Consumes: `CharacterStage.stage_no`, `CharacterStage.kind`, `CharacterStage.label`, `CharacterClip.stage`, `CharacterClip.status`를 사용합니다.

- [ ] **Step 1: 공용 콘텐츠 카탈로그 픽스처를 추가합니다**

`tests/conftest.py`의 기존 `client` 픽스처 아래에 다음 코드를 추가합니다. 프로필 서비스의 운영 기준은 단계당 live 클립 10개이지만, 이 테스트의 관심사는 잠금 계산이므로 픽스처를 사용하는 테스트에서만 기준을 1개로 낮춥니다.

```python
@pytest_asyncio.fixture
async def add_call_stage_catalog(db, monkeypatch):
    from app.models.character.character_clip import CharacterClip
    from app.models.character.character_stage import CharacterStage
    from app.models.media.media import Media

    monkeypatch.setattr(
        "app.services.character.character_get.MIN_CLIPS_PER_STAGE", 1
    )

    async def add(
        character_id: int,
        stages: tuple[tuple[int, str, str], ...] = (
            (1, "relationship", "알아가는 중"),
            (2, "relationship", "썸타는 중"),
            (3, "relationship", "여자친구"),
            (4, "bonus", "특전"),
        ),
    ) -> None:
        for stage_no, kind, label in stages:
            db.add(
                CharacterStage(
                    character_id=character_id,
                    stage_no=stage_no,
                    kind=kind,
                    label=label,
                )
            )
            media = Media(media_type="video", status="ready")
            db.add(media)
            await db.flush()
            db.add(
                CharacterClip(
                    character_id=character_id,
                    media_id=media.id,
                    clip_key=f"stage-{stage_no}-idle",
                    stage=stage_no,
                    status="live",
                )
            )
        await db.flush()

    return add
```

- [ ] **Step 2: 인증 회원의 단계별 해금 표를 API 수준에서 검증합니다**

`tests/routes/test_character_profile.py`에 `pytest`와 `MemberCharacter`를 import하고 다음 테스트를 추가합니다.

```python
import pytest

from app.models.member.member_character import MemberCharacter


@pytest.mark.parametrize(
    ("current_stage", "expected_unlocked"),
    [
        (0, [1]),
        (1, [1, 2]),
        (2, [1, 2, 3]),
        (3, [1, 2, 3, 4]),
    ],
    ids=["not-started", "cleared-one", "cleared-two", "girlfriend"],
)
async def test_stage_unlock_contract_for_authenticated_member(
    client,
    db,
    add_call_stage_catalog,
    current_stage,
    expected_unlocked,
):
    await _make_character(db, 1)
    await _make_member(db, 99)
    db.add(MemberCharacter(member_id=99, character_id=1, stage=current_stage))
    await add_call_stage_catalog(1)
    await db.flush()

    response = await client.get(
        "/api/v1/characters/1", headers=_auth_headers(99)
    )

    assert response.status_code == 200
    body = response.json()
    unlocked = [item["index"] for item in body["stages"] if item["unlocked"]]
    assert unlocked == expected_unlocked
    assert body["available_stages"] == expected_unlocked
```

- [ ] **Step 3: 비로그인 기본값과 중간 콘텐츠 누락을 검증합니다**

같은 테스트 파일에 다음 두 테스트를 추가합니다. 두 번째 테스트는 2단계 콘텐츠가 없을 때 3단계를 임의로 다음 단계처럼 열지 않는다는 계약을 고정합니다.

```python
async def test_anonymous_profile_unlocks_only_first_relationship_stage(
    client, db, add_call_stage_catalog
):
    await _make_character(db, 1)
    await add_call_stage_catalog(1)

    body = (await client.get("/api/v1/characters/1")).json()

    assert [item["index"] for item in body["stages"] if item["unlocked"]] == [1]
    assert body["available_stages"] == [1]


async def test_missing_relationship_content_does_not_skip_to_later_stage(
    client, db, add_call_stage_catalog
):
    await _make_character(db, 1)
    await _make_member(db, 99)
    db.add(MemberCharacter(member_id=99, character_id=1, stage=1))
    await add_call_stage_catalog(
        1,
        stages=(
            (1, "relationship", "알아가는 중"),
            (3, "relationship", "여자친구"),
            (4, "bonus", "특전"),
        ),
    )
    await db.flush()

    body = (
        await client.get("/api/v1/characters/1", headers=_auth_headers(99))
    ).json()

    assert [item["index"] for item in body["stages"]] == [1, 3, 4]
    assert [item["index"] for item in body["stages"] if item["unlocked"]] == [1]
    assert body["available_stages"] == [1]
```

- [ ] **Step 4: 프로필 계약 테스트를 실행합니다**

Run: `uv run pytest tests/routes/test_character_profile.py -v`

Expected: 새 테스트를 포함한 파일 전체가 통과합니다. `current_stage=1` 사례에서 2단계가 잠긴 채 반환되면 `app/api/routes/characters.py:185-198`이 설계 공식과 다른지 확인합니다.

- [ ] **Step 5: 첫 번째 서버 테스트 커밋을 만듭니다**

```bash
git add tests/conftest.py tests/routes/test_character_profile.py
git commit -m "test: lock character stage unlock contract"
```

### Task 2: 성공 종료 직후 다음 스테이지가 조회되는 생명주기를 검증합니다

**Files:**

- Modify: `tests/routes/test_conversations_api.py:136-166`
- Reuse: `tests/conftest.py`의 `add_call_stage_catalog` 픽스처를 사용합니다.

**Interfaces:**

- Consumes: `POST /api/v1/conversations/{character_id}/calls`가 반환하는 `mission_stage`와 `POST /api/v1/calls/{call_id}/end`가 반환하는 `stage`를 사용합니다.
- Verifies: 같은 인증 토큰으로 `GET /api/v1/characters/{character_id}`를 호출하면 `stages[1].unlocked == true`와 `available_stages == [1, 2]`가 성립합니다.

- [ ] **Step 1: 기존 성공 종료 테스트에 실제 스테이지 카탈로그를 연결합니다**

`test_successful_end_advances_stage_and_retry_is_idempotent`의 인자에 `add_call_stage_catalog`를 추가하고 `_room(db)` 직후 카탈로그를 생성합니다.

```python
async def test_successful_end_advances_stage_and_retry_is_idempotent(
    client, db, monkeypatch, add_call_stage_catalog
):
    await _room(db)
    await add_call_stage_catalog(1)
```

- [ ] **Step 2: 종료 응답 직후 프로필 재조회 단언을 추가합니다**

기존 `assert pair.stage == 1` 다음에 아래 단언을 추가합니다.

```python
    profile = await client.get("/api/v1/characters/1", headers=_auth(1))
    assert profile.status_code == 200
    detail = profile.json()
    assert detail["stage"] == 1
    assert [
        item["index"] for item in detail["stages"] if item["unlocked"]
    ] == [1, 2]
    assert detail["available_stages"] == [1, 2]
```

- [ ] **Step 3: 통화 생명주기 테스트를 실행합니다**

Run: `uv run pytest tests/routes/test_conversations_api.py::test_successful_end_advances_stage_and_retry_is_idempotent -v`

Expected: 통화 시작의 `mission_stage`가 1이고, 성공 종료의 `stage`가 1이며, 직후 프로필에서 2단계가 해금된 상태로 통과합니다.

- [ ] **Step 4: 두 번째 서버 테스트 커밋을 만듭니다**

```bash
git add tests/routes/test_conversations_api.py
git commit -m "test: cover next stage after successful call"
```

### Task 3: 서버 후보를 전체 검증합니다

**Files:**

- Verify: 전체 `backend-deprecated` 테스트 스위트를 실행합니다.

**Interfaces:**

- Produces: iOS 계획이 의존할 수 있는 검증된 `GET /api/v1/characters/{id}` 계약을 제공합니다.

- [ ] **Step 1: 관련 테스트를 한 번에 실행합니다**

Run: `uv run pytest tests/routes/test_character_profile.py tests/routes/test_conversations_api.py -v`

Expected: 두 파일의 테스트가 모두 통과합니다.

- [ ] **Step 2: 전체 서버 테스트를 실행합니다**

Run: `uv run pytest`

Expected: 전체 테스트에 실패가 없고 새 skip이나 외부 API 호출이 발생하지 않습니다. 구현 전 기준선은 `463 passed, 8 skipped`이며, 추가한 계약 테스트 수만큼 passed 수가 늘고 기존 PostgreSQL 마이그레이션 테스트 8개의 skip만 유지됩니다.

- [ ] **Step 3: 운영 코드가 불필요하게 변경되지 않았는지 확인합니다**

Run: `git diff origin/main -- app/api/routes/characters.py app/services/character/character_get.py app/services/conversation/service.py`

Expected: 서버 동작이 이미 계약을 만족했다면 출력이 비어 있습니다. 출력이 있다면 테스트 통과에 꼭 필요한 변경인지 검토한 뒤 별도 커밋으로 분리합니다.

- [ ] **Step 4: 실행 결과를 기록합니다**

`git log -2 --oneline`과 두 테스트 명령의 통과 결과를 iOS 작업 인계 메모에 남깁니다. 서버 배포 후보 커밋은 iOS 작업보다 먼저 로컬 이미지에 반영합니다.
