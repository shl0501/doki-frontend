import SwiftUI

/// 단계 카드를 눌렀을 때 올라오는 이야기 시트.
///
/// 카드 위쪽은 그 카드가 틀던 클립을 그대로 이어 튼다 — 누른 카드가 그대로 커진 것처럼 보여야
/// '다른 화면으로 넘어왔다'는 끊김이 없다.
/// 통화 시작 버튼을 여기에도 두는 건, 이야기를 읽고 마음이 선 자리에서 바로 걸 수 있어야 하기 때문이다.
struct CallStorylineSheet: View {
    let character: Character
    let stage: CallStage
    /// 카드가 틀던 그 단계 클립. 없으면 포스터 사진으로 떨어진다.
    let clipURL: URL?
    let posterURL: URL?
    let onStart: () -> Void
    let onClose: () -> Void

    private var story: CallStoryline {
        CallStoryline.of(stage: stage, characterName: character.name)
    }

    var body: some View {
        VStack(spacing: 0) {
            ScrollView {
                VStack(spacing: 0) {
                    hero
                    details
                }
            }
            .scrollIndicators(.hidden)

            ctaBar
        }
        .background(Color(white: 0.1))
    }

    // MARK: - Hero

    private var hero: some View {
        ZStack(alignment: .bottomLeading) {
            Group {
                if let clipURL {
                    RemoteVideoPlayerView(videoURL: clipURL, isPlaying: true, isMuted: true)
                } else {
                    RemoteCharacterImage(character: character, url: posterURL)
                }
            }
            .frame(height: 260)
            .frame(maxWidth: .infinity)
            .clipped()

            LinearGradient(
                colors: [.clear, .black.opacity(0.5), Color(white: 0.1)],
                startPoint: .top,
                endPoint: .bottom
            )
            .frame(height: 160)
            .frame(maxHeight: .infinity, alignment: .bottom)

            if !stage.isPlayable {
                Color.black.opacity(0.4)
            }

            VStack(alignment: .leading, spacing: 8) {
                HStack(spacing: 6) {
                    Text(stage.badge)
                        .font(.app(11, weight: .bold))
                        .foregroundStyle(.white)
                        .padding(.horizontal, 10)
                        .frame(height: 24)
                        .background(.white.opacity(0.18), in: Capsule())
                        .overlay { Capsule().stroke(.white.opacity(0.3), lineWidth: 1) }

                    if stage.isCleared {
                        HStack(spacing: 4) {
                            Image(systemName: "checkmark")
                                .font(.system(size: 9, weight: .black))
                            Text("클리어")
                                .font(.app(11, weight: .bold))
                        }
                        .foregroundStyle(.white)
                        .padding(.horizontal, 10)
                        .frame(height: 24)
                        .background(AppTheme.romanceRose, in: Capsule())
                    } else if !stage.isUnlocked {
                        HStack(spacing: 4) {
                            Image(systemName: "lock.fill")
                                .font(.system(size: 9, weight: .bold))
                            Text("잠김")
                                .font(.app(11, weight: .bold))
                        }
                        .foregroundStyle(.white)
                        .padding(.horizontal, 10)
                        .frame(height: 24)
                        .background(.black.opacity(0.45), in: Capsule())
                        .overlay { Capsule().stroke(.white.opacity(0.3), lineWidth: 1) }
                    }
                }

                Text(stage.name)
                    .font(.app(28, weight: .bold))
                    .foregroundStyle(.white)
            }
            .padding(.horizontal, 22)
            .padding(.bottom, 4)
        }
        .frame(height: 260)
    }

    // MARK: - Details

    private var details: some View {
        VStack(alignment: .leading, spacing: 22) {
            Text(story.logline)
                .font(.app(17, weight: .bold))
                .foregroundStyle(.white)
                .fixedSize(horizontal: false, vertical: true)

            HStack(spacing: 8) {
                settingChip(icon: "mappin.and.ellipse", text: story.place)
                settingChip(icon: "clock", text: story.time)
            }

            beatList

            objectiveCard

            rulesCard
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 22)
        .padding(.top, 18)
        .padding(.bottom, 24)
    }

    private func settingChip(icon: String, text: String) -> some View {
        HStack(spacing: 5) {
            Image(systemName: icon)
                .font(.system(size: 11, weight: .semibold))
            Text(text)
                .font(.app(12, weight: .semibold))
        }
        .foregroundStyle(.white.opacity(0.7))
        .padding(.horizontal, 11)
        .frame(height: 30)
        .background(.white.opacity(0.08), in: Capsule())
    }

