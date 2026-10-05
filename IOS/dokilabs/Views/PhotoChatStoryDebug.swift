#if DEBUG
import SwiftUI

/// 사진 채팅(photo_chat) 화면 확인용 샘플 — 서버 실제 패널 세 편(서연 2·하은 2·세라 2).
/// 원본: docs/specs/stage-photo-chat-samples.json. DEBUG 빌드에만 들어간다.
///
/// 시뮬레이터에서 바로 열기:
///   SIMCTL_CHILD_DOKILABS_DEBUG_SCREEN=photo-chat-seoyeon-2 xcrun simctl launch booted <bundle id>
///   (haeun-2 · sera-2 도 된다. 배너·답장은 자동으로 눌린다.)
enum PhotoChatSamples {
    static let keys = ["seoyeon-2", "haeun-2", "sera-2"]
    /// 표지 영상 확인용 실제 클립(서연). 나머지 스테이지는 사진만 깔린다.
    static let videos: [String: URL] = [
        "seoyeon-2": URL(string: "https://cdn.dev.dokilabs.com/api-svc/characters/2/profile/9fb8d1576b6e4ec1875ecf90794c564e/original.mp4")!,
    ]
    static let names = ["seoyeon-2": "이서연", "haeun-2": "이하은", "sera-2": "박세라"]

    static func panels(_ key: String) -> [StageIntroPanel] {
        guard let all = try? JSONDecoder().decode([String: [StageIntroPanel]].self, from: Data(json.utf8)) else { return [] }
        return all[key] ?? []
    }

