import SwiftUI
import UIKit

enum Palette {
    static let bg = dyn(0xf7f9f8, 0x0e1412)
    static let surface = dyn(0xffffff, 0x17201d)
    static let ink = dyn(0x14201c, 0xe9f0ed)
    static let muted = dyn(0x56655f, 0x9fb0a9)
    static let line = dyn(0xd5deda, 0x2c3934)
    static let accent = dyn(0x0a6b57, 0x5cc9ac)
    static let onAccent = dyn(0xffffff, 0x06201a)

    private static let refs: [String: UIColor] = [
        "a": dyn(0x0a7a63, 0x4fd0ae), "b": dyn(0x8a5a00, 0xe2b04a), "c": dyn(0x1f6fb8, 0x72b7f2),
        "d": dyn(0xc2401f, 0xff8b6b), "e": dyn(0x5b6470, 0xa9b4c0), "f": dyn(0x9a2c83, 0xea8fd4),
        "g": dyn(0x4d5fc4, 0xa3afff),
    ]
    static func ref(_ key: String?) -> UIColor { key.flatMap { refs[$0] } ?? accent }

    private static func dyn(_ light: UInt32, _ dark: UInt32) -> UIColor {
        UIColor { $0.userInterfaceStyle == .dark ? rgb(dark) : rgb(light) }
    }
    private static func rgb(_ v: UInt32) -> UIColor {
        UIColor(red: CGFloat(v >> 16 & 255) / 255, green: CGFloat(v >> 8 & 255) / 255, blue: CGFloat(v & 255) / 255, alpha: 1)
    }
}

extension Color {
    static let bg = Color(uiColor: Palette.bg)
    static let surface = Color(uiColor: Palette.surface)
    static let ink = Color(uiColor: Palette.ink)
    static let muted = Color(uiColor: Palette.muted)
    static let hairline = Color(uiColor: Palette.line)
    static let brand = Color(uiColor: Palette.accent)
    static let onBrand = Color(uiColor: Palette.onAccent)
    static func ref(_ key: String?) -> Color { Color(uiColor: Palette.ref(key)) }
}

enum QuranFont {
    static let name = "AmiriQuran-Regular"
    static let sizes: ClosedRange<Double> = 22...40
    static let defaultSize: Double = 28
    static func ui(_ size: CGFloat) -> UIFont {
        guard let f = UIFont(name: name, size: size) else { fatalError("missing font \(name)") }
        return f
    }
}
