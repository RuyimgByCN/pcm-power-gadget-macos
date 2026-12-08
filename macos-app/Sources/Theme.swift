import AppKit
import SwiftUI

enum AppTheme: String, CaseIterable, Identifiable {
    case system
    case obsidian
    case intel
    case cyber
    case nord

    var id: String { rawValue }

    var localizedName: String {
        switch self {
        case .system: return L10n.tr("theme.system")
        case .obsidian: return L10n.tr("theme.obsidian")
        case .intel: return L10n.tr("theme.intel")
        case .cyber: return L10n.tr("theme.cyber")
        case .nord: return L10n.tr("theme.nord")
        }
    }

    var preferredColorScheme: ColorScheme? {
        switch self {
        case .system: return nil
        case .obsidian, .intel, .cyber: return .dark
        case .nord: return .light
        }
    }

    var nsAppearance: NSAppearance? {
        switch self {
        case .system: return nil
        case .obsidian, .intel, .cyber: return NSAppearance(named: .darkAqua)
        case .nord: return NSAppearance(named: .aqua)
        }
    }

    var palette: ThemePalette {
        switch self {
        case .system:
            return ThemePalette(
                windowBackground: Color(nsColor: .windowBackgroundColor),
                windowTopGlow: Color.orange.opacity(0.06),
                toolbarBackground: Color(nsColor: .controlBackgroundColor).opacity(0.75),
                cardBackground: Color(nsColor: .controlBackgroundColor).opacity(0.68),
                cardBorder: Color.primary.opacity(0.09),
                cardShadow: Color.black.opacity(0.06),
                chipBackground: Color.primary.opacity(0.06),
                dividerColor: Color.primary.opacity(0.10),
                primaryAccent: Color.accentColor,
                bannerBackground: Color.orange.opacity(0.09),
                bannerBorder: Color.orange.opacity(0.28),
                powerColor: Color.orange,
                iaColor: Color.cyan,
                gtColor: Color.purple,
                dramColor: Color.mint,
                pl1Color: Color.yellow,
                freqColor: Color.cyan,
                pCoreColor: Color.blue,
                eCoreColor: Color.teal,
                peakColor: Color.yellow,
                baseClockColor: Color.secondary,
                tempColor: Color.red,
                hotCoreColor: Color.pink,
                tjMaxColor: Color.red,
                utilColor: Color.green,
                previewSwatches: [.orange, .cyan, .green]
            )

        case .obsidian:
            return ThemePalette(
                windowBackground: Color(red: 0.051, green: 0.059, blue: 0.078),
                windowTopGlow: Color(red: 0.96, green: 0.62, blue: 0.04).opacity(0.08),
                toolbarBackground: Color(red: 0.075, green: 0.086, blue: 0.118).opacity(0.92),
                cardBackground: Color(red: 0.086, green: 0.102, blue: 0.137),
                cardBorder: Color(red: 0.165, green: 0.192, blue: 0.259),
                cardShadow: Color.black.opacity(0.35),
                chipBackground: Color.white.opacity(0.06),
                dividerColor: Color.white.opacity(0.08),
                primaryAccent: Color(red: 0.96, green: 0.62, blue: 0.04),
                bannerBackground: Color(red: 0.96, green: 0.62, blue: 0.04).opacity(0.11),
                bannerBorder: Color(red: 0.96, green: 0.62, blue: 0.04).opacity(0.32),
                powerColor: Color(red: 0.98, green: 0.66, blue: 0.12),
                iaColor: Color(red: 0.22, green: 0.74, blue: 0.97),
                gtColor: Color(red: 0.65, green: 0.55, blue: 0.98),
                dramColor: Color(red: 0.20, green: 0.83, blue: 0.60),
                pl1Color: Color(red: 0.99, green: 0.84, blue: 0.28),
                freqColor: Color(red: 0.22, green: 0.74, blue: 0.97),
                pCoreColor: Color(red: 0.38, green: 0.65, blue: 0.98),
                eCoreColor: Color(red: 0.18, green: 0.83, blue: 0.75),
                peakColor: Color(red: 0.99, green: 0.84, blue: 0.28),
                baseClockColor: Color.white.opacity(0.55),
                tempColor: Color(red: 0.97, green: 0.36, blue: 0.36),
                hotCoreColor: Color(red: 0.98, green: 0.45, blue: 0.65),
                tjMaxColor: Color(red: 0.97, green: 0.36, blue: 0.36),
                utilColor: Color(red: 0.20, green: 0.83, blue: 0.55),
                previewSwatches: [
                    Color(red: 0.086, green: 0.102, blue: 0.137),
                    Color(red: 0.98, green: 0.66, blue: 0.12),
                    Color(red: 0.22, green: 0.74, blue: 0.97)
                ]
            )

        case .intel:
            return ThemePalette(
                windowBackground: Color(red: 0.043, green: 0.086, blue: 0.157),
                windowTopGlow: Color(red: 0.00, green: 0.78, blue: 0.99).opacity(0.10),
                toolbarBackground: Color(red: 0.059, green: 0.114, blue: 0.204).opacity(0.92),
                cardBackground: Color(red: 0.071, green: 0.133, blue: 0.231),
                cardBorder: Color(red: 0.00, green: 0.44, blue: 0.77).opacity(0.45),
                cardShadow: Color.black.opacity(0.32),
                chipBackground: Color(red: 0.00, green: 0.78, blue: 0.99).opacity(0.10),
                dividerColor: Color(red: 0.00, green: 0.78, blue: 0.99).opacity(0.14),
                primaryAccent: Color(red: 0.00, green: 0.78, blue: 0.99),
                bannerBackground: Color(red: 0.00, green: 0.44, blue: 0.77).opacity(0.18),
                bannerBorder: Color(red: 0.00, green: 0.78, blue: 0.99).opacity(0.36),
                powerColor: Color(red: 1.00, green: 0.68, blue: 0.18),
                iaColor: Color(red: 0.00, green: 0.78, blue: 0.99),
                gtColor: Color(red: 0.49, green: 0.63, blue: 1.00),
                dramColor: Color(red: 0.28, green: 0.90, blue: 0.76),
                pl1Color: Color(red: 1.00, green: 0.85, blue: 0.35),
                freqColor: Color(red: 0.00, green: 0.78, blue: 0.99),
                pCoreColor: Color(red: 0.00, green: 0.56, blue: 0.96),
                eCoreColor: Color(red: 0.00, green: 0.78, blue: 0.99),
                peakColor: Color(red: 1.00, green: 0.78, blue: 0.26),
                baseClockColor: Color.white.opacity(0.60),
                tempColor: Color(red: 0.98, green: 0.38, blue: 0.38),
                hotCoreColor: Color(red: 1.00, green: 0.54, blue: 0.42),
                tjMaxColor: Color(red: 0.98, green: 0.38, blue: 0.38),
                utilColor: Color(red: 0.22, green: 0.88, blue: 0.66),
                previewSwatches: [
                    Color(red: 0.00, green: 0.44, blue: 0.77),
                    Color(red: 0.00, green: 0.78, blue: 0.99),
                    Color(red: 1.00, green: 0.68, blue: 0.18)
                ]
            )

        case .cyber:
            return ThemePalette(
                windowBackground: Color(red: 0.039, green: 0.035, blue: 0.094),
                windowTopGlow: Color(red: 1.00, green: 0.18, blue: 0.59).opacity(0.11),
                toolbarBackground: Color(red: 0.063, green: 0.055, blue: 0.145).opacity(0.92),
                cardBackground: Color(red: 0.078, green: 0.071, blue: 0.169),
                cardBorder: Color(red: 0.70, green: 0.40, blue: 1.00).opacity(0.32),
                cardShadow: Color(red: 0.00, green: 0.94, blue: 1.00).opacity(0.08),
                chipBackground: Color(red: 0.70, green: 0.40, blue: 1.00).opacity(0.12),
                dividerColor: Color(red: 0.70, green: 0.40, blue: 1.00).opacity(0.20),
                primaryAccent: Color(red: 1.00, green: 0.18, blue: 0.59),
                bannerBackground: Color(red: 1.00, green: 0.18, blue: 0.59).opacity(0.12),
                bannerBorder: Color(red: 0.00, green: 0.94, blue: 1.00).opacity(0.36),
                powerColor: Color(red: 1.00, green: 0.18, blue: 0.59),
                iaColor: Color(red: 0.00, green: 0.94, blue: 1.00),
                gtColor: Color(red: 0.70, green: 0.40, blue: 1.00),
                dramColor: Color(red: 0.64, green: 1.00, blue: 0.07),
                pl1Color: Color(red: 1.00, green: 0.87, blue: 0.18),
                freqColor: Color(red: 0.00, green: 0.94, blue: 1.00),
                pCoreColor: Color(red: 0.00, green: 0.94, blue: 1.00),
                eCoreColor: Color(red: 0.70, green: 0.40, blue: 1.00),
                peakColor: Color(red: 1.00, green: 0.87, blue: 0.18),
                baseClockColor: Color.white.opacity(0.58),
                tempColor: Color(red: 1.00, green: 0.34, blue: 0.20),
                hotCoreColor: Color(red: 1.00, green: 0.18, blue: 0.59),
                tjMaxColor: Color(red: 1.00, green: 0.34, blue: 0.20),
                utilColor: Color(red: 0.64, green: 1.00, blue: 0.07),
                previewSwatches: [
                    Color(red: 1.00, green: 0.18, blue: 0.59),
                    Color(red: 0.00, green: 0.94, blue: 1.00),
                    Color(red: 0.64, green: 1.00, blue: 0.07)
                ]
            )

        case .nord:
            return ThemePalette(
                windowBackground: Color(red: 0.949, green: 0.961, blue: 0.976),
                windowTopGlow: Color(red: 0.15, green: 0.42, blue: 0.78).opacity(0.06),
                toolbarBackground: Color.white.opacity(0.92),
                cardBackground: Color.white,
                cardBorder: Color(red: 0.847, green: 0.878, blue: 0.922),
                cardShadow: Color(red: 0.10, green: 0.16, blue: 0.25).opacity(0.06),
                chipBackground: Color(red: 0.91, green: 0.93, blue: 0.96),
                dividerColor: Color(red: 0.85, green: 0.88, blue: 0.92),
                primaryAccent: Color(red: 0.14, green: 0.42, blue: 0.80),
                bannerBackground: Color(red: 0.85, green: 0.47, blue: 0.02).opacity(0.08),
                bannerBorder: Color(red: 0.85, green: 0.47, blue: 0.02).opacity(0.28),
                powerColor: Color(red: 0.85, green: 0.44, blue: 0.04),
                iaColor: Color(red: 0.02, green: 0.51, blue: 0.64),
                gtColor: Color(red: 0.46, green: 0.32, blue: 0.78),
                dramColor: Color(red: 0.06, green: 0.55, blue: 0.43),
                pl1Color: Color(red: 0.76, green: 0.51, blue: 0.02),
                freqColor: Color(red: 0.02, green: 0.51, blue: 0.64),
                pCoreColor: Color(red: 0.14, green: 0.42, blue: 0.80),
                eCoreColor: Color(red: 0.05, green: 0.54, blue: 0.50),
                peakColor: Color(red: 0.80, green: 0.54, blue: 0.03),
                baseClockColor: Color.secondary,
                tempColor: Color(red: 0.80, green: 0.20, blue: 0.20),
                hotCoreColor: Color(red: 0.78, green: 0.24, blue: 0.45),
                tjMaxColor: Color(red: 0.80, green: 0.20, blue: 0.20),
                utilColor: Color(red: 0.11, green: 0.56, blue: 0.30),
                previewSwatches: [
                    Color(red: 0.949, green: 0.961, blue: 0.976),
                    Color(red: 0.14, green: 0.42, blue: 0.80),
                    Color(red: 0.85, green: 0.44, blue: 0.04)
                ]
            )
        }
    }
}

