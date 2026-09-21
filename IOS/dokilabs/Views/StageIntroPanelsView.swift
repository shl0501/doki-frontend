import SwiftUI

/// 통화 직전 웹툰 인트로 — 카톡 대화 기록을 훑듯 독백(속마음 말풍선)과 장면 사진을
/// 아래로 내리며 읽는다. 웹 `StageIntroPanels.tsx` 와 같은 스펙의 SwiftUI 구현.
///
/// 연출 계약(웹·AND 와 동일):
///  - 채팅처럼 **아래에서 시작**해 위로 쌓인다. 처음 열리면 한 개씩 도착한다(0.3s → 0.95s).
///  - 내리는 동작마다 다음 패널이 **툭**(말풍선) / **슉**(사진, 더 깊은 곳에서) 나타나고,
///    기존 메시지는 스프링으로 밀려 올라간다. 쿨다운 0.36s + 제스처 누적 90pt.
///  - **모르는 `type` 은 조용히 건너뛴다** — 서버가 종류를 늘려도 앱 재심사가 필요 없다.
struct StageIntroPanelsView: View {
    let panels: [StageIntroPanel]
    /// 전부 읽었는지 — 부모(시트)가 시작 버튼 활성화에 쓴다.
    @Binding var finished: Bool
    /// 부모 버튼("계속")이 다음 패널을 대신 부를 때 올리는 값.
    var revealRequest: Int = 0

    @State private var shown = 0
    @State private var locked = false
    @State private var accumulated: CGFloat = 0
    @State private var lastDragY: CGFloat?

    private static let knownTypes: Set<String> = ["MONOLOGUE", "PHOTO", "TRANSITION"]
    private var known: [StageIntroPanel] { panels.filter { Self.knownTypes.contains($0.type) } }
    private var done: Bool { shown >= known.count }

    var body: some View {
        GeometryReader { geo in
            ScrollViewReader { proxy in
                ScrollView {
                    VStack(spacing: 9) {
                        ForEach(known.prefix(shown)) { panel in
                            panelView(panel)
                                .id(panel.no)
                                .transition(
                                    .opacity.combined(
                                        with: .offset(y: panel.type == "PHOTO" ? 46 : 12)
                                    ).combined(with: .scale(scale: 0.95, anchor: .bottom))
                                )
                        }
                        if !done && shown > 0 {
                            Text("아래로 내려서 계속")
                                .font(.app(11))
                                .foregroundStyle(.white.opacity(0.4))
                                .padding(.top, 6)
                        }
                    }
                    .padding(.horizontal, 14)
                    .padding(.vertical, 12)
                    // 채팅처럼 아래에서 시작한다 — 내용이 짧은 동안 위가 비고, 넘치면 스크롤.
                    .frame(minHeight: geo.size.height, alignment: .bottom)
                    .frame(maxWidth: .infinity)
                }
                .scrollIndicators(.hidden)
                // 스크롤과 나란히 받는다 — 내리는 드래그가 누적 90pt 을 넘길 때마다 다음 패널.
                .simultaneousGesture(
                    DragGesture(minimumDistance: 4)
                        .onChanged { value in
                            guard !done else { return }
                            if let last = lastDragY {
                                let delta = last - value.translation.height
                                if delta > 0 { pump(delta, proxy: proxy) }
                            }
                            lastDragY = value.translation.height
                        }
                        .onEnded { _ in lastDragY = nil }
                )
                .onChange(of: revealRequest) { _, _ in reveal(proxy: proxy) }
                .onChange(of: shown) { _, count in
                    finished = count >= known.count
                }
                .task(id: panels.map(\.no)) {
                    // 스테이지가 갈리면 처음부터 — 빈 화면 → 툭, 잠시 뒤 하나 더.
                    shown = 0
                    finished = known.isEmpty
                    prefetchPhotos()
                    try? await Task.sleep(nanoseconds: 300_000_000)
                    revealArrival(proxy: proxy)
                    try? await Task.sleep(nanoseconds: 650_000_000)
                    revealArrival(proxy: proxy)
                }
            }
        }
    }

    // MARK: - 등장 리듬

    /// 도착 연출 전용 — 쿨다운을 걸지 않는다(예약된 두 번뿐이다).
    private func revealArrival(proxy: ScrollViewProxy) {
        guard !done else { return }
        withAnimation(.spring(response: 0.32, dampingFraction: 0.82)) {
            shown = min(shown + 1, known.count)
        }
        scrollToBottom(proxy)
    }

