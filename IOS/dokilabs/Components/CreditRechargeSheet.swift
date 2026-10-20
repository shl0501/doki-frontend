import SwiftUI

/// 크레딧 충전 시트(StoreKit 소모성 상품).
///
/// MY 의 크레딧 칩과, 크레딧이 모자라 구매가 막힌 자리(유료 콘텐츠·특별행동)가 같이 쓴다.
/// 모자란 자리에서 "부족해요"만 띄우고 끝내면 사려던 사람이 MY 까지 찾아가야 한다.
/// 잔액은 서버가 정본이라 열 때 다시 읽고, 지급이 끝나면 `onGranted` 로 새 잔액을 알린다.
struct CreditRechargeSheet: View {
    var onGranted: (Int) -> Void = { _ in }
    let onClose: () -> Void

    @State private var purchases = CreditPurchaseStore.shared
    @State private var balance: Int?
    /// 시트 아래 한 줄 안내(취소·승인 대기·실패·완료).
    @State private var notice: LocalizedStringKey?

    private let packageColumns = [
        GridItem(.flexible(), spacing: 10),
        GridItem(.flexible(), spacing: 10),
    ]

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            HStack {
                Text("크레딧 충전")
                    .font(.app(19, weight: .bold))
                    .foregroundStyle(AppTheme.primaryText)
                Spacer()
                Button(action: onClose) {
                    Image(systemName: "xmark")
                        .font(.system(size: 14, weight: .bold))
                        .foregroundStyle(AppTheme.secondaryText)
                        .frame(width: 32, height: 32)
                        .background(AppTheme.mutedFill, in: Circle())
                }
                .buttonStyle(.plain)
            }

            Text(LocaleStore.text("보유 {n} 크레딧").replacingOccurrences(of: "{n}", with: "\(balance?.formatted() ?? "—")"))
                .font(.app(13))
                .foregroundStyle(AppTheme.secondaryText)

            if let backendNotice = purchases.backendNotice {
                Text(LocalizedStringKey(backendNotice))
                    .font(.app(13))
                    .foregroundStyle(AppTheme.secondaryText)
                    .accessibilityIdentifier("iap.backendNotice")
            }
            if purchases.hasPendingDelivery {
                Text(LocalizedStringKey(purchases.deliveryNotice ?? "결제는 완료됐고 크레딧 지급을 기다리고 있어요. 추가 구매 없이 지급을 다시 시도해 주세요."))
                    .font(.app(13))
                    .foregroundStyle(AppTheme.secondaryText)
                Button("크레딧 지급 다시 시도") {
                    Task { await purchases.resendUnfinished() }
                }
                .disabled(purchases.isRetryingDeliveries)
                .accessibilityIdentifier("iap.retryDelivery")
            }

            if purchases.loadFailed && !purchases.items.isEmpty {
                Text("상품을 불러오지 못했어요. 잠시 후 다시 시도해 주세요.")
                    .font(.app(13)).foregroundStyle(AppTheme.secondaryText)
                Button("다시 시도") { Task { await purchases.loadProducts() } }
                    .disabled(purchases.isLoading || purchases.purchasingProductID != nil)
            }
            if purchases.items.isEmpty {
                Group {
                    if purchases.isLoading {
                        ProgressView()
                    } else {
                        Text(purchases.loadFailed
                             ? "상품을 불러오지 못했어요. 잠시 후 다시 시도해 주세요."
                             : "지금은 구매할 수 있는 상품이 없어요.")
                            .font(.app(13))
                            .foregroundStyle(AppTheme.secondaryText)
                            .multilineTextAlignment(.center)
                        Button("다시 시도") {
                            Task { await purchases.loadProducts() }
                        }
                        .disabled(purchases.isLoading || purchases.purchasingProductID != nil)
                    }
                }
                .frame(maxWidth: .infinity)
                .padding(.vertical, 30)
            } else {
                LazyVGrid(columns: packageColumns, spacing: 10) {
                    ForEach(purchases.items) { item in
                        packageCard(item)
                    }
                }
            }

            if let notice {
                Text(notice)
                    .font(.app(13))
                    .foregroundStyle(AppTheme.secondaryText)
                    .frame(maxWidth: .infinity)
                    .multilineTextAlignment(.center)
            }

            Spacer(minLength: 0)
        }
        .task { await purchases.loadProducts() }
        .task { await loadBalance() }
        // 백그라운드 재전송(Transaction.updates·unfinished)으로 지급돼도 잔액이 따라온다.
        .onReceive(NotificationCenter.default.publisher(for: .creditBalanceChanged)) { note in
            if let value = note.object as? Int { balance = value }
        }
        .padding(20)
        .background(AppTheme.background)
        .presentationDetents([.medium, .large])
        .presentationDragIndicator(.visible)
    }

    private func loadBalance() async {
        do {
            balance = try await MemberAPI.me().creditBalance
        } catch {
            AppTrace.record(error, context: "충전 시트 잔액")
        }
    }

    private func buy(_ item: CreditPurchaseStore.Item) async {
        notice = nil
        switch await purchases.purchase(item) {
        case .granted(let newBalance):
            balance = newBalance
            notice = "충전이 완료됐어요."
            onGranted(newBalance)
        case .cancelled:
            break
        case .pending:
            notice = "승인을 기다리고 있어요. 승인되면 크레딧이 들어와요."
        case .awaitingDelivery:
            notice = "결제는 완료됐고 크레딧 지급을 기다리고 있어요. 추가 구매 없이 지급을 다시 시도해 주세요."
        case .failed(let message):
            notice = LocalizedStringKey(message)
        }
    }

    private func packageCard(_ item: CreditPurchaseStore.Item) -> some View {
        let busy = purchases.purchasingProductID != nil
        let mine = purchases.purchasingProductID == item.productID
        return Button {
            Task { await buy(item) }
        } label: {
            VStack(spacing: 6) {
                Text("\(item.credits.formatted())")
                    .font(.app(22, weight: .bold))
                    .foregroundStyle(AppTheme.primaryText)
                Text("크레딧")
                    .font(.app(12))
                    .foregroundStyle(AppTheme.secondaryText)
                Group {
                    if mine {
                        ProgressView()
                    } else {
                        Text(verbatim: item.displayPrice)
                    }
                }
                .font(.app(13, weight: .semibold))
                .foregroundStyle(AppTheme.primaryText)
                .padding(.top, 4)
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 20)
            .background(AppTheme.surface, in: RoundedRectangle(cornerRadius: 16))
            .overlay {
                RoundedRectangle(cornerRadius: 16).stroke(AppTheme.border, lineWidth: 1)
            }
        }
        .buttonStyle(.plain)
        .disabled(busy || !purchases.canPurchase || purchases.hasPendingDelivery)
        .opacity((busy && !mine) || !purchases.canPurchase || purchases.hasPendingDelivery ? 0.55 : 1)
        .accessibilityIdentifier("iap.product.\(item.productID)")
    }
}
