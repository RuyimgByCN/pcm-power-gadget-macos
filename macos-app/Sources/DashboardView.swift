import AppKit
import SwiftUI

enum DashboardTab: String, CaseIterable, Identifiable {
    case overview
    case perCore
    case analysis
    case hardware
    var id: String { rawValue }
    var title: String {
        switch self {
        case .overview: return L10n.tr("tab.overview")
        case .perCore: return L10n.tr("tab.per_core")
        case .analysis: return L10n.tr("tab.analysis")
        case .hardware: return L10n.tr("tab.hardware")
        }
    }
    var icon: String {
        switch self {
        case .overview: return "chart.xyaxis.line"
        case .perCore: return "cpu"
        case .analysis: return "waveform.path.ecg"
        case .hardware: return "server.rack"
        }
    }
}

private struct SelectedCoreItem: Identifiable {
    let id: Int
}

struct DashboardView: View {
    @ObservedObject var store: TelemetryStore
    let client: TelemetryClient
    @ObservedObject var themeManager: ThemeManager
    @ObservedObject private var updateChecker = UpdateChecker.shared

    @State private var selectedTab: DashboardTab = .overview
    @State private var copiedCommand = false
    @State private var selectedCoreItem: SelectedCoreItem?

    private let intervals = [250, 500, 1000, 2000]

    init(store: TelemetryStore, client: TelemetryClient, themeManager: ThemeManager) {
        self.store = store
        self.client = client
        self.themeManager = themeManager
    }

    private var palette: ThemePalette {
        themeManager.palette
    }

    var body: some View {
        ZStack {
            palette.windowBackground
                .ignoresSafeArea()

            VStack(spacing: 0) {
                LinearGradient(
                    colors: [palette.windowTopGlow, Color.clear],
                    startPoint: .top,
                    endPoint: .bottom
                )
                .frame(height: 180)
                Spacer(minLength: 0)
            }
            .ignoresSafeArea()
            .allowsHitTesting(false)

            VStack(spacing: 0) {
                headerToolbar

                Rectangle()
                    .fill(palette.dividerColor)
                    .frame(height: 1)

                ScrollView {
                    VStack(spacing: 14) {
                        if !store.connectionState.isLive {
                            connectionBanner
                        }

                        if selectedTab == .overview || selectedTab == .analysis {
                            ThrottleStatusStrip(sample: store.latest, hardware: store.hardwareInfo, palette: palette)
                        }

                        kpiRow

                        switch selectedTab {
                        case .overview:
                            overviewChartsGrid
                        case .perCore:
                            perCoreMonitorView
                        case .analysis:
                            AnalysisTabView(store: store, client: client, palette: palette)
                        case .hardware:
                            HardwareAndApiTabView(store: store, palette: palette)
                        }

                        footerStatusStrip
                    }
                    .padding(16)
                }
            }
        }
        .frame(minWidth: 980, minHeight: 680)
        .preferredColorScheme(themeManager.current.preferredColorScheme)
        .sheet(item: $selectedCoreItem) { item in
            CoreDetailSheet(store: store, coreId: item.id, palette: palette)
        }
        .sheet(isPresented: $updateChecker.isSheetPresented) {
            UpdateCheckSheet(checker: updateChecker, palette: palette)
        }
        .onAppear {
            themeManager.applyWindowAppearance()
            updateChecker.checkOnStartupIfNeeded()
        }
    }

