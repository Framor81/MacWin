import AppKit
import SwiftUI

/// MacWin's colors. Light mode keeps the standard macOS look; dark mode is navy rather than black,
/// matching the launch video's palette.
enum Navy {
    static let surface = Color(red: 0.055, green: 0.075, blue: 0.19)  // #0E1330, page background
    static let card = Color(red: 0.09, green: 0.12, blue: 0.27)       // #171E45, cards and fields
    static let sidebar = Color(red: 0.04, green: 0.055, blue: 0.14)   // #0A0E24
}

/// Page background: the window's own in light mode, navy in dark mode.
struct SurfaceStyle: ShapeStyle {
    func resolve(in environment: EnvironmentValues) -> AnyShapeStyle {
        environment.colorScheme == .dark ? AnyShapeStyle(Navy.surface) : AnyShapeStyle(.background)
    }
}

/// Cards, rows and fields: the standard secondary background in light mode, a lighter navy in dark mode.
struct CardStyle: ShapeStyle {
    func resolve(in environment: EnvironmentValues) -> AnyShapeStyle {
        environment.colorScheme == .dark ? AnyShapeStyle(Navy.card) : AnyShapeStyle(.background.secondary)
    }
}

/// The Appearance choice in Settings.
enum Appearance: String, CaseIterable, Identifiable {
    case system = "System", light = "Light", dark = "Dark"
    var id: Self { self }
    /// nil follows the Mac's own setting.
    var nsAppearance: NSAppearance? {
        switch self {
        case .system: return nil
        case .light: return NSAppearance(named: .aqua)
        case .dark: return NSAppearance(named: .darkAqua)
        }
    }
}
