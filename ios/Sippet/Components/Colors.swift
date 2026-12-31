import SwiftUI
import UIKit

extension Color {
    /// A colour for light and dark, resolved by the trait collection like an asset colour.
    /// Nonisolated: SwiftUI resolves colours on its render thread (glass tints), and a main-actor closure traps there.
    nonisolated init(light: SIMD3<Float>, dark: SIMD3<Float>) {
        @Sendable func ui(_ rgb: SIMD3<Float>) -> UIColor {
            UIColor(red: CGFloat(rgb.x), green: CGFloat(rgb.y), blue: CGFloat(rgb.z), alpha: 1)
        }
        self.init(uiColor: UIColor { @Sendable in $0.userInterfaceStyle == .dark ? ui(dark) : ui(light) })
    }

    /// From 0xRRGGBB values.
    nonisolated init(light: UInt32, dark: UInt32) {
        self.init(light: rgb(light), dark: rgb(dark))
    }

    /// Gamma-encoded sRGB components in 0…1.
    nonisolated init(rgb: SIMD3<Float>) {
        self.init(.sRGB, red: Double(rgb.x), green: Double(rgb.y), blue: Double(rgb.z))
    }
}

nonisolated private func rgb(_ hex: UInt32) -> SIMD3<Float> {
    SIMD3(Float(hex >> 16 & 0xFF), Float(hex >> 8 & 0xFF), Float(hex & 0xFF)) / 255
}

/// FNV-1a over UTF-8: a hash that is stable across launches, unlike `hashValue`. Picks a tag's colour and seeds a
/// recipe's art.
nonisolated func fnv1a(_ text: String) -> UInt64 {
    text.utf8.reduce(0xcbf2_9ce4_8422_2325) { ($0 ^ UInt64($1)) &* 0x0000_0100_0000_01b3 }
}
