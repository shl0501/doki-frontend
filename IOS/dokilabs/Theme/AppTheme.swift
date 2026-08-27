import SwiftUI

enum AppTheme {
    static let background = Color(red: 0.973, green: 0.976, blue: 0.984) // #f8f9fb
    static let surface = Color.white
    static let primaryText = Color(red: 0.027, green: 0.031, blue: 0.039) // #07080a
    static let secondaryText = Color(red: 0.486, green: 0.522, blue: 0.565) // #7c8590
    static let border = Color(red: 0.910, green: 0.929, blue: 0.941) // #e8edf0
    static let mutedFill = Color(red: 0.969, green: 0.973, blue: 0.980) // #f7f8fa
    static let accentBlue = Color(red: 0.141, green: 0.471, blue: 1.0) // #2478FF
    // 통화 CTA — 쿨 그레이·블루 팔레트와 맞는 청록-에메랄드 톤
    static let callGreen = Color(red: 0.20, green: 0.66, blue: 0.52) // #33A885
    static let callGreenDark = Color(red: 0.15, green: 0.54, blue: 0.43) // #268A6E
    static let callViolet = Color(red: 0.52, green: 0.40, blue: 0.94) // #8566F0
    static let callVioletDark = Color(red: 0.42, green: 0.32, blue: 0.82) // #6B52D1
    /// 관계를 나타내는 분홍. 여자친구 뱃지와 프로필 버튼이 같이 쓴다.
    static let romancePink = Color(red: 1.0, green: 0.34, blue: 0.54) // #FF578A
    /// 사람에게 가는 버튼의 색. 뱃지의 분홍을 한 톤 눕힌 장미빛이다.
    ///
    /// 뱃지처럼 쨍한 분홍을 넓은 면에 그대로 칠하면 영상보다 버튼이 먼저 눈에
    /// 들어온다. 작은 뱃지에서 괜찮던 채도가 버튼 크기에서는 과하다.
    static let romanceRose = Color(red: 0.76, green: 0.38, blue: 0.50) // #C26180
    static let romancePinkDark = Color(red: 0.84, green: 0.19, blue: 0.42) // #D6306B
    static let urgentRed = Color(red: 0.420, green: 0.071, blue: 0.075) // #6b1213
    static let hangUpRed = Color(red: 1.0, green: 0.231, blue: 0.188) // #FF3B30

    static var callButtonGradient: LinearGradient {
        LinearGradient(
            colors: [callGreen, callGreenDark],
            startPoint: .topLeading,
            endPoint: .bottomTrailing
        )
    }

    static var callBannerGradient: LinearGradient {
        LinearGradient(
            colors: [callViolet, callVioletDark],
            startPoint: .topLeading,
            endPoint: .bottomTrailing
        )
    }
}

extension Font {
    static func app(_ size: CGFloat, weight: Font.Weight = .regular) -> Font {
        .system(size: size, weight: weight)
    }
}
