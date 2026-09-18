#if DEBUG
import SwiftUI

/// 스테이지 해금 연출을 실제 기기 비율과 앱 글꼴로 비교하는 검수용 화면.
/// 운영 흐름에는 연결하지 않고 `DOKILABS_DEBUG_SCREEN=stage-unlock-concepts`에서만 연다.
struct DebugStageUnlockConceptsScreen: View {
    private enum Concept: Int, CaseIterable {
        case risingCard = 1
        case relationship = 2
        case openingDoor = 3

        var title: String {
            switch self {
            case .risingCard: "카드 해금"
            case .relationship: "관계 상승"
            case .openingDoor: "잠금 해제"
            }
        }
    }

    @State private var selection: Concept
    @State private var replay = 0

    init() {
        let raw = Int(ProcessInfo.processInfo.environment["DOKILABS_DEBUG_UNLOCK_VARIANT"] ?? "1") ?? 1
        _selection = State(initialValue: Concept(rawValue: raw) ?? .risingCard)
    }

    var body: some View {
        ZStack(alignment: .top) {
            Group {
                switch selection {
                case .risingCard:
                    RisingCardUnlockConcept(replay: replay)
                case .relationship:
                    RelationshipUnlockConcept(replay: replay)
                case .openingDoor:
                    OpeningDoorUnlockConcept(replay: replay)
                }
            }
            .id("\(selection.rawValue)-\(replay)")

            conceptPicker
                .padding(.horizontal, 14)
                .padding(.top, 8)
        }
        .preferredColorScheme(.dark)
    }

    private var conceptPicker: some View {
        HStack(spacing: 6) {
            Text("시안 \(selection.rawValue) · \(selection.title)")
                .font(.app(12, weight: .bold))
                .foregroundStyle(.white)
                .padding(.leading, 8)

            Spacer(minLength: 4)

            ForEach(Concept.allCases, id: \.rawValue) { concept in
                Button {
                    selection = concept
                    replay += 1
                } label: {
                    Text("\(concept.rawValue)")
                        .font(.app(12, weight: .black))
                        .foregroundStyle(selection == concept ? .white : .white.opacity(0.64))
                        .frame(width: 34, height: 34)
                        .background(
                            selection == concept ? AppTheme.romancePink : .white.opacity(0.12),
                            in: Circle()
                        )
                }
                .buttonStyle(.plain)
            }

            Button { replay += 1 } label: {
                Image(systemName: "arrow.clockwise")
                    .font(.system(size: 13, weight: .bold))
                    .foregroundStyle(.white)
                    .frame(width: 34, height: 34)
                    .background(.black.opacity(0.3), in: Circle())
            }
            .buttonStyle(.plain)
        }
        .padding(5)
        .background(.black.opacity(0.34), in: Capsule())
        .overlay { Capsule().stroke(.white.opacity(0.14), lineWidth: 1) }
    }
}

// MARK: - 1. 다음 카드가 올라오는 연출

private struct RisingCardUnlockConcept: View {
    let replay: Int

    @State private var dimBackground = false
    @State private var cardRaised = false
    @State private var unlocked = false
    @State private var revealCopy = false

