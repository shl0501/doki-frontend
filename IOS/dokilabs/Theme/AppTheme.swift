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
    static let urgentRed = Color(red: 0.420, green: 0.071, blue: 0.075) // #6b1213
    static let hangUpRed = Color(red: 1.0, green: 0.231, blue: 0.188) // #FF3B30

    static var callButtonGradient: LinearGradient {
        LinearGradient(
            colors: [callGreen, callGreenDark],
            startPoint: .topLeading,
            endPoint: .bottomTrailing
        )
    }

    /// 프로필로 넘어가는 버튼.
    ///
    /// 초록은 이 앱에서 '지금 여기서 전화가 걸린다'는 뜻이다. 다른 화면으로
    /// 넘어가는 버튼이 같은 색을 쓰면 색이 거짓말을 한다. 보라는 팔레트에
    /// 진작 있었는데 아직 아무도 안 쓰던 자리라 여기에 준다.
    static var profileButtonGradient: LinearGradient {
        LinearGradient(
            colors: [callViolet, callVioletDark],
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