    /// 왼쪽 세로선으로 묶어 '순서대로 이어지는 이야기'로 읽히게 한다.
    private var beatList: some View {
        VStack(alignment: .leading, spacing: 14) {
            ForEach(Array(story.beats.enumerated()), id: \.offset) { index, beat in
                HStack(alignment: .top, spacing: 12) {
                    ZStack {
                        // 마지막 비트 아래로는 선을 잇지 않는다 — 거기서 통화가 시작된다.
                        if index < story.beats.count - 1 {
                            Rectangle()
                                .fill(.white.opacity(0.15))
                                .frame(width: 1)
                                .frame(maxHeight: .infinity, alignment: .top)
                                .offset(y: 14)
                        }

                        Circle()
                            .fill(AppTheme.callGreen.opacity(0.22))
                            .frame(width: 22, height: 22)
                            .overlay {
                                Text("\(index + 1)")
                                    .font(.app(11, weight: .bold))
                                    .foregroundStyle(AppTheme.callGreen)
                            }
                            .frame(maxHeight: .infinity, alignment: .top)
                    }
                    .frame(width: 22)

                    Text(beat)
                        .font(.app(14))
                        .foregroundStyle(.white.opacity(0.8))
                        .fixedSize(horizontal: false, vertical: true)
                        .padding(.top, 2)
                }
                .fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    private var objectiveCard: some View {
        HStack(spacing: 12) {
            Image(systemName: "target")
                .font(.system(size: 15, weight: .bold))
                .foregroundStyle(AppTheme.callGreen)
                .frame(width: 38, height: 38)
                .background(AppTheme.callGreen.opacity(0.15), in: Circle())

            VStack(alignment: .leading, spacing: 2) {
                Text("이번 통화의 목표")
                    .font(.app(11, weight: .bold))
                    .foregroundStyle(.white.opacity(0.5))
                Text(story.objective)
                    .font(.app(15, weight: .bold))
                    .foregroundStyle(.white)
            }

            Spacer(minLength: 0)
        }
        .padding(14)
        .background(.white.opacity(0.06), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
    }

    /// 들어가기 전에 규칙을 알려 준다.
    ///
    /// 턴 제한은 통화 안에서 카운터로만 보였다. 다 쓰고 나서야 '아, 열 번이었구나'를
    /// 알게 되면 남은 턴을 어떻게 쓸지 계획할 방법이 없다. 무엇을 걸고 몇 번 만에
    /// 해야 하는지는 들어가기 전에 알아야 하는 일이다.
    private var rulesCard: some View {
        VStack(alignment: .leading, spacing: 9) {
            rule(icon: "bubble.left.and.bubble.right.fill",
                 text: "내가 말할 수 있는 건 \(CallMission.turnLimit)번이에요")
            rule(icon: "hourglass",
                 text: "\(CallMission.turnLimit)번을 다 쓰면 이번 이야기는 여기서 끝나요")
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(14)
        .background(.white.opacity(0.06), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
    }

    private func rule(icon: String, text: String) -> some View {
        HStack(alignment: .top, spacing: 10) {
            Image(systemName: icon)
                .font(.system(size: 12, weight: .bold))
                .foregroundStyle(.white.opacity(0.55))
                .frame(width: 18)

            Text(text)
                .font(.app(13, weight: .medium))
                .foregroundStyle(.white.opacity(0.8))
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    // MARK: - CTA

    private var ctaBar: some View {
        VStack(spacing: 8) {
            Button(action: onStart) {
                HStack(spacing: 8) {
                    Image(systemName: stage.isCleared ? "checkmark.circle.fill" : (stage.isUnlocked ? "video.fill" : "lock.fill"))
                        .font(.system(size: 15, weight: .bold))
                    Text(ctaTitle)
                        .font(.app(16, weight: .bold))
                }
                .foregroundStyle(stage.isPlayable ? .white : .white.opacity(0.45))
                .frame(maxWidth: .infinity)
                .frame(height: 54)
                .background {
                    if stage.isPlayable {
                        Capsule().fill(AppTheme.romanceRose)
                    } else {
                        Capsule().fill(.white.opacity(0.08))
                            .overlay { Capsule().stroke(.white.opacity(0.15), lineWidth: 1) }
                    }
                }
            }
            .buttonStyle(.plain)
            .disabled(!stage.isPlayable)

            Button(action: onClose) {
                Text("다른 단계 보기")
                    .font(.app(14, weight: .semibold))
                    .foregroundStyle(.white.opacity(0.6))
                    .frame(maxWidth: .infinity)
                    .frame(height: 40)
            }
            .buttonStyle(.plain)
        }
        .padding(.horizontal, 22)
        .padding(.top, 10)
        .padding(.bottom, 12)
        .background(Color(white: 0.1))
    }

    private var ctaTitle: String {
        if stage.isCleared { return "이미 넘긴 사이예요" }
        guard stage.isUnlocked else {
            guard let previous = stage.previousName else { return "아직 잠긴 단계예요" }
            return "'\(previous)'를 넘겨야 열려요"
        }
        return "이 이야기로 통화하기"
    }
}
