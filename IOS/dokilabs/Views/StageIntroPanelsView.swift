import SwiftUI

/// 일반 스크롤로 읽는 장면 기록. 마지막 줄이 실제 화면 안에 들어왔을 때만 완료한다.
struct StageIntroPanelsView: View {
    let panels: [StageIntroPanel]
    @Binding var finished: Bool
    @Namespace private var scrollSpace

    private var known: [StageIntroPanel] {
        panels.filter { ["MONOLOGUE", "PHOTO", "TRANSITION"].contains($0.type) }
    }

    var body: some View {
        GeometryReader { viewport in
            ScrollView {
                VStack(spacing: 24) {
                    ForEach(known) { panel in
                        panelView(panel)
                    }
                    Color.clear.frame(height: 2)
                        .background(GeometryReader { end in
                            Color.clear.preference(key: StoryEndPosition.self,
                                                   value: end.frame(in: .named(scrollSpace)))
                        })
                }
                .padding(.horizontal, 20).padding(.top, 28).padding(.bottom, 14)
                .frame(maxWidth: 560).frame(maxWidth: .infinity)
            }
            .coordinateSpace(name: scrollSpace)
            .scrollIndicators(.hidden)
            .onPreferenceChange(StoryEndPosition.self) { frame in
                if frame != .zero && frame.minY >= 0 && frame.maxY <= viewport.size.height {
                    finished = true
                }
            }
        }
    }

    @ViewBuilder
    private func panelView(_ panel: StageIntroPanel) -> some View {
        switch panel.type {
        case "PHOTO":
            VStack(alignment: .leading, spacing: 0) {
                CachedAsyncImage(url: panel.imageURL) { image in
                    image.resizable().scaledToFill()
                } placeholder: {
                    Rectangle().fill(.white.opacity(0.06))
                        .overlay { Image(systemName: "photo").foregroundStyle(.white.opacity(0.3)) }
                }
                .frame(maxWidth: .infinity)
                .aspectRatio(4 / 5, contentMode: .fit)
                .clipped()

            }
            .background(.white.opacity(0.06))
            .clipShape(RoundedRectangle(cornerRadius: 22))
        case "TRANSITION":
            Text(panel.text ?? "").font(.app(17, weight: .medium))
                .foregroundStyle(Color(red: 1, green: 0.78, blue: 0.83))
                .lineSpacing(7).multilineTextAlignment(.center)
                .frame(maxWidth: .infinity).padding(.vertical, 20)
        default:
            VStack(alignment: .trailing, spacing: 7) {
                Text(panel.text ?? "").font(.app(19, weight: .medium))
                    .foregroundStyle(.white.opacity(0.95)).lineSpacing(7)
                    .multilineTextAlignment(.leading)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(18)
                    .background(Color(red: 0.20, green: 0.16, blue: 0.22),
                                in: UnevenRoundedRectangle(topLeadingRadius: 22, bottomLeadingRadius: 22,
                                                           bottomTrailingRadius: 6, topTrailingRadius: 22))
                Text("속마음").font(.app(11)).foregroundStyle(.white.opacity(0.55))
            }
            .padding(.leading, 18).frame(maxWidth: .infinity, alignment: .trailing)
        }
    }
}

private struct StoryEndPosition: PreferenceKey {
    static let defaultValue: CGRect = .zero
    static func reduce(value: inout CGRect, nextValue: () -> CGRect) { value = nextValue() }
}
