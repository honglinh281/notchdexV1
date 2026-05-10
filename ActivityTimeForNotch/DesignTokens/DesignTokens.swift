import SwiftUI

enum NotchTokens {
    static let rawTokenFiles = [
        "Raw/primitive-mode-1.tokens.json",
        "Raw/value.tokens.json",
        "Raw/semantic-mode-1.tokens.json",
        "Raw/Sizing/12px.tokens.json",
        "Raw/Sizing/14px.tokens.json",
        "Raw/Sizing/16px.tokens.json",
        "Raw/Sizing/18px.tokens.json",
        "Raw/Sizing/20px.tokens.json",
        "Raw/Sizing/22px.tokens.json",
        "Raw/Sizing/24px.tokens.json",
        "Raw/Sizing/32px.tokens.json",
        "Raw/Sizing/40px.tokens.json",
        "Raw/Sizing/48px.tokens.json"
    ]

    enum Number {
        static let px0: CGFloat = 0
        static let px1: CGFloat = 1
        static let px2: CGFloat = 2
        static let px3: CGFloat = 3
        static let px4: CGFloat = 4
        static let px5: CGFloat = 5
        static let px6: CGFloat = 6
        static let px7: CGFloat = 7
        static let px8: CGFloat = 8
        static let px10: CGFloat = 10
        static let px12: CGFloat = 12
        static let px14: CGFloat = 14
        static let px16: CGFloat = 16
        static let px18: CGFloat = 18
        static let px20: CGFloat = 20
        static let px22: CGFloat = 22
        static let px24: CGFloat = 24
        static let px28: CGFloat = 28
        static let px32: CGFloat = 32
        static let px34: CGFloat = 34
        static let px36: CGFloat = 36
        static let px40: CGFloat = 40
        static let px48: CGFloat = 48
        static let px50: CGFloat = 50
        static let px56: CGFloat = 56
        static let px64: CGFloat = 64
        static let px72: CGFloat = 72
        static let px80: CGFloat = 80
        static let px96: CGFloat = 96
        static let px100: CGFloat = 100
        static let px120: CGFloat = 120
    }

    enum Gap {
        static let px0: CGFloat = 0
        static let px1: CGFloat = 1
        static let px2: CGFloat = 2
        static let px3: CGFloat = 3
        static let px4: CGFloat = 4
        static let px5: CGFloat = 5
        static let px6: CGFloat = 6
        static let px7: CGFloat = 7
        static let px8: CGFloat = 8
        static let px10: CGFloat = 10
        static let px12: CGFloat = 12
        static let px14: CGFloat = 14
        static let px16: CGFloat = 16
        static let px18: CGFloat = 18
        static let px20: CGFloat = 20
        static let px24: CGFloat = 24
        static let px28: CGFloat = 28
        static let px32: CGFloat = 32
        static let px36: CGFloat = 36
        static let px40: CGFloat = 40
        static let px48: CGFloat = 48
        static let px56: CGFloat = 56
        static let px64: CGFloat = 64
        static let px72: CGFloat = 72
        static let px80: CGFloat = 80
        static let px96: CGFloat = 96
        static let px120: CGFloat = 120
    }

    enum Size {
        static let px0: CGFloat = 0
        static let px2: CGFloat = 2
        static let px3: CGFloat = 3
        static let px4: CGFloat = 4
        static let px5: CGFloat = 5
        static let px6: CGFloat = 6
        static let px8: CGFloat = 8
        static let px10: CGFloat = 10
        static let px12: CGFloat = 12
        static let px16: CGFloat = 16
        static let px18: CGFloat = 18
        static let px20: CGFloat = 20
        static let px24: CGFloat = 24
        static let px28: CGFloat = 28
        static let px32: CGFloat = 32
        static let px36: CGFloat = 36
        static let px40: CGFloat = 40
        static let px48: CGFloat = 48
        static let px56: CGFloat = 56
        static let px64: CGFloat = 64
        static let px72: CGFloat = 72
        static let px80: CGFloat = 80
        static let px96: CGFloat = 96
        static let px120: CGFloat = 120
    }

    enum Radius {
        static let px0: CGFloat = 0
        static let px2: CGFloat = 2
        static let px3: CGFloat = 3
        static let px4: CGFloat = 4
        static let px5: CGFloat = 5
        static let px6: CGFloat = 6
        static let px8: CGFloat = 8
        static let px10: CGFloat = 10
        static let px12: CGFloat = 12
        static let px16: CGFloat = 16
        static let px18: CGFloat = 18
        static let px20: CGFloat = 20
        static let px24: CGFloat = 24
        static let px28: CGFloat = 28
        static let px32: CGFloat = 32
        static let px36: CGFloat = 36
        static let px40: CGFloat = 40
        static let px48: CGFloat = 48
        static let px56: CGFloat = 56
        static let px64: CGFloat = 64
        static let px72: CGFloat = 72
        static let px80: CGFloat = 80
        static let px96: CGFloat = 96
        static let px120: CGFloat = 120
    }

    enum Stroke {
        static let px0: CGFloat = 0
        static let px1: CGFloat = 1
        static let px2: CGFloat = 2
        static let px3: CGFloat = 3
        static let px4: CGFloat = 4
    }

    enum IconSize {
        static let px12: CGFloat = 12
        static let px14: CGFloat = 14
        static let px16: CGFloat = 16
        static let px18: CGFloat = 18
        static let px20: CGFloat = 20
        static let px22: CGFloat = 22
        static let px24: CGFloat = 24
        static let px32: CGFloat = 32
        static let px40: CGFloat = 40
        static let px48: CGFloat = 48
    }

