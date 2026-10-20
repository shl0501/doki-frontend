import SwiftUI

/// 신규 가입(또는 동의 기록이 없는 계정) 직후, 앱 진입 전에 뜨는 약관 동의 화면.
struct TermsConsentView: View {
    @Environment(AuthManager.self) private var authManager
    @State private var checkedIds: Set<String> = []
    @State private var presentedDocument: TermsDocument?
    @State private var isSubmitting = false
    @State private var showsSaveError = false
    @State private var termsCache = TermsCache.shared
    /// 서버 약관을 끝내 못 받았다. 사람이 직접 다시 시도할 수 있게 연다.
    @State private var loadFailed = false
    @State private var isRetrying = false

    private var requiredIds: Set<String> {
        Set(ConsentItem.all.filter(\.isRequired).map(\.id))
    }

    private var allChecked: Bool {
        checkedIds.count == ConsentItem.all.count
    }

    private var documentsReady: Bool { termsCache.requiredDocumentsReady }

    private var canContinue: Bool {
        documentsReady && requiredIds.isSubset(of: checkedIds)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            title
                .padding(.top, 32)
                .padding(.bottom, 28)

            agreeAllRow
                .padding(.bottom, 14)

            VStack(spacing: 2) {
                ForEach(ConsentItem.all) { item in
                    itemRow(item)
                }
            }

            Spacer()

            continueButton
                .padding(.bottom, 12)
        }
        .padding(.horizontal, 24)
        .background(AppTheme.background)
        .sheet(item: $presentedDocument) { document in
            TermsDocumentView(document: document)
        }
        .alert(LocaleStore.text("동의를 저장하지 못했어요"), isPresented: $showsSaveError) {
            Button("확인", role: .cancel) {}
        } message: {
            Text("네트워크 연결을 확인하고 다시 시도해 주세요.")
        }
        .task { await loadTerms() }
    }

    // MARK: - Sections

    private var title: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("서비스 이용을 위해\n약관에 동의해 주세요")
                .font(.app(24, weight: .bold))
                .foregroundStyle(AppTheme.primaryText)
                .lineSpacing(4)

            if documentsReady {
                Text("필수 항목에 동의해야 서비스를 시작할 수 있어요")
                    .font(.app(14))
                    .foregroundStyle(AppTheme.secondaryText)
            } else if loadFailed {
                // 약관 본문은 서버에만 있다. 못 받았으면 동의를 받을 수 없으므로
                // 여기서 막다른 길이 되지 않게 다시 시도할 손잡이를 준다.
                HStack(spacing: 10) {
                    Text("약관을 불러오지 못했어요")
                        .font(.app(14))
                        .foregroundStyle(AppTheme.secondaryText)

                    Button(isRetrying ? "불러오는 중…" : "다시 시도") {
                        Task {
                            isRetrying = true
                            loadFailed = false
                            await loadTerms()
                            isRetrying = false
                        }
                    }
                    .font(.app(14, weight: .semibold))
                    .foregroundStyle(AppTheme.accentBlue)
                    .disabled(isRetrying)
                }
            } else {
                Text("최신 약관을 불러오는 중이에요")
                    .font(.app(14))
                    .foregroundStyle(AppTheme.secondaryText)
            }

            Text(LocaleStore.text("AI 캐릭터의 대화·음성·이미지·영상은 생성형 AI로 만들어질 수 있어요"))
                .font(.app(12))
                .foregroundStyle(AppTheme.secondaryText)
        }
    }

    private var agreeAllRow: some View {
        Button {
            if allChecked {
                checkedIds = []
            } else {
                checkedIds = Set(ConsentItem.all.map(\.id))
            }
        } label: {
            HStack(spacing: 12) {
                checkmark(isOn: allChecked)

                Text("전체 동의")
                    .font(.app(16, weight: .bold))
                    .foregroundStyle(AppTheme.primaryText)

                Spacer()
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 16)
            .background(AppTheme.surface, in: RoundedRectangle(cornerRadius: 16))
            .overlay {
                RoundedRectangle(cornerRadius: 16).stroke(AppTheme.border, lineWidth: 1)
            }
        }
        .buttonStyle(.plain)
    }

    private func itemRow(_ item: ConsentItem) -> some View {
        HStack(spacing: 12) {
            Button {
                if checkedIds.contains(item.id) {
                    checkedIds.remove(item.id)
                } else {
                    checkedIds.insert(item.id)
                }
            } label: {
                HStack(spacing: 12) {
                    checkmark(isOn: checkedIds.contains(item.id))

                    Text(LocalizedStringKey(item.title))
                        .font(.app(14))
                        .foregroundStyle(AppTheme.primaryText)

                    Text(LocalizedStringKey(item.isRequired ? "(필수)" : "(선택)"))
                        .font(.app(13))
                        .foregroundStyle(item.isRequired ? AppTheme.accentBlue : AppTheme.secondaryText)

                    Spacer()
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)

            if let document = item.document {
                Button {
                    presentedDocument = document
                } label: {
                    // 글자는 작게 두고 누르는 영역만 44pt 로 키운다(HIG 최소 터치 크기).
                    Text("보기")
                        .font(.app(13))
                        .foregroundStyle(AppTheme.secondaryText)
                        .underline()
                        .frame(minWidth: 44, minHeight: 44)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 12)
    }

    private var continueButton: some View {
        Button {
            Task {
                isSubmitting = true
                let saved = await authManager.completeTermsConsent(
                    marketingOptIn: checkedIds.contains("marketing")
                )
                isSubmitting = false
                // 세션이 만료돼 로그아웃됐으면 로그인 화면이 이유를 알린다.
                showsSaveError = !saved && authManager.isAuthenticated
            }
        } label: {
            Text(LocalizedStringKey(isSubmitting ? "저장 중…" : "동의하고 시작하기"))
                .font(.app(16, weight: .bold))
                .foregroundStyle(.white)
                .frame(maxWidth: .infinity)
                .frame(height: 54)
                .background(
                    canContinue ? AppTheme.accentBlue : AppTheme.secondaryText.opacity(0.4),
                    in: Capsule()
                )
        }
        .buttonStyle(.plain)
        .disabled(!canContinue || isSubmitting)
        .animation(.easeInOut(duration: 0.15), value: canContinue)
    }

    /// 이 화면이 뜬 동안 약관을 직접 받아 온다.
    ///
    /// 앱 시작 시 한 번 도는 조회에만 기대면, 그 한 번이 서버보다 빨랐을 때
    /// 되돌릴 방법이 없다 — 버튼이 영원히 회색으로 남고 앱을 지우기 전에는
    /// 빠져나갈 수 없다. 여기서 짧게 세 번 더 두드려 보고, 그래도 안 되면
    /// 사람이 누를 수 있는 '다시 시도'를 띄운다. 약관 본문은 서버에만 있으므로
    /// 못 받은 채로 동의를 받지는 않는다.
    private func loadTerms() async {
        guard !termsCache.requiredDocumentsReady else { return }
        for attempt in 0..<3 {
            if await termsCache.refresh() { return }
            try? await Task.sleep(for: .seconds(1 << attempt))
        }
        loadFailed = true
    }

    private func checkmark(isOn: Bool) -> some View {
        Image(systemName: "checkmark")
            .font(.system(size: 12, weight: .bold))
            .foregroundStyle(isOn ? .white : AppTheme.secondaryText.opacity(0.6))
            .frame(width: 24, height: 24)
            .background(
                isOn ? AppTheme.accentBlue : AppTheme.mutedFill,
                in: Circle()
            )
            .overlay {
                Circle().stroke(isOn ? .clear : AppTheme.border, lineWidth: 1)
            }
    }
}

/// 약관 본문. 시트(TermsDocumentView)와 설정의 내비게이션 푸시가 같이 쓴다.
struct TermsDocumentContent: View {
    let document: TermsDocument
    // 서버에서 받은 본문이 우선이고, 아직 없으면 번들 폴백이 보인다.
    @State private var cache = TermsCache.shared

    var body: some View {
        ScrollView {
            Text(cache.body(for: document))
                .font(.app(14))
                .foregroundStyle(AppTheme.primaryText)
                .lineSpacing(6)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(20)
        }
        .background(AppTheme.background)
        .navigationTitle(LocalizedStringKey(document.title))
        .navigationBarTitleDisplayMode(.inline)
    }
}

/// 약관 본문을 시트로 여는 래퍼. 동의 화면의 "보기"와 로그인 화면 링크가 쓴다.
struct TermsDocumentView: View {
    let document: TermsDocument
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            TermsDocumentContent(document: document)
                .toolbar {
                    ToolbarItem(placement: .topBarTrailing) {
                        Button("닫기") { dismiss() }
                            .font(.app(14, weight: .semibold))
                            .foregroundStyle(AppTheme.primaryText)
                    }
                }
        }
    }
}

