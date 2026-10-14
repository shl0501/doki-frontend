import SwiftUI

/// 여자친구가 되면 무엇이 열리는지 보여주는 시트.
///
/// 잠긴 기능을 눌렀을 때 띄운다 — 사용자가 '왜 안 되지'라고 느끼는 그 순간이
/// 혜택을 읽을 마음이 가장 큰 지점이다. 평소 화면에 상시 노출하면 광고가 된다.
struct GirlfriendPerksSheet: View {
    let characterName: String
    /// 통화하러 보내기. 관계를 올리는 유일한 수단이라 여기서 바로 이어 준다.
    let onStartCall: () -> Void
    let onClose: () -> Void

    private static let romance = Color(red: 1.0, green: 0.34, blue: 0.54)

    private struct Perk {
        let icon: String
        let title: String
        let detail: String
    }

    private let perks: [Perk] = [
        Perk(icon: "message.fill",
             title: "언제든 채팅할 수 있어요",
             detail: "통화가 아니어도 자유롭게 대화해요"),
        Perk(icon: "video.fill",
             title: "더 많은 통화 영상",
             detail: "여자친구에게만 보여주는 모습이 열려요"),
        Perk(icon: "sparkles",
             title: "특별한 행동",
             detail: "둘만 할 수 있는 행동이 늘어나요"),
    ]

    var body: some View {
        VStack(spacing: 0) {
            VStack(spacing: 6) {
                Image(systemName: "heart.fill")
                    .font(.system(size: 30, weight: .bold))
                    .foregroundStyle(Self.romance)
                    .shadow(color: Self.romance.opacity(0.5), radius: 12)

                Text(LocaleStore.text("{name}의 여자친구가 되면").replacingOccurrences(of: "{name}", with: "\(characterName)"))
                    .font(.app(19, weight: .bold))
                    .foregroundStyle(.white)
            }
            .padding(.top, 26)
            .padding(.bottom, 20)

            VStack(spacing: 12) {
                ForEach(Array(perks.enumerated()), id: \.offset) { _, perk in
                    HStack(spacing: 12) {
                        Image(systemName: perk.icon)
                            .font(.system(size: 15, weight: .bold))
                            .foregroundStyle(Self.romance)
                            .frame(width: 38, height: 38)
                            .background(Self.romance.opacity(0.15), in: Circle())

                        VStack(alignment: .leading, spacing: 2) {
                            Text(LocalizedStringKey(perk.title))
                                .font(.app(14, weight: .bold))
                                .foregroundStyle(.white)
                            Text(LocalizedStringKey(perk.detail))
                                .font(.app(12))
                                .foregroundStyle(.white.opacity(0.65))
                        }

                        Spacer()
                    }
                }
            }
            .padding(.horizontal, 24)

            Spacer(minLength: 20)

            VStack(spacing: 8) {
                Button(action: onStartCall) {
                    HStack(spacing: 8) {
                        Image(systemName: "video.fill")
                            .font(.system(size: 14, weight: .bold))
                        Text("통화로 관계 쌓으러 가기")
                            .font(.app(16, weight: .bold))
                    }
                    .foregroundStyle(.white)
                    .frame(maxWidth: .infinity)
                    .frame(height: 52)
                    .background(AppTheme.callButtonGradient, in: Capsule())
                }
                .buttonStyle(.plain)

                Button(action: onClose) {
                    Text("나중에")
                        .font(.app(14, weight: .semibold))
                        .foregroundStyle(.white.opacity(0.6))
                        .frame(maxWidth: .infinity)
                        .frame(height: 44)
                }
                .buttonStyle(.plain)
            }
            .padding(.horizontal, 24)
            .padding(.bottom, 16)
        }
        .background(Color(white: 0.1))
    }
}
