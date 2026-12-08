import AppKit
import SwiftUI

enum DashboardTab: String, CaseIterable, Identifiable {
    case overview
    case perCore
    var id: String { rawValue }
    var title: String {
        switch self {
        case .overview: return L10n.tr("tab.overview")
        case .perCore: return L10n.tr("tab.per_core")
        }
    }
}

struct DashboardView: View {
    @ObservedObject var store: TelemetryStore
    let client: TelemetryClient

    @State private var selectedTab: DashboardTab = .overview
    @State private var copiedCommand = false

    private let intervals = [250, 500, 1000, 2000]

    var body: some View {
        VStack(spacing: 0) {
            headerToolbar
            Divider()

            ScrollView {
                VStack(spacing: 14) {
                    if !store.connectionState.isLive {
                        connectionBanner
                    }

                    kpiRow

                    if selectedTab == .overview {
                        overviewChartsGrid
                    } else {
                        perCoreMonitorView
                    }

                    footerStatusStrip
                }
                .padding(16)
            }
        }
        .frame(minWidth: 980, minHeight: 680)
        .background(Color(nsColor: .windowBackgroundColor))
    }

    private var headerToolbar: some View {
        HStack(spacing: 12) {
            HStack(spacing: 10) {
                Image(systemName: "bolt.circle.fill")
                    .font(.system(size: 22))
                    .foregroundStyle(.orange)
                VStack(alignment: .leading, spacing: 2) {
                    Text(store.hardwareInfo?.cpuBrand ?? L10n.tr("app.title"))
                        .font(.system(size: 14, weight: .semibold))
                        .lineLimit(1)
                    HStack(spacing: 8) {
                        statusPill
                        if let hw = store.hardwareInfo {
                            Text(hw.isHybrid
                                 ? L10n.fmt("toolbar.threads_hybrid_fmt", hw.numPCores, hw.numECores, hw.numLogicalCores)
                                 : L10n.fmt("toolbar.threads_logical_fmt", hw.numLogicalCores))
                                .font(.system(size: 11))
                                .foregroundStyle(.secondary)
                            if hw.nominalGhz > 0 {
                                Text(L10n.fmt("toolbar.base_ghz_fmt", hw.nominalGhz))
                                    .font(.system(size: 11, design: .monospaced))
                                    .foregroundStyle(.secondary)
                            }
                        }
                    }
                }
            }

            Spacer()

            Picker("", selection: $selectedTab) {
                ForEach(DashboardTab.allCases) { tab in
                    Text(tab.title).tag(tab)
                }
            }
            .pickerStyle(.segmented)
            .frame(width: 220)

            Picker(L10n.tr("toolbar.interval.label"), selection: $store.samplingIntervalMs) {
                ForEach(intervals, id: \.self) { ms in
                    Text("\(ms) ms").tag(ms)
                }
            }
            .labelsHidden()
            .help(L10n.tr("toolbar.interval.help"))
            .frame(width: 96)
            .onChangeCompat(of: store.samplingIntervalMs) { newVal in
                if store.isDemoMode {
                    store.startDemoMode()
                } else if store.connectionState.isLive {
                    client.startDriverAndHelper(intervalMs: newVal)
                }
            }

            Button {
                store.isPaused.toggle()
            } label: {
                Label(store.isPaused ? L10n.tr("toolbar.resume") : L10n.tr("toolbar.pause"),
                      systemImage: store.isPaused ? "play.fill" : "pause.fill")
            }
            .buttonStyle(.bordered)

            Button {
                store.toggleRecordingCSV()
            } label: {
                Label(
                    store.isRecordingCSV ? L10n.fmt("toolbar.stop_csv_fmt", store.recordedRowsCount) : L10n.tr("toolbar.record_csv"),
                    systemImage: store.isRecordingCSV ? "stop.circle.fill" : "record.circle"
                )
            }
            .buttonStyle(.bordered)
            .tint(store.isRecordingCSV ? .red : .accentColor)

            if store.connectionState.isLive {
                Button(L10n.tr("toolbar.stop_helper")) {
                    client.stopHelper()
                }
                .buttonStyle(.bordered)
                .disabled(store.isAdminActionInFlight)
            } else {
                Button {
                    client.startDriverAndHelper(intervalMs: store.samplingIntervalMs)
                } label: {
                    if store.isAdminActionInFlight {
                        ProgressView().controlSize(.small)
                    } else {
                        Label(L10n.tr("toolbar.start_hardware"), systemImage: "play.circle.fill")
                    }
                }
                .buttonStyle(.borderedProminent)
                .disabled(store.isAdminActionInFlight)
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
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 10)
        .background(Color(nsColor: .controlBackgroundColor).opacity(0.6))
    }

    private var statusPill: some View {
        let color: Color = {
            switch store.connectionState {
            case .connectedLive: return .green
            case .demoMode: return .purple
            case .waitingForHelper: return .yellow
            case .disconnected: return .secondary
            case .error: return .red
            }
        }()
        return HStack(spacing: 5) {
            Circle().fill(color).frame(width: 7, height: 7)
            Text(store.connectionState.label)
                .font(.system(size: 11, weight: .medium))
        }
        .padding(.horizontal, 7)
        .padding(.vertical, 2)
        .background(color.opacity(0.14), in: Capsule())
    }

    private var connectionBanner: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .center) {
                Image(systemName: store.isDemoMode ? "sparkles.tv" : "cpu")
                    .font(.system(size: 18))
                    .foregroundStyle(store.isDemoMode ? .purple : .orange)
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
                    .foregroundStyle(.green)
            }
        }
        .padding(12)
        .background(
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .fill(Color.orange.opacity(0.08))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .strokeBorder(Color.orange.opacity(0.25), lineWidth: 1)
        )
    }

    private var kpiRow: some View {
        let pkgStats = store.stats(for: \.pkgW)
        let freqStats = store.stats(for: \.freqAllGhz)
        let tempStats = store.stats(for: \.pkgTempC)
        let utilStats = store.stats(for: \.utilPct)
        let latest = store.latest

        return HStack(spacing: 12) {
            KPICard(
                title: L10n.tr("kpi.pkg_power"),
                value: latest.map { $0.pkgW >= 0 ? String(format: "%.1f W", $0.pkgW) : "-- W" } ?? "-- W",
                detail: latest.map {
                    let ia = $0.iaW >= 0 ? L10n.fmt("kpi.ia_fmt", $0.iaW) : L10n.tr("kpi.ia_na")
                    let gt = $0.gtW >= 0 ? L10n.fmt("kpi.gt_fmt", $0.gtW) : L10n.tr("kpi.gt_na")
                    return "\(ia) · \(gt)"
                } ?? L10n.tr("kpi.awaiting"),
                footer: L10n.fmt("kpi.min_avg_max_w_fmt", pkgStats.min, pkgStats.avg, pkgStats.max),
                accent: .orange
            )

            KPICard(
                title: L10n.tr("kpi.core_freq"),
                value: latest.map { String(format: "%.2f GHz", $0.freqAllGhz) } ?? "-- GHz",
                detail: latest.map {
                    if $0.freqPAvgGhz >= 0 && $0.freqEAvgGhz >= 0 {
                        return L10n.fmt("kpi.pe_ghz_fmt", $0.freqPAvgGhz, $0.freqEAvgGhz)
                    }
                    return L10n.fmt("kpi.peak_ghz_fmt", $0.freqMaxGhz)
                } ?? L10n.tr("kpi.awaiting"),
                footer: L10n.fmt("kpi.min_avg_max_ghz_fmt", freqStats.min, freqStats.avg, freqStats.max),
                accent: .cyan
            )

            KPICard(
                title: L10n.tr("kpi.pkg_temp"),
                value: latest.map { $0.pkgTempC > 0 ? String(format: "%.0f °C", $0.pkgTempC) : "-- °C" } ?? "-- °C",
                detail: latest.map {
                    L10n.fmt("kpi.hot_core_margin_fmt", $0.maxCoreTempC, $0.pkgThermalHeadroomC)
                } ?? L10n.tr("kpi.awaiting"),
                footer: L10n.fmt("kpi.min_avg_max_c_fmt", tempStats.min, tempStats.avg, tempStats.max),
                accent: .red
            )

            KPICard(
                title: L10n.tr("kpi.util_ipc"),
                value: latest.map { String(format: "%.1f%%", $0.utilPct) } ?? "-- %",
                detail: latest.map {
                    var s = L10n.fmt("kpi.ipc_fmt", $0.ipc)
                    if $0.memReadGbs >= 0 {
                        s += L10n.fmt("kpi.mem_bw_fmt", $0.memReadGbs + max(0, $0.memWriteGbs))
                    }
                    return s
                } ?? L10n.tr("kpi.awaiting"),
                footer: L10n.fmt("kpi.min_avg_max_pct_fmt", utilStats.min, utilStats.avg, utilStats.max),
                accent: .green
            )
        }
    }

    private var overviewChartsGrid: some View {
        VStack(spacing: 12) {
            HStack(spacing: 12) {
                PowerChartCard(samples: store.samples, hardware: store.hardwareInfo)
                FrequencyChartCard(samples: store.samples, hardware: store.hardwareInfo)
            }
            HStack(spacing: 12) {
                TemperatureChartCard(samples: store.samples, hardware: store.hardwareInfo)
                UtilizationIPCChartCard(samples: store.samples)
            }
        }
    }

    private var perCoreMonitorView: some View {
        let cores = store.latest?.cores ?? []
        let pCores = cores.filter { $0.type == "P" || $0.type == "C" }
        let eCores = cores.filter { $0.type == "E" }

        return VStack(alignment: .leading, spacing: 14) {
            if cores.isEmpty {
                Text(L10n.tr("percore.empty"))
                    .foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity, minHeight: 220)
            } else {
                if !pCores.isEmpty {
                    CoreGroupSection(
                        title: eCores.isEmpty ? L10n.tr("percore.group.logical") : L10n.tr("percore.group.p_cores"),
                        accent: .blue,
                        cores: pCores,
                        tjMax: Double(store.hardwareInfo?.tjMaxC ?? 100)
                    )
                }
                if !eCores.isEmpty {
                    CoreGroupSection(
                        title: L10n.tr("percore.group.e_cores"),
                        accent: .teal,
                        cores: eCores,
                        tjMax: Double(store.hardwareInfo?.tjMaxC ?? 100)
                    )
                }
            }
        }
    }

    private var footerStatusStrip: some View {
        let s = store.latest
        let driverStr = store.driverLoaded ? L10n.tr("footer.driver_loaded") : L10n.tr("footer.driver_unloaded")
        return HStack(spacing: 16) {
            Text(L10n.fmt("footer.driver_fmt", driverStr))
                .foregroundStyle(store.driverLoaded ? .green : .secondary)
            if let s {
                Text(L10n.fmt("footer.energy_fmt", s.cumPkgJ))
                if s.dramW >= 0 {
                    Text(L10n.fmt("footer.dram_fmt", s.dramW))
                }
                if s.pc2Pct >= 0 {
                    Text(L10n.fmt("footer.pkg_c2_fmt", s.pc2Pct))
                }
                if s.pc3Pct >= 0 {
                    Text(String(format: "C3: %.0f%%", s.pc3Pct))
                }
                if s.pc6Pct >= 0 {
                    Text(String(format: "C6: %.0f%%", s.pc6Pct))
                }
                if s.pc8Pct >= 0 {
                    Text(String(format: "C8: %.0f%%", s.pc8Pct))
                }
                if s.memReadGbs >= 0 {
                    Text(L10n.fmt("footer.mem_rw_fmt", s.memReadGbs, max(0, s.memWriteGbs)))
                }
            }
            Spacer()
            if let hw = store.hardwareInfo {
                Text(String(format: "CPUID %d:%d (0x%X) · TjMax %d°C", hw.cpuFamily, hw.cpuModel, hw.cpuModel, hw.tjMaxC))
                    .foregroundStyle(.secondary)
            }
        }
        .font(.system(size: 11, design: .monospaced))
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
        .background(
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .fill(Color(nsColor: .controlBackgroundColor).opacity(0.5))
        )
    }
}

