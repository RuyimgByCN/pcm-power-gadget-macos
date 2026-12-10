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
    }

    private var menuBarLabel: String {
        guard let s = coordinator.store.latest else {
            return "⚡ PCM"
        }
        let w = s.pkgW >= 0 ? String(format: "%.1fW", s.pkgW) : "--W"
        let g = String(format: "%.2fGHz", s.freqAllGhz)
        let t = s.pkgTempC > 0 ? String(format: "%.0f°C", s.pkgTempC) : "--°C"
        return "⚡ \(w) · \(g) · \(t)"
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
                Grid(alignment: .leading, horizontalSpacing: 16, verticalSpacing: 6) {
                    GridRow {
                        Text(L10n.tr("menubar.package_power")).foregroundStyle(.secondary)
                        Text(s.pkgW >= 0 ? String(format: "%.2f W", s.pkgW) : "--")
                            .font(.system(size: 12, weight: .semibold, design: .monospaced))
                            .monospacedDigit()
                            .foregroundStyle(palette.powerColor)
                    }
                    GridRow {
                        Text(L10n.tr("menubar.all_core_freq")).foregroundStyle(.secondary)
                        Text(String(format: "%.2f GHz", s.freqAllGhz))
                            .font(.system(size: 12, weight: .semibold, design: .monospaced))
                            .monospacedDigit()
                            .foregroundStyle(palette.freqColor)
                    }
                    if s.freqPAvgGhz >= 0 && s.freqEAvgGhz >= 0 {
                        GridRow {
                            Text(L10n.tr("menubar.pe_avg")).foregroundStyle(.secondary)
                            Text(String(format: "%.2f / %.2f GHz", s.freqPAvgGhz, s.freqEAvgGhz))
                                .font(.system(size: 12, design: .monospaced))
                                .monospacedDigit()
                        }
                    }
                    GridRow {
                        Text(L10n.tr("menubar.package_temp")).foregroundStyle(.secondary)
                        Text(s.pkgTempC > 0 ? String(format: "%.0f °C", s.pkgTempC) : "--")
                            .font(.system(size: 12, weight: .semibold, design: .monospaced))
                            .monospacedDigit()
                            .foregroundStyle(palette.tempColor)
                    }
                    GridRow {
                        Text(L10n.tr("menubar.util_ipc")).foregroundStyle(.secondary)
                        Text(String(format: "%.1f%% · %.2f", s.utilPct, s.ipc))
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
}
