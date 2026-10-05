import AVFoundation
import SwiftUI

/// 앱에 처음 들어온 순간 한 번 보여 주는 "앱 접근권한 안내".
///
/// 정보통신망법 제22조의2 는 접근권한을 받을 때 **필수/선택 구분과 필요한 이유**를 알리라고
/// 한다. 시스템 권한 창만으로는 그 두 가지가 안 보이므로, 이 화면이 먼저 알리고 확인을 누르면
/// 시스템 창을 띄운다. 두 권한 모두 선택이다 — 거부해도 앱은 그대로 쓸 수 있다.
///
/// 여기서 마이크를 허용하지 않았으면, 통화에 들어갈 때 예전처럼 다시 묻는다
/// (`ContentView.beginConnecting`). 이 화면은 기기마다 한 번만 뜬다.
struct PermissionNoticeView: View {
    var onFinish: () -> Void
    @State private var isRequesting = false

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
        VStack(alignment: .leading, spacing: 0) {
            Text("앱 접근권한 안내")
                .font(.app(26, weight: .bold))
                .foregroundStyle(AppTheme.primaryText)
                .padding(.top, 48)
            Text("더 나은 통화를 위해 아래 권한을 사용해요.\n모두 선택 권한이라 허용하지 않아도 앱을 이용할 수 있어요.")
                .font(.app(14))
                .foregroundStyle(AppTheme.secondaryText)
                .lineSpacing(5)
                .padding(.top, 12)

            Text("선택 권한")
                .font(.app(12, weight: .semibold))
                .foregroundStyle(AppTheme.secondaryText)
                .padding(.top, 36)
                .padding(.bottom, 10)

            VStack(spacing: 0) {
                ForEach(items) { item in
                    HStack(alignment: .top, spacing: 14) {
                        Image(systemName: item.icon)
                            .font(.system(size: 16, weight: .semibold))
                            .foregroundStyle(AppTheme.romancePinkAction)
                            .frame(width: 40, height: 40)
                            .background(AppTheme.romancePinkSoft, in: Circle())
                        VStack(alignment: .leading, spacing: 4) {
                            Text(item.title).font(.app(16, weight: .semibold)).foregroundStyle(AppTheme.primaryText)
                            Text(item.reason).font(.app(13)).foregroundStyle(AppTheme.secondaryText)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                        Spacer(minLength: 0)
                    }
                    .padding(.vertical, 16)
                    if item.id != items.last?.id { Divider().overlay(AppTheme.border) }
                }
            }
            .padding(.horizontal, 18)
            .background(AppTheme.surface, in: RoundedRectangle(cornerRadius: 18))
            .overlay(RoundedRectangle(cornerRadius: 18).stroke(AppTheme.border))

            Text("권한은 언제든 기기 설정에서 바꿀 수 있어요.")
                .font(.app(12))
                .foregroundStyle(AppTheme.secondaryText)
                .padding(.top, 14)

            Spacer()

            Button {
                Task { await confirm() }
            } label: {
                Text("확인")
                    .font(.app(17, weight: .semibold))
                    .foregroundStyle(.white)
                    .frame(maxWidth: .infinity)
                    .frame(height: 56)
                    .background(AppTheme.romancePinkAction, in: RoundedRectangle(cornerRadius: 28))
            }
            .disabled(isRequesting)
            .padding(.bottom, 12)
        }
        .padding(.horizontal, 24)
        .background(AppTheme.background.ignoresSafeArea())
        .interactiveDismissDisabled()
    }

    /// 마이크 → 알림 순서로 시스템 창을 띄운다. 이미 정해진 권한은 다시 묻지 않는다.
    private func confirm() async {
        isRequesting = true
        if AVAudioApplication.shared.recordPermission == .undetermined {
            _ = await withCheckedContinuation { continuation in
                AVAudioApplication.requestRecordPermission { continuation.resume(returning: $0) }
            }
        }
        PushService.shared.requestPermissionIfNeeded()
        isRequesting = false
        onFinish()
    }
}

enum PermissionNotice {
    static let shownKey = "permissionNotice.shown"
}

#Preview {
    PermissionNoticeView(onFinish: {})
}
