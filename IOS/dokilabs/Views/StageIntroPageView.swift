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
/// 사진이 화면을 채우고 글은 아래 어둠 위에 앉는다. 장을 넘길수록 카메라가
/// 다가오도록 사진을 고르기로 했으므로(공간 → 옆모습 → 정면), 화면은 사진을
/// 자르지 않고 그대로 채운다.
struct StageIntroPageView: View {
    let page: StageIntroPage
    /// 장에 붙은 사진이 없을 때 깔 그림.
    let fallbackImage: URL?
    let character: Character
    /// 이 장이 지금 보이는 장인가. 타이핑 연출은 보일 때만 시작한다.
    var isActive: Bool = true

    var body: some View {
        // 사진은 scaledToFill 이라 프레임보다 넓게 몸집을 잡는다. maxWidth 만 주면
        // ZStack 의 레이아웃 폭이 사진을 따라 화면 밖까지 커지고, 그 왼쪽 끝에 앉힌
        // 글이 통째로 화면 밖으로 밀렸다 — 문구 앞부분이 잘려 보이던 원인.
        // GeometryReader 로 화면 크기를 받아 사진과 판 전체를 그 크기에 못박는다.
        GeometryReader { geo in
            ZStack(alignment: .bottomLeading) {
                RemoteCharacterImage(character: character, url: page.imageURL ?? fallbackImage)
                    .frame(width: geo.size.width, height: geo.size.height)
                    .clipped()

                LinearGradient(
                    colors: [
                        .black.opacity(0.5), .black.opacity(0.05),
                        .black.opacity(0.7), .black.opacity(0.96),
                    ],
                    startPoint: .top, endPoint: .bottom
                )

                VStack(alignment: .leading, spacing: 14) {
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
            .frame(width: geo.size.width, height: geo.size.height)
            .clipped()
        }
    }
}
