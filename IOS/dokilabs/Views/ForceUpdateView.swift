import SwiftUI

/// 강제 업데이트. 서버 설정(app.min_version)보다 낮은 버전은 여기서 막는다.
///
/// 닫기가 없다 — 구버전이 서버와 어긋난 채 돌아다니는 걸 끊는 게 목적이다.
/// 평소에는 min_version 을 낮게 두어 아무도 안 걸리고, 구버전을 끊어야 하는 날
/// DB 값만 올리면 그 순간부터 이 화면이 뜬다.
struct ForceUpdateView: View {
    var body: some View {
        VStack(spacing: 16) {
            Spacer()

            Image(systemName: "arrow.down.circle.fill")
                .font(.system(size: 56, weight: .bold))
                .foregroundStyle(AppTheme.accentBlue)

            Text("새 버전이 필요해요")
                .font(.app(22, weight: .bold))
                .foregroundStyle(AppTheme.primaryText)

            Text("지금 버전으로는 서비스를 이용할 수 없어요.\n최신 버전으로 업데이트해 주세요.")
                .font(.app(14))
                .foregroundStyle(AppTheme.secondaryText)
                .multilineTextAlignment(.center)
                .lineSpacing(4)

            Spacer()

            Button {
                // 앱 스토어 링크는 앱에 고정한다. 예전에는 app.store_url 이 비면 버튼이 아무 일도 안 했다.
                SoftUpdatePolicy.openStore()
            } label: {
                Text(LocaleStore.text("App Store에서 업데이트"))
                    .font(.app(16, weight: .bold))
                    .foregroundStyle(.white)
                    .frame(maxWidth: .infinity)
                    .frame(height: 54)
                    .background(AppTheme.accentBlue, in: Capsule())
            }
            .buttonStyle(.plain)
            .padding(.bottom, 24)
        }
        .padding(.horizontal, 24)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(AppTheme.background)
    }

    /// 지금 앱이 최소 지원 버전보다 낮은가. "1.2.3" 꼴을 자리별 숫자로 비교한다.
    static var isUpdateRequired: Bool {
        // 플랫폼별 키(app.min_version.ios)가 먼저, 없으면 공용 키. "0" 은 막지 않는다는 뜻.
        let minimum = RemoteConfig.string("app.min_version.ios", fallback: RemoteConfig.string("app.min_version"))
        guard !minimum.isEmpty, minimum != "0",
              let current = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String
        else { return false }
        return compare(current, isOlderThan: minimum)
    }

    private static func compare(_ version: String, isOlderThan other: String) -> Bool {
        AppVersion.compare(version, isOlderThan: other)
    }
}

#Preview {
    ForceUpdateView()
}