    var body: some View {
        ZStack {
            Image("profile")
                .resizable()
                .scaledToFill()
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .clipped()
                .scaleEffect(dimBackground ? 1.05 : 1)

            LinearGradient(
                colors: [.black.opacity(0.12), .black.opacity(0.18), .black.opacity(0.9)],
                startPoint: .top,
                endPoint: .bottom
            )
            .ignoresSafeArea()

            Color.black.opacity(dimBackground ? 0.18 : 0)
                .ignoresSafeArea()

            UnlockSparkles(active: unlocked)

            VStack(spacing: 0) {
                Spacer(minLength: 108)

                VStack(spacing: 8) {
                    Text("STAGE 2 COMPLETE")
                        .font(.app(12, weight: .black))
                        .tracking(2.2)
                        .foregroundStyle(.white.opacity(0.66))

                    Text("새로운 스테이지가 열렸어요")
                        .font(.app(25, weight: .black))
                        .foregroundStyle(.white)
                }
                .opacity(revealCopy ? 1 : 0)
                .offset(y: revealCopy ? 0 : 10)

                Spacer(minLength: 22)

                ZStack(alignment: .bottomLeading) {
                    Image("profile")
                        .resizable()
                        .scaledToFill()
                        .frame(width: 276, height: 352)
                        .clipped()

                    LinearGradient(
                        colors: [.clear, .black.opacity(0.88)],
                        startPoint: .center,
                        endPoint: .bottom
                    )

                    VStack(alignment: .leading, spacing: 7) {
                        HStack(spacing: 6) {
                            Image(systemName: unlocked ? "lock.open.fill" : "lock.fill")
                            Text(unlocked ? "STAGE 3  해금" : "STAGE 3")
                        }
                        .font(.app(12, weight: .black))
                        .tracking(1.1)
                        .foregroundStyle(unlocked ? AppTheme.romancePink : .white.opacity(0.75))

                        Text("여자친구")
                            .font(.app(28, weight: .black))
                            .foregroundStyle(.white)

                        Text("새로 열린 이야기를 확인해 보세요")
                            .font(.app(14, weight: .semibold))
                            .foregroundStyle(.white.opacity(0.76))
                    }
                    .padding(22)
                }
                .frame(width: 276, height: 352)
                .clipShape(RoundedRectangle(cornerRadius: 28, style: .continuous))
                .overlay {
                    RoundedRectangle(cornerRadius: 28, style: .continuous)
                        .stroke(unlocked ? AppTheme.romancePink.opacity(0.9) : .white.opacity(0.2), lineWidth: 2)
                }
                .shadow(color: unlocked ? AppTheme.romancePink.opacity(0.48) : .black.opacity(0.35), radius: 26, y: 12)
                .overlay(alignment: .topTrailing) {
                    Image(systemName: unlocked ? "lock.open.fill" : "lock.fill")
                        .font(.system(size: 18, weight: .bold))
                        .foregroundStyle(.white)
                        .frame(width: 46, height: 46)
                        .background(unlocked ? AppTheme.romancePink : .black.opacity(0.58), in: Circle())
                        .padding(16)
                        .symbolEffect(.bounce, value: unlocked)
                }
                .scaleEffect(cardRaised ? 1 : 0.83)
                .offset(y: cardRaised ? 0 : 180)
                .opacity(cardRaised ? 1 : 0)

                Spacer(minLength: 24)

                UnlockCTA()
                    .padding(.horizontal, 24)
                    .padding(.bottom, 28)
                    .opacity(revealCopy ? 1 : 0)
                    .offset(y: revealCopy ? 0 : 12)
            }
        }
        .ignoresSafeArea()
        .task(id: replay) { await play() }
    }

    @MainActor
    private func play() async {
        dimBackground = false
        cardRaised = false
        unlocked = false
        revealCopy = false
        try? await Task.sleep(for: .milliseconds(300))
        withAnimation(.easeOut(duration: 0.45)) { dimBackground = true }
        withAnimation(.spring(response: 0.62, dampingFraction: 0.72)) { cardRaised = true }
        try? await Task.sleep(for: .milliseconds(620))
        withAnimation(.spring(response: 0.38, dampingFraction: 0.58)) { unlocked = true }
        try? await Task.sleep(for: .milliseconds(180))
        withAnimation(.easeOut(duration: 0.35)) { revealCopy = true }
    }
}

// MARK: - 2. 세 단계 관계선이 채워지는 연출

private struct RelationshipUnlockConcept: View {
    let replay: Int

    @State private var lineFilled = false
    @State private var thirdStage = false
    @State private var cardVisible = false