/// 설정 > 약관 및 정책. 문서 목록에서 골라 본문으로 들어간다.
struct TermsPolicyListView: View {
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 10) {
                    ForEach(TermsDocument.allCases) { document in
                        NavigationLink {
                            TermsDocumentContent(document: document)
                        } label: {
                            HStack {
                                Text(LocalizedStringKey(document.title))
                                    .font(.app(14, weight: .semibold))
                                    .foregroundStyle(AppTheme.primaryText)

                                Spacer()

                                Image(systemName: "chevron.right")
                                    .font(.system(size: 12, weight: .semibold))
                                    .foregroundStyle(AppTheme.secondaryText)
                            }
                            .padding(.horizontal, 16)
                            .padding(.vertical, 16)
                            .background(AppTheme.surface, in: RoundedRectangle(cornerRadius: 16))
                            .overlay {
                                RoundedRectangle(cornerRadius: 16).stroke(AppTheme.border, lineWidth: 1)
                            }
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(.horizontal, 20)
                .padding(.top, 16)
            }
            .background(AppTheme.background)
            .navigationTitle("약관 및 정책")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("닫기") { dismiss() }
                        .font(.app(14, weight: .semibold))
                        .foregroundStyle(AppTheme.primaryText)
                }
            }
        }
    }
}

#Preview {
    TermsConsentView()
        .environment(AuthManager())
}