    private var headerToolbar: some View {
        VStack(spacing: 8) {
            HStack(spacing: 12) {
                HStack(spacing: 10) {
                    ZStack {
                        RoundedRectangle(cornerRadius: 9, style: .continuous)
                            .fill(
                                LinearGradient(
                                    colors: [palette.powerColor, palette.primaryAccent],
                                    startPoint: .topLeading,
                                    endPoint: .bottomTrailing
                                )
                            )
                            .frame(width: 34, height: 34)
                        Image(systemName: "bolt.fill")
                            .font(.system(size: 16, weight: .bold))
                            .foregroundStyle(.white)
                    }
                    .shadow(color: palette.powerColor.opacity(0.28), radius: 5, x: 0, y: 2)

                    VStack(alignment: .leading, spacing: 3) {
                        Text(store.hardwareInfo?.cpuBrand ?? L10n.tr("app.title"))
                            .font(.system(size: 14, weight: .semibold))
                            .lineLimit(1)
                        HStack(spacing: 6) {
                            statusPill
                            if let hw = store.hardwareInfo {
                                Text(hw.isHybrid
                                     ? L10n.fmt("toolbar.threads_hybrid_fmt", hw.numPCores, hw.numECores, hw.numLogicalCores)
                                     : L10n.fmt("toolbar.threads_logical_fmt", hw.numLogicalCores))
                                    .font(.system(size: 10.5, weight: .medium))
                                    .foregroundStyle(.secondary)
                                    .lineLimit(1)
                                    .padding(.horizontal, 7)
                                    .padding(.vertical, 2)
                                    .background(palette.chipBackground, in: Capsule())

                                if hw.nominalGhz > 0 {
                                    Text(L10n.fmt("toolbar.base_ghz_fmt", hw.nominalGhz))
                                        .font(.system(size: 10.5, weight: .medium, design: .monospaced))
                                        .monospacedDigit()
                                        .foregroundStyle(.secondary)
                                        .lineLimit(1)
                                        .padding(.horizontal, 7)
                                        .padding(.vertical, 2)
                                        .background(palette.chipBackground, in: Capsule())
                                }
                            }
                        }
                    }
                }
                .layoutPriority(0)

                Spacer(minLength: 12)

                HStack(spacing: 8) {
                    themeMenu
                        .fixedSize(horizontal: true, vertical: false)

                    Picker(L10n.tr("toolbar.interval.label"), selection: $store.samplingIntervalMs) {
                        ForEach(intervals, id: \.self) { ms in
                            Text(String(format: "%d ms", ms)).tag(ms)
                        }
                    }
                    .labelsHidden()
                    .help(L10n.tr("toolbar.interval.help"))
                    .frame(width: 96)
                    .onChangeCompat(of: store.samplingIntervalMs) { newVal in
                        if store.isDemoMode {
                            store.startDemoMode()
                        } else if store.connectionState.isLive {
                            client.startDriverAndHelper(intervalMs: newVal, pmuPreset: store.selectedPmuPreset.rawValue)
                        }
                    }

                    Button {
                        store.isPaused.toggle()
                    } label: {
                        Label(store.isPaused ? L10n.tr("toolbar.resume") : L10n.tr("toolbar.pause"),
                              systemImage: store.isPaused ? "play.fill" : "pause.fill")
                    }
                    .buttonStyle(.bordered)
                    .fixedSize(horizontal: true, vertical: false)

                    Button {
                        store.toggleRecordingCSV()
                    } label: {
                        Label(
                            store.isRecordingCSV ? L10n.fmt("toolbar.stop_csv_fmt", store.recordedRowsCount) : L10n.tr("toolbar.record_csv"),
                            systemImage: store.isRecordingCSV ? "stop.circle.fill" : "record.circle"
                        )
                    }
                    .buttonStyle(.bordered)
                    .tint(store.isRecordingCSV ? .red : palette.primaryAccent)
                    .fixedSize(horizontal: true, vertical: false)

                    if store.connectionState.isLive {
                        Button(L10n.tr("toolbar.stop_helper")) {
                            client.stopHelper()
                        }
                        .buttonStyle(.bordered)
                        .disabled(store.isAdminActionInFlight)
                        .fixedSize(horizontal: true, vertical: false)
                    } else {
                        Button {
                            client.startDriverAndHelper(intervalMs: store.samplingIntervalMs, pmuPreset: store.selectedPmuPreset.rawValue)
                        } label: {
                            if store.isAdminActionInFlight {
                                ProgressView().controlSize(.small)
                            } else {
                                Label(L10n.tr("toolbar.start_hardware"), systemImage: "play.circle.fill")
                            }
                        }
                        .buttonStyle(.borderedProminent)
                        .tint(palette.primaryAccent)
                        .disabled(store.isAdminActionInFlight)
                        .fixedSize(horizontal: true, vertical: false)
                    }

                    Button(store.isDemoMode ? L10n.tr("toolbar.exit_demo") : L10n.tr("toolbar.demo")) {
                        if store.isDemoMode {
                            store.stopDemoMode()
                            client.refreshEnvironmentStatus()
                        } else {
                            store.startDemoMode()
                        }
                    }
                    .buttonStyle(.bordered)
                    .tint(store.isDemoMode ? .purple : .secondary)
                    .fixedSize(horizontal: true, vertical: false)
                }
            }

            HStack(spacing: 12) {
                tabSwitcher
                Spacer()
                if let latest = store.latest {
                    Text(String(format: "%.1fs · %d samples", latest.elapsedS, store.samples.count))
                        .font(.system(size: 10.5, weight: .medium, design: .monospaced))
                        .monospacedDigit()
                        .foregroundStyle(.secondary)
                        .padding(.horizontal, 8)
                        .padding(.vertical, 3)
                        .background(palette.chipBackground, in: Capsule())
                }
                if case .updateAvailable(let info) = updateChecker.state {
                    updateAvailablePill(info)
                }
                githubStarPill
            }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 10)
        .background(palette.toolbarBackground)
    }

