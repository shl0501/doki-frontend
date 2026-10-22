# 2026-10-21 통화 화면 대표 지시 묶음 (특별 행동 구역 잠금 외 5건)

## 무엇을 바꿨나

브랜치 `feat/special-actions-section-lock`. 커밋 7개, Android·iOS·WEB.

| 커밋 | 내용 | 플랫폼 |
|---|---|---|
| `b9c9340` | 특별 행동 여자친구 전 잠금: 시트 전체 자물쇠 → 탭 유지 + 구역마다 자물쇠 덮개 | AND·IOS |
| `f31aeb8` | 같은 것 | WEB |
| `45a1455` | 행동 영상으로 바뀔 때 가운데 로딩 원 제거 | AND·IOS |
| `5c6d4f6` | 입력창 포커스 때 옆 버튼을 접고 입력창이 줄 전체를 차지(5ed23a5 에서 버그로 오해해 없앴던 것 복구) | AND·IOS |
| `ada55eb` | "미션 성공!" 아래 1·2단계 고정 문구(뮤지컬 등) 제거, 마지막 단계만 "여자친구가 되었어요" | AND·IOS·WEB |
| `829f53f` | 도전 중 깬 단계는 이야기 시트를 못 연다(칩·카드 탭). 여자친구 모드는 그대로 | AND·IOS·WEB |
| `b8b1ded` | 호감도 게이지 끌어 옮기기, 자리를 기기에 비율로 저장 | AND·IOS·WEB |

## 왜

모두 대표 지시(2026-10-21). 특히 입력창 접기는 5ed23a5 커밋이 "버그 신고"로 읽고 반대로 고쳤던 것이다 —
대표가 원한 것은 접히는 쪽이다. 다시 "버튼이 사라진다"는 신고가 와도 되돌리지 말 것.

## 지금 진행 중인 것

- **iOS 는 xcodebuild 로 빌드하지 못했다.** 작업 중 디스크 여유가 150~370MB 뿐이라 DerivedData 를 만들 수 없었다.
  `swiftc -parse`(문법)만 통과했다. 머지 전에 시뮬레이터 빌드 한 번 필요.
- 실기기·시뮬레이터에서 화면을 직접 보지 않았다(드래그 감, 덮개 모양).

## 다음 세션이 알아야 할 것

- 게이지 자리 저장 키: iOS `@AppStorage callAffinityMeter.x/y`, Android SharedPreferences `dokilabs_call_ui`
  (`affinity_meter_x/y`), WEB localStorage `dokilabs.callAffinityMeter.position`. 값은 헤더 아래~하단 묶음 위
  빈 칸 안의 비율(0…1). 기본 (0.5, 0) = 헤더 바로 아래 가운데. 지우면 기본 자리로 돌아간다.
- iOS 헤더 최소 높이를 96 → 56 으로 줄였다(게이지가 빠진 만큼). 헤더가 어색하면 여기부터 본다.
- WEB 작은 화면은 헤더(.videocall__mission) 안 두 번째 게이지를 없애고 영상 위 게이지 하나만 둔다.
- 깬 단계 판정은 세 곳 모두 `opensStory(stage)`. 시트의 시작 버튼은 원래부터 playable 만 받는다.
- 특별 행동 카드: girlfriend_required 항목에는 자물쇠·가격 뱃지를 달지 않는다(가격 문구 금지 원칙과도 맞다).

## 2026-10-22 main 병합·iOS 빌드 복구 (543e878, 8fdac4f)

- **성공 문구 충돌**: main 의 a70d78f(1·2단계 문구를 "서로 좀 더 알게 되었어요"/"더 깊은 사이가 되었어요"로
  통일)와 이 PR(앞 단계 문구 삭제, 대표 지시)이 부딪혔다. 이 PR 쪽을 따랐고 그 번역들도 세 플랫폼에서 뺐다.
  a70d78f 쪽으로 되돌리려면 543e878 의 해당 hunk 를 main 쪽으로 다시 고르면 된다.
- **웹 번역 키**: main(#205)이 한국어 원문 키를 의미 키로 옮겼다. 구역 자물쇠 문구는
  `action.girlfriendSectionLock`, 마지막 단계 한 줄은 `call.mission.unlockedGirlfriend`.
  새 문구는 의미 키로만 넣는다(keyCoverage 테스트가 막는다).
- **iOS 빌드 실패 원인**: VideoCallView 가 ada55eb 에서 없앤 `CallMission.reward` 를 아직 불렀다.
  거대한 body 체인 안의 미해결 호출이 "unable to type-check … reasonable time" 으로 보였다.
  body 를 쪼갤 때도 먼저 없는 심볼 호출이 있는지부터 본다.
