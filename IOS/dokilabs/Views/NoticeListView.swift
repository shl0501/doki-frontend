import SwiftUI

/// 설정 > 공지사항. 목록에서 골라 본문으로 들어간다. 내용은 전부 서버(DB)에서 온다.
struct NoticeListView: View {
    @Environment(\.dismiss) private var dismiss
    @State private var notices: [SystemAPI.Notice] = []
    @State private var isLoaded = false

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 10) {
                    if isLoaded && notices.isEmpty {
                        Text("등록된 공지가 없습니다")
                            .font(.app(14))
                            .foregroundStyle(AppTheme.secondaryText)
                            .padding(.top, 60)
                            .frame(maxWidth: .infinity)
                    }

                    ForEach(notices) { notice in
                        NavigationLink {
                            noticeDetail(notice)
                        } label: {
                            HStack(spacing: 10) {
                                if notice.isPinned {
                                    Image(systemName: "pin.fill")
                                        .font(.system(size: 11, weight: .bold))
                                        .foregroundStyle(AppTheme.accentBlue)
                                }

                                VStack(alignment: .leading, spacing: 4) {
                                    Text(notice.title)
                                        .font(.app(14, weight: .semibold))
                                        .foregroundStyle(AppTheme.primaryText)
                                        .multilineTextAlignment(.leading)
                                    Text(notice.createdAt)
                                        .font(.app(12))
                                        .foregroundStyle(AppTheme.secondaryText)
                                }
                                .frame(maxWidth: .infinity, alignment: .leading)

                                Image(systemName: "chevron.right")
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
                    }
                }
                .padding(.horizontal, 20)
                .padding(.top, 16)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(AppTheme.background)
            .navigationTitle("공지사항")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("닫기") { dismiss() }
                        .font(.app(14, weight: .semibold))
                        .foregroundStyle(AppTheme.primaryText)
                }
            }
            .task {
                notices = await SystemAPI.notices()
                isLoaded = true
            }
        }
    }

    private func noticeDetail(_ notice: SystemAPI.Notice) -> some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 10) {
                Text(notice.title)
                    .font(.app(18, weight: .bold))
                    .foregroundStyle(AppTheme.primaryText)
                Text(notice.createdAt)
                    .font(.app(12))
                    .foregroundStyle(AppTheme.secondaryText)
                Divider()
                    .padding(.vertical, 4)
                Text(notice.body)
                    .font(.app(14))
                    .foregroundStyle(AppTheme.primaryText)
                    .lineSpacing(6)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(20)
        }
        .background(AppTheme.background)
        .navigationTitle("공지사항")
        .navigationBarTitleDisplayMode(.inline)
    }
}

#Preview {
    NoticeListView()
}