    private var githubStarPill: some View {
        Button {
            if let url = URL(string: "https://github.com/RuyimgByCN/pcm-power-gadget-macos") {
                NSWorkspace.shared.open(url)
            }
        } label: {
            HStack(spacing: 4) {
                Image(systemName: "star.fill")
                    .font(.system(size: 10, weight: .semibold))
                Text(L10n.tr("toolbar.star"))
                    .font(.system(size: 10.5, weight: .medium))
                    .lineLimit(1)
            }
            .fixedSize(horizontal: true, vertical: false)
            .foregroundStyle(palette.powerColor)
            .padding(.horizontal, 9)
            .padding(.vertical, 3.5)
            .background(palette.powerColor.opacity(0.12), in: Capsule())
            .overlay(
                Capsule().strokeBorder(palette.powerColor.opacity(0.30), lineWidth: 0.8)
            )
            .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .help(L10n.tr("toolbar.star.help"))
    }

    private func updateAvailablePill(_ info: ReleaseUpdateInfo) -> some View {
        Button {
            updateChecker.isSheetPresented = true
        } label: {
            HStack(spacing: 4) {
                Image(systemName: "arrow.down.circle.fill")
                    .font(.system(size: 10, weight: .semibold))
                Text(L10n.fmt("update.available_pill_fmt", info.version))
                    .font(.system(size: 10.5, weight: .semibold, design: .monospaced))
                    .lineLimit(1)
            }
            .fixedSize(horizontal: true, vertical: false)
            .foregroundStyle(palette.utilColor)
            .padding(.horizontal, 9)
            .padding(.vertical, 3.5)
            .background(palette.utilColor.opacity(0.14), in: Capsule())
            .overlay(
                Capsule().strokeBorder(palette.utilColor.opacity(0.35), lineWidth: 0.8)
            )
            .contentShape(Capsule())
        }
        .buttonStyle(.plain)
    }

    private var tabSwitcher: some View {
        HStack(spacing: 4) {
            ForEach(DashboardTab.allCases) { tab in
                let isSelected = (selectedTab == tab)
                Button {
                    selectedTab = tab
                } label: {
                    HStack(spacing: 5) {
                        Image(systemName: tab.icon)
                            .font(.system(size: 11, weight: .semibold))
                        Text(tab.title)
                            .font(.system(size: 12, weight: isSelected ? .semibold : .medium))
                            .lineLimit(1)
                    }
                    .fixedSize(horizontal: true, vertical: false)
                    .padding(.horizontal, 12)
                    .padding(.vertical, 5)
                    .background(
                        RoundedRectangle(cornerRadius: 7, style: .continuous)
                            .fill(isSelected ? palette.primaryAccent.opacity(0.20) : Color.clear)
                    )
                    .overlay(
                        RoundedRectangle(cornerRadius: 7, style: .continuous)
                            .strokeBorder(isSelected ? palette.primaryAccent.opacity(0.42) : Color.clear, lineWidth: 1)
                    )
                    .foregroundStyle(isSelected ? palette.primaryAccent : .secondary)
                    .contentShape(RoundedRectangle(cornerRadius: 7, style: .continuous))
                }
                .buttonStyle(.plain)
            }
        }
        .padding(3)
        .background(
            RoundedRectangle(cornerRadius: 9, style: .continuous)
                .fill(palette.chipBackground)
        )
        .overlay(
            RoundedRectangle(cornerRadius: 9, style: .continuous)
                .strokeBorder(palette.cardBorder, lineWidth: 1)
        )
    }

    private var themeMenu: some View {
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
            HStack(spacing: 5) {
                Image(systemName: "paintpalette.fill")
                    .font(.system(size: 11.5))
                    .foregroundStyle(palette.primaryAccent)
                HStack(spacing: 2) {
                    ForEach(Array(palette.previewSwatches.prefix(2).enumerated()), id: \.offset) { _, swatch in
                        Circle()
                            .fill(swatch)
                            .frame(width: 6, height: 6)
                            .overlay(Circle().strokeBorder(Color.primary.opacity(0.25), lineWidth: 0.5))
                    }
                }
                Text(themeManager.current.localizedName)
                    .font(.system(size: 11.5, weight: .medium))
                    .lineLimit(1)
            }
            .padding(.horizontal, 8)
            .padding(.vertical, 4)
        }
        .menuStyle(.borderedButton)
        .help(L10n.tr("toolbar.theme.help"))
    }

