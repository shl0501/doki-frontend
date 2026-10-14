import AudioToolbox
import SwiftUI
import UIKit

/// 알림만으로 통화를 만들지 않는다. 회차의 소유권·만료는 수락 API가 최종 확인한다.
struct MorningCallIncomingView: View {
    @Environment(\.scenePhase) private var scenePhase
    let notification: MorningCallNotification
    let onClose: (Bool) -> Void
    /// 알람에서 이미 '받기'를 눌렀다. 캐릭터를 불러오면 바로 수락한다.
    var answerOnOpen = false
    @State private var character: Character?
    @State private var callID: Int?
    @State private var busy = false
    @State private var errorMessage: String?
    @State private var now = Date()
    @State private var pulse = false
    /// 회원이 고른 배경이 없을 때 깔 캐릭터 프로필 사진.
    @State private var profilePhoto: URL?
    @State private var retry = 0
    /// 사용자가 모닝콜 설정에서 고른 배경. 없으면 기본 어두운 배경.
    @State private var backdrop: UIImage?

    var body: some View {
        Group {
            if let character, let callID {
                VideoCallView(character: character, initialCallID: callID, onBack: { onClose(true) })
            } else {
                // 수신 화면은 배경 + 이름 + 받기·거절뿐이다(디자인 시안 '모닝콜 수신').
                VStack(spacing: 0) {
                    Text("모닝콜")
                        .font(.app(16, weight: .medium))
                        .foregroundStyle(.white.opacity(0.8))
                        .padding(.top, 64)
                    Text(character?.name ?? "")
                        .font(.app(40, weight: .bold))
                        .foregroundStyle(.white)
                        .padding(.top, 10)
                        .opacity(pulse ? 1 : 0.85)
                    if notification.expiresAt <= now {
                        Text(LocaleStore.text("모닝콜 수신 시간이 지났어요."))
                            .font(.app(16))
                            .foregroundStyle(.white.opacity(0.8))
                            .padding(.top, 8)
                    }
                    if let errorMessage {
                        Text(errorMessage)
                            .font(.app(14))
                            .foregroundStyle(.red)
                            .multilineTextAlignment(.center)
                            .padding(.top, 18)
                        if character == nil && notification.expiresAt > now {
                            Button(LocaleStore.text("다시 확인")) { retry += 1 }
                                .foregroundStyle(.white)
                        }
                    }
                    if busy { ProgressView().tint(.white).padding(.top, 18) }
                    Spacer()
                    if notification.expiresAt <= now {
                        Button("닫기") { onClose(false) }
                            .buttonStyle(.borderedProminent)
                            .padding(.bottom, 68)
                    } else {
                        HStack(spacing: 72) {
                            callButton(LocaleStore.text("거절"), symbol: "phone.down.fill", color: .red) {
                                Task {
                                    busy = true
                                    do { try await MorningCallAPI.decline(notification.id); onClose(true) }
                                    catch { errorMessage = error.localizedDescription }
                                    busy = false
                                }
                            }
                            callButton("받기", symbol: "phone.fill", color: .green) {
                                Task { await accept() }
                            }
                        }
                        .disabled(busy || character == nil)
                        .padding(.bottom, 68)
                    }
                }
                .padding(32)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .background {
                    ZStack {
                        Color(red: 0.06, green: 0.08, blue: 0.12)
                        // 회원이 고른 사진, 없으면 캐릭터 프로필 사진을 화면 가득 깐다.
                        if let backdrop {
                            Image(uiImage: backdrop).resizable().scaledToFill()
                        } else if let profilePhoto {
                            CachedAsyncImage(url: profilePhoto) { $0.resizable().scaledToFill() } placeholder: { Color.clear }
                        }
                        // 흰 글자와 버튼이 어떤 사진 위에서도 읽히게 위·아래를 어둡게 깐다.
                        LinearGradient(colors: [.black.opacity(0.6), .black.opacity(0.1), .black.opacity(0.1), .black.opacity(0.7)],
                                       startPoint: .top, endPoint: .bottom)
                    }
                    .ignoresSafeArea()
                }
                .task {
                    backdrop = MorningCallBackground.image(characterID: String(notification.characterID))
                    // 기기 알람이 함께 울리고 있으면 끈다. 여기서부터는 이 화면이 울린다.
                    MorningCallAlarms.stopAlerting(characterID: notification.characterID)
                }
            }
        }
        .task(id: retry) {
            errorMessage = nil
            do {
                let occurrence = try await MorningCallAPI.occurrence(notification.id)
                guard occurrence.character_id == notification.characterID,
                      occurrence.expires_at > Date(), ["pending", "accepted"].contains(occurrence.status) else {
                    errorMessage = LocaleStore.text("이미 종료되었거나 받을 수 없는 모닝콜이에요.")
                    return
                }
                try await MorningCallAPI.acknowledge(notification.id)
                let detail = try await CharacterProfileAPI.fetch(characterID: notification.characterID)
                profilePhoto = detail.profilePhotoURL.flatMap(URL.init(string:))
                character = Character(id: String(detail.id), name: detail.name ?? "", handle: detail.handle ?? "", desc: detail.description ?? "", followers: "", posts: detail.galleryCount, online: true, hue: 0.1, callEnabled: detail.callEnabled)
                if answerOnOpen { await accept() }
            } catch { errorMessage = error.localizedDescription }
        }
        .task {
            while !Task.isCancelled {
                now = Date()
                do { try await Task.sleep(for: .seconds(1)) } catch { return }
            }
        }
        .task(id: scenePhase) {
            guard scenePhase == .active else { return }
            withAnimation(.easeInOut(duration: 1.1).repeatForever(autoreverses: true)) { pulse = true }
            // 받거나 거절하거나 만료될 때까지 계속 진동한다. 햅틱(탭틱)은 손에 쥐어야 느껴질
            // 만큼 약해서, 실제 진동 모터를 쓰는 시스템 진동을 짧은 간격으로 되풀이한다.
            // 앱이 백그라운드로 가면 iOS 가 이 루프를 멈춘다 — 그때는 푸시 알림 한 번만 울린다.
            while !Task.isCancelled && callID == nil && notification.expiresAt > Date() {
                if !busy { AudioServicesPlaySystemSound(kSystemSoundID_Vibrate) }
                do { try await Task.sleep(for: MorningCallIncomingView.vibrationInterval) } catch { return }
            }
        }
        .interactiveDismissDisabled(true)
    }

    /// 시스템 진동 한 번이 약 0.4초라 1.2초 간격이면 '지잉—지잉' 하고 끊김 없이 울린다.
    static let vibrationInterval: Duration = .milliseconds(1200)

    private func callButton(_ title: String, symbol: String, color: Color, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            VStack(spacing: 10) {
                Image(systemName: symbol)
                    .font(.system(size: 27, weight: .semibold))
                    .frame(width: 72, height: 72)
                    .background(color, in: Circle())
                Text(title).font(.app(15, weight: .semibold))
            }
            .foregroundStyle(.white)
        }
        .buttonStyle(.plain)
    }
    private func accept() async {
        guard !busy, notification.expiresAt > Date() else { return }
        busy = true
        defer { busy = false }
        do {
            let accepted = try await MorningCallAPI.accept(notification.id)
            guard accepted.status == "active" else {
                errorMessage = LocaleStore.text("이미 종료된 통화예요.")
                return
            }
            callID = accepted.call_id
        }
        catch { errorMessage = error.localizedDescription }
    }
}