    private static let json = #"""
{
  "seoyeon-2": [
    {
      "no": 1,
      "type": "MONOLOGUE",
      "text": "좋아하는 작가의 전시가\n이번 주까지라고 했다.",
      "presentation": {
        "title": "그림보다 자꾸,\n그녀가 보인다.",
        "relationship": "취향을 조금씩 알아가는 사이",
        "place": "전시장으로 가는 길",
        "time": "오후 2:10",
        "subtitle": "같은 작품을 다르게 보는 첫 데이트",
        "prologue_panel_nos": [
          1,
          2
        ],
        "layout": "photo_chat",
        "ending_line": "이거예요, 제가 제일 좋아하는 그림."
      }
    },
    {
      "no": 2,
      "type": "MONOLOGUE",
      "text": "먼저 보자고 한 건 서연이었다.\n무엇을 보여주고 싶은 걸까."
    },
    {
      "no": 3,
      "type": "MESSAGE",
      "text": "오늘 전시, 같이 가는 거 기억하시죠?"
    },
    {
      "no": 4,
      "type": "MESSAGE",
      "text": "제일 좋아하는 그림이 있어요.\n꼭 같이 보고 싶었어요."
    },
    {
      "no": 5,
      "type": "CHOICE",
      "text": "어떤 말로 답할까요?",
      "choices": [
        {
          "id": "option-1",
          "text": "서연 씨가 좋아하는 이유가 궁금해요",
          "response": "그 이유… 그림 앞에서 얘기해 드릴게요.",
          "response_type": "MESSAGE"
        },
        {
          "id": "option-2",
          "text": "같이 보면 다르게 보일 것 같아요",
          "response": "저도요. 혼자 볼 때랑 다를 것 같아서 불렀어요.",
          "response_type": "MESSAGE"
        }
      ]
    },
    {
      "no": 6,
      "type": "MESSAGE",
      "text": "이 그림은 설명 먼저 안 읽으셨으면 좋겠어요.\n어떻게 보이는지 먼저 듣고 싶어서요."
    },
    {
      "no": 7,
      "type": "PHOTO",
      "text": "좋아하는 그림 앞에서 걸음이 느려진다.",
      "image": "https://d2vnjr9ky4ygi1.cloudfront.net/api-svc/characters/2/stage_intro/ee36b36737714544a0470ce3fe85ad95/original.png"
    },
    {
      "no": 8,
      "type": "MONOLOGUE",
      "text": "인사가 끝나기도 전에, 그녀의 걸음이 빨라졌다."
    },
    {
      "no": 9,
      "type": "PHOTO",
      "text": "그림을 보는 서연의 옆모습. 말보다 시선이 먼저 머문다.",
      "image": "https://d2vnjr9ky4ygi1.cloudfront.net/api-svc/characters/2/stage_intro/ff3df70f4f3644739afb27dee5bbfe68/original.png"
    },
    {
      "no": 10,
      "type": "MONOLOGUE",
      "text": "좋아하는 그림 앞에서 걸음이 느려진다.\n말보다 시선이 먼저 머문다."
    },
    {
      "no": 11,
      "type": "PHOTO",
      "text": "내 생각을 듣고 싶다며, 서연이 이쪽으로 돌아본다.",
      "image": "https://d2vnjr9ky4ygi1.cloudfront.net/api-svc/characters/2/stage_intro/7a0a84ac4b29495a91749a6d3bacd449/original.png"
    },
    {
      "no": 12,
      "type": "ARRIVAL",
      "text": "그림을 보던 그녀가\n내 기척에 돌아본다.",
      "label": "전시장, 그녀가 좋아하는 그림 앞",
      "action_text": "서연의 옆에 서기"
    }
  ],
  "haeun-2": [
    {
      "no": 1,
      "type": "MONOLOGUE",
      "text": "그날 이후로 연락이 이어지고 있다.\n먼저 오는 쪽은, 언제나 그녀다.",
      "presentation": {
        "title": "두 번째 우연은,\n조금 다르다.",
        "relationship": "먼저 오는 연락이 익숙해진 사이",
        "place": "교재를 사러 간 교내 서점",
        "time": "오후 1:12",
        "subtitle": "서점에서 다시 마주친 우연",
        "prologue_panel_nos": [
          1,
          2
        ],
        "layout": "photo_chat",
        "ending_line": "어, 또 만났네요?"
      }
    },
    {
      "no": 2,
      "type": "MONOLOGUE",
      "text": "오늘은 교재를 사러 서점에 왔다.\n익숙한 이름이 다시 화면에 떴다."
    },
    {
      "no": 3,
      "type": "MESSAGE",
      "text": "오늘 학교 와요?"
    },
    {
      "no": 4,
      "type": "MESSAGE",
      "text": "저 교재 사러 서점 왔는데,\n혹시 그쪽도 필요한 책 있어요?"
    },
    {
      "no": 5,
      "type": "CHOICE",
      "text": "어떤 말로 답할까요?",
      "choices": [
        {
          "id": "option-1",
          "text": "저도 지금 서점인데요?",
          "response": "진짜요? 우연이 너무 자주 겹치는데 ㅎㅎ",
          "response_type": "MESSAGE"
        },
        {
          "id": "option-2",
          "text": "필요한 책보다, 보고 싶은 사람이 있어요",
          "response": "…그럼 책장 뒤쪽으로 와 볼래요?",
          "response_type": "MESSAGE"
        }
      ]
    },
    {
      "no": 6,
      "type": "MESSAGE",
      "text": "책만 고르고 바로 가지 말아요.\n오늘은 제가 물어보고 싶은 게 있어서요."
    },
    {
      "no": 7,
      "type": "PHOTO",
      "text": "교내 서점에서 다시 발견한, 익숙한 얼굴.",
      "image": "https://d2vnjr9ky4ygi1.cloudfront.net/api-svc/characters/5/stage_intro/d857b1d8e7304212b2185f807ba1f8c1/original.png"
    },
    {
      "no": 8,
      "type": "MONOLOGUE",
      "text": "과 사람들이 다 지나다니는 곳.\n그런데 심장이 먼저 그녀를 알아봤다."
    },
    {
      "no": 9,
      "type": "PHOTO",
      "text": "같은 책장 앞에서 잠깐, 고르던 책을 잊었다.",
      "image": "https://d2vnjr9ky4ygi1.cloudfront.net/api-svc/characters/5/stage_intro/8e54750bec6c4e01ab20e31e51b2296a/original.png"
    },
    {
      "no": 10,
      "type": "MONOLOGUE",
      "text": "같은 책장 앞에서 잠깐,\n고르던 책을 잊었다."
    },
    {
      "no": 11,
      "type": "PHOTO",
      "text": "책을 내려다보던 그녀가, 내 기척에 고개를 든다.",
      "image": "https://d2vnjr9ky4ygi1.cloudfront.net/api-svc/characters/5/stage_intro/88485ad520864211843387be6a82e703/original.png"
    },
    {
      "no": 12,
      "type": "ARRIVAL",
      "text": "책을 내려다보던 그녀가\n내 기척에 고개를 든다.",
      "label": "교내 서점, 같은 책장 앞",
      "action_text": "하은의 옆에 서기"
    }
  ],
  "sera-2": [
    {
      "no": 1,
      "type": "MONOLOGUE",
      "text": "다시 만나자는 메시지 끝에\n주소 하나가 붙어 있었다.",
      "presentation": {
        "title": "오늘은,\n그녀의 세계 안으로.",
        "relationship": "서로의 세계가 궁금한 사이",
        "place": "세라가 보내 온 주소 앞",
        "time": "오후 7:20",
        "subtitle": "다시 만나기로 한 호텔의 정체",
        "prologue_panel_nos": [
          1,
          2
        ],
        "layout": "photo_chat",
        "ending_line": "잘 찾아왔네. 놀랐지?"
      }
    },
    {
      "no": 2,
      "type": "MONOLOGUE",
      "text": "지도에 찍힌 곳은 호텔이었다.\n약속 장소를 다시 확인했다."
    },
    {
      "no": 3,
      "type": "MESSAGE",
      "text": "주소 잘 받았지? 입구에서 헤매지 말고 ㅋㅋ"
    },
    {
      "no": 4,
      "type": "MESSAGE",
      "text": "나 먼저 와 있어. 들어오면 왼쪽 봐."
    },
    {
      "no": 5,
      "type": "CHOICE",
      "text": "어떤 말로 답할까요?",
      "choices": [
        {
          "id": "option-1",
          "text": "여기 맞아? 생각보다 근사한데",
          "response": "맞아. 너무 놀란 표정으로 들어오진 말고?",
          "response_type": "MESSAGE"
        },
        {
          "id": "option-2",
          "text": "세라가 있는 곳이면 잘 찾아갈게",
          "response": "오, 그런 말도 할 줄 알아? 얼른 와.",
          "response_type": "MESSAGE"
        }
      ]
    },
    {
      "no": 6,
      "type": "MESSAGE",
      "text": "뭐 마실지는 오면 고르자.\n오늘은 네 얘기도 좀 듣고 싶네."
    },
    {
      "no": 7,
      "type": "PHOTO",
      "text": "내가 들어오기를 기다리며, 그녀가 휴대폰을 본다.",
      "image": "https://d2vnjr9ky4ygi1.cloudfront.net/api-svc/characters/4/stage_intro/e7c61765f925419f817eb16f5a7b20f7/original.png"
    },
    {
      "no": 8,
      "type": "MONOLOGUE",
      "text": "들어서서 왼쪽을 봤다.\n휴대폰을 보며, 그녀가 나를 기다리고 있다."
    },
    {
      "no": 9,
      "type": "PHOTO",
      "text": "자기 공간이라 그런지, 오늘은 조금 더 편안한 얼굴이다.",
      "image": "https://d2vnjr9ky4ygi1.cloudfront.net/api-svc/characters/4/stage_intro/86c859b46544494698bec594b811f3fc/original.png"
    },
    {
      "no": 10,
      "type": "MONOLOGUE",
      "text": "자기 공간이라 그런지,\n오늘은 조금 더 편안한 얼굴이다."
    },
    {
      "no": 11,
      "type": "PHOTO",
      "text": "맞은편에 앉자, 그녀가 몸을 조금 앞으로 기울인다.",
      "image": "https://d2vnjr9ky4ygi1.cloudfront.net/api-svc/characters/4/stage_intro/1d8205980fff4f12841b93ecee20c793/original.png"
    },
    {
      "no": 12,
      "type": "ARRIVAL",
      "text": "그녀가 빈 의자를\n손끝으로 가리킨다.",
      "label": "호텔 라운지, 세라가 잡아 둔 자리",
      "action_text": "세라의 맞은편에 앉기"
    }
  ]
}
"""#
}

struct DebugPhotoChatScreen: View {
    let key: String
    var autoplay = true
    @State private var runID = 0

    var body: some View {
        let panels = PhotoChatSamples.panels(key)
        if let presentation = panels.compactMap(\.presentation).first {
            PhotoChatStoryView(
                characterName: PhotoChatSamples.names[key] ?? "",
                presentation: presentation, panels: panels, avatar: nil, fallbackPhoto: nil,
                canStart: true, isCleared: false, started: false, autoplay: autoplay,
                onStart: { print("[photo-chat] accept tapped") },
                onBack: { runID += 1 }
            )
            .id(runID)
        } else {
            Text(verbatim: "sample \(key) failed to decode")
        }
    }
}

/// 표지(CallStorylineSheet)부터 보는 확인용. DOKILABS_DEBUG_SCREEN=photo-chat-cover-<key>
struct DebugPhotoChatCoverScreen: View {
    let key: String
    var body: some View {
        CallStorylineSheet(
            character: Character(id: "0", name: PhotoChatSamples.names[key] ?? "", handle: "", desc: "",
                                 followers: "", posts: 0, online: true, hue: 0.94),
            stage: CallStage(index: 2, name: "", isUnlocked: true, isCleared: false, previousName: nil),
            introPanels: PhotoChatSamples.panels(key),
            stageVideo: PhotoChatSamples.videos[key],
            onStart: { print("[photo-chat] start tapped") }
        )
        .preferredColorScheme(.dark)
    }
}

#Preview("서연 2") { DebugPhotoChatScreen(key: "seoyeon-2", autoplay: false) }
#Preview("하은 2") { DebugPhotoChatScreen(key: "haeun-2", autoplay: false) }
#Preview("세라 2") { DebugPhotoChatScreen(key: "sera-2", autoplay: false) }
#endif
