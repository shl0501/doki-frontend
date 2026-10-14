import SwiftUI

/// 설정 > 차단 목록. 차단한 캐릭터를 보고 해제한다.
struct BlockedListView: View {
    @Environment(\.dismiss) private var dismiss
    @State private var blocks: [ModerationAPI.BlockedCharacter] = []
    @State private var isLoaded = false

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 10) {
                    if isLoaded && blocks.isEmpty {
                        Text("차단한 캐릭터가 없습니다")
                            .font(.app(14))
                            .foregroundStyle(AppTheme.secondaryText)
                            .padding(.top, 60)
                            .frame(maxWidth: .infinity)
                    }

                    ForEach(blocks) { block in
                        HStack {
                            Text(block.name ?? LocaleStore.text("캐릭터 {n}").replacingOccurrences(of: "{n}", with: "\(block.characterID)"))
                                .font(.app(14, weight: .semibold))
                                .foregroundStyle(AppTheme.primaryText)

                            Spacer()

                            Button {
                                Task { await unblock(block) }
                            } label: {
                                Text("차단 해제")
                                    .font(.app(13, weight: .semibold))
                                    .foregroundStyle(AppTheme.accentBlue)
                                    .padding(.horizontal, 12)
                                    .frame(height: 30)
                                    .background(AppTheme.mutedFill, in: Capsule())
                            }
                            .buttonStyle(.plain)
                        }
                        .padding(.horizontal, 16)
                        .padding(.vertical, 13)
                        .background(AppTheme.surface, in: RoundedRectangle(cornerRadius: 16))
                        .overlay {
                            RoundedRectangle(cornerRadius: 16).stroke(AppTheme.border, lineWidth: 1)
                        }
                    }
                }
                .padding(.horizontal, 20)
                .padding(.top, 16)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(AppTheme.background)
            .navigationTitle("차단 목록")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("닫기") { dismiss() }
                        .font(.app(14, weight: .semibold))
                        .foregroundStyle(AppTheme.primaryText)
                }
            }
            .task {
                blocks = await ModerationAPI.blockedCharacters()
                isLoaded = true
            }
        }
    }

    private func unblock(_ block: ModerationAPI.BlockedCharacter) async {
        // 화면을 먼저 바꾸고 서버에 보낸다. 실패하면 되돌린다.
        let removed = blocks
        blocks.removeAll { $0.characterID == block.characterID }
        if await ModerationAPI.unblock(characterID: block.characterID) == false {
            blocks = removed
        }
    }
}

#Preview {
    BlockedListView()
}
