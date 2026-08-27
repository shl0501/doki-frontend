import SwiftUI

struct ExploreView: View {
    let onProfile: (Character) -> Void
    let onVideoCall: (Character) -> Void

    var body: some View {
        // 탐색은 이제 하단바를 달고 있다. 나가는 길은 탭이 대신하므로 위쪽
        // 뒤로가기는 영상만 가리는 자리가 됐다.
        SwipeView(
            onProfile: onProfile,
            onVideoCall: onVideoCall
        )
        .ignoresSafeArea(edges: .top)
    }
}
