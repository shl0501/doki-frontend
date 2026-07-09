import SwiftUI

struct ExploreView: View {
    let onProfile: (Character) -> Void
    let onChat: (Character) -> Void
    let onVideoCall: (Character) -> Void
    let onBack: () -> Void

    var body: some View {
        ZStack(alignment: .topLeading) {
            SwipeView(
                onProfile: onProfile,
                onChat: onChat,
                onVideoCall: onVideoCall
            )
            .ignoresSafeArea(edges: .top)

            Button(action: onBack) {
                Image(systemName: "chevron.left")
                    .font(.system(size: 17, weight: .semibold))
                    .foregroundStyle(.white)
                    .frame(width: 38, height: 38)
                    .background(.black.opacity(0.35), in: Circle())
                    .overlay { Circle().stroke(.white.opacity(0.2), lineWidth: 1) }
            }
            .buttonStyle(.plain)
            .padding(.horizontal, 20)
            .padding(.top, 12)
        }
    }
}
