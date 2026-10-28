import SwiftUI
import UserNotifications

/// 설정 > 알림 설정. 마케팅 수신 동의 토글과 시스템 알림 설정 진입.
struct NotificationSettingsView: View {
    @Environment(AuthManager.self) private var authManager
    @Environment(\.dismiss) private var dismiss
    @Environment(\.scenePhase) private var scenePhase
    @State private var marketingOptIn = false
    /// OS 푸시 권한 상태. 꺼져 있으면 어떤 알림도 안 오니 눈에 띄게 보여 준다.
    @State private var pushStatus: UNAuthorizationStatus?
    /// 마케팅은 켰는데 OS 푸시가 꺼져 있다 — 받을 수 없다는 걸 그 자리에서 알린다.
    @State private var showsPushOffAlert = false
    @State private var isSavingMarketing = false
    @State private var showsSaveError = false
    @State private var isRequestingPush = false

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 10) {
                    if let memberId = authManager.currentMember?.id {
                        marketingToggle(memberId: memberId)
                    } else {
                        guestNotice
                    }
                    systemSettingsRow
                }
                .padding(.horizontal, 20)
                .padding(.top, 16)
            }
            .background(AppTheme.background)
            .navigationTitle("알림 설정")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("닫기") { dismiss() }
                        .font(.app(14, weight: .semibold))
                        .foregroundStyle(AppTheme.primaryText)
                }
            }
            .task {
                if let memberId = authManager.currentMember?.id {
                    do {
                        let response = try await ConsentAPI.fetch()
                        ConsentStore.applyServerResponse(memberId: memberId, response)
                    } catch {
                        // 오프라인이면 마지막으로 동기화한 로컬 값을 보여 준다.
                    }
                    marketingOptIn = ConsentStore.record(memberId: memberId)?.marketingOptIn ?? false
                }
                pushStatus = await UNUserNotificationCenter.current()
                    .notificationSettings().authorizationStatus
            }
            .onChange(of: scenePhase) { _, phase in
                if phase == .active {
                    Task { await refreshPushStatus() }
                }
            }
            .alert(LocaleStore.text("알림이 꺼져 있어요"), isPresented: $showsPushOffAlert) {
                Button("나중에", role: .cancel) {}
                Button("설정 열기") {
                    if let url = URL(string: UIApplication.openSettingsURLString) {
                        UIApplication.shared.open(url)
                    }
                }
            } message: {
                Text("수신 동의는 저장됐지만, iOS 알림이 꺼져 있어 소식을 받을 수 없어요. 설정에서 알림을 켜 주세요.")
            }
            .alert(LocaleStore.text("설정을 저장하지 못했어요"), isPresented: $showsSaveError) {
                Button("확인", role: .cancel) {}
            } message: {
                Text("변경 사항이 적용되지 않았습니다. 잠시 후 다시 시도해 주세요.")
            }
        }
    }

    private func marketingToggle(memberId: Int) -> some View {
        HStack(spacing: 14) {
            VStack(alignment: .leading, spacing: 3) {
                Text("마케팅 정보 수신")
                    .font(.app(14, weight: .semibold))
                    .foregroundStyle(AppTheme.primaryText)
                Text("새 캐릭터, 이벤트 및 혜택 소식")
                    .font(.app(12))
                    .foregroundStyle(AppTheme.secondaryText)
            }
            .frame(maxWidth: .infinity, alignment: .leading)

            Toggle("마케팅 정보 수신", isOn: Binding(
                get: { marketingOptIn },
                set: { newValue in
                    Task { await updateMarketing(memberId: memberId, newValue: newValue) }
                }
            ))
                .labelsHidden()
                .tint(AppTheme.accentBlue)
                .disabled(isSavingMarketing)
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 14)
        .background(AppTheme.surface, in: RoundedRectangle(cornerRadius: 16))
        .overlay {
            RoundedRectangle(cornerRadius: 16).stroke(AppTheme.border, lineWidth: 1)
        }
    }

    @MainActor
    private func updateMarketing(memberId: Int, newValue: Bool) async {
        guard !isSavingMarketing else { return }
        let previous = marketingOptIn
        marketingOptIn = newValue
        isSavingMarketing = true
        do {
            let response = try await ConsentAPI.updateMarketing(newValue)
            ConsentStore.applyServerResponse(memberId: memberId, response)
            marketingOptIn = response.consent?.marketingOptIn ?? false
            if newValue, pushStatus == .denied {
                showsPushOffAlert = true
            }
        } catch {
            marketingOptIn = previous
            showsSaveError = true
        }
        isSavingMarketing = false
    }

    /// 게스트는 계정이 없어 마케팅 수신을 관리할 수 없다. 이유를 보여 준다.
    private var guestNotice: some View {
        Text("로그인하면 마케팅 수신 설정을 관리할 수 있어요")
            .font(.app(13))
            .foregroundStyle(AppTheme.secondaryText)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(16)
            .background(AppTheme.mutedFill, in: RoundedRectangle(cornerRadius: 16))
    }

    private var pushStatusLabel: (text: String, color: Color) {
        switch pushStatus {
        case .authorized, .provisional, .ephemeral: (LocaleStore.text("허용됨"), AppTheme.callGreen)
        case .denied: (LocaleStore.text("꺼짐"), AppTheme.urgentRed)
        default: (LocaleStore.text("미설정"), AppTheme.secondaryText)
        }
    }

    private var systemSettingsRow: some View {
        Button {
            guard let pushStatus else { return }
            if pushStatus == .notDetermined {
                isRequestingPush = true
                Task {
                    self.pushStatus = await PushService.shared.requestPermissionIfNeeded()
                    isRequestingPush = false
                }
            } else if let url = URL(string: UIApplication.openSettingsURLString) {
                UIApplication.shared.open(url)
            }
        } label: {
            HStack(spacing: 10) {
                VStack(alignment: .leading, spacing: 3) {
                    Text("푸시 알림")
                        .font(.app(14, weight: .semibold))
                        .foregroundStyle(AppTheme.primaryText)
                    Text(pushStatusDescription)
                        .font(.app(12))
                        .foregroundStyle(AppTheme.secondaryText)
                }
                .frame(maxWidth: .infinity, alignment: .leading)

                Text(pushStatusLabel.text)
                    .font(.app(12, weight: .bold))
                    .foregroundStyle(pushStatusLabel.color)
                    .padding(.horizontal, 10)
                    .frame(height: 24)
                    .background(pushStatusLabel.color.opacity(0.12), in: Capsule())

                Image(systemName: pushStatus == .notDetermined ? "chevron.right" : "arrow.up.right")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(AppTheme.secondaryText)
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 14)
            .background(AppTheme.surface, in: RoundedRectangle(cornerRadius: 16))
            .overlay {
                RoundedRectangle(cornerRadius: 16).stroke(AppTheme.border, lineWidth: 1)
            }
        }
        .buttonStyle(.plain)
        .disabled(pushStatus == nil || isRequestingPush)
    }

    private var pushStatusDescription: LocalizedStringKey {
        switch pushStatus {
        case .notDetermined: "탭하여 알림 권한 요청"
        case .denied: "꺼져 있어요 — iOS 설정에서 켤 수 있어요"
        default: "허용 여부는 iOS 설정에서 변경"
        }
    }

    private func refreshPushStatus() async {
        pushStatus = await UNUserNotificationCenter.current().notificationSettings().authorizationStatus
        await NotificationPermissionAPI.report()
    }
}

#Preview {
    NotificationSettingsView()
        .environment(AuthManager())
}
