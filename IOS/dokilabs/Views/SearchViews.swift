import SwiftUI

struct SearchView: View {
    let onBack: () -> Void
    let onResults: (String) -> Void

    @State private var query = ""
    @State private var recents = UserDefaults.standard.stringArray(forKey: "dokilabs.recentSearches") ?? []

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

                    TextField(LocaleStore.text("캐릭터 이름, 세계관, 키워드"), text: $query)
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
                            HStack {
                                Button { submit(term) } label: {
                                    Text(term)
                                        .font(.app(14))
                                        .foregroundStyle(AppTheme.primaryText)
                                        .frame(maxWidth: .infinity, alignment: .leading)
                                }
                                .buttonStyle(.plain)
                                Button {
                                    recents.removeAll { $0 == term }
                                    UserDefaults.standard.set(recents, forKey: "dokilabs.recentSearches")
                                } label: {
                                    Image(systemName: "xmark")
                                        .font(.system(size: 11, weight: .bold))
                                        .foregroundStyle(AppTheme.secondaryText)
                                        .frame(width: 32, height: 44)
                                }
                                .buttonStyle(.plain)
                            }
                            .padding(.horizontal, 16)
                            .frame(height: 52)
                            .background(AppTheme.surface, in: RoundedRectangle(cornerRadius: 14))
                            .overlay {
                                RoundedRectangle(cornerRadius: 14).stroke(AppTheme.border, lineWidth: 1)
                            }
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
        UserDefaults.standard.set(recents, forKey: "dokilabs.recentSearches")
        onResults(trimmed)
    }
}

struct SearchResultsView: View {
    let query: String
    let onBack: () -> Void
    let onProfile: (Character) -> Void

    @State private var results: [SearchCharacter] = []
    @State private var isLoading = true
    @State private var failed = false

    private struct SearchCharacter: Decodable, Identifiable {
        let id: Int
        let name: String?
        let handle: String?
        let description: String?
        let profilePhotoURL: String?

        enum CodingKeys: String, CodingKey {
            case id, name, handle, description
            case profilePhotoURL = "profile_photo_url"
        }

        var asCharacter: Character {
            Character(
                id: String(id), name: name ?? "", handle: handle ?? "", desc: description ?? "",
                followers: "", posts: 0, online: false, hue: Double(id % 10) / 10
            )
        }
    }

    private struct SearchResponse: Decodable {
        let characters: [SearchCharacter]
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
                if isLoading {
                    ProgressView().padding(.top, 60)
                } else if failed {
                    VStack(spacing: 12) {
                        Text("연결을 확인하고 다시 시도해 주세요.")
                        Button("다시 시도") { Task { await load() } }
                    }
                    .padding(.top, 60)
                } else if results.isEmpty {
                    Text("검색 결과가 없어요")
                        .foregroundStyle(AppTheme.secondaryText)
                        .padding(.top, 60)
                } else {
                    LazyVStack(spacing: 10) {
                        ForEach(results) { character in
                            Button { onProfile(character.asCharacter) } label: {
                                HStack(spacing: 12) {
                                    AsyncImage(url: character.profilePhotoURL.flatMap(URL.init(string:))) { image in
                                        image.resizable().scaledToFill()
                                    } placeholder: {
                                        CharacterArtwork(character: character.asCharacter, isCircle: true)
                                    }
                                    .frame(width: 40, height: 40)
                                    .clipShape(Circle())

                                    VStack(alignment: .leading, spacing: 2) {
                                        Text(character.name ?? "")
                                            .font(.app(13, weight: .semibold))
                                            .foregroundStyle(AppTheme.primaryText)
                                        Text(character.description ?? "")
                                            .font(.app(12))
                                            .foregroundStyle(AppTheme.secondaryText)
                                            .lineLimit(1)
                                    }

                                    Spacer()

                                    Text("캐릭터 정보")
                                        .font(.app(12, weight: .semibold))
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
                            .buttonStyle(.plain)
                        }
                    }
                    .padding(16)
                }
            }
        }
        .background(AppTheme.background)
        .task(id: "\(query)|\(LocaleStore.preferred)") { await load() }
    }

    private func load() async {
        isLoading = true
        defer { isLoading = false }
        do {
            await GuestSession.ensure()
            var components = URLComponents(
                url: AppConfig.apiBaseURL.appending(path: "/api/v1/characters/search"),
                resolvingAgainstBaseURL: false
            )
            components?.queryItems = [
                URLQueryItem(name: "q", value: query),
                URLQueryItem(name: "locale", value: LocaleStore.contentLocale(for: LocaleStore.preferred) ?? "ko")
            ]
            guard let url = components?.url else { throw URLError(.badURL) }
            var request = URLRequest(url: url)
            request.timeoutInterval = 15
            if let token = TokenStore.accessToken {
                request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
            }
            let (data, response) = try await URLSession.shared.data(for: request)
            guard let http = response as? HTTPURLResponse,
                  (200..<300).contains(http.statusCode) else { throw URLError(.badServerResponse) }
            results = try JSONDecoder().decode(SearchResponse.self, from: data).characters
            failed = false
        } catch is CancellationError {
            return
        } catch {
            results = []
            failed = true
        }
    }
}