    var body: some View {
        ZStack {
            AppTheme.background.ignoresSafeArea()

            Circle()
                .fill(AppTheme.romancePink.opacity(0.12))
                .frame(width: 360, height: 360)
                .blur(radius: 8)
                .offset(y: -310)

            VStack(spacing: 0) {
                Spacer().frame(height: 104)

                Image("profile")
                    .resizable()
                    .scaledToFill()
                    .frame(width: 92, height: 92)
                    .clipShape(Circle())
                    .overlay { Circle().stroke(.white, lineWidth: 4) }
                    .shadow(color: .black.opacity(0.14), radius: 16, y: 6)

                Text("이서연과 더 가까워졌어요")
                    .font(.app(24, weight: .black))
                    .foregroundStyle(AppTheme.primaryText)
                    .padding(.top, 18)

                Text("새로운 관계 단계가 열렸습니다")
                    .font(.app(14, weight: .semibold))
                    .foregroundStyle(AppTheme.secondaryText)
                    .padding(.top, 7)

                relationshipTrack
                    .padding(.horizontal, 34)
                    .padding(.top, 42)

                VStack(spacing: 4) {
                    Text("STAGE 3")
                        .font(.app(12, weight: .black))
                        .tracking(1.6)
                        .foregroundStyle(AppTheme.romancePink)
                    Text("여자친구")
                        .font(.app(28, weight: .black))
                        .foregroundStyle(AppTheme.primaryText)
                }
                .padding(.top, 32)
                .opacity(thirdStage ? 1 : 0.18)
                .scaleEffect(thirdStage ? 1 : 0.92)

                Spacer()

                HStack(spacing: 14) {
                    Image("profile")
                        .resizable()
                        .scaledToFill()
                        .frame(width: 76, height: 94)
                        .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))

                    VStack(alignment: .leading, spacing: 6) {
                        Text("새로 열린 스테이지")
                            .font(.app(12, weight: .bold))
                            .foregroundStyle(AppTheme.romancePink)
                        Text("서연 · 3")
                            .font(.app(20, weight: .black))
                            .foregroundStyle(AppTheme.primaryText)
                        Text("스테이지 선택에서 확인할 수 있어요")
                            .font(.app(12, weight: .medium))
                            .foregroundStyle(AppTheme.secondaryText)
                    }

                    Spacer()

                    Image(systemName: "lock.open.fill")
                        .font(.system(size: 17, weight: .bold))
                        .foregroundStyle(.white)
                        .frame(width: 38, height: 38)
                        .background(AppTheme.romancePink, in: Circle())
                }
                .padding(12)
                .background(.white, in: RoundedRectangle(cornerRadius: 24, style: .continuous))
                .overlay { RoundedRectangle(cornerRadius: 24).stroke(AppTheme.border, lineWidth: 1) }
                .shadow(color: .black.opacity(0.08), radius: 18, y: 8)
                .padding(.horizontal, 24)
                .opacity(cardVisible ? 1 : 0)
                .offset(y: cardVisible ? 0 : 28)

                UnlockCTA()
                    .padding(.horizontal, 24)
                    .padding(.top, 16)
                    .padding(.bottom, 28)
                    .opacity(cardVisible ? 1 : 0)
            }
        }
        .task(id: replay) { await play() }
    }

    private var relationshipTrack: some View {
        VStack(spacing: 13) {
            GeometryReader { proxy in
                let segment = (proxy.size.width - 78) / 2
                ZStack(alignment: .leading) {
                    Capsule()
                        .fill(AppTheme.border)
                        .frame(height: 5)
                        .padding(.horizontal, 35)

                    Capsule()
                        .fill(AppTheme.romancePink)
                        .frame(width: lineFilled ? proxy.size.width - 70 : segment + 36, height: 5)
                        .padding(.leading, 35)

                    HStack {
                        stageNode(text: "1", complete: true)
                        Spacer()
                        stageNode(text: "2", complete: true)
                        Spacer()
                        stageNode(text: "3", complete: thirdStage)
                    }
                }
            }
            .frame(height: 36)

            HStack {
                Text("알아가는 중")
                Spacer()
                Text("썸타는 중")
                Spacer()
                Text("여자친구")
            }
            .font(.app(12, weight: .bold))
            .foregroundStyle(AppTheme.secondaryText)
        }
    }

    private func stageNode(text: String, complete: Bool) -> some View {
        ZStack {
            Circle()
                .fill(complete ? AppTheme.romancePink : .white)
                .frame(width: 36, height: 36)
                .overlay { Circle().stroke(complete ? AppTheme.romancePink : AppTheme.border, lineWidth: 3) }
                .shadow(color: complete ? AppTheme.romancePink.opacity(0.28) : .clear, radius: 10)

            if complete {
                Image(systemName: "checkmark")
                    .font(.system(size: 13, weight: .black))
                    .foregroundStyle(.white)
            } else {
                Text(text)
                    .font(.app(12, weight: .bold))
                    .foregroundStyle(AppTheme.secondaryText)
            }
        }
        .scaleEffect(text == "3" && thirdStage ? 1.16 : 1)
        .symbolEffect(.bounce, value: thirdStage)
    }

    @MainActor
    private func play() async {
        lineFilled = false
        thirdStage = false
        cardVisible = false
        try? await Task.sleep(for: .milliseconds(450))
        withAnimation(.easeInOut(duration: 0.85)) { lineFilled = true }
        try? await Task.sleep(for: .milliseconds(700))
        withAnimation(.spring(response: 0.42, dampingFraction: 0.55)) { thirdStage = true }
        try? await Task.sleep(for: .milliseconds(260))
        withAnimation(.spring(response: 0.48, dampingFraction: 0.82)) { cardVisible = true }
    }
}

