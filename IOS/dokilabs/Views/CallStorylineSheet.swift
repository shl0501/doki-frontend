import SwiftUI

/// 단계를 고르고 통화에 들어가기 직전에 읽는 화면.
///
/// 두 장이다. 앞장은 **이번 판의 규칙**, 뒷장은 **이 챕터의 이야기**다.
/// 규칙을 앞에 두는 건, 통화 안에서 처음 알게 되면 이미 늦기 때문이다 — 열 번뿐이라는
/// 것도 중간에 고백할 수 있다는 것도 다 쓰고 나서 알면 계획할 방법이 없다.
///
/// 위쪽 단계 표시와 아래 버튼은 넘겨도 자리를 지킨다. 두 장 다 같은 도전에 대한
/// 이야기라, 넘길 때마다 제목이 바뀌면 다른 화면으로 온 것처럼 보인다.
struct CallStorylineSheet: View {
    let character: Character
    let stage: CallStage
    /// 서버가 준 이 단계의 이야기. 없으면 앱 안의 기본 문구로 떨어진다.
    var serverStory: String? = nil
    let onStart: () -> Void

    @State private var page = 0

    private var story: CallStoryline {
        CallStoryline.of(stage: stage, characterName: character.name)
    }

    var body: some View {
        VStack(spacing: 0) {
            stageHeader

            TabView(selection: $page) {
                rulesPage.tag(0)
                storyPage.tag(1)
            }
            .tabViewStyle(.page(indexDisplayMode: .always))
            .indexViewStyle(.page(backgroundDisplayMode: .always))

            ctaBar
        }
        .background(Color(white: 0.1))
    }

    // MARK: - 고정 머리

    /// 어느 단계의 도전인지. 넘겨도 자리를 지킨다.
    private var stageHeader: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(stage.badge)
                .font(.app(11, weight: .bold))
                .foregroundStyle(.white.opacity(0.75))
                .padding(.horizontal, 10)
                .frame(height: 24)
                .background(.white.opacity(0.1), in: Capsule())

            Text(stage.name)
                .font(.app(28, weight: .bold))
                .foregroundStyle(.white)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 22)
        .padding(.top, 20)
        .padding(.bottom, 16)
    }

    // MARK: - 앞장: 규칙

    private var rulesPage: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                objectiveCard

                VStack(alignment: .leading, spacing: 14) {
                    rule(icon: "bubble.left.and.bubble.right.fill",
                         title: "\(CallMission.turnLimit)번 말할 수 있어요",
                         detail: "\(CallMission.turnLimit)번을 다 쓰면 이번 이야기는 거기서 끝나요")

                    rule(icon: "heart.fill",
                         title: "중간에 고백할 수 있어요",
                         detail: "마음이 통했다 싶으면 열 번을 다 쓰지 않아도 돼요")

                    rule(icon: "chart.line.uptrend.xyaxis",
                         title: "호감도를 쌓아야 넘어가요",
                         detail: "친밀 · 신뢰 · 편안 · 끌림 네 가지를 봐요")

                    rule(icon: "lightbulb.fill",
                         title: "무슨 얘길 할지 모르겠다면",
                         detail: "프로필에서 \(character.name.withParticle("이", "가")) 좋아하는 걸 알아보고 그 이야기를 꺼내 보세요")
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, 22)
            .padding(.bottom, 28)
        }
        .scrollIndicators(.hidden)
    }

    private var objectiveCard: some View {
        HStack(spacing: 12) {
            Image(systemName: "target")
                .font(.system(size: 15, weight: .bold))
                .foregroundStyle(AppTheme.romancePink)
                .frame(width: 38, height: 38)
                .background(AppTheme.romancePink.opacity(0.15), in: Circle())

            VStack(alignment: .leading, spacing: 2) {
                Text("이번 도전의 목표")
                    .font(.app(11, weight: .bold))
                    .foregroundStyle(.white.opacity(0.5))
                Text(story.objective)
                    .font(.app(16, weight: .bold))
                    .foregroundStyle(.white)
            }

            Spacer(minLength: 0)
        }
        .padding(14)
        .background(.white.opacity(0.06), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
    }

    private func rule(icon: String, title: String, detail: String) -> some View {
        HStack(alignment: .top, spacing: 12) {
            Image(systemName: icon)
                .font(.system(size: 13, weight: .bold))
                .foregroundStyle(.white.opacity(0.6))
                .frame(width: 26, height: 26)
                .background(.white.opacity(0.08), in: Circle())

            VStack(alignment: .leading, spacing: 3) {
                Text(title)
                    .font(.app(15, weight: .bold))
                    .foregroundStyle(.white)
                Text(detail)
                    .font(.app(13))
                    .foregroundStyle(.white.opacity(0.65))
                    .fixedSize(horizontal: false, vertical: true)
            }

            Spacer(minLength: 0)
        }
    }

    // MARK: - 뒷장: 이야기

    /// 서버가 쓴 글이 있으면 그대로 읽는다. 문단만 나눠 소설처럼 앉힌다.
    private var storyPage: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                HStack(spacing: 8) {
                    settingChip(icon: "mappin.and.ellipse", text: story.place)
                    settingChip(icon: "clock", text: story.time)
                }

                ForEach(Array(paragraphs.enumerated()), id: \.offset) { _, paragraph in
                    Text(paragraph)
                        .font(.app(15))
                        .foregroundStyle(.white.opacity(0.88))
                        .lineSpacing(7)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, 22)
            .padding(.bottom, 28)
        }
        .scrollIndicators(.hidden)
    }

    /// 읽을 문단.
    ///
    /// 서버 글은 빈 줄로 문단을 나눈 그대로 쓴다. 없으면 앱 안 문구를 이어 붙여
    /// 한 덩이로 읽히게 만든다 — 예전처럼 번호를 매겨 늘어놓으면 이야기가 아니라
    /// 할 일 목록으로 읽힌다.
    private var paragraphs: [String] {
        if let raw = serverStory?.trimmingCharacters(in: .whitespacesAndNewlines), !raw.isEmpty {
            let split = raw.components(separatedBy: "\n\n")
                .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
                .filter { !$0.isEmpty }
            return split.isEmpty ? [raw] : split
        }
        return [story.logline, story.beats.joined(separator: " ")]
            .filter { !$0.isEmpty }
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

    // MARK: - CTA

    /// 닫기 버튼은 두지 않는다. 위쪽 드래그 손잡이가 그 일을 한다.
    private var ctaBar: some View {
        Button(action: onStart) {
            HStack(spacing: 8) {
                Image(systemName: stage.isPlayable ? "video.fill" : "lock.fill")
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
        .padding(.horizontal, 22)
        .padding(.top, 10)
        .padding(.bottom, 12)
        .background(Color(white: 0.1))
    }

    private var ctaTitle: String {
        if stage.isCleared { return "클리어한 이야기예요" }
        guard stage.isUnlocked else {
            guard let previous = stage.previousName else { return "아직 잠긴 단계예요" }
            return "'\(previous)'를 넘겨야 열려요"
        }
        return "도전 시작하기"
    }
}