struct ThemePalette {
    let windowBackground: Color
    let windowTopGlow: Color
    let toolbarBackground: Color
    let cardBackground: Color
    let cardBorder: Color
    let cardShadow: Color
    let chipBackground: Color
    let dividerColor: Color

    let primaryAccent: Color
    let bannerBackground: Color
    let bannerBorder: Color

    let powerColor: Color
    let iaColor: Color
    let gtColor: Color
    let dramColor: Color
    let pl1Color: Color

    let freqColor: Color
    let pCoreColor: Color
    let eCoreColor: Color
    let peakColor: Color
    let baseClockColor: Color

    let tempColor: Color
    let hotCoreColor: Color
    let tjMaxColor: Color

    let utilColor: Color
    let previewSwatches: [Color]
}

@MainActor
final class ThemeManager: ObservableObject {
    static let shared = ThemeManager()
    private static let defaultsKey = "pcm.selectedTheme"

    @Published var current: AppTheme {
        didSet {
            UserDefaults.standard.set(current.rawValue, forKey: Self.defaultsKey)
            applyWindowAppearance()
        }
    }

    var palette: ThemePalette {
        current.palette
    }

    private init() {
        let saved = UserDefaults.standard.string(forKey: Self.defaultsKey)
        self.current = saved.flatMap(AppTheme.init(rawValue:)) ?? .system
        DispatchQueue.main.async { [weak self] in
            self?.applyWindowAppearance()
        }
    }

    func applyWindowAppearance() {
        NSApp?.appearance = current.nsAppearance
    }
}
