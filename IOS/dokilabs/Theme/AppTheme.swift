import SwiftUI

enum AppTheme {
    static let background = Color(red: 0.973, green: 0.976, blue: 0.984) // #f8f9fb
    static let surface = Color.white
    static let primaryText = Color(red: 0.027, green: 0.031, blue: 0.039) // #07080a
    static let secondaryText = Color(red: 0.486, green: 0.522, blue: 0.565) // #7c8590
    static let border = Color(red: 0.910, green: 0.929, blue: 0.941) // #e8edf0
    static let mutedFill = Color(red: 0.969, green: 0.973, blue: 0.980) // #f7f8fa
    static let accentBlue = Color(red: 0.141, green: 0.471, blue: 1.0) // #2478FF
    // 성공·권한 허용처럼 상태 자체가 긍정임을 알릴 때만 쓰는 초록.
    // 통화·채팅의 일반 CTA에는 관계 프라이머리(romancePink)를 쓴다.
    static let callGreen = Color(red: 0.20, green: 0.66, blue: 0.52) // #33A885
    static let callGreenDark = Color(red: 0.15, green: 0.54, blue: 0.43) // #268A6E
    static let callViolet = Color(red: 0.52, green: 0.40, blue: 0.94) // #8566F0
    static let callVioletDark = Color(red: 0.42, green: 0.32, blue: 0.82) // #6B52D1
    /// 관계를 나타내는 분홍. 여자친구 뱃지와 프로필 버튼이 같이 쓴다.
    static let romancePink = Color(red: 1.0, green: 0.34, blue: 0.54) // #FF578A
    /// 흰색 작은 글자를 올리는 버튼·말풍선에는 대비가 높은 장미색을 쓴다.
    static let romancePinkAction = Color(red: 0.851, green: 0.137, blue: 0.392) // #D92364
    /// 기존 이름을 쓰는 화면도 한 프라이머리를 보도록 둔 호환 별칭.
    static let romanceRose = romancePink
    static let romancePinkDark = Color(red: 0.91, green: 0.22, blue: 0.44) // #E83870
    static let romancePinkSoft = Color(red: 1.0, green: 0.90, blue: 0.93) // #FFE6EE
    static let urgentRed = Color(red: 0.420, green: 0.071, blue: 0.075) // #6b1213
    static let hangUpRed = Color(red: 1.0, green: 0.231, blue: 0.188) // #FF3B30

    static var callButtonGradient: LinearGradient {
        LinearGradient(
            // 일반 버튼은 그라데이션을 쓰지 않는다. 기존 호출부를 깨지 않으면서
            // 단색 프라이머리로 보이도록 같은 색을 양 끝에 둔다.
            colors: [romancePink, romancePink],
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
        let style: Font.TextStyle
        switch size {
        case ..<12: style = .caption2
        case ..<13: style = .caption
        case ..<15: style = .footnote
        case ..<16: style = .subheadline
        case ..<18: style = .body
        case ..<20: style = .headline
        case ..<24: style = .title3
        case ..<29: style = .title2
        case ..<34: style = .title
        default: style = .largeTitle
        }
        return .system(style, design: .default).weight(weight)
    }
}
