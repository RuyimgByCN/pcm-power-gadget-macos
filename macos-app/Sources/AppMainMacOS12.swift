import AppKit
import Combine
import SwiftUI

@MainActor
final class AppCoordinator: ObservableObject {
    static let shared = AppCoordinator()

    let store = TelemetryStore()
    let client: TelemetryClient
    let themeManager = ThemeManager.shared

    private init() {
        self.client = TelemetryClient(store: store)
        self.client.start()
        self.themeManager.applyWindowAppearance()
    }
}

@main
struct PCMPowerGadgetApp: App {
    @NSApplicationDelegateAdaptor(LegacyAppDelegate.self) private var appDelegate
    @ObservedObject private var coordinator = AppCoordinator.shared

    var body: some Scene {
        WindowGroup(L10n.tr("app.title")) {
            DashboardView(
                store: coordinator.store,
                client: coordinator.client,
                themeManager: coordinator.themeManager
            )
            .frame(minWidth: 980, idealWidth: 1180, minHeight: 680, idealHeight: 800)
        }
        .commands {
            CommandGroup(after: .appInfo) {
                Button(L10n.tr("update.menu_item")) {
                    UpdateChecker.shared.checkAndPresentSheet()
                }
            }
        }
    }
}

@MainActor
final class LegacyAppDelegate: NSObject, NSApplicationDelegate {
    private var statusItem: NSStatusItem?
    private var popover: NSPopover?
    private var cancellable: AnyCancellable?
    private var fallbackWindow: NSWindow?

    func applicationDidFinishLaunching(_ notification: Notification) {
        let coordinator = AppCoordinator.shared
        coordinator.themeManager.applyWindowAppearance()

        let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        if let button = item.button {
            button.title = "⚡ PCM"
            button.font = NSFont.monospacedSystemFont(ofSize: 11, weight: .medium)
            button.target = self
            button.action = #selector(togglePopover(_:))
        }
        self.statusItem = item

        let pop = NSPopover()
        pop.behavior = .transient
        pop.animates = true
        pop.contentViewController = NSHostingController(
            rootView: MenuBarPopoverViewMacOS12(
                store: coordinator.store,
                client: coordinator.client,
                themeManager: coordinator.themeManager,
                openMainWindow: { [weak self] in
                    self?.openMainWindow()
                }
            )
        )
        self.popover = pop

        cancellable = coordinator.store.$latest
            .receive(on: DispatchQueue.main)
            .sink { [weak self] sample in
                self?.statusItem?.button?.title = Self.formatMenuBarLabel(sample)
            }
    }

    private static func formatMenuBarLabel(_ sample: TelemetrySample?) -> String {
        guard let s = sample else {
            return "⚡ PCM"
        }
        let w = s.pkgW >= 0 ? String(format: "%.1fW", s.pkgW) : "--W"
        let g = String(format: "%.2fGHz", s.freqAllGhz)
        let t = s.pkgTempC > 0 ? String(format: "%.0f°C", s.pkgTempC) : "--°C"
        return "⚡ \(w) · \(g) · \(t)"
    }

    @objc private func togglePopover(_ sender: AnyObject?) {
        guard let pop = popover, let button = statusItem?.button else { return }
        if pop.isShown {
            pop.performClose(sender)
        } else {
            pop.show(relativeTo: button.bounds, of: button, preferredEdge: .minY)
            NSApp.activate(ignoringOtherApps: true)
        }
    }

    private func openMainWindow() {
        popover?.performClose(nil)
        NSApp.activate(ignoringOtherApps: true)

        if let existing = NSApp.windows.first(where: { $0.canBecomeMain && !($0 is NSPanel) }) {
            if existing.isMiniaturized {
                existing.deminiaturize(nil)
            }
            existing.makeKeyAndOrderFront(nil)
            return
        }

        if let fallback = fallbackWindow {
            if fallback.isMiniaturized {
                fallback.deminiaturize(nil)
            }
            fallback.makeKeyAndOrderFront(nil)
            return
        }

        let coordinator = AppCoordinator.shared
        let rootView = DashboardView(
            store: coordinator.store,
            client: coordinator.client,
            themeManager: coordinator.themeManager
        )
        .frame(minWidth: 980, idealWidth: 1180, minHeight: 680, idealHeight: 800)

        let window = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 1180, height: 800),
            styleMask: [.titled, .closable, .miniaturizable, .resizable],
            backing: .buffered,
            defer: false
        )
        window.title = L10n.tr("app.title")
        window.contentViewController = NSHostingController(rootView: rootView)
        window.isReleasedWhenClosed = false
        window.center()
        window.makeKeyAndOrderFront(nil)
        self.fallbackWindow = window
    }
}

