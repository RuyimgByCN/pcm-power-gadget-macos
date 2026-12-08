import AppKit
import Combine
import SwiftUI

@MainActor
final class AppCoordinator: ObservableObject {
    static let shared = AppCoordinator()

    let store = TelemetryStore()
    let client: TelemetryClient

    private init() {
        self.client = TelemetryClient(store: store)
        self.client.start()
    }
}

@main
struct PCMPowerGadgetApp: App {
    @NSApplicationDelegateAdaptor(LegacyAppDelegate.self) private var appDelegate
    @ObservedObject private var coordinator = AppCoordinator.shared

    var body: some Scene {
        WindowGroup(L10n.tr("app.title")) {
            DashboardView(store: coordinator.store, client: coordinator.client)
                .frame(minWidth: 980, idealWidth: 1140, minHeight: 680, idealHeight: 780)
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
        let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        if let button = item.button {
            button.title = "⚡ PCM"
            button.font = NSFont.monospacedSystemFont(ofSize: 11, weight: .medium)
            button.target = self
            button.action = #selector(togglePopover(_:))
        }
        self.statusItem = item

        let coordinator = AppCoordinator.shared
        let pop = NSPopover()
        pop.behavior = .transient
        pop.animates = true
        pop.contentViewController = NSHostingController(
            rootView: MenuBarPopoverViewMacOS12(
                store: coordinator.store,
                client: coordinator.client,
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
        let rootView = DashboardView(store: coordinator.store, client: coordinator.client)
            .frame(minWidth: 980, idealWidth: 1140, minHeight: 680, idealHeight: 780)
        let window = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 1140, height: 780),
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
    let openMainWindow: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text(L10n.tr("app.title"))
                    .font(.system(size: 13, weight: .semibold))
                Spacer()
                Text(store.connectionState.label)
                    .font(.system(size: 10, weight: .medium))
                    .foregroundStyle(store.connectionState.isLive ? .green : .secondary)
            }

            Divider()

            if let s = store.latest {
                VStack(alignment: .leading, spacing: 6) {
                    metricRow(
                        label: L10n.tr("menubar.package_power"),
                        value: s.pkgW >= 0 ? String(format: "%.2f W", s.pkgW) : "--",
                        bold: true
                    )
                    metricRow(
                        label: L10n.tr("menubar.all_core_freq"),
                        value: String(format: "%.2f GHz", s.freqAllGhz),
                        bold: true
                    )
                    if s.freqPAvgGhz >= 0 && s.freqEAvgGhz >= 0 {
                        metricRow(
                            label: L10n.tr("menubar.pe_avg"),
                            value: String(format: "%.2f / %.2f GHz", s.freqPAvgGhz, s.freqEAvgGhz),
                            bold: false
                        )
                    }
                    metricRow(
                        label: L10n.tr("menubar.package_temp"),
                        value: s.pkgTempC > 0 ? String(format: "%.0f °C", s.pkgTempC) : "--",
                        bold: true
                    )
                    metricRow(
                        label: L10n.tr("menubar.util_ipc"),
                        value: String(format: "%.1f%% · %.2f", s.utilPct, s.ipc),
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
                Button(L10n.tr("menubar.open_dashboard")) {
                    openMainWindow()
                }
                .buttonStyle(.borderedProminent)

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
        .frame(width: 280)
    }

    private func metricRow(label: String, value: String, bold: Bool) -> some View {
        HStack {
            Text(label)
                .foregroundStyle(.secondary)
            Spacer()
            Text(value)
                .font(.system(size: 12, weight: bold ? .semibold : .regular, design: .monospaced))
        }
    }
}