    private var statusPill: some View {
        let color: Color = {
            switch store.connectionState {
            case .connectedLive: return palette.utilColor
            case .demoMode: return .purple
            case .waitingForHelper: return .yellow
            case .disconnected: return .secondary
            case .error: return palette.tempColor
            }
        }()
        return HStack(spacing: 5) {
            Circle().fill(color).frame(width: 7, height: 7)
            Text(store.connectionState.label)
                .font(.system(size: 10.5, weight: .semibold))
                .foregroundStyle(color == .secondary ? .secondary : color)
        }
        .padding(.horizontal, 7)
        .padding(.vertical, 2)
        .background(color.opacity(0.14), in: Capsule())
        .overlay(Capsule().strokeBorder(color.opacity(0.25), lineWidth: 0.75))
    }

    private var connectionBanner: some View {
        let bannerAccent: Color = store.isDemoMode ? .purple : palette.powerColor
        return VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .center, spacing: 10) {
                ZStack {
                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                        .fill(bannerAccent.opacity(0.16))
                        .frame(width: 32, height: 32)
                    Image(systemName: store.isDemoMode ? "sparkles.tv" : "cpu")
                        .font(.system(size: 16, weight: .semibold))
                        .foregroundStyle(bannerAccent)
                }

                VStack(alignment: .leading, spacing: 2) {
                    if store.isDemoMode {
                        Text(L10n.tr("banner.demo.title"))
                            .font(.system(size: 13, weight: .semibold))
                        Text(L10n.tr("banner.demo.subtitle"))
                            .font(.system(size: 11))
                            .foregroundStyle(.secondary)
                    } else {
                        Text(store.driverLoaded
                             ? L10n.tr("banner.driver_loaded.title")
                             : L10n.tr("banner.driver_missing.title"))
                            .font(.system(size: 13, weight: .semibold))
                        Text(L10n.tr("banner.driver.subtitle"))
                            .font(.system(size: 11))
                            .foregroundStyle(.secondary)
                    }
                }
                Spacer()
                Button(copiedCommand ? L10n.tr("banner.copied") : L10n.tr("banner.copy_cmd")) {
                    let installScript = TelemetryClient.locateScript(named: "install-kext.sh")
                        ?? "/Applications/PCM Power Gadget.app/Contents/Resources/scripts/install-kext.sh"
                    let helperScript = TelemetryClient.locateScript(named: "run-helper.sh")
                        ?? "/Applications/PCM Power Gadget.app/Contents/Resources/scripts/run-helper.sh"
                    let cmd = "sudo \"\(installScript)\" && sudo \"\(helperScript)\" start \(store.samplingIntervalMs)"
                    NSPasteboard.general.clearContents()
                    NSPasteboard.general.setString(cmd, forType: .string)
                    copiedCommand = true
                    DispatchQueue.main.asyncAfter(deadline: .now() + 2.0) {
                        copiedCommand = false
                    }
                }
                .buttonStyle(.bordered)
            }

