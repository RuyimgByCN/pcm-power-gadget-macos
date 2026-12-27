import AppKit
import SwiftUI

@MainActor
final class AppCoordinator: ObservableObject {
    let store = TelemetryStore()
    let client: TelemetryClient
    let themeManager = ThemeManager.shared

    init() {
        self.client = TelemetryClient(store: store)
        self.client.start()
        self.themeManager.applyWindowAppearance()
    }
}

@main
struct PCMPowerGadgetApp: App {
    @StateObject private var coordinator = AppCoordinator()
    @Environment(\.openWindow) private var openWindow

    var body: some Scene {
        WindowGroup(L10n.tr("app.title"), id: "main") {
            DashboardView(
                store: coordinator.store,
                client: coordinator.client,
                themeManager: coordinator.themeManager
            )
        }
        .defaultSize(width: 1180, height: 800)
        .commands {
            CommandGroup(after: .appInfo) {
                Button(L10n.tr("update.menu_item")) {
                    UpdateChecker.shared.checkAndPresentSheet()
                }
            }
        }

        MenuBarExtra {
            MenuBarPopoverView(
                store: coordinator.store,
                client: coordinator.client,
                themeManager: coordinator.themeManager,
                openMainWindow: {
                    NSApp.activate(ignoringOtherApps: true)
                    openWindow(id: "main")
                }
            )
        } label: {
            Text(menuBarLabel)
                .font(.system(size: 11, weight: .medium, design: .monospaced))
        }
        .menuBarExtraStyle(.window)

        Settings {
            AppSettingsForm(
                store: coordinator.store,
                client: coordinator.client,
                themeManager: coordinator.themeManager
            )
        }
    }

    private var menuBarLabel: String {
        guard let sample = coordinator.store.latest else {
            return "⚡ PCM"
        }
        let watts = sample.menuPackageWatts >= 0 ? String(format: "%.1fW", sample.menuPackageWatts) : "--W"
        let gigahertz = String(format: "%.2fGHz", sample.freqAllGhz)
        let temp = sample.pkgTempC > 0 ? String(format: "%.0f°C", sample.pkgTempC) : "--°C"
        return "⚡ \(watts) · \(gigahertz) · \(temp)"
    }
}

private struct MenuBarPopoverView: View {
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
                Button {
                    AppSettingsOpener.open(store: store, client: client, themeManager: themeManager)
                } label: {
                    Image(systemName: "gearshape")
                }
                .buttonStyle(.borderless)
                .help(L10n.tr("settings.title"))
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

            if let sample = store.latest {
                Grid(alignment: .leading, horizontalSpacing: 16, verticalSpacing: 6) {
                    GridRow {
                        Text(L10n.tr("menubar.package_power")).foregroundStyle(.secondary)
                        Text(sample.pkgW >= 0 ? String(format: "%.2f W", sample.pkgW) : "--")
                            .font(.system(size: 12, weight: .semibold, design: .monospaced))
                            .monospacedDigit()
                            .foregroundStyle(palette.powerColor)
                    }
                    GridRow {
                        Text(L10n.tr("menubar.all_core_freq")).foregroundStyle(.secondary)
                        Text(String(format: "%.2f GHz", sample.freqAllGhz))
                            .font(.system(size: 12, weight: .semibold, design: .monospaced))
                            .monospacedDigit()
                            .foregroundStyle(palette.freqColor)
                    }
                    if sample.freqPAvgGhz >= 0 && sample.freqEAvgGhz >= 0 {
                        GridRow {
                            Text(L10n.tr("menubar.pe_avg")).foregroundStyle(.secondary)
                            Text(String(format: "%.2f / %.2f GHz", sample.freqPAvgGhz, sample.freqEAvgGhz))
                                .font(.system(size: 12, design: .monospaced))
                                .monospacedDigit()
                        }
                    }
                    GridRow {
                        Text(L10n.tr("menubar.package_temp")).foregroundStyle(.secondary)
                        Text(sample.pkgTempC > 0 ? String(format: "%.0f °C", sample.pkgTempC) : "--")
                            .font(.system(size: 12, weight: .semibold, design: .monospaced))
                            .monospacedDigit()
                            .foregroundStyle(palette.tempColor)
                    }
                    GridRow {
                        Text(L10n.tr("menubar.util_ipc")).foregroundStyle(.secondary)
                        Text(String(format: "%.1f%% · %.2f", sample.utilPct, sample.ipc))
                            .font(.system(size: 12, design: .monospaced))
                            .monospacedDigit()
                            .foregroundStyle(palette.utilColor)
                    }
                }
                .font(.system(size: 12))
            } else {
                Text(L10n.tr("menubar.no_stream"))
                    .font(.system(size: 12))
                    .foregroundStyle(.secondary)
            }

            Divider()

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
}
