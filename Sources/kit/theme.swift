import SwiftUI

enum palette {
    static let bg = _00010_color(0x0E0C08)
    static let card = _00010_color(0x17130C)
    static let line = _00010_color(0x3A2F18)
    static let gold = _00010_color(0xD9B45A)
    static let gold_dim = _00010_color(0x8A6A1F)
    static let text = _00010_color(0xEDE4CF)
    static let muted = _00010_color(0x9C8D6C)
    static let red = _00010_color(0xC8553D)
}

func _00010_color(_ hex: UInt32) -> Color {
    Color(red: Double((hex >> 16) & 0xFF) / 255, green: Double((hex >> 8) & 0xFF) / 255, blue: Double(hex & 0xFF) / 255)
}

func _00011_mono(_ size: CGFloat) -> Font { .custom("SpaceMono-Regular", size: size) }
func _00012_mono_bold(_ size: CGFloat) -> Font { .custom("SpaceMono-Bold", size: size) }
func _00013_icon(_ size: CGFloat) -> Font { .custom("FontAwesome6Free-Solid", size: size) }
