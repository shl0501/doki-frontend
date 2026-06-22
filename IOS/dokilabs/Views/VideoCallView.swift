import SwiftUI

struct VideoCallView: View {
    let character: Character
    let onBack: () -> Void

    @State private var input = ""
    @State private var muted = false

    var body: some View {
        ZStack {
            CharacterArtwork(character: character)
                .ignoresSafeArea()

            LinearGradient(
                colors: [
                    .black.opacity(0.35),
                    .clear,
                    .clear,
                    .black.opacity(0.7),
                    .black.opacity(0.85),
                ],
                startPoint: .top,
                endPoint: .bottom
            )
            .ignoresSafeArea()

            VStack {
                HStack {
                    Button(action: onBack) {
                        Label("뒤로가기", systemImage: "chevron.left")
                            .font(.app(13, weight: .semibold))
                            .foregroundStyle(.white.opacity(0.9))
                    }
                    .buttonStyle(.plain)

                    Spacer()

                    VStack(spacing: 2) {
                        Text(character.name)
                            .font(.app(16, weight: .bold))
                            .foregroundStyle(.white)
                        Text("@\(character.handle)")
                            .font(.app(11))
                            .foregroundStyle(.white.opacity(0.6))
                    }

                    Spacer()
                    Color.clear.frame(width: 64)
                }
                .padding(.horizontal, 20)
                .padding(.top, 8)

                Spacer()

                VStack(alignment: .leading, spacing: 8) {
                    ForEach(SampleData.videoMessages, id: \.self) { message in
                        Text(message)
                            .font(.app(14, weight: .medium))
                            .foregroundStyle(.white)
                            .shadow(color: .black.opacity(0.8), radius: 4, y: 1)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, 20)
                .padding(.bottom, 16)

                HStack {
                    TextField("메시지 입력...", text: $input)
                        .font(.app(13))
                        .foregroundStyle(.white)
                        .padding(.horizontal, 16)
                        .frame(height: 44)
                        .background(.white.opacity(0.15), in: Capsule())
                        .overlay { Capsule().stroke(.white.opacity(0.25), lineWidth: 1) }
                }
                .padding(.horizontal, 20)
                .padding(.bottom, 24)

                HStack(spacing: 32) {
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
                .padding(.bottom, 32)
            }
        }
        .background(.black)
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
