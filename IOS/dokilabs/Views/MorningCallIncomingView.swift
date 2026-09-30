import SwiftUI

/// 알림만으로 통화를 만들지 않는다. 회차의 소유권·만료는 수락 API가 최종 확인한다.
struct MorningCallIncomingView: View {
    let notification: MorningCallNotification
    let onClose: (Bool) -> Void
    @State private var character: Character?
    @State private var callID: Int?
    @State private var busy = false
    @State private var errorMessage: String?
    @State private var now = Date()

    var body: some View {
        Group {
            if let character, let callID {
                VideoCallView(character: character, initialCallID: callID, onBack: { onClose(true) })
            } else {
                VStack(spacing: 24) {
                    Image(systemName: "sunrise.fill").font(.system(size: 52)).foregroundStyle(MorningCall.tint)
                    Text(character.map { "\($0.name)의 모닝콜" } ?? "모닝콜").font(.title2.bold())
                    if let errorMessage { Text(errorMessage).multilineTextAlignment(.center) }
                    if notification.expiresAt <= now { Text("모닝콜 수신 시간이 지났어요.") }
                    if busy { ProgressView() }
                    Button("받기") { Task { await accept() } }
                        .buttonStyle(.borderedProminent)
                        .disabled(busy || character == nil || notification.expiresAt <= now)
                    Button("거절") {
                        Task {
                            busy = true
                            do { try await MorningCallAPI.decline(notification.id); onClose(true) }
                            catch { errorMessage = error.localizedDescription }
                            busy = false
                        }
                    }.disabled(busy || notification.expiresAt <= now)
                    Button("닫기") { onClose(false) }.disabled(busy)
                }
                .padding(32)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .background(AppTheme.background)
            }
        }
        .task {
            do {
                let occurrence = try await MorningCallAPI.occurrence(notification.id)
                guard occurrence.character_id == notification.characterID,
                      occurrence.expires_at > Date(), ["pending", "accepted"].contains(occurrence.status) else {
                    errorMessage = "이미 종료되었거나 받을 수 없는 모닝콜이에요."
                    return
                }
                try await MorningCallAPI.acknowledge(notification.id)
                let detail = try await CharacterProfileAPI.fetch(characterID: notification.characterID)
                character = Character(id: String(detail.id), name: detail.name ?? "", handle: detail.handle ?? "", desc: detail.description ?? "", followers: "", posts: detail.galleryCount, online: true, hue: 0.1, callEnabled: detail.callEnabled)
            } catch { errorMessage = error.localizedDescription }
        }
        .task {
            while !Task.isCancelled {
                now = Date()
                do { try await Task.sleep(for: .seconds(1)) } catch { return }
            }
        }
        .interactiveDismissDisabled(busy || callID != nil)
    }
    private func accept() async {
        guard !busy, notification.expiresAt > Date() else { return }
        busy = true
        defer { busy = false }
        do {
            let accepted = try await MorningCallAPI.accept(notification.id)
            guard accepted.status == "active" else {
                errorMessage = "이미 종료된 통화예요."
                return
            }
            callID = accepted.call_id
        }
        catch { errorMessage = error.localizedDescription }
    }
}