// MARK: - 3. 잠긴 카드가 양옆으로 열리는 연출

private struct OpeningDoorUnlockConcept: View {
    let replay: Int

    @State private var glow = false
    @State private var open = false
    @State private var copyVisible = false

    var body: some View {
        ZStack {
            LinearGradient(
                colors: [Color(red: 0.11, green: 0.055, blue: 0.12), .black],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )
            .ignoresSafeArea()

            UnlockSparkles(active: open)

            VStack(spacing: 0) {
                Spacer().frame(height: 108)

                Text("STAGE UNLOCK")
                    .font(.app(12, weight: .black))
                    .tracking(3)
                    .foregroundStyle(AppTheme.romancePink)
                    .opacity(copyVisible ? 1 : 0)

                Text("다음 이야기가 시작됩니다")
                    .font(.app(25, weight: .black))
                    .foregroundStyle(.white)
                    .padding(.top, 9)
                    .opacity(copyVisible ? 1 : 0)

                Spacer(minLength: 28)

                ZStack {
                    RoundedRectangle(cornerRadius: 30, style: .continuous)
                        .fill(AppTheme.romancePink.opacity(glow ? 0.42 : 0.12))
                        .frame(width: 292, height: 430)
                        .blur(radius: glow ? 30 : 12)

                    Image("profile")
                        .resizable()
                        .scaledToFill()
                        .frame(width: 276, height: 414)
                        .clipShape(RoundedRectangle(cornerRadius: 28, style: .continuous))

                    LinearGradient(
                        colors: [.clear, .black.opacity(0.82)],
                        startPoint: .center,
                        endPoint: .bottom
                    )
                    .frame(width: 276, height: 414)
                    .clipShape(RoundedRectangle(cornerRadius: 28, style: .continuous))

                    VStack(spacing: 5) {
                        Spacer()
                        Text("STAGE 3")
                            .font(.app(12, weight: .black))
                            .tracking(1.6)
                            .foregroundStyle(AppTheme.romancePink)
                        Text("여자친구")
                            .font(.app(28, weight: .black))
                            .foregroundStyle(.white)
                            .padding(.bottom, 24)
                    }
                    .frame(width: 276, height: 414)

                    HStack(spacing: 2) {
                        RoundedRectangle(cornerRadius: 27, style: .continuous)
                            .fill(.ultraThinMaterial)
                            .overlay(alignment: .trailing) {
                                Rectangle().fill(.white.opacity(0.16)).frame(width: 1)
                            }
                            .offset(x: open ? -158 : 0)

                        RoundedRectangle(cornerRadius: 27, style: .continuous)
                            .fill(.ultraThinMaterial)
                            .overlay(alignment: .leading) {
                                Rectangle().fill(.white.opacity(0.16)).frame(width: 1)
                            }
                            .offset(x: open ? 158 : 0)
                    }
                    .frame(width: 276, height: 414)
                    .clipShape(RoundedRectangle(cornerRadius: 28, style: .continuous))

                    Image(systemName: open ? "lock.open.fill" : "lock.fill")
                        .font(.system(size: 25, weight: .bold))
                        .foregroundStyle(.white)
                        .frame(width: 62, height: 62)
                        .background(AppTheme.romancePink, in: Circle())
                        .shadow(color: AppTheme.romancePink.opacity(0.65), radius: glow ? 24 : 8)
                        .scaleEffect(open ? 0.74 : 1)
                        .opacity(open ? 0 : 1)
                }
                .frame(width: 320, height: 446)

                Spacer(minLength: 18)

                UnlockCTA()
                    .padding(.horizontal, 24)
                    .padding(.bottom, 28)
                    .opacity(copyVisible ? 1 : 0)
                    .offset(y: copyVisible ? 0 : 12)
            }
        }
        .task(id: replay) { await play() }
    }

