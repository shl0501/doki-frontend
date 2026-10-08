import SwiftUI

/// Choices belong to this prelude only; they never create a real call turn.
struct StageIntroPanelsView: View {
    let panels: [StageIntroPanel]
    @Binding var finished: Bool
    var characterName: String = ""
    var isActive = true
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.scenePhase) private var scenePhase
    /// 한 글자가 써지는 간격(ms). 대화가 '줄줄줄' 써지는 속도다. 웹·안드로이드와 같다.
    private static let typeMilliseconds = 30
    @State private var selected: [Int: String] = [:]
    @State private var typed: [String: Int] = [:]
    @State private var loadedPhotos: Set<Int> = []
    @State private var delivered = 1
    @State private var generation = 0
    @State private var paused = false
    @State private var follows = true
    @State private var zoom: StageIntroPanel?
    @State private var pressedChoice: String?

    private var known: [StageIntroPanel] { StageIntroFlow.known(panels) }
    private var available: [StageIntroPanel] { StageIntroFlow.available(panels, selected: selected) }
    private var interactive: Bool { known.contains { ["MESSAGE", "CHOICE", "ARRIVAL"].contains($0.type) } }
    private var visible: [StageIntroPanel] { Array(available.prefix(interactive ? delivered : available.count)) }
    /// 대화 화면의 글은 전부 한 글자씩 써진다 — 상대 메시지·내 생각·상황 설명·선택의 반응.
    private var activeMessage: (key: String, text: String)? {
        guard interactive, let last = visible.last else { return nil }
        switch last.type {
        case "MESSAGE": return ("message-\(last.no)", last.text ?? "")
        case "MONOLOGUE": return ("thought-\(last.no)", last.text ?? "")
        case "TRANSITION": return ("context-\(last.no)", last.text ?? "")
        case "CHOICE":
            if let answer = last.choices?.first(where: { $0.id == selected[last.no] }) { return ("response-\(last.no)", answer.response) }
            return nil
        default: return nil
        }
    }
    private var cursor: Int { activeMessage.map { typed[$0.key] ?? 0 } ?? 0 }
    private var typing: Bool { activeMessage.map { cursor < $0.text.count } ?? false }
    private var ready: Bool {
        visible.count == known.count && !typing && known.allSatisfy { panel in panel.type != "CHOICE" || (panel.choices ?? []).contains { $0.id == selected[panel.no] } }
    }

    var body: some View {
        VStack(spacing: 0) {
            if interactive {
                HStack {
                    Text(LocalizedStringKey(known.contains { $0.type == "MESSAGE" } ? "약속 전 연락" : "첫 인사 전 · 나의 시선"))
                        .font(.app(11)).foregroundStyle(Color(red: 0.65, green: 0.74, blue: 0.59))
                    Spacer()
                    Button { paused.toggle() } label: {
                        Image(systemName: paused ? "play" : "pause").frame(width: 44, height: 40)
                    }.accessibilityLabel(Text(LocalizedStringKey(paused ? "계속 보기" : "잠시 멈춤")))
                }.padding(.horizontal, 22).padding(.bottom, 8)
            }
            GeometryReader { viewport in
                ScrollViewReader { proxy in
                    ScrollView {
                        VStack(spacing: 28) {
                            ForEach(visible) { panel in panelView(panel, photoHeight: min((viewport.size.width - 40) * 1.25, max(150, viewport.size.height - 140))).id("panel-\(panel.no)") }
                            Color.clear.frame(height: 2).id("story-end")
                        }
                        .padding(.horizontal, 20).padding(.top, 24).padding(.bottom, 14)
                        .frame(maxWidth: 560).frame(maxWidth: .infinity)
                    }
                    .scrollIndicators(.hidden)
                    .simultaneousGesture(DragGesture().onChanged { _ in follows = false })
                    .onChange(of: delivered) { _, _ in
                        guard follows else { return }
                        withAnimation(reduceMotion ? nil : .easeInOut(duration: 0.6)) {
                            if let last = visible.last, last.type == "PHOTO" { proxy.scrollTo("panel-\(last.no)", anchor: .top) }
                            else { proxy.scrollTo("story-end", anchor: .bottom) }
                        }
                    }
                    .onChange(of: typed) { _, _ in if follows { proxy.scrollTo("story-end", anchor: .bottom) } }
                    .onChange(of: selected) { _, _ in if follows { proxy.scrollTo("story-end", anchor: .bottom) } }
                }
            }
        }
        .background(interactive ? Color(red: 0.125, green: 0.165, blue: 0.137) : .clear)
        .onChange(of: "\(generation)-\(isActive && ready)", initial: true) { _, _ in
            if isActive && ready { finished = true }
        }
        .task(id: "\(activeMessage?.key ?? "")-\(cursor)-\(paused)-\(isActive)-\(generation)") {
            guard isActive, !paused, let message = activeMessage, typing else { return }
            do {
                let interval = max(14, min(Self.typeMilliseconds, 1_800 / max(message.text.count, 1)))
                try await Task.sleep(for: .milliseconds(reduceMotion ? 0 : cursor == 0 ? 80 : interval))
                while scenePhase != .active { try await Task.sleep(for: .milliseconds(50)) }
                guard !Task.isCancelled else { return }
                typed[message.key] = reduceMotion ? message.text.count : min(cursor + 1, message.text.count)
            } catch { return }
        }
        .task(id: "\(available.count)-\(delivered)-\(paused)-\(generation)-\(isActive)-\(typing)-\(loadedPhotos.count)") {
            guard isActive, interactive, !paused, !typing, delivered < available.count else { return }
            do {
                let last = visible.last
                if let last, last.type == "PHOTO", !loadedPhotos.contains(last.no) {
                    try await Task.sleep(for: .seconds(5))
                    guard !Task.isCancelled else { return }
                    loadedPhotos.insert(last.no)
                    return
                }
                var remaining = last?.type == "PHOTO" ? 850
                    // 글은 써지는 동안 이미 읽힌다. 다 써진 뒤에는 짧게만 머문다.
                    : last?.type == "MONOLOGUE" || last?.type == "TRANSITION" ? 550 : 500
                while remaining > 0 {
                    let quantum = min(50, remaining)
                    try await Task.sleep(for: .milliseconds(quantum))
                    if scenePhase == .active { remaining -= quantum }
                }
                guard !Task.isCancelled else { return }
                delivered += 1
            } catch { return }
        }
        .onChange(of: panels) { _, _ in selected = [:]; typed = [:]; loadedPhotos = []; delivered = 1; generation += 1; finished = false; paused = false; follows = true; pressedChoice = nil }
        .fullScreenCover(item: $zoom) { photo in
            ZStack(alignment: .topTrailing) {
                Color(red: 0.08, green: 0.13, blue: 0.10).ignoresSafeArea()
                VStack(spacing: 18) {
                    Spacer()
                    CachedAsyncImage(url: photo.imageURL) { $0.resizable().scaledToFit() } placeholder: { ProgressView() }
                    Text(photo.text ?? "").font(.app(13)).foregroundStyle(.white.opacity(0.8)).multilineTextAlignment(.center)
                    Spacer()
                }.padding(24)
                Button { zoom = nil } label: { Image(systemName: "xmark").frame(width: 44, height: 44) }
                    .accessibilityLabel("닫기").padding(15).foregroundStyle(.white)
            }
        }
    }

    @ViewBuilder private func panelView(_ panel: StageIntroPanel, photoHeight: CGFloat) -> some View {
        switch panel.type {
        case "PHOTO":
            VStack(alignment: .leading, spacing: 10) {
                if interactive {
                    Text(String(format: NSLocalizedString("그날의 장면 · %lld / %lld", comment: "Story photo ordinal"), known.filter { $0.type == "PHOTO" && $0.no <= panel.no }.count, known.filter { $0.type == "PHOTO" }.count))
                        .font(.app(9)).foregroundStyle(.white.opacity(0.55)).padding(.horizontal, 14).padding(.top, 12)
                }
                Button { zoom = panel } label: {
                    CachedAsyncImage(url: panel.imageURL) { image in
                        image.resizable().scaledToFit()
                            .opacity(loadedPhotos.contains(panel.no) ? 1.0 : 0.0)
                            .offset(y: loadedPhotos.contains(panel.no) || reduceMotion ? 0 : 7)
                            .onAppear { withAnimation(reduceMotion ? nil : .easeOut(duration: 0.7)) { _ = loadedPhotos.insert(panel.no) } }
                    } placeholder: {
                        Rectangle().fill(.white.opacity(0.06)).overlay { Image(systemName: "photo").foregroundStyle(.white.opacity(0.3)) }
                    }.frame(maxWidth: .infinity).frame(height: photoHeight).clipped()
                }.buttonStyle(.plain).accessibilityLabel("사진 크게 보기")
                if let caption = panel.text { Text(caption).font(.app(14)).lineSpacing(6).foregroundStyle(.white.opacity(0.85)).padding(.horizontal, 14).padding(.bottom, 13) }
            }.background(Color(red: 1, green: 1, blue: 1, opacity: 0.06)).clipShape(RoundedRectangle(cornerRadius: 18))
        case "MESSAGE": message(panel.text ?? "", sender: characterName, key: "message-\(panel.no)")
        case "CHOICE":
            if let answer = panel.choices?.first(where: { $0.id == selected[panel.no] }) {
                VStack(alignment: .leading, spacing: 17) {
                    Text(answer.text).font(.app(14)).lineSpacing(6).foregroundStyle(Color(red: 0.27, green: 0.12, blue: 0.24))
                        .padding(14).background(Color(red: 1, green: 0.81, blue: 0.73), in: RoundedRectangle(cornerRadius: 15))
                        .frame(maxWidth: .infinity, alignment: .trailing)
                    if answer.responseType == "MONOLOGUE" { thought(answer.response, key: "response-\(panel.no)") } else { message(answer.response, sender: characterName, key: "response-\(panel.no)") }
                }
            } else {
                VStack(alignment: .leading, spacing: 9) {
                    Text(panel.text ?? "").font(.app(13)).foregroundStyle(.white.opacity(0.9))
                    ForEach(panel.choices ?? []) { choice in
                        Button {
                            guard selected[panel.no] == nil, pressedChoice == nil else { return }
                            pressedChoice = "\(panel.no)-\(choice.id)"
                            Task { @MainActor in
                                try? await Task.sleep(for: .milliseconds(reduceMotion ? 0 : 210))
                                guard pressedChoice == "\(panel.no)-\(choice.id)" else { return }
                                follows = true; selected[panel.no] = choice.id; pressedChoice = nil
                            }
                        } label: {
                            let pressed = pressedChoice == "\(panel.no)-\(choice.id)"
                            HStack(spacing: 12) {
                                Image(systemName: pressed ? "sparkles" : "sparkle").foregroundStyle(Color(red: 0.92, green: 0.55, blue: 0.35))
                                Text(choice.text).font(.app(15, weight: .semibold)).multilineTextAlignment(.leading)
                                Spacer(minLength: 10)
                                Image(systemName: "arrow.up.right")
                            }
                                .padding(15).frame(maxWidth: .infinity).frame(minHeight: 56)
                                .foregroundStyle(Color(red: 0.34, green: 0.16, blue: 0.34))
                                .background(LinearGradient(colors: pressed ? [Color(red: 1, green: 0.88, blue: 0.65), Color(red: 1, green: 0.72, blue: 0.72)] : [Color(red: 1, green: 0.94, blue: 0.86), Color(red: 0.94, green: 0.88, blue: 1)], startPoint: .topLeading, endPoint: .bottomTrailing), in: RoundedRectangle(cornerRadius: 15))
                                .overlay(RoundedRectangle(cornerRadius: 15).stroke(.white.opacity(pressed ? 0.95 : 0.48), lineWidth: pressed ? 2 : 1))
                                .shadow(color: Color(red: 1, green: 0.65, blue: 0.67).opacity(pressed ? 0.7 : 0.23), radius: pressed ? 22 : 9)
                                .scaleEffect(pressed ? 1.025 : 1)
                                .animation(.spring(response: 0.22, dampingFraction: 0.65), value: pressed)
                        }.buttonStyle(.plain)
                    }
                }
            }
        case "ARRIVAL":
            VStack(spacing: 13) { Text(panel.label ?? "").font(.app(11)); Text("이제, 같은 자리에서").font(.app(16)) }
                .foregroundStyle(Color(red: 0.72, green: 0.82, blue: 0.64)).padding(25).frame(maxWidth: .infinity)
                .background(.white.opacity(0.04), in: RoundedRectangle(cornerRadius: 13))
        case "TRANSITION":
            VStack(alignment: .leading, spacing: 12) {
                Text("상황 설명").font(.app(11)).foregroundStyle(.white.opacity(0.75))
                Text(typedText(panel.text ?? "", key: "context-\(panel.no)")).font(.app(17)).lineSpacing(8).foregroundStyle(.white.opacity(0.95))
                    .fixedSize(horizontal: false, vertical: true).accessibilityLabel(panel.text ?? "")
            }.padding(20).frame(maxWidth: .infinity, alignment: .leading).background(.white.opacity(0.06), in: RoundedRectangle(cornerRadius: 13))
        default:
            if interactive { thought(panel.text ?? "", key: "thought-\(panel.no)") }
            else {
                VStack(alignment: .trailing, spacing: 7) {
                    Text(panel.text ?? "").font(.app(19, weight: .medium)).foregroundStyle(.white.opacity(0.95)).lineSpacing(7)
                        .fixedSize(horizontal: false, vertical: true).padding(18)
                        .background(Color(red: 0.20, green: 0.16, blue: 0.22), in: RoundedRectangle(cornerRadius: 22))
                    Text("속마음").font(.app(11)).foregroundStyle(.white.opacity(0.55))
                }.padding(.leading, 18).frame(maxWidth: .infinity, alignment: .trailing)
            }
        }
    }
    private func message(_ text: String, sender: String, key: String) -> some View {
        let count = typed[key] ?? 0
        return VStack(alignment: .leading, spacing: 8) {
            Text(sender).font(.app(12)).foregroundStyle(Color(red: 0.77, green: 0.83, blue: 0.71))
            Text(count == 0 && !text.isEmpty ? "…" : String(text.prefix(count))).font(.app(16)).lineSpacing(7).fixedSize(horizontal: false, vertical: true)
                .accessibilityLabel(text)
                .foregroundStyle(Color(red: 0.94, green: 0.96, blue: 0.92)).padding(17)
                .background(Color(red: 0.22, green: 0.29, blue: 0.21), in: RoundedRectangle(cornerRadius: 16))
        }.frame(maxWidth: .infinity, alignment: .leading)
    }
    /// 써진 만큼의 글. 지나간 패널은 typed 에 끝까지 남아 있어 전문이 보인다.
    private func typedText(_ text: String, key: String) -> String {
        String(text.prefix(typed[key] ?? (interactive ? 0 : text.count)))
    }
    private func thought(_ text: String, key: String) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("나의 독백").font(.app(11, weight: .semibold)).foregroundStyle(Color(red: 0.38, green: 0.45, blue: 0.32))
            Text(typedText(text, key: key)).font(.app(17)).lineSpacing(9).fixedSize(horizontal: false, vertical: true)
                .accessibilityLabel(text)
        }.padding(21).frame(maxWidth: .infinity, alignment: .leading)
            .foregroundStyle(Color(red: 0.20, green: 0.26, blue: 0.18))
            .background(Color(red: 0.92, green: 0.91, blue: 0.86), in: RoundedRectangle(cornerRadius: 13)).padding(.vertical, 8)
    }

}
/// A pending choice keeps later content hidden; unsupported panels are skipped.
enum StageIntroFlow {
    static func prologue(_ panels: [StageIntroPanel]) -> [StageIntroPanel] {
        let numbers = panels.compactMap(\.presentation).first?.prologuePanelNos ?? []
        return numbers.compactMap { no in panels.first { $0.no == no && $0.type == "MONOLOGUE" } }
    }
    static func feed(_ panels: [StageIntroPanel]) -> [StageIntroPanel] {
        let numbers = Set(prologue(panels).map(\.no))
        return panels.filter { !numbers.contains($0.no) }
    }
    static func known(_ panels: [StageIntroPanel]) -> [StageIntroPanel] {
        panels.sorted { $0.no < $1.no }.filter {
            ["MONOLOGUE", "PHOTO", "TRANSITION", "MESSAGE", "CHOICE", "ARRIVAL"].contains($0.type)
                && ($0.type != "CHOICE" || ($0.choices?.count ?? 0) >= 2)
        }
    }
    static func available(_ panels: [StageIntroPanel], selected: [Int: String]) -> [StageIntroPanel] {
        var result: [StageIntroPanel] = []
        for panel in known(panels) {
            result.append(panel)
            if panel.type == "CHOICE" && !(panel.choices ?? []).contains(where: { $0.id == selected[panel.no] }) { break }
        }
        return result
    }
}
