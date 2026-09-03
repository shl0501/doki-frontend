import SwiftUI

/// 글자를 하나씩 떨어뜨려 보여 준다.
///
/// 문장부호에서 한 박자 쉰다. 고르게 흐르면 기계가 찍어 내는 것처럼 읽히는데,
/// 쉼표와 마침표에서 멈추면 말하는 리듬이 생긴다.
///
/// 한 장에 한 줄뿐이라 이 연출이 성립한다. 두 줄만 넘어가도 다 뜨는 데 3초가
/// 걸리고, 매 통화마다 보는 화면이라 그 3초가 곧 성가심이 된다.
struct TypedText: View {
    let text: String
    var perCharacter: Double = 0.038
    var startDelay: Double = 0.12
    /// 이 장이 지금 화면에 보이는가. TabView 는 옆 장을 미리 만들어 두는데,
    /// 그때 타이핑이 돌아 버리면 넘겨 도착했을 땐 글이 이미 다 떠 있다 —
    /// 몇 장에서 연출이 안 보이던 원인. 보일 때만 치기 시작한다.
    var isActive: Bool = true

    @State private var shown = 0

    /// 이 글자 뒤에 더 쉬는 시간.
    ///
    /// 사전 대신 함수로 둔다 — 이 앱에는 `Character` 라는 제 타입이 있어서
    /// `[Character: Double]` 이 Swift 의 글자가 아니라 그쪽을 가리킨다.
    private static func pause(after ch: Swift.Character) -> Double {
        switch ch {
        case ",": return 0.095
        case ".": return 0.17
        case "?": return 0.21
        case "!": return 0.19
        case "…": return 0.25
        default: return 0
        }
    }

    var body: some View {
        Text(String(text.prefix(shown)))
            // 글자가 늘어날 때마다 줄이 흔들리지 않게 자리를 미리 잡아 둔다.
            .background(alignment: .topLeading) {
                Text(text).opacity(0)
            }
            .task(id: "\(isActive)|\(text)") {
                shown = 0
                // 안 보이는 동안은 빈 채로 대기 — 보이는 순간 처음부터 친다.
                guard isActive else { return }
                try? await Task.sleep(nanoseconds: UInt64(startDelay * 1_000_000_000))
                for ch in text {
                    guard !Task.isCancelled else { return }
                    shown += 1
                    let wait = perCharacter + Self.pause(after: ch)
                    try? await Task.sleep(nanoseconds: UInt64(wait * 1_000_000_000))
                }
            }
    }
}

/// 통화에 들어가기 전 넘겨 읽는 소개 한 장.
///
/// 장마다 다른 것은 **글자뿐**이다. 뒤에 깔리는 영상은 시트가 한 벌만 들고 계속
/// 돌린다 — 장마다 사진을 갈아 끼우던 때는 넘길 때마다 새 파일을 받느라 화면이
/// 멈췄고, 받는 동안은 아무것도 없는 검은 판이 보였다. 배경이 안 끊기니 넘기는
/// 동작이 같은 장면 안에서 이야기가 이어지는 것처럼 읽히기도 한다.
struct StageIntroPageView: View {
    let page: StageIntroPage
    /// 이 장이 지금 보이는 장인가. 타이핑 연출은 보일 때만 시작한다.
    var isActive: Bool = true

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Spacer(minLength: 0)

            TypedText(text: page.title, perCharacter: 0.04, isActive: isActive)
                .font(.app(27, weight: .bold))
                .foregroundStyle(.white)
                .lineSpacing(4)

            if let body = page.body, !body.isEmpty {
                // 제목이 다 떨어진 뒤에 시작한다. 같이 흐르면 어디를 읽어야 할지 흩어진다.
                TypedText(
                    text: body,
                    perCharacter: 0.026,
                    startDelay: Double(page.title.count) * 0.04 + 0.24,
                    isActive: isActive
                )
                .font(.app(15))
                .foregroundStyle(.white.opacity(0.88))
                .lineSpacing(5)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 24)
        // 아래 페이지 점(인디케이터)과 겹치지 않게 그만큼 비워 둔다.
        .padding(.bottom, 56)
    }
}