    @MainActor
    private func play() async {
        glow = false
        open = false
        copyVisible = false
        try? await Task.sleep(for: .milliseconds(420))
        withAnimation(.easeInOut(duration: 0.6).repeatCount(2, autoreverses: true)) { glow = true }
        try? await Task.sleep(for: .milliseconds(820))
        withAnimation(.spring(response: 0.7, dampingFraction: 0.82)) { open = true }
        try? await Task.sleep(for: .milliseconds(260))
        withAnimation(.easeOut(duration: 0.36)) { copyVisible = true }
    }
}

// MARK: - Shared preview pieces

private struct UnlockCTA: View {
    var body: some View {
        HStack(spacing: 9) {
            Image(systemName: "rectangle.stack.fill")
                .font(.system(size: 15, weight: .bold))
            Text("스테이지 선택으로 돌아가기")
                .font(.app(16, weight: .bold))
        }
        .foregroundStyle(.white)
        .frame(maxWidth: .infinity)
        .frame(height: 56)
        .background(AppTheme.romancePink, in: Capsule())
        .shadow(color: AppTheme.romancePink.opacity(0.34), radius: 12, y: 5)
    }
}

private struct UnlockSparkles: View {
    let active: Bool

    private let offsets: [(CGFloat, CGFloat)] = [
        (-132, -176), (-86, -232), (-22, -194), (54, -226), (126, -164),
        (-150, -54), (-116, 42), (-58, 98), (38, 104), (112, 58), (154, -34)
    ]

    var body: some View {
        ZStack {
            ForEach(offsets.indices, id: \.self) { index in
                Group {
                    if index.isMultiple(of: 3) {
                        Image(systemName: "sparkle")
                            .font(.system(size: 14, weight: .bold))
                    } else {
                        Circle().frame(width: 7, height: 7)
                    }
                }
                .foregroundStyle(index.isMultiple(of: 2) ? AppTheme.romancePink : .white)
                .offset(x: active ? offsets[index].0 : 0, y: active ? offsets[index].1 : 0)
                .scaleEffect(active ? 1 : 0.2)
                .opacity(active ? 0 : 1)
                .animation(.easeOut(duration: 0.9).delay(Double(index) * 0.025), value: active)
            }
        }
        .allowsHitTesting(false)
    }
}
#endif
