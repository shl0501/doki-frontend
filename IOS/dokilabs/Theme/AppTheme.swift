import SwiftUI

enum AppTheme {
    static let background = Color(red: 0.973, green: 0.976, blue: 0.984) // #f8f9fb
    static let surface = Color.white
    static let primaryText = Color(red: 0.027, green: 0.031, blue: 0.039) // #07080a
    static let secondaryText = Color(red: 0.486, green: 0.522, blue: 0.565) // #7c8590
    static let border = Color(red: 0.910, green: 0.929, blue: 0.941) // #e8edf0
    static let mutedFill = Color(red: 0.969, green: 0.973, blue: 0.980) // #f7f8fa
    static let accentBlue = Color(red: 0.141, green: 0.471, blue: 1.0) // #2478FF
    static let urgentRed = Color(red: 0.420, green: 0.071, blue: 0.075) // #6b1213
    static let hangUpRed = Color(red: 1.0, green: 0.231, blue: 0.188) // #FF3B30
}

extension Font {
    static func app(_ size: CGFloat, weight: Font.Weight = .regular) -> Font {
        .system(size: size, weight: weight)
    }
}
