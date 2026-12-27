import AppKit
import Darwin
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

enum AppSettingsOpener {
    @MainActor private static var window: NSWindow?

    @MainActor
    static func open(store: TelemetryStore, client: TelemetryClient, themeManager: ThemeManager) {
        NSApp.activate(ignoringOtherApps: true)
        if let window {
            window.makeKeyAndOrderFront(nil)
            return
        }
        let host = NSHostingController(
            rootView: AppSettingsForm(store: store, client: client, themeManager: themeManager)
                .preferredColorScheme(themeManager.current.preferredColorScheme)
        )
        let panel = NSWindow(contentViewController: host)
        panel.title = L10n.tr("settings.title")
        panel.styleMask = [.titled, .closable]
        panel.isReleasedWhenClosed = false
        panel.center()
        window = panel
        DispatchQueue.main.async {
            panel.makeKeyAndOrderFront(nil)
        }
    }
}

enum AppLoginItem {
    static let label = "com.pcm.powergadget.login"

    static var plistURL: URL {
        FileManager.default.homeDirectoryForCurrentUser
            .appendingPathComponent("Library/LaunchAgents/\(label).plist")
    }

    static var isEnabled: Bool {
        FileManager.default.fileExists(atPath: plistURL.path)
    }

    static func setEnabled(_ enabled: Bool) throws {
        let url = plistURL
        let domain = "gui/\(getuid())"
        if !enabled {
            _ = runLaunchctl(["bootout", "\(domain)/\(label)"])
            try? FileManager.default.removeItem(at: url)
            return
        }
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        let data = try makePlist(bundlePath: Bundle.main.bundlePath)
        try data.write(to: url)
        _ = runLaunchctl(["bootout", "\(domain)/\(label)"])
        let loaded = runLaunchctl(["bootstrap", domain, url.path])
        if loaded.status != 0 {
            try? FileManager.default.removeItem(at: url)
            let detail = loaded.stderr.isEmpty ? L10n.tr("settings.login.failed") : loaded.stderr
            throw CocoaError(.coderInvalidValue, userInfo: [NSLocalizedDescriptionKey: detail])
        }
    }

    static func makePlist(bundlePath: String) throws -> Data {
        let obj: [String: Any] = [
            "Label": label,
            "ProgramArguments": ["/usr/bin/open", bundlePath],
            "RunAtLoad": true
        ]
        let data = try PropertyListSerialization.data(fromPropertyList: obj, format: .xml, options: 0)
        let check = try PropertyListSerialization.propertyList(from: data, format: nil) as? [String: Any]
        let args = check?["ProgramArguments"] as? [String]
        assert(args?.first == "/usr/bin/open")
        assert(args?.last == bundlePath)
        assert(check?["RunAtLoad"] as? Bool == true)
        assert(check?["KeepAlive"] == nil)
        return data
    }

    private static func runLaunchctl(_ args: [String]) -> (status: Int32, stderr: String) {
        let proc = Process()
        proc.executableURL = URL(fileURLWithPath: "/bin/launchctl")
        proc.arguments = args
        let err = Pipe()
        proc.standardError = err
        proc.standardOutput = Pipe()
        do {
            try proc.run()
            proc.waitUntilExit()
        } catch {
            return (1, error.localizedDescription)
        }
        let text = String(data: err.fileHandleForReading.readDataToEndOfFile(), encoding: .utf8)?
            .trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        return (proc.terminationStatus, text)
    }
}

struct AppSettingsForm: View {
    @ObservedObject var store: TelemetryStore
    let client: TelemetryClient
    @ObservedObject var themeManager: ThemeManager

    private let intervals = [250, 500, 1000, 2000]
    @AppStorage(TelemetryClient.autoStartDefaultsKey) private var autoStart = false
    @State private var launchAtLogin = AppLoginItem.isEnabled
    @State private var checkUpdatesOnStartup = UpdateChecker.checksOnStartup
    private let historyLengths = [60, 120, 300, 600]