    enum Primary {
        static let primary100 = NotchTokens.color(hex: 0x6635F2, opacity: 1)
        static let primary20 = NotchTokens.color(hex: 0x6635F2, opacity: 0.2)
        static let primary12 = NotchTokens.color(hex: 0x6635F2, opacity: 0.12)
    }

    enum Content {
        static let content100 = NotchTokens.color(hex: 0xFFFFFF, opacity: 1)
        static let content80 = NotchTokens.color(hex: 0xFFFFFF, opacity: 0.8)
        static let content64 = NotchTokens.color(hex: 0xFFFFFF, opacity: 0.64)
        static let content48 = NotchTokens.color(hex: 0xFFFFFF, opacity: 0.48)
        static let content32 = NotchTokens.color(hex: 0xFFFFFF, opacity: 0.32)
        static let contentInvert = NotchTokens.color(hex: 0x000000, opacity: 1)
        static let contentSuccess = NotchTokens.color(hex: 0x41D975, opacity: 1)
        static let contentError = NotchTokens.color(hex: 0xFA3532, opacity: 1)
        static let contentWarning = NotchTokens.color(hex: 0xFB8E2D, opacity: 1)
        static let contentInfomation = NotchTokens.color(hex: 0x37A3DE, opacity: 1)
        static let contentInformation = contentInfomation
    }

    enum Icon {
        static let icon100 = NotchTokens.color(hex: 0xFFFFFF, opacity: 1)
        static let icon80 = NotchTokens.color(hex: 0xFFFFFF, opacity: 0.8)
        static let icon64 = NotchTokens.color(hex: 0xFFFFFF, opacity: 0.64)
        static let icon48 = NotchTokens.color(hex: 0xFFFFFF, opacity: 0.48)
        static let icon32 = NotchTokens.color(hex: 0xFFFFFF, opacity: 0.32)
        static let iconSuccess = NotchTokens.color(hex: 0x41D975, opacity: 1)
        static let iconError = NotchTokens.color(hex: 0xFA3532, opacity: 1)
        static let iconWarning = NotchTokens.color(hex: 0xFB8B28, opacity: 1)
        static let iconInfomation = NotchTokens.color(hex: 0x37A3DE, opacity: 1)
        static let iconInformation = iconInfomation
    }

    enum Border {
        static let border100 = NotchTokens.color(hex: 0xFFFFFF, opacity: 1)
        static let border20 = NotchTokens.color(hex: 0xFFFFFF, opacity: 0.2)
        static let border16 = NotchTokens.color(hex: 0xFFFFFF, opacity: 0.16)
        static let border12 = NotchTokens.color(hex: 0xFFFFFF, opacity: 0.12)
        static let border8 = NotchTokens.color(hex: 0xFFFFFF, opacity: 0.08)
        static let border6 = NotchTokens.color(hex: 0xFFFFFF, opacity: 0.06)
    }

    enum Surface {
        static let surface100 = NotchTokens.color(hex: 0xFFFFFF, opacity: 1)
        static let surface64 = NotchTokens.color(hex: 0xFFFFFF, opacity: 0.64)
        static let surface40 = NotchTokens.color(hex: 0xFFFFFF, opacity: 0.48)
        static let surface20 = NotchTokens.color(hex: 0xFFFFFF, opacity: 0.2)
        static let surface16 = NotchTokens.color(hex: 0xFFFFFF, opacity: 0.16)
        static let surface12 = NotchTokens.color(hex: 0xFFFFFF, opacity: 0.12)
        static let surface8 = NotchTokens.color(hex: 0xFFFFFF, opacity: 0.08)
        static let surfacePrimary = NotchTokens.color(hex: 0x230E67, opacity: 1)
        static let surfaceSuccess = NotchTokens.color(hex: 0x0B2F16, opacity: 1)
        static let surfaceError = NotchTokens.color(hex: 0x641514, opacity: 1)
        static let surfaceWarning = NotchTokens.color(hex: 0x693B11, opacity: 1)
        static let surfaceInfomation = NotchTokens.color(hex: 0x1E2854, opacity: 1)
        static let surfaceInformation = surfaceInfomation
        static let menu = NotchTokens.color(hex: 0x050505, opacity: 1)
        static let background = NotchTokens.color(hex: 0x000000, opacity: 1)
    }

    enum Opacity {
        static let opacity100: Double = 1
        static let opacity80: Double = 0.8
        static let opacity64: Double = 0.64
        static let opacity50: Double = 0.64
        static let opacity40: Double = 0.4
        static let opacity32: Double = 0.32
        static let opacity24: Double = 0.24
        static let opacity20: Double = 0.2
        static let opacity16: Double = 0.16
        static let opacity12: Double = 0.12
        static let opacity8: Double = 0.08
        static let opacity6: Double = 0.06
        static let opacity4: Double = 0.04
        static let opacity2: Double = 0.02
        static let opacity0: Double = 0
    }

    private static func color(hex: UInt32, opacity: Double) -> SwiftUI.Color {
        SwiftUI.Color(
            red: Double((hex >> 16) & 0xFF) / 255,
            green: Double((hex >> 8) & 0xFF) / 255,
            blue: Double(hex & 0xFF) / 255,
            opacity: opacity
        )
    }
}
