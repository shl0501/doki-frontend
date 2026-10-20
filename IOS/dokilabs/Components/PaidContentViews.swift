import SwiftUI
import UIKit

/// 아직 안 산 유료 콘텐츠를 덮는 막.
///
/// 밑에 깔리는 그림은 서버가 준 **흐린 사본**이라 막을 걷어도 원본이 아니다. 이 막은
/// 무엇을 사는지(가격)와 사는 길을 보여 주는 안내다.
struct PaidLockOverlay: View {
    let price: Int
    var onBuy: (() -> Void)? = nil

    var body: some View {
        VStack(spacing: 10) {
            Image(systemName: "lock.fill")
                .font(.system(size: 18, weight: .bold))
                .foregroundStyle(.white)
                .frame(width: 44, height: 44)
                .background(.white.opacity(0.16), in: Circle())

            Text("유료 콘텐츠예요")
                .font(.app(17, weight: .bold))
                .foregroundStyle(.white)

            Text("한 번 구매하면 계속 볼 수 있어요")
                .font(.app(13))
                .foregroundStyle(.white.opacity(0.7))

            if let onBuy {
                Button(action: onBuy) {
                    HStack(spacing: 6) {
                        Image(systemName: "diamond.fill")
                            .font(.system(size: 12, weight: .bold))
                        Text(LocaleStore.text("{n} 크레딧으로 보기").replacingOccurrences(of: "{n}", with: "\(price)"))
                            .font(.app(15, weight: .bold))
                    }
                    .foregroundStyle(.white)
                    .padding(.horizontal, 22)
                    .frame(height: 46)
                    .background(AppTheme.romancePink, in: Capsule())
                }
                .buttonStyle(.plain)
                .padding(.top, 6)
            }
        }
        .padding(24)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Color.black.opacity(0.35))
    }
}

/// 격자 칸 위에 얹는 자물쇠 + 가격 배지. 누르는 것은 칸 버튼이 받는다.
struct PaidPriceChip: View {
    let price: Int

    var body: some View {
        HStack(spacing: 3) {
            Image(systemName: "lock.fill")
                .font(.system(size: 9, weight: .bold))
            Text(verbatim: "\(price)")
                .font(.app(11, weight: .bold))
        }
        .foregroundStyle(.white)
        .padding(.horizontal, 7)
        .padding(.vertical, 4)
        .background(.black.opacity(0.55), in: Capsule())
        .padding(6)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text("유료 콘텐츠예요"))
    }
}

/// 시트에 넘길 구매 대상. `sheet(item:)` 용.
struct PaidPurchaseTarget: Identifiable {
    /// 숏츠 id 또는 게시글 id. 종류를 붙여 가른다.
    let id: String
    let offer: PaidOffer
    let previewURL: URL?
    let characterName: String
    let characterPhotoURL: URL?
    let isVideo: Bool
}

/// 유료 콘텐츠 구매 시트.
///
/// 무엇을 사는지(흐린 미리보기·캐릭터), 얼마인지, 사고 나면 얼마가 남는지를 한 화면에 둔다.
/// 잔액이 모자라면 구매 버튼 대신 부족 안내가 선다 — 눌러 보고 나서야 모자란 줄 알면 헛걸음이다.
/// 숏츠와 게시글은 같은 상품이라 한 번 사면 양쪽이 같이 열린다.
struct PaidContentSheet: View {
    let target: PaidPurchaseTarget
    let isGuest: Bool
    /// 게스트 — 기존 로그인 길(게스트 세션을 접으면 로그인 화면으로 돌아간다).
    let onSignIn: () -> Void
    /// 산 뒤 — 부모가 원본 주소를 다시 받아 연다.
    let onPurchased: () async -> Void
    let onClose: () -> Void

