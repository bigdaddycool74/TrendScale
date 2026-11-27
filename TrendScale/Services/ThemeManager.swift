import SwiftUI

/// 9 curated accent color themes designed to pop cleanly against AMOLED True Black (#000000).
enum AccentTheme: String, CaseIterable, Identifiable, Codable {
    case sapphire = "sapphire"
    case emerald = "emerald"
    case coral = "coral"
    case cyan = "cyan"
    case amber = "amber"
    case violet = "violet"
    case teal = "teal"
    case orange = "orange"
    case sand = "sand"

    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .sapphire: return "Sapphire"
        case .emerald: return "Emerald"
        case .coral: return "Coral"
        case .cyan: return "Cyan"
        case .amber: return "Amber"
        case .violet: return "Violet"
        case .teal: return "Teal"
        case .orange: return "Orange"
        case .sand: return "Sand"
        }
    }

    var hexString: String {
        switch self {
        case .sapphire: return "#3B82F6"
        case .emerald:  return "#10B981"
        case .coral:    return "#FB7185"
        case .cyan:     return "#06B6D4"
        case .amber:    return "#F59E0B"
        case .violet:   return "#8B5CF6"
        case .teal:     return "#14B8A6"
        case .orange:   return "#F97316"
        case .sand:     return "#D6B98C"
        }
    }

    var primaryColor: Color {
        switch self {
        case .sapphire: return Color(hex: 0x3B82F6)
        case .emerald:  return Color(hex: 0x10B981)
        case .coral:    return Color(hex: 0xFB7185)
        case .cyan:     return Color(hex: 0x06B6D4)
        case .amber:    return Color(hex: 0xF59E0B)
        case .violet:   return Color(hex: 0x8B5CF6)
        case .teal:     return Color(hex: 0x14B8A6)
        case .orange:   return Color(hex: 0xF97316)
        case .sand:     return Color(hex: 0xD6B98C)
        }
    }

    var secondaryColor: Color {
        switch self {
        case .sapphire: return Color(hex: 0x60A5FA)
        case .emerald:  return Color(hex: 0x34D399)
        case .coral:    return Color(hex: 0xFDA4AF)
        case .cyan:     return Color(hex: 0x22D3EE)
        case .amber:    return Color(hex: 0xFBBF24)
        case .violet:   return Color(hex: 0xA78BFA)
        case .teal:     return Color(hex: 0x2DD4BF)
        case .orange:   return Color(hex: 0xFB923C)
        case .sand:     return Color(hex: 0xE7D3B1)
        }
    }

    var gradient: LinearGradient {
        LinearGradient(
            colors: [primaryColor, secondaryColor],
            startPoint: .topLeading,
            endPoint: .bottomTrailing
        )
    }
}

/// Shared AMOLED True Black surface tokens.
enum AmoledPalette {
    static let background = Color(hex: 0x000000)
    static let cardSurface = Color(hex: 0x0E0F12)
    static let elevatedSurface = Color(hex: 0x16181D)
    static let hairline = Color.white.opacity(0.08)
    static let primaryText = Color.white
    static let secondaryText = Color(hex: 0x9CA3AF)
    static let mutedText = Color(hex: 0x6B7280)
    static let positiveGreen = Color(hex: 0x22C55E)
    static let negativeRed = Color(hex: 0xEF4444)
    static let warningAmber = Color(hex: 0xF59E0B)
}

extension Color {
    init(hex: UInt32, alpha: Double = 1.0) {
        let r = Double((hex >> 16) & 0xFF) / 255.0
        let g = Double((hex >> 8) & 0xFF) / 255.0
        let b = Double(hex & 0xFF) / 255.0
        self.init(.sRGB, red: r, green: g, blue: b, opacity: alpha)
    }
}