private struct KPICard: View {
    let title: String
    let value: String
    let detail: String
    let footer: String
    let accent: Color

    var body: some View {
        VStack(alignment: .leading, spacing: 5) {
            HStack {
                Text(title)
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(.secondary)
                Spacer()
                Circle().fill(accent).frame(width: 7, height: 7)
            }
            Text(value)
                .font(.system(size: 24, weight: .bold, design: .monospaced))
                .foregroundStyle(.primary)
            Text(detail)
                .font(.system(size: 11, design: .monospaced))
                .foregroundStyle(.secondary)
                .lineLimit(1)
            Divider().opacity(0.4)
            Text(footer)
                .font(.system(size: 10, design: .monospaced))
                .foregroundStyle(.secondary)
                .lineLimit(1)
        }
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .fill(Color(nsColor: .controlBackgroundColor).opacity(0.65))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .strokeBorder(accent.opacity(0.22), lineWidth: 1)
        )
    }
}

private struct CoreGroupSection: View {
    let title: String
    let accent: Color
    let cores: [CoreSample]
    let tjMax: Double

    private let columns = [
        GridItem(.adaptive(minimum: 180, maximum: 260), spacing: 10)
    ]

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(title)
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(accent)

            LazyVGrid(columns: columns, spacing: 10) {
                ForEach(cores) { core in
                    VStack(alignment: .leading, spacing: 6) {
                        HStack {
                            Text("\(core.type)\(core.id)")
                                .font(.system(size: 11, weight: .bold, design: .monospaced))
                                .padding(.horizontal, 6)
                                .padding(.vertical, 2)
                                .background(accent.opacity(0.18), in: RoundedRectangle(cornerRadius: 5))
                                .foregroundStyle(accent)
                            Text(L10n.fmt("percore.core_label_fmt", core.coreId))
                                .font(.system(size: 10))
                                .foregroundStyle(.secondary)
                            Spacer()
                            Text(String(format: "%.0f°C", core.tempC))
                                .font(.system(size: 11, weight: .medium, design: .monospaced))
                                .foregroundStyle(core.tempC > tjMax - 12 ? .red : .secondary)
                        }

                        HStack(alignment: .firstTextBaseline) {
                            Text(String(format: "%.2f GHz", core.freqGhz))
                                .font(.system(size: 14, weight: .semibold, design: .monospaced))
                            Spacer()
                            Text(String(format: "%.0f%%", core.utilPct))
                                .font(.system(size: 11, design: .monospaced))
                                .foregroundStyle(.secondary)
                        }

                        GeometryReader { geo in
                            ZStack(alignment: .leading) {
                                Capsule().fill(Color.primary.opacity(0.08))
                                Capsule()
                                    .fill(accent)
                                    .frame(width: max(2, geo.size.width * min(1.0, max(0.0, core.utilPct / 100.0))))
                            }
                        }
                        .frame(height: 5)

                        Text(String(format: "IPC: %.2f", core.ipc))
                            .font(.system(size: 10, design: .monospaced))
                            .foregroundStyle(.secondary)
                    }
                    .padding(10)
                    .background(
                        RoundedRectangle(cornerRadius: 10, style: .continuous)
                            .fill(Color(nsColor: .controlBackgroundColor).opacity(0.65))
                    )
                    .overlay(
                        RoundedRectangle(cornerRadius: 10, style: .continuous)
                            .strokeBorder(Color.primary.opacity(0.08), lineWidth: 1)
                    )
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