            if let err = store.lastActionError {
                Text(err)
                    .font(.system(size: 11))
                    .foregroundStyle(.red)
            }
            if let csvPath = store.lastSavedCSVPath {
                Text(L10n.fmt("banner.saved_csv_fmt", csvPath))
                    .font(.system(size: 11))
                    .foregroundStyle(palette.utilColor)
            }
        }
        .padding(12)
        .background(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .fill(store.isDemoMode ? Color.purple.opacity(0.09) : palette.bannerBackground)
        )
        .overlay(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .strokeBorder(store.isDemoMode ? Color.purple.opacity(0.28) : palette.bannerBorder, lineWidth: 1)
        )
    }

    private var kpiRow: some View {
        let pkgStats = store.stats(for: \.pkgW)
        let freqStats = store.stats(for: \.freqAllGhz)
        let tempStats = store.stats(for: \.pkgTempC)
        let utilStats = store.stats(for: \.utilPct)
        let latest = store.latest
        let recent = Array(store.samples.suffix(32))

        let pkgSeries = recent.map(\.pkgW).filter { $0 >= 0 && $0.isFinite }
        let freqSeries = recent.map(\.freqAllGhz).filter { $0 >= 0 && $0.isFinite }
        let tempSeries = recent.map(\.pkgTempC).filter { $0 > 0 && $0.isFinite }
        let utilSeries = recent.map(\.utilPct).filter { $0 >= 0 && $0.isFinite }

        let powerCeiling: Double = {
            if let pl2 = store.hardwareInfo?.pl2Watts, pl2 > 0 { return pl2 }
            if let pl1 = store.hardwareInfo?.pl1Watts, pl1 > 0 { return pl1 * 1.5 }
            return max(65.0, pkgStats.max * 1.15)
        }()
        let pkgProgress = latest.flatMap { $0.pkgW >= 0 ? min(1.0, max(0.0, $0.pkgW / max(1.0, powerCeiling))) : nil }

        let freqCeiling = max(5.2, freqStats.max * 1.08)
        let freqProgress = latest.map { min(1.0, max(0.0, $0.freqAllGhz / freqCeiling)) }

        let tjMax = Double(store.hardwareInfo?.tjMaxC ?? 100)
        let tempProgress = latest.flatMap { $0.pkgTempC > 0 ? min(1.0, max(0.0, $0.pkgTempC / max(60.0, tjMax))) : nil }

        let utilProgress = latest.map { min(1.0, max(0.0, $0.utilPct / 100.0)) }

        return HStack(spacing: 12) {
            KPICard(
                title: L10n.tr("kpi.pkg_power"),
                icon: "bolt.fill",
                value: latest.map { $0.pkgW >= 0 ? String(format: "%.1f W", $0.pkgW) : "-- W" } ?? "-- W",
                detail: latest.map {
                    let ia = $0.iaW >= 0 ? L10n.fmt("kpi.ia_fmt", $0.iaW) : L10n.tr("kpi.ia_na")
                    let gt = $0.gtW >= 0 ? L10n.fmt("kpi.gt_fmt", $0.gtW) : L10n.tr("kpi.gt_na")
                    return "\(ia) · \(gt)"
                } ?? L10n.tr("kpi.awaiting"),
                footer: L10n.fmt("kpi.min_avg_max_w_fmt", pkgStats.min, pkgStats.avg, pkgStats.max),
                sparkline: pkgSeries,
                progress: pkgProgress,
                accent: palette.powerColor,
                palette: palette
            )

            KPICard(
                title: L10n.tr("kpi.core_freq"),
                icon: "speedometer",
                value: latest.map { String(format: "%.2f GHz", $0.freqAllGhz) } ?? "-- GHz",
                detail: latest.map {
                    if $0.freqPAvgGhz >= 0 && $0.freqEAvgGhz >= 0 {
                        return L10n.fmt("kpi.pe_ghz_fmt", $0.freqPAvgGhz, $0.freqEAvgGhz)
                    }
                    return L10n.fmt("kpi.peak_ghz_fmt", $0.freqMaxGhz)
                } ?? L10n.tr("kpi.awaiting"),
                footer: L10n.fmt("kpi.min_avg_max_ghz_fmt", freqStats.min, freqStats.avg, freqStats.max),
                sparkline: freqSeries,
                progress: freqProgress,
                accent: palette.freqColor,
                palette: palette
            )

            KPICard(
                title: L10n.tr("kpi.pkg_temp"),
                icon: "thermometer",
                value: latest.map { $0.pkgTempC > 0 ? String(format: "%.0f °C", $0.pkgTempC) : "-- °C" } ?? "-- °C",
                detail: latest.map {
                    L10n.fmt("kpi.hot_core_margin_fmt", $0.maxCoreTempC, $0.pkgThermalHeadroomC)
                } ?? L10n.tr("kpi.awaiting"),
                footer: L10n.fmt("kpi.min_avg_max_c_fmt", tempStats.min, tempStats.avg, tempStats.max),
                sparkline: tempSeries,
                progress: tempProgress,
                accent: palette.tempColor,
                palette: palette
            )

            KPICard(
                title: L10n.tr("kpi.util_ipc"),
                icon: "gauge",
                value: latest.map { String(format: "%.1f%%", $0.utilPct) } ?? "-- %",
                detail: latest.map {
                    var s = L10n.fmt("kpi.ipc_fmt", $0.ipc)
                    if $0.memReadGbs >= 0 {
                        s += L10n.fmt("kpi.mem_bw_fmt", $0.memReadGbs + max(0, $0.memWriteGbs))
                    }
                    return s
                } ?? L10n.tr("kpi.awaiting"),
                footer: L10n.fmt("kpi.min_avg_max_pct_fmt", utilStats.min, utilStats.avg, utilStats.max),
                sparkline: utilSeries,
                progress: utilProgress,
                accent: palette.utilColor,
                palette: palette
            )
        }
    }

    private var overviewChartsGrid: some View {
        VStack(spacing: 12) {
            HStack(spacing: 12) {
                PowerChartCard(samples: store.samples, hardware: store.hardwareInfo, palette: palette)
                FrequencyChartCard(samples: store.samples, hardware: store.hardwareInfo, palette: palette)
            }
            HStack(spacing: 12) {
                TemperatureChartCard(samples: store.samples, hardware: store.hardwareInfo, palette: palette)
                UtilizationIPCChartCard(samples: store.samples, palette: palette)
            }
        }
    }

    private var perCoreMonitorView: some View {
        let cores = store.latest?.cores ?? []
        let pCores = cores.filter { $0.type == "P" || $0.type == "C" }
        let eCores = cores.filter { $0.type == "E" }

        return VStack(alignment: .leading, spacing: 14) {
            if cores.isEmpty {
                VStack(spacing: 10) {
                    Image(systemName: "cpu")
                        .font(.system(size: 28, weight: .medium))
                        .foregroundStyle(palette.primaryAccent.opacity(0.6))
                    Text(L10n.tr("percore.empty"))
                        .font(.system(size: 12.5))
                        .foregroundStyle(.secondary)
                        .multilineTextAlignment(.center)
                }
                .frame(maxWidth: .infinity, minHeight: 240)
                .background(
                    RoundedRectangle(cornerRadius: 14, style: .continuous)
                        .fill(palette.cardBackground)
                )
                .overlay(
                    RoundedRectangle(cornerRadius: 14, style: .continuous)
                        .strokeBorder(palette.cardBorder, lineWidth: 1)
                )
            } else {
                Text(L10n.tr("percore.click_hint"))
                    .font(.system(size: 11))
                    .foregroundStyle(.secondary)

                if !pCores.isEmpty {
                    CoreGroupSection(
                        title: eCores.isEmpty ? L10n.tr("percore.group.logical") : L10n.tr("percore.group.p_cores"),
                        accent: palette.pCoreColor,
                        cores: pCores,
                        tjMax: Double(store.hardwareInfo?.tjMaxC ?? 100),
                        palette: palette,
                        onSelectCore: { cid in
                            selectedCoreItem = SelectedCoreItem(id: cid)
                        }
                    )
                }
                if !eCores.isEmpty {
                    CoreGroupSection(
                        title: L10n.tr("percore.group.e_cores"),
                        accent: palette.eCoreColor,
                        cores: eCores,
                        tjMax: Double(store.hardwareInfo?.tjMaxC ?? 100),
                        palette: palette,
                        onSelectCore: { cid in
                            selectedCoreItem = SelectedCoreItem(id: cid)
                        }
                    )
                }
            }
        }
    }

    private var footerStatusStrip: some View {
        let s = store.latest
        let driverStr = store.driverLoaded ? L10n.tr("footer.driver_loaded") : L10n.tr("footer.driver_unloaded")
        return HStack(spacing: 8) {
            footerChip(
                text: L10n.fmt("footer.driver_fmt", driverStr),
                color: store.driverLoaded ? palette.utilColor : .secondary
            )
            if let s {
                footerChip(text: L10n.fmt("footer.energy_fmt", s.cumPkgJ), color: .primary)
                if s.dramW >= 0 {
                    footerChip(text: L10n.fmt("footer.dram_fmt", s.dramW), color: palette.dramColor)
                }
                if s.pc2Pct >= 0 {
                    footerChip(text: L10n.fmt("footer.pkg_c2_fmt", s.pc2Pct), color: .secondary)
                }
                if s.pc3Pct >= 0 {
                    footerChip(text: String(format: "C3: %.0f%%", s.pc3Pct), color: .secondary)
                }
                if s.pc6Pct >= 0 {
                    footerChip(text: String(format: "C6: %.0f%%", s.pc6Pct), color: .secondary)
                }
                if s.pc8Pct >= 0 {
                    footerChip(text: String(format: "C8: %.0f%%", s.pc8Pct), color: .secondary)
                }
                if s.memReadGbs >= 0 {
                    footerChip(
                        text: L10n.fmt("footer.mem_rw_fmt", s.memReadGbs, max(0, s.memWriteGbs)),
                        color: palette.iaColor
                    )
                }
            }
            Spacer(minLength: 8)
            if let hw = store.hardwareInfo {
                Text(String(format: "CPUID %d:%d (0x%X) · TjMax %d°C", hw.cpuFamily, hw.cpuModel, hw.cpuModel, hw.tjMaxC))
                    .font(.system(size: 10.5, design: .monospaced))
                    .monospacedDigit()
                    .foregroundStyle(.secondary)
            }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
        .background(
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .fill(palette.cardBackground)
        )
        .overlay(
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .strokeBorder(palette.cardBorder, lineWidth: 1)
        )
    }

    private func footerChip(text: String, color: Color) -> some View {
        Text(text)
            .font(.system(size: 10.5, weight: .medium, design: .monospaced))
            .monospacedDigit()
            .foregroundStyle(color)
            .padding(.horizontal, 7)
            .padding(.vertical, 3)
            .background(palette.chipBackground, in: RoundedRectangle(cornerRadius: 6, style: .continuous))
    }
}

