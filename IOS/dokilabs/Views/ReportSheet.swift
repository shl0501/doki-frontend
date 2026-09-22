import SwiftUI

/// 공용 신고 시트. 대화 메시지·쇼츠·갤러리·캐릭터 어디서든 이 하나를 띄운다.
struct ReportSheet: View {
    let target: ModerationAPI.ReportTarget
    let targetID: Int
    /// 대화 메시지 신고일 때 원문. 이력이 지워져도 서버에서 검토할 수 있게 같이 보낸다.
    var snapshot: String? = nil

    @Environment(\.dismiss) private var dismiss
    @State private var selectedReason: String?
    @State private var detail = ""
    @State private var isSubmitting = false
    @State private var showsDone = false
    @State private var showsError = false

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 10) {
                    Text("신고 사유를 선택해 주세요")
                        .font(.app(13, weight: .semibold))
                        .foregroundStyle(AppTheme.secondaryText)
                        .padding(.leading, 4)

                    ForEach(ModerationAPI.ReportReason.all) { reason in
                        reasonRow(reason)
                    }

                    TextField("상세 내용 (선택)", text: $detail, axis: .vertical)
                        .font(.app(14))
                        .lineLimit(3...6)
                        .padding(14)
                        .background(AppTheme.surface, in: RoundedRectangle(cornerRadius: 16))
                        .overlay {
                            RoundedRectangle(cornerRadius: 16).stroke(AppTheme.border, lineWidth: 1)
                        }
                        .padding(.top, 6)

                    Text("접수된 신고는 24시간 이내에 검토되며, 정책 위반이 확인되면 해당 콘텐츠에 조치합니다.")
                        .font(.app(12))
                        .foregroundStyle(AppTheme.secondaryText)
                        .padding(.horizontal, 4)
                        .padding(.top, 4)
                }
                .padding(.horizontal, 20)
                .padding(.top, 16)
            }
            .background(AppTheme.background)
            .navigationTitle("신고하기")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button("닫기") { dismiss() }
                        .font(.app(14, weight: .semibold))
                        .foregroundStyle(AppTheme.primaryText)
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Button("제출") { Task { await submit() } }
                        .font(.app(14, weight: .bold))
                        .foregroundStyle(selectedReason == nil ? AppTheme.secondaryText : AppTheme.accentBlue)
                        .disabled(selectedReason == nil || isSubmitting)
                }
            }
            .alert("신고가 접수되었습니다", isPresented: $showsDone) {
                Button("확인") { dismiss() }
            } message: {
                Text("24시간 이내에 검토 후 조치하겠습니다.")
            }
            .alert("신고 접수에 실패했습니다", isPresented: $showsError) {
                Button("확인", role: .cancel) {}
            } message: {
                Text("잠시 후 다시 시도해 주세요.")
            }
        }
        .presentationDetents([.medium, .large])
    }

    private func reasonRow(_ reason: ModerationAPI.ReportReason) -> some View {
        Button {
            selectedReason = reason.id
        } label: {
            HStack {
                Text(LocalizedStringKey(reason.title))
                    .font(.app(14, weight: .semibold))
                    .foregroundStyle(AppTheme.primaryText)
                Spacer()
                Image(systemName: selectedReason == reason.id ? "checkmark.circle.fill" : "circle")
                    .font(.system(size: 18))
                    .foregroundStyle(selectedReason == reason.id ? AppTheme.accentBlue : AppTheme.border)
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 13)
            .background(AppTheme.surface, in: RoundedRectangle(cornerRadius: 16))
            .overlay {
                RoundedRectangle(cornerRadius: 16)
                    .stroke(selectedReason == reason.id ? AppTheme.accentBlue : AppTheme.border, lineWidth: 1)
            }
        }
        .buttonStyle(.plain)
    }

    private func submit() async {
        guard let selectedReason else { return }
        isSubmitting = true
        defer { isSubmitting = false }
        let ok = await ModerationAPI.report(
            target: target,
            targetID: targetID,
            reason: selectedReason,
            detail: detail,
            snapshot: snapshot
        )
        if ok { showsDone = true } else { showsError = true }
    }
}

#Preview {
    ReportSheet(target: .shorts, targetID: 1)
}
