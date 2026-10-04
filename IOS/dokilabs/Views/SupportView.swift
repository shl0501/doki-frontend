import SwiftUI

/// 설정 > 고객센터.
///
/// 예전에는 이 자리가 메일 앱을 바로 열었다. 그런데 묻고 싶은 게 대개 정해져
/// 있어서 — 크레딧이 왜 줄었는지, 단계가 왜 안 열리는지 — 답이 이미 있는 것을
/// 메일로 묻고 하루를 기다리게 됐다. 먼저 읽을 것을 두고, 그래도 안 풀리면
/// 그때 메일을 연다.
struct SupportView: View {
    @Environment(\.dismiss) private var dismiss

    /// 문의 메일 주소. 서버 설정(app_config)이 원본이고, 못 받으면 내장값이다.
    @State private var email = SystemAPI.fallbackSupportEmail

    private struct Question: Identifiable {
        let id = UUID()
        let ask: String
        let answer: String
    }

    /// 실제로 자주 오는 것만 둔다. 목록이 길면 아무도 안 읽고 그냥 메일을 쓴다.
    private let questions: [Question] = [
        .init(
            ask: "통화 중에 목소리가 안 들려요",
            answer: """
            무음 모드거나 볼륨이 내려가 있는 경우가 가장 많아요. 옆면 볼륨 버튼을 올려 보세요.

            그래도 안 들리면 통화를 나갔다 다시 들어와 주세요. 연결이 끊기면 자막만 나오는 상태가 될 수 있어요.
            """
        ),
        .init(
            ask: "대화 횟수는 어떻게 세나요",
            answer: """
            한 번의 통화에서 내가 보내는 말만 세요. 캐릭터가 하는 대답은 횟수에 들어가지 않아요.

            횟수를 다 쓰면 그 통화는 거기서 끝나고, 결과를 볼지 물어봐요.
            """
        ),
        .init(
            ask: "고백은 언제 할 수 있나요",
            answer: """
            몇 마디 나눈 뒤부터 언제든 할 수 있어요. 횟수를 다 쓸 때까지 기다리지 않아도 돼요.

            다만 한 통화에 한 번뿐이고, 고백하면 그 자리에서 결과가 나요. 남은 횟수는 사라져요.
            """
        ),
        .init(
            ask: "다음 단계가 안 열려요",
            answer: """
            단계는 앞 단계를 넘겨야 열려요. 통화가 끝나면 나눈 이야기를 보고 넘겼는지 정해져요.

            넘기지 못했다면 같은 단계를 다시 도전할 수 있어요.
            """
        ),
        .init(
            ask: "계정을 지우고 싶어요",
            answer: """
            설정 > 계정 설정 > 회원 탈퇴에서 직접 지울 수 있어요.

            지우면 대화 기록과 진행 상황이 함께 사라지고 되돌릴 수 없어요.
            """
        ),
    ]

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 22) {
                    header

                    VStack(alignment: .leading, spacing: 10) {
                        Text("자주 묻는 것")
                            .font(.app(12, weight: .semibold))
                            .foregroundStyle(AppTheme.secondaryText)
                            .padding(.leading, 4)

                        VStack(spacing: 10) {
                            ForEach(questions) { question in
                                QuestionRow(ask: question.ask, answer: question.answer)
                            }
                        }
                    }

                    mailCard
                }
                .padding(.horizontal, 20)
                .padding(.top, 8)
                .padding(.bottom, 40)
            }
            .background(AppTheme.background)
            .navigationTitle("고객센터")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("닫기") { dismiss() }
                        .font(.app(14, weight: .semibold))
                        .foregroundStyle(AppTheme.primaryText)
                }
            }
        }
        .task {
            // 주소가 바뀌어도 앱을 다시 심지 않아도 되게, 서버 설정을 먼저 본다.
            if let remote = await SystemAPI.config()["support_email"], !remote.isEmpty {
                email = remote
            }
        }
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("무엇을 도와드릴까요")
                .font(.app(20, weight: .bold))
                .foregroundStyle(AppTheme.primaryText)

            Text("아래에서 답을 찾지 못하셨다면 메일로 알려 주세요.")
                .font(.app(13))
                .foregroundStyle(AppTheme.secondaryText)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    /// 메일 카드. 주소를 눈에 보이게 둔다 — 메일 앱이 없는 기기에서도
    /// 어디로 보내야 하는지는 알 수 있어야 한다.
    private var mailCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("그래도 안 풀렸다면")
                .font(.app(14, weight: .semibold))
                .foregroundStyle(AppTheme.primaryText)

            Text(email)
                .font(.app(13))
                .foregroundStyle(AppTheme.secondaryText)
                .textSelection(.enabled)

            Button(action: openMail) {
                Text("메일로 문의하기")
                    .font(.app(15, weight: .bold))
                    .foregroundStyle(.white)
                    .frame(maxWidth: .infinity)
                    .frame(height: 48)
                    .background(AppTheme.romancePinkAction, in: RoundedRectangle(cornerRadius: 14))
            }
            .buttonStyle(.plain)
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(AppTheme.surface, in: RoundedRectangle(cornerRadius: 16))
        .overlay {
            RoundedRectangle(cornerRadius: 16).stroke(AppTheme.border, lineWidth: 1)
        }
    }

    private func openMail() {
        let subject = String(localized: "dokilabs 문의")
        let encoded = subject.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) ?? subject
        guard let url = URL(string: "mailto:\(email)?subject=\(encoded)") else { return }
        UIApplication.shared.open(url)
    }
}

/// 눌러서 펴 보는 문답 한 줄.
private struct QuestionRow: View {
    let ask: String
    let answer: String

    @State private var open = false

    var body: some View {
        Button {
            withAnimation(.easeOut(duration: 0.22)) { open.toggle() }
        } label: {
            VStack(alignment: .leading, spacing: open ? 10 : 0) {
                HStack(spacing: 12) {
                    Text(LocalizedStringKey(ask))
                        .font(.app(14, weight: .semibold))
                        .foregroundStyle(AppTheme.primaryText)
                        .multilineTextAlignment(.leading)

                    Spacer(minLength: 0)

                    Image(systemName: "chevron.down")
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(AppTheme.secondaryText)
                        .rotationEffect(.degrees(open ? 0 : -90))
                }

                if open {
                    Text(LocalizedStringKey(answer))
                        .font(.app(13))
                        .foregroundStyle(AppTheme.secondaryText)
                        .lineSpacing(4)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
            }
            .padding(16)
            .background(AppTheme.surface, in: RoundedRectangle(cornerRadius: 16))
            .overlay {
                RoundedRectangle(cornerRadius: 16).stroke(AppTheme.border, lineWidth: 1)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}