private struct SparklineView: View {
    let values: [Double]
    let color: Color

    var body: some View {
        Canvas { context, size in
            guard values.count >= 2, size.width > 2, size.height > 2 else { return }
            let mn = values.min() ?? 0
            let mx = values.max() ?? 1
            let span = max(1e-6, mx - mn)

            var path = Path()
            for (idx, val) in values.enumerated() {
                let x = size.width * CGFloat(idx) / CGFloat(values.count - 1)
                let norm = (mx == mn) ? 0.5 : (val - mn) / span
                let y = size.height * (1.0 - CGFloat(norm) * 0.8 - 0.1)
                let pt = CGPoint(x: x, y: y)
                if idx == 0 {
                    path.move(to: pt)
                } else {
                    path.addLine(to: pt)
                }
            }

            var fillPath = path
            fillPath.addLine(to: CGPoint(x: size.width, y: size.height))
            fillPath.addLine(to: CGPoint(x: 0, y: size.height))
            fillPath.closeSubpath()
            context.fill(
                fillPath,
                with: .linearGradient(
                    Gradient(colors: [color.opacity(0.28), color.opacity(0.01)]),
                    startPoint: CGPoint(x: 0, y: 0),
                    endPoint: CGPoint(x: 0, y: size.height)
                )
            )
            context.stroke(
                path,
                with: .color(color),
                style: StrokeStyle(lineWidth: 1.5, lineCap: .round, lineJoin: .round)
            )
        }
    }
}