private struct MenuBarPopoverViewMacOS12: View {
    @ObservedObject var store: TelemetryStore
    let client: TelemetryClient
    @ObservedObject var themeManager: ThemeManager
    let openMainWindow: () -> Void
    @ObservedObject private var updateChecker = UpdateChecker.shared

    private var palette: ThemePalette {
        themeManager.palette
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                HStack(spacing: 6) {
                    Image(systemName: "bolt.circle.fill")
                        .font(.system(size: 14))
                        .foregroundStyle(palette.powerColor)
                    Text(L10n.tr("app.title"))
                        .font(.system(size: 13, weight: .semibold))
                }
                Spacer()
                Text(store.connectionState.label)
                    .font(.system(size: 10, weight: .semibold))
                    .foregroundStyle(store.connectionState.isLive ? palette.utilColor : .secondary)
                    .padding(.horizontal, 7)
                    .padding(.vertical, 2)
                    .background(
                        (store.connectionState.isLive ? palette.utilColor : Color.secondary).opacity(0.14),
                        in: Capsule()
                    )
            }

            Divider()

            if let s = store.latest {
                VStack(alignment: .leading, spacing: 6) {
                    metricRow(
                        label: L10n.tr("menubar.package_power"),
                        value: s.pkgW >= 0 ? String(format: "%.2f W", s.pkgW) : "--",
                        color: palette.powerColor,
                        bold: true
                    )
                    metricRow(
                        label: L10n.tr("menubar.all_core_freq"),
                        value: String(format: "%.2f GHz", s.freqAllGhz),
                        color: palette.freqColor,
                        bold: true
                    )
                    if s.freqPAvgGhz >= 0 && s.freqEAvgGhz >= 0 {
                        metricRow(
                            label: L10n.tr("menubar.pe_avg"),
                            value: String(format: "%.2f / %.2f GHz", s.freqPAvgGhz, s.freqEAvgGhz),
                            color: .primary,
                            bold: false
                        )
                    }
                    metricRow(
                        label: L10n.tr("menubar.package_temp"),
                        value: s.pkgTempC > 0 ? String(format: "%.0f °C", s.pkgTempC) : "--",
                        color: palette.tempColor,
                        bold: true
                    )
                    metricRow(
                        label: L10n.tr("menubar.util_ipc"),
                        value: String(format: "%.1f%% · %.2f", s.utilPct, s.ipc),
                        color: palette.utilColor,
                        bold: false
                    )
                }
                .font(.system(size: 12))
            } else {
                Text(L10n.tr("menubar.no_stream"))
                    .font(.system(size: 12))
                    .foregroundStyle(.secondary)
            }

            Divider()

            HStack {
                Text(L10n.tr("toolbar.theme.label"))
                    .font(.system(size: 11))
                    .foregroundStyle(.secondary)
                Spacer()
                Menu {
                    ForEach(AppTheme.allCases) { theme in
                        Button {
                            themeManager.current = theme
                        } label: {
                            if theme == themeManager.current {
                                Label(theme.localizedName, systemImage: "checkmark")
                            } else {
                                Text(theme.localizedName)
                            }
                        }
                    }
                } label: {
                    HStack(spacing: 4) {
                        Image(systemName: "paintpalette.fill")
                            .font(.system(size: 10.5))
                            .foregroundStyle(palette.primaryAccent)
                        Text(themeManager.current.localizedName)
                            .font(.system(size: 11, weight: .medium))
                    }
                }
                .menuStyle(.borderedButton)
            }

            if case .updateAvailable(let info) = updateChecker.state {
                MenuBarUpdateBanner(info: info, palette: palette) {
                    openMainWindow()
                    updateChecker.isSheetPresented = true
                }
            }

            HStack {
                Button(L10n.tr("menubar.open_dashboard")) {
                    openMainWindow()
                }
                .buttonStyle(.borderedProminent)
                .tint(palette.primaryAccent)

                if !store.connectionState.isLive {
                    Button(L10n.tr("menubar.start")) {
                        client.startDriverAndHelper(intervalMs: store.samplingIntervalMs)
                    }
                    .buttonStyle(.bordered)
                }

                Spacer()

                Button(L10n.tr("menubar.quit")) {
                    client.stop()
                    NSApp.terminate(nil)
                }
                .buttonStyle(.bordered)
            }
        }
        .padding(12)
        .frame(width: 295)
        .background(palette.windowBackground)
        .preferredColorScheme(themeManager.current.preferredColorScheme)
    }

    private func metricRow(label: String, value: String, color: Color, bold: Bool) -> some View {
        HStack {
            Text(label)
                .foregroundStyle(.secondary)
            Spacer()
            Text(value)
                .font(.system(size: 12, weight: bold ? .semibold : .regular, design: .monospaced))
                .monospacedDigit()
                .foregroundStyle(color)
        }
    }
}
