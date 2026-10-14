import SwiftUI

struct PaymentHistoryView: View {
    @Environment(\.dismiss) private var dismiss
    @State private var items: [CreditHistoryItem] = []
    @State private var loading = true
    @State private var failed = false

    var body: some View {
        NavigationStack {
            Group {
                if loading {
                    ProgressView(LocaleStore.text("불러오는 중…"))
                } else if failed {
                    ContentUnavailableView("내역을 불러오지 못했어요", systemImage: "exclamationmark.triangle", description: Text("잠시 후 다시 시도해 주세요."))
                } else if items.isEmpty {
                    ContentUnavailableView(LocaleStore.text("결제 내역이 없어요"), systemImage: "creditcard")
                } else {
                    List(items) { item in
                        HStack(spacing: 12) {
                            Image(systemName: item.isCredit ? "plus.circle.fill" : "minus.circle.fill")
                                .foregroundStyle(item.isCredit ? .green : AppTheme.secondaryText)
                            VStack(alignment: .leading, spacing: 4) {
                                Text(item.transactionType ?? (item.isCredit ? "크레딧 충전" : LocaleStore.text("크레딧 사용")))
                                    .font(.app(15, weight: .semibold))
                                Text("\(item.createdAt.formatted(date: .numeric, time: .shortened)) · \(item.expiryText)")
                                    .font(.app(12))
                                    .foregroundStyle(AppTheme.secondaryText)
                            }
                            Spacer()
                            Text("\((item.changeAmount ?? 0) >= 0 ? "+" : "")\(item.changeAmount ?? 0)")
                                .font(.app(15, weight: .bold))
                        }
                        .padding(.vertical, 5)
                    }
                    .listStyle(.plain)
                }
            }
            .navigationTitle("결제 내역")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .topBarLeading) { Button("닫기") { dismiss() } } }
            .task { await load() }
        }
    }

    private func load() async {
        do { items = try await CreditAPI.history() } catch { failed = true }
        loading = false
    }
}