private struct KPICard: View {
    let title: String
    let icon: String
    let value: String
    let detail: String
    let footer: String
    let sparkline: [Double]
    let progress: Double?
    let accent: Color
    let palette: ThemePalette

    var body: some View {
        VStack(alignment: .leading, spacing: 7) {
            HStack(spacing: 7) {
                ZStack {
                    RoundedRectangle(cornerRadius: 6, style: .continuous)
                        .fill(accent.opacity(0.15))
                        .frame(width: 22, height: 22)
                    Image(systemName: icon)
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(accent)
                }
                Text(title)
                    .font(.system(size: 11.5, weight: .semibold))
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                Spacer()
                Circle().fill(accent).frame(width: 6, height: 6)
            }

            HStack(alignment: .bottom, spacing: 8) {
                Text(value)
                    .font(.system(size: 24, weight: .bold, design: .monospaced))
                    .monospacedDigit()
                    .foregroundStyle(.primary)
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)

                Spacer(minLength: 4)

                if sparkline.count >= 2 {
                    SparklineView(values: sparkline, color: accent)
                        .frame(width: 56, height: 22)
                }
            }

            GeometryReader { geo in
                ZStack(alignment: .leading) {
                    Capsule()
                        .fill(palette.chipBackground)
                    if let p = progress {
                        Capsule()
                            .fill(
                                LinearGradient(
                                    colors: [accent.opacity(0.75), accent],
                                    startPoint: .leading,
                                    endPoint: .trailing
                                )
                            )
                            .frame(width: max(4, geo.size.width * min(1.0, max(0.0, p))))
                    }
                }
            }
            .frame(height: 4)

            Text(detail)
                .font(.system(size: 11, design: .monospaced))
                .monospacedDigit()
                .foregroundStyle(.secondary)
                .lineLimit(1)

            Rectangle()
                .fill(palette.dividerColor)
                .frame(height: 1)

            Text(footer)
                .font(.system(size: 10, design: .monospaced))
                .monospacedDigit()
                .foregroundStyle(.secondary)
                .lineLimit(1)
        }
        .padding(13)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .fill(palette.cardBackground)
        )
        .overlay(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .strokeBorder(palette.cardBorder, lineWidth: 1)
        )
        .shadow(color: palette.cardShadow, radius: 7, x: 0, y: 2)
    }
}

private struct CoreGroupSection: View {
    let title: String
    let accent: Color
    let cores: [CoreSample]
    let tjMax: Double
    let palette: ThemePalette
    let onSelectCore: (Int) -> Void

    private let columns = [
        GridItem(.adaptive(minimum: 185, maximum: 260), spacing: 10)
    ]