    @State private var balance: Int?
    @State private var buying = false
    @State private var failure: PaidPurchaseFailure?
    /// 시트를 열 때 한 번 만든다 — 같은 시트에서 다시 눌러도 한 번만 산다.
    @State private var purchaseKey = PaidContentAPI.newPurchaseKey()
    /// 모자라면 이 자리에서 바로 충전한다. 충전이 끝나면 잔액을 새로 받아 구매 버튼이 돌아온다.
    @State private var showRecharge = false

    private var price: Int { target.offer.price }
    private var isShort: Bool {
        if case .insufficient = failure { return true }
        guard let balance else { return false }
        return balance < price
    }

    var body: some View {
        VStack(spacing: 0) {
            preview
                .padding(.top, 24)

            HStack(spacing: 8) {
                CachedAsyncImage(url: target.characterPhotoURL) { image in
                    image.resizable().scaledToFill()
                } placeholder: {
                    Color.white.opacity(0.12)
                }
                .frame(width: 28, height: 28)
                .clipShape(Circle())
                Text(verbatim: target.characterName)
                    .font(.app(14, weight: .semibold))
                    .foregroundStyle(.white.opacity(0.85))
            }
            .padding(.top, 16)

            Text(target.isVideo ? "이 영상을 구매할까요?" : "이 게시물을 구매할까요?")
                .font(.app(19, weight: .bold))
                .foregroundStyle(.white)
                .padding(.top, 10)

            Text("구매하면 숏츠와 프로필 게시물에서 모두 열려요.\n한 번 구매하면 다시 차감되지 않아요.")
                .font(.app(13))
                .foregroundStyle(.white.opacity(0.6))
                .multilineTextAlignment(.center)
                .lineSpacing(2)
                .padding(.top, 6)

            ledger
                .padding(.top, 18)

            if let message = failureMessage {
                Text(message)
                    .font(.app(13, weight: .semibold))
                    .foregroundStyle(Color(red: 1, green: 0.55, blue: 0.6))
                    .multilineTextAlignment(.center)
                    .padding(.top, 12)
            }

            Spacer(minLength: 16)

            primaryButton

            Button(action: onClose) {
                Text("나중에")
                    .font(.app(15, weight: .semibold))
                    .foregroundStyle(.white.opacity(0.55))
                    .frame(maxWidth: .infinity)
                    .frame(height: 44)
            }
            .buttonStyle(.plain)
            .padding(.top, 4)
        }
        .padding(.horizontal, 22)
        .padding(.bottom, 12)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Color(red: 0.08, green: 0.08, blue: 0.10).ignoresSafeArea())
        .presentationDetents([.large])
        .presentationDragIndicator(.visible)
        .task { await loadBalance() }
        .sheet(isPresented: $showRecharge) {
            CreditRechargeSheet(
                onGranted: { newBalance in
                    balance = newBalance
                    failure = nil
                },
                onClose: { showRecharge = false }
            )
        }
    }

    private var preview: some View {
        ZStack {
            if let url = target.previewURL {
                CachedAsyncImage(url: url) { image in
                    image.resizable().scaledToFill()
                } placeholder: {
                    Color.white.opacity(0.08)
                }
                // 서버가 이미 흐리게 준다. 혹시 원본이 와도 비치지 않게 한 겹 더 흐린다.
                .blur(radius: 6)
            } else {
                LinearGradient(
                    colors: [AppTheme.romancePink.opacity(0.35), .black.opacity(0.6)],
                    startPoint: .topLeading, endPoint: .bottomTrailing
                )
            }
            Image(systemName: target.isVideo ? "play.fill" : "lock.fill")
                .font(.system(size: 22, weight: .bold))
                .foregroundStyle(.white)
                .frame(width: 52, height: 52)
                .background(.black.opacity(0.4), in: Circle())
        }
        .frame(width: 150, height: 200)
        .clipShape(RoundedRectangle(cornerRadius: 16))
    }

    private var ledger: some View {
        VStack(spacing: 10) {
            ledgerRow("가격") {
                HStack(spacing: 4) {
                    Image(systemName: "diamond.fill").font(.system(size: 11, weight: .bold))
                    Text(verbatim: "\(price)")
                }
                .foregroundStyle(AppTheme.romancePink)
            }
            if !isGuest {
                ledgerRow("보유 크레딧") {
                    Text(verbatim: balance.map { "\($0)" } ?? "—")
                        .foregroundStyle(.white)
                }
                ledgerRow("구매 후") {
                    Text(verbatim: balance.map { "\($0 - price)" } ?? "—")
                        .foregroundStyle(isShort ? Color(red: 1, green: 0.55, blue: 0.6) : .white)
                }
            }
        }
        .font(.app(15, weight: .bold))
        .padding(16)
        .background(.white.opacity(0.06), in: RoundedRectangle(cornerRadius: 14))
    }

    private func ledgerRow<Value: View>(_ title: LocalizedStringKey, @ViewBuilder value: () -> Value) -> some View {
        HStack {
            Text(title)
                .font(.app(14))
                .foregroundStyle(.white.opacity(0.6))
            Spacer()
            value()
        }
    }

    @ViewBuilder
    private var primaryButton: some View {
        if isGuest {
            primaryLabel(action: {
                onClose()
                onSignIn()
            }) {
                Text("로그인하고 구매하기")
            }
        } else if isShort {
            // 충전(인앱결제)이 열려 있을 때만 충전 버튼을 둔다. 닫혀 있으면 안내 문구만 남긴다.
            if AppConfig.creditPurchaseEnabled {
                primaryLabel(action: { showRecharge = true }) {
                    Text("크레딧 충전하기")
                }
            }
        } else {
            primaryLabel(action: { Task { await buy() } }) {
                HStack(spacing: 6) {
                    if buying {
                        ProgressView().tint(.white)
                    } else {
                        Image(systemName: "lock.open.fill").font(.system(size: 14, weight: .bold))
                    }
                    Text(LocaleStore.text("{n} 크레딧으로 구매").replacingOccurrences(of: "{n}", with: "\(price)"))
                }
            }
            .disabled(buying || balance == nil || (failure == .minor || failure == .verify))
            .opacity(buying || balance == nil || (failure == .minor || failure == .verify) ? 0.55 : 1)
        }
    }

    private func primaryLabel<Label: View>(
        action: @escaping () -> Void,
        @ViewBuilder label: () -> Label
    ) -> some View {
        Button(action: action) {
            label()
                .font(.app(16, weight: .bold))
                .foregroundStyle(.white)
                .frame(maxWidth: .infinity)
                .frame(height: 52)
                .background(AppTheme.romancePink, in: RoundedRectangle(cornerRadius: 14))
        }
        .buttonStyle(.plain)
    }

    private var failureMessage: LocalizedStringKey? {
        guard let failure else { return nil }
        switch failure {
        case .insufficient:
            return AppConfig.creditPurchaseEnabled
                ? "크레딧이 부족해요. 충전한 뒤 다시 구매해 주세요."
                : "크레딧이 부족해요."
        case .minor, .verify:
            return "이 콘텐츠는 앱에서 이용할 수 없어요."
        case .priceChanged:
            return "가격이 바뀌었어요. 닫고 다시 열어 주세요."
        case .login:
            return "로그인이 필요해요."
        case .other:
            return "구매하지 못했어요. 잠시 후 다시 시도해 주세요."
        }
    }

    private func loadBalance() async {
        guard !isGuest else { return }
        balance = try? await MemberAPI.me().creditBalance
    }

    private func buy() async {
        guard !buying else { return }
        buying = true
        failure = nil
        defer { buying = false }
        do {
            _ = try await PaidContentAPI.purchase(target.offer, idempotencyKey: purchaseKey)
            await onPurchased()
            onClose()
        } catch let error as PaidPurchaseError {
            switch error.failure {
            case .insufficient(let available):
                if let available { balance = available }
                failure = error.failure
            default:
                failure = error.failure
            }
        } catch {
            failure = .other(nil)
        }
    }
}
