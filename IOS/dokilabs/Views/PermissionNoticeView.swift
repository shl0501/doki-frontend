import SwiftUI

/// 첫 실행에는 용도만 안내한다. 실제 권한은 통화 시작·알림 기능의 조작 시점에 요청한다.
struct PermissionNoticeView: View {
    var availableHeight: CGFloat = 700
    var onFinish: () -> Void
    @State private var detailsHeight: CGFloat = 240
    @State private var sheetHeight: CGFloat = 420

    private struct Item: Identifiable {
        let id: String
        let icon: String
        let title: LocalizedStringKey
        let reason: LocalizedStringKey
    }

    private let items: [Item] = [
        Item(id: "mic", icon: "mic.fill", title: "마이크",
             reason: "영상통화에서 말로 대화할 때 사용해요. 녹음은 저장하지 않아요."),
        Item(id: "push", icon: "bell.fill", title: "알림",
             reason: "모닝콜과 캐릭터의 새 소식을 알려 드려요."),
    ]

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            HStack(spacing: 12) {
                Text("앱 접근권한 안내")
                    .font(.title3.weight(.bold))
                    .foregroundStyle(AppTheme.primaryText)
                    .accessibilityAddTraits(.isHeader)
                Spacer(minLength: 0)
                Button(action: onFinish) {
                    Image(systemName: "xmark")
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundStyle(AppTheme.secondaryText)
                        .frame(width: 44, height: 44)
                        .background(AppTheme.mutedFill, in: Circle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel("닫기")
            }

            ScrollView {
                details
                    .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { detailsHeight = $0 }
            }
            .frame(height: min(detailsHeight, max(120, availableHeight * 0.85 - 180)))
            .scrollBounceBehavior(.basedOnSize)

            Button(action: onFinish) {
                Text("확인")
                    .font(.headline)
                    .foregroundStyle(.white)
                    .frame(maxWidth: .infinity, minHeight: 50)
                    .background(AppTheme.romancePinkAction, in: Capsule())
            }
            .buttonStyle(.plain)
        }
        .padding(.horizontal, 24)
        .padding(.top, 8)
        .padding(.bottom, 20)
        .fixedSize(horizontal: false, vertical: true)
        .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { sheetHeight = $0 }
        .presentationDetents([.height(sheetHeight)])
        .presentationSizing(.fitted)
        .presentationDragIndicator(.visible)
        .presentationCornerRadius(28)
        .presentationBackground(AppTheme.background)
    }

    private var details: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text("마이크·알림은 선택 권한이에요. 필요한 기능을 사용할 때 요청할게요.")
                .font(.subheadline)
                .foregroundStyle(AppTheme.secondaryText)
                .fixedSize(horizontal: false, vertical: true)

            VStack(spacing: 14) {
                ForEach(items) { item in
                    HStack(alignment: .top, spacing: 12) {
                        Image(systemName: item.icon)
                            .font(.system(size: 16, weight: .semibold))
                            .foregroundStyle(AppTheme.romancePinkAction)
                            .frame(width: 38, height: 38)
                            .background(AppTheme.romancePinkSoft, in: Circle())
                            .accessibilityHidden(true)
                        VStack(alignment: .leading, spacing: 4) {
                            Text(item.title)
                                .font(.subheadline.weight(.semibold))
                                .foregroundStyle(AppTheme.primaryText)
                            Text(item.reason)
                                .font(.footnote)
                                .foregroundStyle(AppTheme.secondaryText)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                        Spacer(minLength: 0)
                    }
                    .accessibilityElement(children: .combine)
                }
            }
            Text("권한은 언제든 기기 설정에서 바꿀 수 있어요.")
                .font(.footnote)
                .foregroundStyle(AppTheme.secondaryText)
        }
    }
}

enum PermissionNotice {
    static let shownKey = "permissionNotice.shown"
}

#Preview {
    Color.black.opacity(0.15)
        .sheet(isPresented: .constant(true)) {
            PermissionNoticeView(onFinish: {})
        }
}
