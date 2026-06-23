import SwiftUI

struct VideoCallView: View {
    let character: Character
    let onBack: () -> Void

    @State private var input = ""
    @State private var muted = false
    @State private var showChatLog = true

    var body: some View {
        ZStack {
            LoopingVideoPlayerView(resourceName: AppMedia.callVideo, isMuted: false)
                .ignoresSafeArea()

            LinearGradient(
                colors: [
                    .black.opacity(0.45),
                    .clear,
                    .clear,
                    .black.opacity(0.65),
                    .black.opacity(0.9),
                ],
                startPoint: .top,
                endPoint: .bottom
            )
            .ignoresSafeArea()

            VStack(spacing: 0) {
                headerBar
                    .padding(.horizontal, 16)
                    .padding(.top, 8)
                    .padding(.bottom, 12)

                Spacer()

                if showChatLog {
                    chatLogSection
                        .transition(.move(edge: .bottom).combined(with: .opacity))
                }

                inputBar
                    .padding(.horizontal, 16)
                    .padding(.bottom, 12)

                controlBar
                    .padding(.bottom, 28)
            }
        }
        .background(.black)
        .animation(.easeInOut(duration: 0.2), value: showChatLog)
    }

    private var headerBar: some View {
        HStack {
            Button(action: onBack) {
                Image(systemName: "chevron.left")
                    .font(.system(size: 16, weight: .semibold))
                    .foregroundStyle(.white)
                    .frame(width: 40, height: 40)
                    .background(.white.opacity(0.18), in: Circle())
            }
            .buttonStyle(.plain)

            Spacer()

            Button {
                showChatLog.toggle()
            } label: {
                Image(systemName: showChatLog ? "captions.bubble.fill" : "captions.bubble")
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundStyle(.white)
                    .frame(width: 40, height: 40)
                    .background(.white.opacity(0.18), in: Circle())
            }
            .buttonStyle(.plain)
        }
        .overlay {
            VStack(spacing: 2) {
                Text(character.name)
                    .font(.app(17, weight: .bold))
                    .foregroundStyle(.white)
                Text("@\(character.handle)")
                    .font(.app(11))
                    .foregroundStyle(.white.opacity(0.65))
            }
        }
    }

    private var chatLogSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            ForEach(SampleData.videoMessages, id: \.self) { message in
                Text(message)
                    .font(.app(14, weight: .medium))
                    .foregroundStyle(.white)
                    .padding(.horizontal, 14)
                    .padding(.vertical, 10)
                    .background(.black.opacity(0.35), in: RoundedRectangle(cornerRadius: 14))
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 16)
        .padding(.bottom, 12)
    }

    private var inputBar: some View {
        HStack(spacing: 10) {
            TextField("메시지 입력...", text: $input)
                .font(.app(14))
                .foregroundStyle(.white)
                .padding(.horizontal, 16)
                .frame(height: 44)
                .background(.white.opacity(0.15), in: Capsule())
                .overlay { Capsule().stroke(.white.opacity(0.2), lineWidth: 1) }

            Button(action: sendMessage) {
                Image(systemName: "arrow.up")
                    .font(.system(size: 14, weight: .bold))
                    .foregroundStyle(.white)
                    .frame(width: 44, height: 44)
                    .background(canSend ? AppTheme.accentBlue : .white.opacity(0.2), in: Circle())
            }
            .buttonStyle(.plain)
            .disabled(!canSend)
        }
    }

    private var controlBar: some View {
        HStack(spacing: 36) {
            controlButton(
                systemName: muted ? "mic.slash.fill" : "mic.fill",
                action: { muted.toggle() }
            )

            Button(action: onBack) {
                Image(systemName: "phone.down.fill")
                    .font(.system(size: 24, weight: .semibold))
                    .foregroundStyle(.white)
                    .frame(width: 64, height: 64)
                    .background(AppTheme.hangUpRed, in: Circle())
                    .shadow(color: .black.opacity(0.25), radius: 8, y: 4)
            }
            .buttonStyle(.plain)

            controlButton(systemName: "video.fill", action: {})
        }
    }

    private var canSend: Bool {
        !input.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    private func sendMessage() {
        input = ""
    }

    private func controlButton(systemName: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: systemName)
                .font(.system(size: 20, weight: .semibold))
                .foregroundStyle(.white)
                .frame(width: 56, height: 56)
                .background(.white.opacity(0.15), in: Circle())
                .overlay { Circle().stroke(.white.opacity(0.25), lineWidth: 1) }
        }
        .buttonStyle(.plain)
    }
}