    /// 잠금 중의 드래그는 버린다 — 관성으로 쌓인 양이 다음 팝을 앞당기지 않게.
    private func pump(_ delta: CGFloat, proxy: ScrollViewProxy) {
        guard !locked else { return }
        accumulated += delta
        if accumulated >= 90 { reveal(proxy: proxy) }
    }

    private func reveal(proxy: ScrollViewProxy) {
        guard !locked, !done else { return }
        locked = true
        accumulated = 0
        withAnimation(.spring(response: 0.32, dampingFraction: 0.82)) {
            shown = min(shown + 1, known.count)
        }
        scrollToBottom(proxy)
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.36) { locked = false }
    }

    private func scrollToBottom(_ proxy: ScrollViewProxy) {
        guard let last = known.prefix(shown).last else { return }
        withAnimation(.spring(response: 0.32, dampingFraction: 0.85)) {
            proxy.scrollTo(last.no, anchor: .bottom)
        }
    }

    /// 사진은 열리는 순간 전부 미리 받는다(단계당 몇 장 안 된다) — 패널이 "툭" 뜰 때
    /// 이미 그려져 있어야 한다.
    private func prefetchPhotos() {
        for panel in known where panel.type == "PHOTO" {
            guard let url = panel.imageURL else { continue }
            Task { _ = await ImageCache.shared.load(url) }
        }
    }

    // MARK: - 패널

    @ViewBuilder
    private func panelView(_ panel: StageIntroPanel) -> some View {
        switch panel.type {
        case "PHOTO": photoPanel(panel)
        case "TRANSITION": transitionPanel(panel)
        default: monologuePanel(panel)
        }
    }

    /// 독백 — 오른쪽 정렬 점선 말풍선(속마음). 실선이면 보낸 메시지처럼 읽힌다.
    private func monologuePanel(_ panel: StageIntroPanel) -> some View {
        VStack(alignment: .trailing, spacing: 3) {
            Text(panel.text ?? "")
                .font(.app(14))
                .italic()
                .foregroundStyle(.white.opacity(0.86))
                .lineSpacing(5)
                .multilineTextAlignment(.trailing)
                .padding(.horizontal, 12)
                .padding(.vertical, 9)
                .overlay {
                    UnevenRoundedRectangle(
                        topLeadingRadius: 14, bottomLeadingRadius: 14,
                        bottomTrailingRadius: 4, topTrailingRadius: 14
                    )
                    .strokeBorder(style: StrokeStyle(lineWidth: 1, dash: [4, 3]))
                    .foregroundStyle(.white.opacity(0.34))
                }

            Text("속마음")
                .font(.app(10))
                .italic()
                .foregroundStyle(.white.opacity(0.42))
        }
        .padding(.leading, 52)
        .frame(maxWidth: .infinity, alignment: .trailing)
    }

    /// 장면 사진 — 카톡 사진 메시지 카드(가운데 큰 판형) + 카드 하단 캡션 바.
    private func photoPanel(_ panel: StageIntroPanel) -> some View {
        VStack(spacing: 0) {
            CachedAsyncImage(url: panel.imageURL) { image in
                image.resizable().scaledToFill()
            } placeholder: {
                Rectangle().fill(.white.opacity(0.04))
                    .overlay { ProgressView().tint(.white.opacity(0.4)) }
            }
            .frame(width: 300, height: 375)
            .clipped()

            if let caption = panel.text, !caption.isEmpty {
                Text(caption)
                    .font(.app(11.5))
                    .foregroundStyle(.white.opacity(0.66))
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.horizontal, 11)
                    .padding(.vertical, 8)
                    .background(.black.opacity(0.5))
            }
        }
        .frame(width: 300)
        .background(.black.opacity(0.5))
        .clipShape(RoundedRectangle(cornerRadius: 16))
        .overlay {
            RoundedRectangle(cornerRadius: 16)
                .stroke(.white.opacity(0.14), lineWidth: 1)
        }
    }

    /// 전환 라인 — "그녀가 돌아본다". 이 뒤에 통화가 열린다.
    private func transitionPanel(_ panel: StageIntroPanel) -> some View {
        Text(panel.text ?? "")
            .font(.app(11.5))
            .kerning(0.8)
            .foregroundStyle(.white.opacity(0.55))
            .multilineTextAlignment(.center)
            .padding(.top, 8)
            .padding(.horizontal, 20)
    }
}
