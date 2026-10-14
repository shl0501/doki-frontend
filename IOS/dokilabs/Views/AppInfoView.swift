import SwiftUI

/// 설정 > 앱 정보. 버전, 사업자 정보(서버 설정), 오픈소스 라이선스.
struct AppInfoView: View {
    @Environment(\.dismiss) private var dismiss
    @State private var companyInfo = ""

    private var displayedCompanyInfo: String {
        if !companyInfo.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            let redacted = companyInfo.split(separator: "\n", omittingEmptySubsequences: false).map { line -> String in
                guard let separator = line.firstIndex(of: ":") else { return String(line) }
                let key = line[..<separator].trimmingCharacters(in: .whitespaces)
                guard key == "사업장 주소" || key == "사업장소재지" else { return String(line) }
                let value = line[line.index(after: separator)...]
                    .split(separator: ",", maxSplits: 1, omittingEmptySubsequences: false).first
                    .map(String.init)?.trimmingCharacters(in: .whitespaces) ?? ""
                return "\(key): \(value)"
            }.joined(separator: "\n")
            return localizedCompanyInfo(redacted)
        }
        if LocaleStore.preferred == "ko-KR" {
            return "상호명: 도키랩스\n대표자명: 이상현\n사업자등록번호: 459-10-03154\n사업장 주소: 서울특별시 노원구 월계동 500-17\n고객지원: owner@example.com"
        }
        if LocaleStore.preferred == "hi-IN" {
            return "व्यवसाय का नाम: 도키랩스\nप्रतिनिधि: 이상현\nव्यवसाय पंजीकरण नंबर: 459-10-03154\nव्यवसाय का पता: 서울특별시 노원구 월계동 500-17\nसहायता: owner@example.com"
        }
        if LocaleStore.preferred == "es-ES" {
            return "Razón social: 도키랩스\nRepresentante: 이상현\nN.º de registro comercial: 459-10-03154\nDirección comercial: 서울특별시 노원구 월계동 500-17\nSoporte: owner@example.com"
        }
        if LocaleStore.preferred == "ja-JP" {
            return "事業者名: 도키랩스\n代表者: 이상현\n事業者登録番号: 459-10-03154\n事業所所在地: 서울특별시 노원구 월계동 500-17\nサポート: owner@example.com"
        }
        return "Business name: 도키랩스\nRepresentative: 이상현\nBusiness registration no.: 459-10-03154\nBusiness address: 서울특별시 노원구 월계동 500-17\nSupport: owner@example.com"
    }

    private func localizedCompanyInfo(_ source: String) -> String {
        guard LocaleStore.preferred != "ko-KR" else { return source }
        let labels: [String: String] = LocaleStore.preferred == "ja-JP"
            ? ["상호": "事業者名", "상호명": "事業者名", "대표자": "代表者", "대표자명": "代表者", "사업자등록번호": "事業者登録番号", "통신판매업 신고번호": "通信販売業届出番号", "사업장 주소": "事業所所在地", "전화": "電話", "대표전화번호": "代表電話番号", "고객지원": "サポート"]
            : LocaleStore.preferred == "es-ES"
            ? ["상호": "Razón social", "상호명": "Razón social", "대표자": "Representante", "대표자명": "Representante", "사업자등록번호": "N.º de registro comercial", "통신판매업 신고번호": "N.º de registro de venta en línea", "사업장 주소": "Dirección comercial", "전화": "Teléfono", "대표전화번호": "Teléfono", "고객지원": "Soporte"]
            : LocaleStore.preferred == "hi-IN"
            ? ["상호": "व्यवसाय का नाम", "상호명": "व्यवसाय का नाम", "대표자": "प्रतिनिधि", "대표자명": "प्रतिनिधि", "사업자등록번호": "व्यवसाय पंजीकरण नंबर", "통신판매업 신고번호": "ऑनलाइन बिक्री पंजीकरण नंबर", "사업장 주소": "व्यवसाय का पता", "전화": "फ़ोन", "대표전화번호": "फ़ोन", "고객지원": "सहायता"]
            : ["상호": "Business name", "상호명": "Business name", "대표자": "Representative", "대표자명": "Representative", "사업자등록번호": "Business registration no.", "통신판매업 신고번호": "Mail-order business registration no.", "사업장 주소": "Business address", "전화": "Phone", "대표전화번호": "Phone", "고객지원": "Support"]
        return source.split(separator: "\n", omittingEmptySubsequences: false).map { line in
            guard let separator = line.firstIndex(of: ":") else { return String(line) }
            let key = line[..<separator].trimmingCharacters(in: .whitespaces)
            return "\(labels[key] ?? key):\(line[line.index(after: separator)...])"
        }.joined(separator: "\n")
    }

    private var version: String {
        let short = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "-"
        let build = Bundle.main.object(forInfoDictionaryKey: "CFBundleVersion") as? String ?? "-"
        return "\(short) (\(build))"
    }

    /// SPM 으로 들어오는 주요 패키지. 새 패키지를 붙이면 여기도 한 줄 더한다.
    private static let licenses: [(name: String, license: String, url: String)] = [
        ("Firebase iOS SDK", "Apache-2.0", "https://github.com/firebase/firebase-ios-sdk"),
        ("Google Sign-In for iOS", "Apache-2.0", "https://github.com/google/GoogleSignIn-iOS"),
        ("Kakao iOS SDK", "Apache-2.0", "https://github.com/kakao/kakao-ios-sdk"),
        ("Alamofire", "MIT", "https://github.com/Alamofire/Alamofire"),
        ("AppAuth for iOS", "Apache-2.0", "https://github.com/openid/AppAuth-iOS"),
        ("Swift Protobuf", "Apache-2.0", "https://github.com/apple/swift-protobuf"),
    ]

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 20) {
                    section("버전") {
                        row("앱 버전", value: version)
                    }

                    section("사업자 정보") {
                        Text(displayedCompanyInfo)
                            .font(.app(13))
                            .foregroundStyle(AppTheme.primaryText)
                            .lineSpacing(5)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding(16)
                            .background(AppTheme.surface, in: RoundedRectangle(cornerRadius: 16))
                            .overlay {
                                RoundedRectangle(cornerRadius: 16).stroke(AppTheme.border, lineWidth: 1)
                            }
                    }

                    section("오픈소스 라이선스") {
                        VStack(spacing: 10) {
                            ForEach(Self.licenses, id: \.name) { item in
                                Button {
                                    if let url = URL(string: item.url) {
                                        UIApplication.shared.open(url)
                                    }
                                } label: {
                                    HStack {
                                        VStack(alignment: .leading, spacing: 3) {
                                            Text(item.name)
                                                .font(.app(14, weight: .semibold))
                                                .foregroundStyle(AppTheme.primaryText)
                                            Text(item.license)
                                                .font(.app(12))
                                                .foregroundStyle(AppTheme.secondaryText)
                                        }
                                        Spacer()
                                        Image(systemName: "arrow.up.right")
                                            .font(.system(size: 12, weight: .semibold))
                                            .foregroundStyle(AppTheme.secondaryText)
                                    }
                                    .padding(.horizontal, 16)
                                    .padding(.vertical, 12)
                                    .background(AppTheme.surface, in: RoundedRectangle(cornerRadius: 16))
                                    .overlay {
                                        RoundedRectangle(cornerRadius: 16).stroke(AppTheme.border, lineWidth: 1)
                                    }
                                }
                                .buttonStyle(.plain)
                            }
                        }
                    }
                }
                .padding(.horizontal, 20)
                .padding(.top, 16)
                .padding(.bottom, 24)
            }
            .background(AppTheme.background)
            .navigationTitle("앱 정보")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("닫기") { dismiss() }
                        .font(.app(14, weight: .semibold))
                        .foregroundStyle(AppTheme.primaryText)
                }
            }
            .task {
                companyInfo = await SystemAPI.config()["company_info"] ?? ""
            }
        }
    }

    private func section(_ title: String, @ViewBuilder content: () -> some View) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(LocalizedStringKey(title))
                .font(.app(12, weight: .semibold))
                .foregroundStyle(AppTheme.secondaryText)
                .padding(.leading, 4)
            content()
        }
    }

    private func row(_ title: String, value: String) -> some View {
        HStack {
            Text(LocalizedStringKey(title))
                .font(.app(14, weight: .semibold))
                .foregroundStyle(AppTheme.primaryText)
            Spacer()
            Text(value)
                .font(.app(14))
                .foregroundStyle(AppTheme.secondaryText)
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 14)
        .background(AppTheme.surface, in: RoundedRectangle(cornerRadius: 16))
        .overlay {
            RoundedRectangle(cornerRadius: 16).stroke(AppTheme.border, lineWidth: 1)
        }
    }
}

#Preview {
    AppInfoView()
}
