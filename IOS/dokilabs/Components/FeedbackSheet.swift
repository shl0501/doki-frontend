import SwiftUI

/// 스테이지 클리어 뒤 앱 안 피드백 시트(2026-10-23). 별점 1~5 와 한 줄 의견, 처음 한 번 보상한다.
/// 스토어 리뷰와 엮지 않는다(`FeedbackAPI`). [onSent] 는 보낸 별점을 알린다 — 높으면 부른 쪽이 닫힌 뒤
/// 시스템 리뷰 창을 띄운다.
struct FeedbackSheet: View {
    let status: FeedbackStatus
    let onSent: (Int) -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var rating = 0
    @State private var comment = ""
    @State private var sending = false
    @State private var message: String?

    var body: some View {
        VStack(spacing: 16) {
            Text(LocaleStore.text("이야기 어땠어요?"))
                .font(.system(size: 18, weight: .bold))
                .foregroundStyle(AppTheme.primaryText)
            if status.reward > 0 {
                Text(LocaleStore.text("의견을 남겨 주시면 {n} 크레딧을 드려요").replacingOccurrences(of: "{n}", with: "\(status.reward)"))
                    .font(.system(size: 14))
                    .foregroundStyle(AppTheme.secondaryText)
                    .multilineTextAlignment(.center)
            }
            HStack(spacing: 6) {
                ForEach(1...5, id: \.self) { star in
                    Button { rating = star } label: {
                        Image(systemName: star <= rating ? "star.fill" : "star")
                            .font(.system(size: 32))
                            .foregroundStyle(Color.orange)
                    }
                    .buttonStyle(.plain)
                    .disabled(sending)
                }
            }
            TextField(LocaleStore.text("한 줄 의견 (선택)"), text: $comment, axis: .vertical)
                .lineLimit(1...3)
                .padding(12)
                .background(RoundedRectangle(cornerRadius: 12).stroke(AppTheme.secondaryText.opacity(0.4)))
                .disabled(sending)
            if let message {
                Text(message)
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundStyle(AppTheme.romancePink)
            }
            HStack(spacing: 12) {
                Button(LocaleStore.text("나중에")) { dismiss() }
                    .buttonStyle(.bordered)
                    .disabled(sending)
                Button(LocaleStore.text("보내기")) { Task { await send() } }
                    .buttonStyle(.borderedProminent)
                    .tint(AppTheme.romancePink)
                    .disabled(rating < 1 || sending)
            }
        }
        .padding(24)
        .interactiveDismissDisabled(sending)
    }

    private func send() async {
        sending = true
        do {
            let claim = try await FeedbackAPI.submit(rating: rating, comment: String(comment.prefix(1000)))
            message = claim.granted > 0
                ? LocaleStore.text("고마워요! +{n} 크레딧").replacingOccurrences(of: "{n}", with: "\(claim.granted)")
                : LocaleStore.text("의견 고마워요!")
            onSent(rating)
            try? await Task.sleep(for: .milliseconds(1_200))
            dismiss()
        } catch {
            message = LocaleStore.text("의견을 보내지 못했어요. 잠시 후 다시 시도해 주세요.")
            sending = false
        }
    }
}
