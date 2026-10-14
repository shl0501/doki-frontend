import SwiftUI

struct SettingsDetailView: View {
    @Environment(AuthManager.self) private var authManager
    @State private var showsTermsPolicies = false
    @State private var showsAccountSettings = false
    @State private var showsNotificationSettings = false
    @State private var showsBlockedList = false
    @State private var showsNotices = false
    @State private var showsAppInfo = false
    @State private var showsPrivacyDoc = false
    @State private var showsSupport = false
    @State private var showsSignOutConfirm = false
    @AppStorage(LocaleStore.key) private var preferredLocale = LocaleStore.preferred

    let onBack: () -> Void

    var body: some View {
        VStack(spacing: 0) {
            header

            ScrollView {
                VStack(alignment: .leading, spacing: 20) {
                    languageSection
                    ForEach(SampleData.settingsDetailSections) { section in
                        sectionView(section)
                    }
                }
                .padding(.horizontal, 20)
                .padding(.top, 8)
                .padding(.bottom, 24)
            }
        }
        .background(AppTheme.background)
        .sheet(isPresented: $showsTermsPolicies) {
            TermsPolicyListView()
        }
        .sheet(isPresented: $showsAccountSettings) {
            AccountSettingsView()
        }
        .sheet(isPresented: $showsNotificationSettings) {
            NotificationSettingsView()
        }
        .sheet(isPresented: $showsBlockedList) {
            BlockedListView()
        }
        .sheet(isPresented: $showsNotices) {
            NoticeListView()
        }
        .sheet(isPresented: $showsAppInfo) {
            AppInfoView()
        }
        .sheet(isPresented: $showsSupport) {
            SupportView()
        }
        .sheet(isPresented: $showsPrivacyDoc) {
            TermsDocumentView(document: .privacyPolicy)
        }
    }

    private var languageSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("화면")
                .font(.app(13, weight: .semibold))
                .foregroundStyle(AppTheme.secondaryText)
            HStack {
                Label("언어", systemImage: "globe")
                    .foregroundStyle(AppTheme.primaryText)
                Spacer()
                Picker("언어", selection: Binding(
                    get: { preferredLocale },
                    set: { next in
                        LocaleStore.preferred = next
                        preferredLocale = next
                        // 화면을 떠나도 저장을 이어 가고, 통화가 기다릴 작업을 선택 즉시 등록한다.
                        let save = MemberAPI.enqueuePreferences(preferredLocale: next)
                        Task {
                            TermsCache.shared.activateLocale(LocaleStore.preferred)
                            await TermsCache.shared.refresh()
                            try? await save.value
                        }
                    }
                )) {
                    Text(verbatim: "한국어").tag("ko-KR")
                    Text(verbatim: "English").tag("en-US")
                    Text(verbatim: "日本語").tag("ja-JP")
                    Text(verbatim: "हिन्दी").tag("hi-IN")
                    Text(verbatim: "Español").tag("es-ES")
                }
                .pickerStyle(.menu)
            }
            .padding(.vertical, 12)
        }
    }

    private var header: some View {
        HStack(spacing: 12) {
            Button(action: onBack) {
                Image(systemName: "chevron.left")
                    .font(.system(size: 18, weight: .semibold))
                    .foregroundStyle(AppTheme.primaryText)
                    .frame(width: 32, height: 32)
            }
            .buttonStyle(.plain)

            Text("설정")
                .font(.app(20, weight: .bold))
                .foregroundStyle(AppTheme.primaryText)

            Spacer()

            if authManager.isGuest {
                // 게스트에게 "로그아웃"은 어색하다 — 로그인 화면으로 보내는 버튼이다.
                Button {
                    authManager.signOut()
                } label: {
                    Text("로그인하기")
                        .font(.app(13, weight: .semibold))
                        .foregroundStyle(AppTheme.accentBlue)
                }
                .buttonStyle(.plain)
            } else {
                Button {
                    showsSignOutConfirm = true
                } label: {
                    Text("로그아웃")
                        .font(.app(13, weight: .semibold))
                        .foregroundStyle(AppTheme.urgentRed)
                }
                .buttonStyle(.plain)
            }
        }
        .padding(.horizontal, 20)
        .padding(.top, 8)
        .padding(.bottom, 12)
        // 오터치 한 번에 세션이 날아가지 않게 한 번 묻는다.
        // alert 로 띄운다. confirmationDialog 는 iOS 26 에서 누른 자리에 붙는 팝오버로
        // 그려지는데, 그러면 목록을 덮고 취소 버튼이 아예 사라진다.
        .alert("로그아웃할까요?", isPresented: $showsSignOutConfirm) {
            Button("취소", role: .cancel) {}
            Button("로그아웃", role: .destructive) {
                authManager.signOut()
            }
        } message: {
            Text("다시 로그인하면 이어서 쓸 수 있어요.")
        }
    }

    private func sectionView(_ section: SettingsDetailSection) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(LocalizedStringKey(section.title))
                .font(.app(12, weight: .semibold))
                .foregroundStyle(AppTheme.secondaryText)
                .padding(.leading, 4)

            VStack(spacing: 10) {
                ForEach(section.items) { item in
                    detailRow(item)
                }
            }
        }
    }

    private func detailRow(_ item: SettingsDetailItem) -> some View {
        Button {
            // 아직 항목별 화면이 다 없어서 되는 것부터 잇는다.
            switch item.title {
            case "약관 및 정책": showsTermsPolicies = true
            case "계정 설정": showsAccountSettings = true
            case "알림 설정": showsNotificationSettings = true
            case "차단 목록": showsBlockedList = true
            case "공지사항": showsNotices = true
            case "앱 정보": showsAppInfo = true
            case "개인정보 보호": showsPrivacyDoc = true
            case "고객센터": showsSupport = true
            default: break
            }
        } label: {
            HStack(spacing: 14) {
                if let icon = item.icon {
                    Image(systemName: icon)
                        .font(.system(size: 16, weight: .semibold))
                        .foregroundStyle(AppTheme.primaryText)
                        .frame(width: 40, height: 40)
                        .background(AppTheme.mutedFill, in: Circle())
                }

                VStack(alignment: .leading, spacing: item.subtitle == nil ? 0 : 3) {
                    Text(LocalizedStringKey(item.title))
                        .font(.app(14, weight: .semibold))
                        .foregroundStyle(AppTheme.primaryText)
                    if let subtitle = item.subtitle {
                        Text(LocalizedStringKey(subtitle))
                            .font(.app(12))
                            .foregroundStyle(AppTheme.secondaryText)
                            .lineLimit(2)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)

                Image(systemName: "chevron.right")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(AppTheme.secondaryText)
            }
            .padding(.horizontal, 16)
            .padding(.vertical, item.subtitle == nil ? 16 : 14)
            .background(AppTheme.surface, in: RoundedRectangle(cornerRadius: 16))
            .overlay {
                RoundedRectangle(cornerRadius: 16).stroke(AppTheme.border, lineWidth: 1)
            }
        }
        .buttonStyle(.plain)
    }
}

#Preview {
    SettingsDetailView(onBack: {})
        .environment(AuthManager())
}
