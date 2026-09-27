import SwiftUI

/// 통화 직전의 이야기에 집중하는 전체 화면. 끝까지 읽거나 명시적으로 건너뛰어 통화한다.
struct CallStorylineSheet: View {
    let character: Character
    let stage: CallStage
    var serverStory: String? = nil
    var introPages: [StageIntroPage] = []
    var introPanels: [StageIntroPanel] = []
    var stagePhoto: URL? = nil
    var stageVideo: URL? = nil
    let onStart: () -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var finished = false

    private var panels: [StageIntroPanel] {
        if !introPanels.isEmpty { return introPanels.sorted { $0.no < $1.no } }
        let lines: [String]
        if !introPages.isEmpty {
            lines = introPages.map { [$0.title, $0.body ?? ""].filter { !$0.isEmpty }.joined(separator: "\n") }
        } else if let text = serverStory, !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            lines = text.components(separatedBy: "\n\n").filter { !$0.isEmpty }
        } else {
            let story = CallStoryline.of(stage: stage, characterName: character.name)
            lines = [story.logline] + story.beats
        }
        return lines.enumerated().map { StageIntroPanel(no: $0.offset, type: "MONOLOGUE", text: $0.element, image: nil) }
    }

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                Button { dismiss() } label: {
                    Image(systemName: "chevron.left").font(.system(size: 20, weight: .semibold))
                        .frame(width: 44, height: 44)
                }
                .accessibilityLabel("뒤로가기")
                .accessibilityIdentifier("stage-intro-back")
                Spacer()
                Text(character.name).font(.app(17, weight: .semibold))
                Spacer()
                Color.clear.frame(width: 44, height: 44)
            }
            .foregroundStyle(.white)
            .padding(.horizontal, 12)

            StageIntroPanelsView(panels: panels, finished: $finished)

            VStack(spacing: 2) {
                if !finished {
                    Text("아래로 내려 이야기를 끝까지 읽어보세요")
                        .font(.app(12)).foregroundStyle(.white.opacity(0.65))
                        .padding(.bottom, 10)
                }
                Button(action: onStart) {
                    Label(LocalizedStringKey(stage.isPlayable ? "통화하기" : (stage.isCleared ? "클리어한 이야기예요" : "아직 잠긴 이야기예요")),
                          systemImage: stage.isPlayable ? "video.fill" : "lock.fill")
                        .font(.app(17, weight: .bold))
                        .frame(maxWidth: .infinity).frame(minHeight: 56)
                        .foregroundStyle(.white.opacity(canStart ? 1 : 0.45))
                        .background(canStart ? AppTheme.romancePink : .white.opacity(0.09), in: RoundedRectangle(cornerRadius: 18))
                }
                .buttonStyle(.plain)
                .disabled(!canStart)
                .accessibilityIdentifier("stage-intro-call")
                Button("건너뛰고 통화하기", action: onStart)
                    .font(.app(13, weight: .medium))
                    .foregroundStyle(.white.opacity(0.7))
                    .frame(minHeight: 44)
                    .disabled(!stage.isPlayable)
                    .accessibilityIdentifier("stage-intro-skip")
            }
            .padding(.horizontal, 22).padding(.top, 12).padding(.bottom, 4)
        }
        .background {
            LinearGradient(colors: [Color(red: 0.10, green: 0.08, blue: 0.13), Color(red: 0.055, green: 0.05, blue: 0.075)],
                           startPoint: .topLeading, endPoint: .bottomTrailing).ignoresSafeArea()
        }
    }

    private var canStart: Bool { stage.isPlayable && finished }
}
