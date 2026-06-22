import SwiftUI

struct SearchView: View {
    let onBack: () -> Void
    let onResults: (String) -> Void

    @State private var query = ""
    @State private var recents = SampleData.initialRecents

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 12) {
                Button(action: onBack) {
                    Image(systemName: "chevron.left")
                        .font(.system(size: 18, weight: .semibold))
                        .foregroundStyle(AppTheme.primaryText)
                        .frame(width: 32, height: 32)
                }
                .buttonStyle(.plain)

                HStack(spacing: 10) {
                    Image(systemName: "magnifyingglass")
                        .font(.system(size: 15))
                        .foregroundStyle(AppTheme.secondaryText)

                    TextField("캐릭터 이름, 세계관, 키워드", text: $query)
                        .font(.app(13))
                        .submitLabel(.search)
                        .onSubmit { submit(query) }

                    if !query.isEmpty {
                        Button { query = "" } label: {
                            Image(systemName: "xmark")
                                .font(.system(size: 12, weight: .bold))
                                .foregroundStyle(AppTheme.secondaryText)
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(.horizontal, 16)
                .frame(height: 44)
                .background(AppTheme.mutedFill, in: Capsule())
                .overlay {
                    Capsule().stroke(AppTheme.border, lineWidth: 1)
                }
            }
            .padding(.horizontal, 16)
            .padding(.top, 8)
            .padding(.bottom, 12)

            ScrollView {
                VStack(alignment: .leading, spacing: 12) {
                    if !recents.isEmpty {
                        Text("최근검색어")
                            .font(.app(14, weight: .bold))
                            .foregroundStyle(AppTheme.primaryText)
                            .padding(.bottom, 4)

                        ForEach(recents, id: \.self) { term in
                            Button {
                                submit(term)
                            } label: {
                                HStack {
                                    Text(term)
                                        .font(.app(14))
                                        .foregroundStyle(AppTheme.primaryText)
                                    Spacer()
                                    Button {
                                        recents.removeAll { $0 == term }
                                    } label: {
                                        Image(systemName: "xmark")
                                            .font(.system(size: 11, weight: .bold))
                                            .foregroundStyle(AppTheme.secondaryText)
                                    }
                                    .buttonStyle(.plain)
                                }
                                .padding(.horizontal, 16)
                                .frame(height: 52)
                                .background(AppTheme.surface, in: RoundedRectangle(cornerRadius: 14))
                                .overlay {
                                    RoundedRectangle(cornerRadius: 14)
                                        .stroke(AppTheme.border, lineWidth: 1)
                                }
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }
                .padding(.horizontal, 20)
                .padding(.top, 8)
            }
        }
        .background(AppTheme.surface)
    }

    private func submit(_ term: String) {
        let trimmed = term.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        recents = [trimmed] + recents.filter { $0 != trimmed }
        recents = Array(recents.prefix(10))
        onResults(trimmed)
    }
}

struct SearchResultsView: View {
    let query: String
    let onBack: () -> Void

    private var results: [Character] {
        let filtered = SampleData.characters.filter {
            $0.name.localizedCaseInsensitiveContains(query)
        }
        return filtered.isEmpty ? SampleData.characters : filtered
    }

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 12) {
                Button(action: onBack) {
                    Image(systemName: "chevron.left")
                        .font(.system(size: 18, weight: .semibold))
                        .foregroundStyle(AppTheme.primaryText)
                        .frame(width: 32, height: 32)
                }
                .buttonStyle(.plain)

                HStack(spacing: 10) {
                    Image(systemName: "magnifyingglass")
                        .foregroundStyle(AppTheme.secondaryText)
                    Text(query)
                        .font(.app(13))
                        .foregroundStyle(AppTheme.secondaryText)
                        .frame(maxWidth: .infinity, alignment: .leading)
                    Button(action: onBack) {
                        Image(systemName: "xmark")
                            .font(.system(size: 12, weight: .bold))
                            .foregroundStyle(AppTheme.secondaryText)
                    }
                    .buttonStyle(.plain)
                }
                .padding(.horizontal, 16)
                .frame(height: 44)
                .background(AppTheme.mutedFill, in: Capsule())
                .overlay { Capsule().stroke(AppTheme.border, lineWidth: 1) }
            }
            .padding(.horizontal, 16)
            .padding(.top, 8)
            .padding(.bottom, 12)
            .background(AppTheme.surface)
            .overlay(alignment: .bottom) {
                Rectangle().fill(AppTheme.border).frame(height: 1)
            }

            ScrollView {
                LazyVStack(spacing: 10) {
                    ForEach(results) { character in
                        HStack(spacing: 12) {
                            CharacterArtwork(character: character, isCircle: true)
                                .frame(width: 40, height: 40)

                            VStack(alignment: .leading, spacing: 2) {
                                Text(character.name)
                                    .font(.app(13, weight: .semibold))
                                    .foregroundStyle(AppTheme.primaryText)
                                Text(character.desc)
                                    .font(.app(11))
                                    .foregroundStyle(AppTheme.secondaryText)
                                    .lineLimit(1)
                            }

                            Spacer()

                            Text("캐릭터 정보")
                                .font(.app(11, weight: .semibold))
                                .foregroundStyle(.white)
                                .padding(.horizontal, 12)
                                .frame(height: 30)
                                .background(AppTheme.primaryText, in: Capsule())
                        }
                        .padding(.horizontal, 16)
                        .frame(height: 70)
                        .background(AppTheme.surface, in: RoundedRectangle(cornerRadius: 16))
                        .overlay {
                            RoundedRectangle(cornerRadius: 16).stroke(AppTheme.border, lineWidth: 1)
                        }
                    }
                }
                .padding(16)
            }
        }
        .background(AppTheme.background)
    }
}