    private var avgFreq: Double {
        guard !cores.isEmpty else { return 0 }
        return cores.map(\.freqGhz).reduce(0, +) / Double(cores.count)
    }

    private var peakFreq: Double {
        cores.map(\.freqGhz).max() ?? 0
    }

    private var maxTemp: Double {
        cores.map(\.tempC).max() ?? 0
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                HStack(spacing: 6) {
                    RoundedRectangle(cornerRadius: 2, style: .continuous)
                        .fill(accent)
                        .frame(width: 4, height: 14)
                    Text(title)
                        .font(.system(size: 13.5, weight: .semibold))
                        .foregroundStyle(accent)
                }

                Spacer()

                Text(L10n.fmt("percore.summary_fmt", avgFreq, peakFreq, maxTemp))
                    .font(.system(size: 11, weight: .medium, design: .monospaced))
                    .monospacedDigit()
                    .foregroundStyle(.secondary)
                    .padding(.horizontal, 9)
                    .padding(.vertical, 3)
                    .background(palette.chipBackground, in: Capsule())
            }

            LazyVGrid(columns: columns, spacing: 10) {
                ForEach(cores) { core in
                    let tempColor: Color = {
                        if core.tempC >= tjMax - 10 { return palette.tempColor }
                        if core.tempC >= tjMax - 22 { return palette.powerColor }
                        return .secondary
                    }()

                    VStack(alignment: .leading, spacing: 7) {
                        HStack {
                            Text("\(core.type)\(core.id)")
                                .font(.system(size: 11, weight: .bold, design: .monospaced))
                                .padding(.horizontal, 6)
                                .padding(.vertical, 2)
                                .background(accent.opacity(0.18), in: RoundedRectangle(cornerRadius: 5, style: .continuous))
                                .foregroundStyle(accent)
                            Text(L10n.fmt("percore.core_label_fmt", core.coreId))
                                .font(.system(size: 10))
                                .foregroundStyle(.secondary)
                            Spacer()
                            Text(String(format: "%.0f°C", core.tempC))
                                .font(.system(size: 11, weight: .semibold, design: .monospaced))
                                .monospacedDigit()
                                .foregroundStyle(tempColor)
                        }

                        HStack(alignment: .firstTextBaseline) {
                            Text(String(format: "%.2f GHz", core.freqGhz))
                                .font(.system(size: 15, weight: .semibold, design: .monospaced))
                                .monospacedDigit()
                            Spacer()
                            Text(String(format: "%.0f%%", core.utilPct))
                                .font(.system(size: 11, weight: .medium, design: .monospaced))
                                .monospacedDigit()
                                .foregroundStyle(.secondary)
                        }

                        GeometryReader { geo in
                            ZStack(alignment: .leading) {
                                Capsule().fill(palette.chipBackground)
                                Capsule()
                                    .fill(accent)
                                    .frame(width: max(2, geo.size.width * min(1.0, max(0.0, core.utilPct / 100.0))))
                            }
                        }
                        .frame(height: 5)

                        HStack {
                            Text(String(format: "IPC: %.2f", core.ipc))
                                .font(.system(size: 10, design: .monospaced))
                                .monospacedDigit()
                                .foregroundStyle(.secondary)
                            Spacer()
                            if core.vcoreV > 0 {
                                Text(String(format: "%.3fV", core.vcoreV))
                                    .font(.system(size: 10, design: .monospaced))
                                    .monospacedDigit()
                                    .foregroundStyle(palette.powerColor)
                            }
                            if core.l2HitPct >= 0 {
                                Text(String(format: "L2 %.0f%%", core.l2HitPct))
                                    .font(.system(size: 10, design: .monospaced))
                                    .monospacedDigit()
                                    .foregroundStyle(.secondary)
                            }
                        }
                    }
                    .padding(11)
                    .background(
                        RoundedRectangle(cornerRadius: 12, style: .continuous)
                            .fill(palette.cardBackground)
                    )
                    .overlay(
                        RoundedRectangle(cornerRadius: 12, style: .continuous)
                            .strokeBorder(palette.cardBorder, lineWidth: 1)
                    )
                    .shadow(color: palette.cardShadow, radius: 4, x: 0, y: 1)
                    .contentShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                    .onTapGesture {
                        onSelectCore(core.id)
                    }
                }
            }
        }
    }
}

private extension View {
    @ViewBuilder
    func onChangeCompat<V: Equatable>(of value: V, perform action: @escaping (V) -> Void) -> some View {
        if #available(macOS 14.0, *) {
            self.onChange(of: value) { _, newValue in
                action(newValue)
            }
        } else {
            self.onChange(of: value, perform: action)
        }
    }
}