    private var autoStartBinding: Binding<Bool> {
        Binding(
            get: { autoStart },
            set: { newValue in
                if newValue {
                    client.installBootDaemon(intervalMs: store.samplingIntervalMs, pmuPreset: store.selectedPmuPreset.rawValue)
                } else {
                    client.removeBootDaemon()
                }
            }
        )
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            settingsSection(L10n.tr("settings.section.look"))
            Picker(L10n.tr("toolbar.theme.label"), selection: $themeManager.current) {
                ForEach(AppTheme.allCases) { theme in
                    Text(theme.localizedName).tag(theme)
                }
            }
            Picker(L10n.tr("settings.history"), selection: $store.historyCapacity) {
                ForEach(historyLengths, id: \.self) { count in
                    Text(L10n.fmt("settings.history.samples", count)).tag(count)
                }
            }
            .onChangeCompat(of: store.historyCapacity) { newVal in
                UserDefaults.standard.set(newVal, forKey: historyCapacityDefaultsKey)
                store.trimHistory(to: newVal)
            }
            settingsNote(L10n.tr("settings.history.help"))

            settingsSection(L10n.tr("settings.section.collect"))
            Picker(L10n.tr("toolbar.interval.label"), selection: $store.samplingIntervalMs) {
                ForEach(intervals, id: \.self) { ms in
                    Text(String(format: "%d ms", ms)).tag(ms)
                }
            }
            .onChangeCompat(of: store.samplingIntervalMs) { newVal in
                client.applyCollectionPreference(intervalMs: newVal, preset: store.selectedPmuPreset)
            }
            Picker(L10n.tr("settings.pmu"), selection: $store.selectedPmuPreset) {
                ForEach(PMUPreset.allCases) { preset in
                    Text(preset.localizedName).tag(preset)
                }
            }
            .onChangeCompat(of: store.selectedPmuPreset) { newVal in
                client.applyCollectionPreference(intervalMs: store.samplingIntervalMs, preset: newVal)
            }
            settingsNote(store.selectedPmuPreset.localizedDesc)
            Toggle(L10n.tr("settings.autostart"), isOn: autoStartBinding)
            settingsNote(L10n.tr("settings.autostart.help"))

            settingsSection(L10n.tr("settings.section.app"))
            Toggle(L10n.tr("settings.login"), isOn: launchAtLoginBinding)
            settingsNote(L10n.tr("settings.login.help"))
            Toggle(L10n.tr("settings.update_startup"), isOn: $checkUpdatesOnStartup)
                .onChangeCompat(of: checkUpdatesOnStartup) { newVal in
                    UserDefaults.standard.set(newVal, forKey: UpdateChecker.startupCheckKey)
                }
            settingsNote(L10n.tr("settings.update_startup.help"))

            settingsSection(L10n.tr("about.title"))
            Text("v\(UpdateChecker.shared.currentVersion)")
                .font(.system(size: 12, weight: .semibold, design: .monospaced))
            settingsNote(L10n.tr("about.subtitle"))
            settingsNote(L10n.tr("about.body"))
            HStack(spacing: 8) {
                Button {
                    NSWorkspace.shared.open(UpdateChecker.repoURL)
                } label: {
                    Label(L10n.tr("about.star_button"), systemImage: "star.fill")
                }
                .buttonStyle(.borderedProminent)
                Button {
                    NSWorkspace.shared.open(UpdateChecker.issuesURL)
                } label: {
                    Label(L10n.tr("about.issue_button"), systemImage: "exclamationmark.bubble")
                }
                .buttonStyle(.bordered)
            }
        }
        .onAppear {
            launchAtLogin = AppLoginItem.isEnabled
        }
        .padding(20)
        .frame(width: 420)
    }

    private var launchAtLoginBinding: Binding<Bool> {
        Binding(
            get: { launchAtLogin },
            set: { newValue in
                do {
                    try AppLoginItem.setEnabled(newValue)
                } catch {
                    store.lastActionError = error.localizedDescription
                }
                launchAtLogin = AppLoginItem.isEnabled
            }
        )
    }

    private func settingsSection(_ title: String) -> some View {
        Text(title)
            .font(.system(size: 12, weight: .semibold))
            .foregroundStyle(.secondary)
            .padding(.top, 4)
    }

    private func settingsNote(_ text: String) -> some View {
        Text(text)
            .font(.system(size: 11))
            .foregroundStyle(.secondary)
            .fixedSize(horizontal: false, vertical: true)
    }
}
