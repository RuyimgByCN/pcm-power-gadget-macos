import AppKit
import SwiftUI

struct ThrottleStatusStrip: View {
    let sample: TelemetrySample?
    let hardware: HardwareInfo?
    let palette: ThemePalette

    var body: some View {
        HStack(spacing: 8) {
            let s = sample
            let anyThrottle = (s?.throttleThermal ?? false)
                || (s?.throttleProchot ?? false)
                || (s?.throttlePower ?? false)
                || (s?.throttleCurrent ?? false)
                || (s?.throttleVrThermal ?? false)

            HStack(spacing: 5) {
                Circle()
                    .fill(anyThrottle ? palette.tempColor : palette.utilColor)
                    .frame(width: 6, height: 6)
                Text(anyThrottle ? L10n.tr("throttle.active") : L10n.tr("throttle.ok"))
                    .font(.system(size: 10.5, weight: .semibold))
                    .foregroundStyle(anyThrottle ? palette.tempColor : palette.utilColor)
            }
            .padding(.horizontal, 8)
            .padding(.vertical, 3)
            .background(
                (anyThrottle ? palette.tempColor : palette.utilColor).opacity(0.14),
                in: Capsule()
            )

            limitBadge(label: L10n.tr("throttle.thermal"), active: s?.throttleThermal ?? false, color: palette.tempColor)
            limitBadge(label: L10n.tr("throttle.prochot"), active: s?.throttleProchot ?? false, color: palette.tempColor)
            limitBadge(label: L10n.tr("throttle.power"), active: s?.throttlePower ?? false, color: palette.powerColor)
            limitBadge(label: L10n.tr("throttle.current"), active: s?.throttleCurrent ?? false, color: palette.powerColor)
            limitBadge(label: L10n.tr("throttle.vr_thermal"), active: s?.throttleVrThermal ?? false, color: palette.tempColor)

            Spacer(minLength: 8)

            if let s {
                if s.psysW >= 0 {
                    quickMetricChip(
                        title: L10n.tr("metric.psys"),
                        value: String(format: "%.1fW", s.psysW),
                        color: palette.pl1Color
                    )
                }
                if s.vcoreV > 0 {
                    quickMetricChip(
                        title: L10n.tr("metric.vcore"),
                        value: String(format: "%.3fV", s.vcoreV),
                        color: palette.powerColor
                    )
                }
                if s.hwpEpp >= 0 {
                    quickMetricChip(
                        title: L10n.tr("metric.epp"),
                        value: "\(s.hwpEpp)",
                        color: palette.primaryAccent
                    )
                }
                if s.uncoreGhz > 0 {
                    quickMetricChip(
                        title: L10n.tr("metric.uncore"),
                        value: String(format: "%.2fGHz", s.uncoreGhz),
                        color: palette.freqColor
                    )
                }
                if s.uncoreV > 0 {
                    quickMetricChip(
                        title: L10n.tr("metric.uncore_v"),
                        value: String(format: "%.3fV", s.uncoreV),
                        color: palette.powerColor
                    )
                }
                if s.uncoreThrottleMs >= 0 {
                    quickMetricChip(
                        title: L10n.tr("metric.uncore_throttle"),
                        value: String(format: "%.0f ms", s.uncoreThrottleMs),
                        color: s.uncoreThrottleMs > 0 ? palette.tempColor : .secondary
                    )
                }
                if s.l3HitPct >= 0 {
                    quickMetricChip(
                        title: L10n.tr("metric.l3_hit"),
                        value: String(format: "%.1f%%", s.l3HitPct),
                        color: palette.dramColor
                    )
                }
                quickMetricChip(
                    title: L10n.tr("metric.smi"),
                    value: "\(s.cumSmiCount)",
                    color: s.cumSmiCount > 0 ? palette.powerColor : .secondary
                )
            }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 7)
        .background(
            RoundedRectangle(cornerRadius: 11, style: .continuous)
                .fill(palette.cardBackground)
        )
        .overlay(
            RoundedRectangle(cornerRadius: 11, style: .continuous)
                .strokeBorder(palette.cardBorder, lineWidth: 1)
        )
    }

    private func limitBadge(label: String, active: Bool, color: Color) -> some View {
        Text(label)
            .font(.system(size: 10, weight: active ? .bold : .medium))
            .foregroundStyle(active ? color : .secondary.opacity(0.75))
            .padding(.horizontal, 7)
            .padding(.vertical, 2.5)
            .background(
                active ? color.opacity(0.18) : palette.chipBackground,
                in: RoundedRectangle(cornerRadius: 6, style: .continuous)
            )
            .overlay(
                RoundedRectangle(cornerRadius: 6, style: .continuous)
                    .strokeBorder(active ? color.opacity(0.50) : Color.clear, lineWidth: 0.8)
            )
    }

    private func quickMetricChip(title: String, value: String, color: Color) -> some View {
        HStack(spacing: 4) {
            Text(title)
                .font(.system(size: 10, weight: .medium))
                .foregroundStyle(.secondary)
            Text(value)
                .font(.system(size: 10.5, weight: .semibold, design: .monospaced))
                .monospacedDigit()
                .foregroundStyle(color)
        }
        .padding(.horizontal, 7)
        .padding(.vertical, 3)
        .background(palette.chipBackground, in: RoundedRectangle(cornerRadius: 6, style: .continuous))
    }
}

struct AnalysisTabView: View {
    @ObservedObject var store: TelemetryStore
    let client: TelemetryClient
    let palette: ThemePalette

    var body: some View {
        VStack(spacing: 12) {
            HStack(alignment: .top, spacing: 12) {
                TopdownAnalysisCard(sample: store.latest, hardware: store.hardwareInfo, palette: palette)
                CacheVoltageCard(samples: store.samples, latest: store.latest, palette: palette)
            }
            HStack(alignment: .top, spacing: 12) {
                MemoryBreakdownCard(sample: store.latest, hardware: store.hardwareInfo, palette: palette)
                CStateSMICard(sample: store.latest, palette: palette)
            }
            CustomPMUProfilerCard(store: store, client: client, palette: palette)
        }
    }
}

struct HardwareAndApiTabView: View {
    @ObservedObject var store: TelemetryStore
    let palette: ThemePalette

    var body: some View {
        VStack(spacing: 12) {
            HStack(alignment: .top, spacing: 12) {
                HardwareSpecsCard(hardware: store.hardwareInfo, latest: store.latest, palette: palette)
                TurboRatioTableCard(hardware: store.hardwareInfo, palette: palette)
            }
            HStack(alignment: .top, spacing: 12) {
                ThrottleDiagnosticsCard(sample: store.latest, palette: palette)
                LocalHttpApiCard(hardware: store.hardwareInfo, palette: palette)
            }
            HStack(alignment: .top, spacing: 12) {
                ReadOnlyMSRInspectorCard(hardware: store.hardwareInfo, palette: palette)
                PCIeBrowserCard(palette: palette)
            }
            AboutOpenSourceCard(palette: palette)
        }
    }
}

private struct EngineeringCard<Content: View>: View {
    let title: String
    let subtitle: String
    let icon: String
    let badgeText: String?
    let accent: Color
    let palette: ThemePalette
    @ViewBuilder let content: () -> Content

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 10) {
                ZStack {
                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                        .fill(accent.opacity(0.14))
                        .frame(width: 28, height: 28)
                    Image(systemName: icon)
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(accent)
                }

                VStack(alignment: .leading, spacing: 2) {
                    Text(title)
                        .font(.system(size: 13, weight: .semibold))
                    Text(subtitle)
                        .font(.system(size: 11))
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }

                Spacer()

                if let badgeText {
                    Text(badgeText)
                        .font(.system(size: 11.5, weight: .semibold, design: .monospaced))
                        .monospacedDigit()
                        .padding(.horizontal, 9)
                        .padding(.vertical, 3.5)
                        .background(accent.opacity(0.16), in: Capsule())
                        .overlay(Capsule().strokeBorder(accent.opacity(0.28), lineWidth: 0.75))
                        .foregroundStyle(accent)
                }
            }

            content()
        }
        .padding(14)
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

private struct CustomPMUProfilerCard: View {
    @ObservedObject var store: TelemetryStore
    let client: TelemetryClient
    let palette: ThemePalette

    var body: some View {
        let latest = store.latest
        let hw = store.hardwareInfo
        let activePreset = PMUPreset(rawValue: hw?.pmuPreset ?? store.selectedPmuPreset.rawValue) ?? store.selectedPmuPreset
        let names = hw?.customEventNames ?? []
        let rates = latest?.customEventsK ?? []

        return EngineeringCard(
            title: L10n.tr("pmu.title"),
            subtitle: L10n.tr("pmu.subtitle"),
            icon: "slider.horizontal.3",
            badgeText: latest.map { String(format: "%.2f GIPS", $0.gips) },
            accent: palette.primaryAccent,
            palette: palette
        ) {
            VStack(alignment: .leading, spacing: 10) {
                HStack(spacing: 8) {
                    ForEach(PMUPreset.allCases) { preset in
                        let selected = (store.selectedPmuPreset == preset)
                        Button {
                            guard store.selectedPmuPreset != preset else { return }
                            store.selectedPmuPreset = preset
                            client.applyCollectionPreference(intervalMs: store.samplingIntervalMs, preset: preset)
                        } label: {
                            Text(preset.localizedName)
                                .font(.system(size: 11, weight: selected ? .semibold : .medium))
                                .lineLimit(1)
                                .fixedSize(horizontal: true, vertical: false)
                                .padding(.horizontal, 10)
                                .padding(.vertical, 5)
                                .background(
                                    RoundedRectangle(cornerRadius: 7, style: .continuous)
                                        .fill(selected ? palette.primaryAccent.opacity(0.20) : palette.chipBackground)
                                )
                                .overlay(
                                    RoundedRectangle(cornerRadius: 7, style: .continuous)
                                        .strokeBorder(selected ? palette.primaryAccent.opacity(0.45) : Color.clear, lineWidth: 1)
                                )
                                .foregroundStyle(selected ? palette.primaryAccent : .secondary)
                        }
                        .buttonStyle(.plain)
                    }

                    Spacer()

                    if let latest {
                        HStack(spacing: 10) {
                            Text("\(L10n.tr("metric.gips")): \(String(format: "%.2f", latest.gips))")
                                .font(.system(size: 11, weight: .semibold, design: .monospaced))
                                .monospacedDigit()
                                .foregroundStyle(palette.utilColor)
                            if latest.coreIpc >= 0 {
                                Text("\(L10n.tr("metric.core_ipc")): \(String(format: "%.2f", latest.coreIpc))")
                                    .font(.system(size: 11, weight: .semibold, design: .monospaced))
                                    .monospacedDigit()
                                    .foregroundStyle(palette.freqColor)
                            }
                        }
                    }
                }

                Text(activePreset.localizedDesc)
                    .font(.system(size: 11))
                    .foregroundStyle(.secondary)

                if activePreset != .default && !names.isEmpty && rates.count >= 4 {
                    let maxRate = max(100.0, rates.max() ?? 100.0)
                    HStack(spacing: 14) {
                        VStack(spacing: 6) {
                            HorizontalBarRow(label: shortEventName(names[0]), value: rates[0], maxValue: maxRate, unit: "K/s", color: palette.utilColor, palette: palette, labelWidth: 148)
                            HorizontalBarRow(label: shortEventName(names[1]), value: rates[1], maxValue: maxRate, unit: "K/s", color: palette.powerColor, palette: palette, labelWidth: 148)
                        }
                        VStack(spacing: 6) {
                            HorizontalBarRow(label: shortEventName(names[2]), value: rates[2], maxValue: maxRate, unit: "K/s", color: palette.freqColor, palette: palette, labelWidth: 148)
                            HorizontalBarRow(label: shortEventName(names[3]), value: rates[3], maxValue: maxRate, unit: "K/s", color: palette.tempColor, palette: palette, labelWidth: 148)
                        }
                    }

                    if let summary = derivedSummaryText(preset: activePreset, rates: rates) {
                        Text(summary)
                            .font(.system(size: 11, weight: .semibold, design: .monospaced))
                            .monospacedDigit()
                            .foregroundStyle(palette.primaryAccent)
                            .padding(.horizontal, 9)
                            .padding(.vertical, 5)
                            .background(palette.chipBackground, in: RoundedRectangle(cornerRadius: 7, style: .continuous))
                    }
                }
            }
        }
    }

    private func shortEventName(_ raw: String) -> String {
        raw.replacingOccurrences(of: "MEM_LOAD_RETIRED.", with: "")
            .replacingOccurrences(of: "BR_INST_RETIRED.", with: "BR.")
            .replacingOccurrences(of: "BR_MISP_RETIRED.", with: "MISP.")
            .replacingOccurrences(of: "_MISSES.WALK", with: ".WALK")
    }

    private func derivedSummaryText(preset: PMUPreset, rates: [Double]) -> String? {
        guard rates.count >= 4 else { return nil }
        switch preset {
        case .default:
            return nil
        case .branch:
            let allMisp = rates[0] > 0 ? (rates[1] / rates[0] * 100.0) : 0
            let condMisp = rates[2] > 0 ? (rates[3] / rates[2] * 100.0) : 0
            return L10n.fmt("pmu.derived.branch_misp_fmt", allMisp, condMisp)
        case .cacheTlb:
            let totalL1 = rates[0] + rates[1]
            let hitPct = totalL1 > 0 ? (rates[0] / totalL1 * 100.0) : 100.0
            let walks = rates[2] + rates[3]
            return L10n.fmt("pmu.derived.l1d_hit_fmt", hitPct, walks)
        case .memoryRetired:
            let total = max(1e-6, rates[0] + rates[1] + rates[2] + rates[3])
            return L10n.fmt(
                "pmu.derived.mem_mix_fmt",
                rates[0] / total * 100.0,
                rates[1] / total * 100.0,
                rates[2] / total * 100.0,
                rates[3] / total * 100.0
            )
        }
    }
}

private struct TopdownAnalysisCard: View {
    let sample: TelemetrySample?
    let hardware: HardwareInfo?
    let palette: ThemePalette

    var body: some View {
        let ret = sample?.tmaRetiringPct ?? -1
        let fe = sample?.tmaFrontendPct ?? -1
        let be = sample?.tmaBackendPct ?? -1
        let bad = sample?.tmaBadSpecPct ?? -1
        let valid = ret >= 0 && fe >= 0 && be >= 0 && bad >= 0

        return EngineeringCard(
            title: L10n.tr("tma.title"),
            subtitle: L10n.tr("tma.subtitle"),
            icon: "waveform.path.ecg",
            badgeText: valid ? String(format: "%.1f%%", ret) : "--",
            accent: palette.pCoreColor,
            palette: palette
        ) {
            if !valid {
                Text(L10n.tr("tma.unsupported"))
                    .font(.system(size: 11.5))
                    .foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity, minHeight: 165, alignment: .center)
                    .multilineTextAlignment(.center)
            } else {
                VStack(alignment: .leading, spacing: 10) {
                    let sum = max(1.0, ret + fe + bad + be)
                    GeometryReader { geo in
                        HStack(spacing: 2) {
                            segmentBar(width: geo.size.width * (ret / sum), color: palette.utilColor)
                            segmentBar(width: geo.size.width * (fe / sum), color: palette.freqColor)
                            segmentBar(width: geo.size.width * (bad / sum), color: palette.powerColor)
                            segmentBar(width: geo.size.width * (be / sum), color: palette.tempColor)
                        }
                    }
                    .frame(height: 12)
                    .clipShape(Capsule())

                    HStack(spacing: 10) {
                        l1Badge(name: L10n.tr("tma.retiring"), value: ret, color: palette.utilColor)
                        l1Badge(name: L10n.tr("tma.frontend"), value: fe, color: palette.freqColor)
                        l1Badge(name: L10n.tr("tma.bad_spec"), value: bad, color: palette.powerColor)
                        l1Badge(name: L10n.tr("tma.backend"), value: be, color: palette.tempColor)
                    }

                    if let s = sample, hardware?.hasTmaL2 == true, s.tmaMemBoundPct >= 0 {
                        Rectangle().fill(palette.dividerColor).frame(height: 1)

                        HStack(spacing: 12) {
                            VStack(alignment: .leading, spacing: 5) {
                                l2Row(label: L10n.tr("tma.mem_bound"), value: s.tmaMemBoundPct, color: palette.tempColor)
                                l2Row(label: L10n.tr("tma.core_bound"), value: s.tmaCoreBoundPct, color: palette.hotCoreColor)
                                l2Row(label: L10n.tr("tma.fetch_lat"), value: s.tmaFetchLatPct, color: palette.freqColor)
                                l2Row(label: L10n.tr("tma.fetch_bw"), value: s.tmaFetchBwPct, color: palette.iaColor)
                            }
                            VStack(alignment: .leading, spacing: 5) {
                                l2Row(label: L10n.tr("tma.branch_misp"), value: s.tmaBranchMispPct, color: palette.powerColor)
                                l2Row(label: L10n.tr("tma.mach_clears"), value: s.tmaMachClearsPct, color: palette.pl1Color)
                                l2Row(label: L10n.tr("tma.heavy_ops"), value: s.tmaHeavyOpsPct, color: palette.dramColor)
                                l2Row(label: L10n.tr("tma.light_ops"), value: s.tmaLightOpsPct, color: palette.utilColor)
                            }
                        }
                    }
                }
                .frame(minHeight: 165, alignment: .top)
            }
        }
    }

    private func segmentBar(width: CGFloat, color: Color) -> some View {
        Rectangle()
            .fill(color)
            .frame(width: max(2, width))
    }

    private func l1Badge(name: String, value: Double, color: Color) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            HStack(spacing: 4) {
                Circle().fill(color).frame(width: 6, height: 6)
                Text(name)
                    .font(.system(size: 10))
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }
            Text(String(format: "%.1f%%", value))
                .font(.system(size: 12.5, weight: .semibold, design: .monospaced))
                .monospacedDigit()
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 7)
        .padding(.vertical, 5)
        .background(palette.chipBackground, in: RoundedRectangle(cornerRadius: 7, style: .continuous))
    }

    private func l2Row(label: String, value: Double, color: Color) -> some View {
        HStack(spacing: 6) {
            Circle().fill(color).frame(width: 5, height: 5)
            Text(label)
                .font(.system(size: 10.5))
                .foregroundStyle(.secondary)
                .lineLimit(1)
            Spacer(minLength: 4)
            Text(value >= 0 ? String(format: "%.1f%%", value) : "--")
                .font(.system(size: 10.5, weight: .semibold, design: .monospaced))
                .monospacedDigit()
        }
    }
}

private struct CacheVoltageCard: View {
    let samples: [TelemetrySample]
    let latest: TelemetrySample?
    let palette: ThemePalette

    var body: some View {
        let vcoreStr = latest.flatMap { $0.vcoreV > 0 ? String(format: "%.3f V", $0.vcoreV) : nil } ?? "-- V"

        return EngineeringCard(
            title: L10n.tr("cache.title"),
            subtitle: L10n.tr("cache.subtitle"),
            icon: "memorychip",
            badgeText: vcoreStr,
            accent: palette.dramColor,
            palette: palette
        ) {
            VStack(alignment: .leading, spacing: 10) {
                HStack(spacing: 10) {
                    metricTile(
                        title: L10n.tr("metric.l2_hit"),
                        value: (latest?.l2HitPct ?? -1) >= 0 ? String(format: "%.1f%%", latest?.l2HitPct ?? 0) : "--",
                        sub: (latest?.l2MissesK ?? -1) >= 0 ? String(format: "%.0f K/s", latest?.l2MissesK ?? 0) : "",
                        color: palette.iaColor
                    )
                    metricTile(
                        title: L10n.tr("metric.l3_hit"),
                        value: (latest?.l3HitPct ?? -1) >= 0 ? String(format: "%.1f%%", latest?.l3HitPct ?? 0) : "--",
                        sub: (latest?.l3MissesK ?? -1) >= 0 ? String(format: "%.0f K/s", latest?.l3MissesK ?? 0) : "",
                        color: palette.dramColor
                    )
                    metricTile(
                        title: L10n.tr("metric.vcore"),
                        value: vcoreStr,
                        sub: (latest?.perfRatio ?? -1) > 0 ? String(format: "Ratio %.1fx", latest?.perfRatio ?? 0) : "",
                        color: palette.powerColor
                    )
                }

                let l2Pts = samples.map(\.l2HitPct).filter { $0 >= 0 && $0.isFinite }
                let l3Pts = samples.map(\.l3HitPct).filter { $0 >= 0 && $0.isFinite }
                let vPts = samples.map(\.vcoreV).filter { $0 > 0 && $0.isFinite }

                Canvas { context, size in
                    guard size.width > 4, size.height > 4 else { return }
                    let gridColor = Color.primary.opacity(0.12)
                    for step in 0...3 {
                        let y = size.height * CGFloat(step) / 3.0
                        var p = Path()
                        p.move(to: CGPoint(x: 0, y: y))
                        p.addLine(to: CGPoint(x: size.width, y: y))
                        context.stroke(p, with: .color(gridColor), style: StrokeStyle(lineWidth: 0.5, dash: [2, 3]))
                    }

                    drawNormalizedLine(context: &context, size: size, values: l2Pts, minVal: 50, maxVal: 100, color: palette.iaColor)
                    drawNormalizedLine(context: &context, size: size, values: l3Pts, minVal: 50, maxVal: 100, color: palette.dramColor)
                    if !vPts.isEmpty {
                        drawNormalizedLine(context: &context, size: size, values: vPts, minVal: 0.5, maxVal: 1.55, color: palette.powerColor)
                    }
                }
                .frame(height: 90)
                .background(palette.chipBackground.opacity(0.45), in: RoundedRectangle(cornerRadius: 8, style: .continuous))
            }
            .frame(minHeight: 165, alignment: .top)
        }
    }

    private func metricTile(title: String, value: String, sub: String, color: Color) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            HStack(spacing: 4) {
                Circle().fill(color).frame(width: 6, height: 6)
                Text(title)
                    .font(.system(size: 10))
                    .foregroundStyle(.secondary)
            }
            Text(value)
                .font(.system(size: 15, weight: .bold, design: .monospaced))
                .monospacedDigit()
            if !sub.isEmpty {
                Text(sub)
                    .font(.system(size: 9.5, design: .monospaced))
                    .monospacedDigit()
                    .foregroundStyle(.secondary)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 8)
        .padding(.vertical, 6)
        .background(palette.chipBackground, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
    }

    private func drawNormalizedLine(
        context: inout GraphicsContext,
        size: CGSize,
        values: [Double],
        minVal: Double,
        maxVal: Double,
        color: Color
    ) {
        guard values.count >= 2, maxVal > minVal else { return }
        var path = Path()
        for (idx, v) in values.enumerated() {
            let x = size.width * CGFloat(idx) / CGFloat(values.count - 1)
            let ratio = max(0.0, min(1.0, (v - minVal) / (maxVal - minVal)))
            let y = size.height * (1.0 - CGFloat(ratio) * 0.85 - 0.075)
            let pt = CGPoint(x: x, y: y)
            if idx == 0 { path.move(to: pt) } else { path.addLine(to: pt) }
        }
        context.stroke(path, with: .color(color), style: StrokeStyle(lineWidth: 1.8, lineCap: .round, lineJoin: .round))
    }
}

private struct MemoryBreakdownCard: View {
    let sample: TelemetrySample?
    let hardware: HardwareInfo?
    let palette: ThemePalette

    var body: some View {
        let uncoreBadge = sample.flatMap { $0.uncoreGhz > 0 ? String(format: "Uncore %.2f GHz", $0.uncoreGhz) : nil }

        return EngineeringCard(
            title: L10n.tr("imc.title"),
            subtitle: L10n.tr("imc.subtitle"),
            icon: "arrow.left.arrow.right.circle",
            badgeText: uncoreBadge,
            accent: palette.iaColor,
            palette: palette
        ) {
            if let s = sample, s.memReadGbs >= 0 {
                let totalBW = max(10.0, s.memReadGbs + max(0.0, s.memWriteGbs))
                VStack(alignment: .leading, spacing: 9) {
                    HorizontalBarRow(label: L10n.tr("imc.read"), value: s.memReadGbs, maxValue: totalBW, unit: "GB/s", color: palette.iaColor, palette: palette)
                    HorizontalBarRow(label: L10n.tr("imc.write"), value: max(0.0, s.memWriteGbs), maxValue: totalBW, unit: "GB/s", color: palette.dramColor, palette: palette)

                    if s.memIaGbs >= 0 || s.memGtGbs >= 0 || s.memIoGbs >= 0 {
                        Rectangle().fill(palette.dividerColor).frame(height: 1)
                        if s.memIaGbs >= 0 {
                            HorizontalBarRow(label: L10n.tr("imc.ia"), value: s.memIaGbs, maxValue: totalBW, unit: "GB/s", color: palette.pCoreColor, palette: palette)
                        }
                        if s.memGtGbs >= 0 {
                            HorizontalBarRow(label: L10n.tr("imc.gt"), value: s.memGtGbs, maxValue: totalBW, unit: "GB/s", color: palette.gtColor, palette: palette)
                        }
                        if s.memIoGbs >= 0 {
                            HorizontalBarRow(label: L10n.tr("imc.io"), value: s.memIoGbs, maxValue: totalBW, unit: "GB/s", color: palette.powerColor, palette: palette)
                        }
                    }
                }
                .frame(minHeight: 155, alignment: .top)
            } else {
                Text(L10n.tr("imc.unsupported"))
                    .font(.system(size: 11.5))
                    .foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity, minHeight: 155, alignment: .center)
            }
        }
    }
}

private struct CStateSMICard: View {
    let sample: TelemetrySample?
    let palette: ThemePalette

    var body: some View {
        let smiBadge = sample.map { L10n.fmt("cstate.smi_total_fmt", $0.cumSmiCount) } ?? "--"

        return EngineeringCard(
            title: L10n.tr("cstate.title"),
            subtitle: L10n.tr("cstate.subtitle"),
            icon: "moon.zzz.fill",
            badgeText: smiBadge,
            accent: palette.eCoreColor,
            palette: palette
        ) {
            VStack(alignment: .leading, spacing: 10) {
                HStack(alignment: .top, spacing: 14) {
                    VStack(alignment: .leading, spacing: 6) {
                        Text(L10n.tr("cstate.core_group"))
                            .font(.system(size: 10.5, weight: .semibold))
                            .foregroundStyle(.secondary)
                        HorizontalBarRow(label: "C0", value: sample?.c0ResPct ?? -1, maxValue: 100, unit: "%", color: palette.utilColor, palette: palette)
                        HorizontalBarRow(label: "CC1", value: sample?.cc1Pct ?? -1, maxValue: 100, unit: "%", color: palette.freqColor, palette: palette)
                        HorizontalBarRow(label: "CC3", value: sample?.cc3Pct ?? -1, maxValue: 100, unit: "%", color: palette.pCoreColor, palette: palette)
                        HorizontalBarRow(label: "CC6", value: sample?.cc6Pct ?? -1, maxValue: 100, unit: "%", color: palette.eCoreColor, palette: palette)
                        HorizontalBarRow(label: "CC7", value: sample?.cc7Pct ?? -1, maxValue: 100, unit: "%", color: palette.dramColor, palette: palette)
                    }

                    VStack(alignment: .leading, spacing: 6) {
                        Text(L10n.tr("cstate.pkg_group"))
                            .font(.system(size: 10.5, weight: .semibold))
                            .foregroundStyle(.secondary)
                        HorizontalBarRow(label: "PC2", value: sample?.pc2Pct ?? -1, maxValue: 100, unit: "%", color: palette.iaColor, palette: palette)
                        HorizontalBarRow(label: "PC3", value: sample?.pc3Pct ?? -1, maxValue: 100, unit: "%", color: palette.pCoreColor, palette: palette)
                        HorizontalBarRow(label: "PC6", value: sample?.pc6Pct ?? -1, maxValue: 100, unit: "%", color: palette.eCoreColor, palette: palette)
                        HorizontalBarRow(label: "PC8", value: sample?.pc8Pct ?? -1, maxValue: 100, unit: "%", color: palette.gtColor, palette: palette)
                        HorizontalBarRow(label: "PC10", value: sample?.pc10Pct ?? -1, maxValue: 100, unit: "%", color: palette.dramColor, palette: palette)
                    }
                }

                if let s = sample {
                    HStack {
                        Text(L10n.fmt("cstate.smi_interval_fmt", s.smiCount))
                            .font(.system(size: 10.5, weight: .medium, design: .monospaced))
                            .monospacedDigit()
                            .foregroundStyle(s.smiCount > 0 ? palette.powerColor : .secondary)
                        Spacer()
                        Text(L10n.fmt("cstate.smi_total_fmt", s.cumSmiCount))
                            .font(.system(size: 10.5, weight: .medium, design: .monospaced))
                            .monospacedDigit()
                            .foregroundStyle(.secondary)
                    }
                    .padding(.horizontal, 8)
                    .padding(.vertical, 5)
                    .background(palette.chipBackground, in: RoundedRectangle(cornerRadius: 7, style: .continuous))
                }
            }
            .frame(minHeight: 155, alignment: .top)
        }
    }
}

private struct HardwareSpecsCard: View {
    let hardware: HardwareInfo?
    let latest: TelemetrySample?
    let palette: ThemePalette

    var body: some View {
        EngineeringCard(
            title: L10n.tr("hw.specs.title"),
            subtitle: L10n.tr("hw.specs.subtitle"),
            icon: "cpu.fill",
            badgeText: hardware.map { String(format: "0x%X", $0.cpuModel) },
            accent: palette.primaryAccent,
            palette: palette
        ) {
            if let hw = hardware {
                VStack(alignment: .leading, spacing: 6) {
                    specRow(L10n.tr("hw.topology"), hw.isHybrid ? L10n.fmt("toolbar.threads_hybrid_fmt", hw.numPCores, hw.numECores, hw.numLogicalCores) : L10n.fmt("toolbar.threads_logical_fmt", hw.numLogicalCores))
                    specRow(L10n.tr("hw.tdp"), hw.tdpWatts > 0 ? String(format: "%.0f W", hw.tdpWatts) : "--")
                    specRow(
                        L10n.tr("hw.pl1_pl2"),
                        String(
                            format: "%@ / %@",
                            hw.pl1Watts > 0 ? String(format: "%.0f W", hw.pl1Watts) : "--",
                            hw.pl2Watts > 0 ? String(format: "%.0f W", hw.pl2Watts) : "--"
                        )
                    )
                    specRow(
                        L10n.tr("hw.pl_tau"),
                        String(
                            format: "%@ / %@ · %@",
                            hw.pl1TauS > 0 ? formatTau(hw.pl1TauS) : "--",
                            hw.pl2TauS > 0 ? formatTau(hw.pl2TauS) : "--",
                            hw.plLocked ? L10n.tr("hw.pl_locked") : L10n.tr("hw.pl_unlocked")
                        )
                    )
                    specRow(
                        L10n.tr("hw.power_range"),
                        String(
                            format: "%@ ~ %@",
                            hw.minPowerWatts > 0 ? String(format: "%.0f W", hw.minPowerWatts) : "--",
                            hw.maxPowerWatts > 0 ? String(format: "%.0f W", hw.maxPowerWatts) : "--"
                        )
                    )
                    specRow(L10n.tr("hw.tjmax"), "\(hw.tjMaxC) °C")

                    if hw.hwpEnabled, hw.hwpHighest > 0 {
                        let epp = latest?.hwpEpp ?? -1
                        let eppLabel: String = {
                            if epp < 0 { return "" }
                            let descKey = epp < 64 ? "hw.hwp_epp_perf" : (epp < 170 ? "hw.hwp_epp_balanced" : "hw.hwp_epp_powersave")
                            return L10n.fmt("hw.hwp_epp_fmt", epp, L10n.tr(descKey))
                        }()
                        specRow(
                            L10n.tr("hw.hwp"),
                            eppLabel.isEmpty
                                ? L10n.fmt("hw.hwp_range_fmt", hw.hwpLowest, hw.hwpEfficient, hw.hwpGuaranteed, hw.hwpHighest)
                                : eppLabel
                        )
                    }

                    Rectangle().fill(palette.dividerColor).frame(height: 1)

                    HStack(spacing: 5) {
                        featureTag("RAPL", enabled: hw.hasPkgPower)
                        featureTag("PSYS", enabled: hw.hasPsys)
                        featureTag("Vcore", enabled: hw.hasVoltage)
                        featureTag("IMC", enabled: hw.hasMemBw)
                        featureTag("TMA L1", enabled: hw.hasTmaL1)
                        featureTag("TMA L2", enabled: hw.hasTmaL2)
                    }
                }
                .frame(minHeight: 175, alignment: .top)
            } else {
                Text(L10n.tr("kpi.awaiting"))
                    .font(.system(size: 12))
                    .foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity, minHeight: 175)
            }
        }
    }

    private func formatTau(_ s: Double) -> String {
        if s >= 1.0 { return String(format: "%.1fs", s) }
        return String(format: "%.1fms", s * 1000.0)
    }

    private func specRow(_ label: String, _ value: String) -> some View {
        HStack {
            Text(label)
                .font(.system(size: 11))
                .foregroundStyle(.secondary)
            Spacer()
            Text(value)
                .font(.system(size: 11, weight: .semibold, design: .monospaced))
                .monospacedDigit()
        }
    }

    private func featureTag(_ name: String, enabled: Bool) -> some View {
        Text(name)
            .font(.system(size: 9.5, weight: .semibold, design: .monospaced))
            .foregroundStyle(enabled ? palette.utilColor : .secondary.opacity(0.6))
            .padding(.horizontal, 6)
            .padding(.vertical, 2.5)
            .background(enabled ? palette.utilColor.opacity(0.14) : palette.chipBackground, in: Capsule())
    }
}

private struct TurboRatioTableCard: View {
    let hardware: HardwareInfo?
    let palette: ThemePalette

    var body: some View {
        let ratios = hardware?.turboRatios ?? []
        let peakGhz = ratios.first.map { String(format: "%.1f GHz", Double($0) * 0.1) }

        return EngineeringCard(
            title: L10n.tr("hw.turbo.title"),
            subtitle: L10n.tr("hw.turbo.subtitle"),
            icon: "speedometer",
            badgeText: peakGhz,
            accent: palette.peakColor,
            palette: palette
        ) {
            if ratios.isEmpty {
                Text(L10n.tr("hw.turbo.unavailable"))
                    .font(.system(size: 11.5))
                    .foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity, minHeight: 175, alignment: .center)
            } else {
                let maxRatio = Double(max(50, ratios.max() ?? 50))
                VStack(alignment: .leading, spacing: 6) {
                    ForEach(Array(ratios.enumerated()), id: \.offset) { idx, ratio in
                        let ghz = Double(ratio) * 0.1
                        HorizontalBarRow(
                            label: L10n.fmt("hw.turbo.cores_fmt", idx + 1),
                            value: ghz,
                            maxValue: maxRatio * 0.1,
                            unit: "GHz",
                            color: idx == 0 ? palette.peakColor : palette.pCoreColor,
                            palette: palette
                        )
                    }
                }
                .frame(minHeight: 175, alignment: .top)
            }
        }
    }
}

private struct ThrottleDiagnosticsCard: View {
    let sample: TelemetrySample?
    let palette: ThemePalette

    var body: some View {
        EngineeringCard(
            title: L10n.tr("throttle.title"),
            subtitle: L10n.tr("throttle.subtitle"),
            icon: "exclamationmark.shield.fill",
            badgeText: sample?.throttleRawHex ?? "0x00000000",
            accent: palette.tempColor,
            palette: palette
        ) {
            VStack(alignment: .leading, spacing: 8) {
                diagRow(
                    label: L10n.tr("throttle.thermal"),
                    active: sample?.throttleThermal ?? false,
                    logged: sample?.throttleLogThermal ?? false
                )
                diagRow(
                    label: L10n.tr("throttle.prochot"),
                    active: sample?.throttleProchot ?? false,
                    logged: sample?.throttleLogProchot ?? false
                )
                diagRow(
                    label: L10n.tr("throttle.power"),
                    active: sample?.throttlePower ?? false,
                    logged: sample?.throttleLogPower ?? false
                )
                diagRow(
                    label: L10n.tr("throttle.current"),
                    active: sample?.throttleCurrent ?? false,
                    logged: sample?.throttleLogCurrent ?? false
                )
                diagRow(
                    label: L10n.tr("throttle.vr_thermal"),
                    active: sample?.throttleVrThermal ?? false,
                    logged: sample?.throttleLogVrThermal ?? false
                )
            }
            .frame(minHeight: 165, alignment: .top)
        }
    }

    private func diagRow(label: String, active: Bool, logged: Bool) -> some View {
        let color = active ? palette.tempColor : palette.utilColor
        let logColor = logged ? palette.powerColor : .secondary
        return HStack(spacing: 8) {
            Circle().fill(color).frame(width: 7, height: 7)
            Text(label)
                .font(.system(size: 11.5, weight: .medium))
            Spacer()
            Text(logged ? L10n.tr("throttle.history_hit") : L10n.tr("throttle.history_none"))
                .font(.system(size: 9.5, weight: .semibold, design: .monospaced))
                .foregroundStyle(logColor)
                .padding(.horizontal, 6)
                .padding(.vertical, 2)
                .background(logged ? palette.powerColor.opacity(0.15) : palette.chipBackground, in: Capsule())

            Text(active ? L10n.tr("throttle.active") : L10n.tr("throttle.clear"))
                .font(.system(size: 10, weight: .semibold, design: .monospaced))
                .foregroundStyle(color)
                .padding(.horizontal, 8)
                .padding(.vertical, 2)
                .background(color.opacity(0.14), in: Capsule())
        }
        .padding(.horizontal, 9)
        .padding(.vertical, 5)
        .background(palette.chipBackground, in: RoundedRectangle(cornerRadius: 7, style: .continuous))
    }
}

private struct LocalHttpApiCard: View {
    let hardware: HardwareInfo?
    let palette: ThemePalette
    @State private var copiedKey: String?

    var body: some View {
        let port = (hardware?.httpPort ?? 0) > 0 ? (hardware?.httpPort ?? 9738) : 9738
        let active = (hardware?.httpPort ?? 0) > 0
        let promURL = "http://127.0.0.1:\(port)/metrics"
        let jsonURL = "http://127.0.0.1:\(port)/json"

        return EngineeringCard(
            title: L10n.tr("api.title"),
            subtitle: L10n.tr("api.subtitle"),
            icon: "network",
            badgeText: active ? L10n.tr("api.status_active") : L10n.tr("api.status_inactive"),
            accent: active ? palette.utilColor : .secondary,
            palette: palette
        ) {
            VStack(alignment: .leading, spacing: 9) {
                endpointRow(title: L10n.tr("api.prometheus_url"), url: promURL, key: "prom")
                endpointRow(title: L10n.tr("api.json_url"), url: jsonURL, key: "json")

                Rectangle().fill(palette.dividerColor).frame(height: 1)

                VStack(alignment: .leading, spacing: 3) {
                    Text(L10n.tr("api.cli_title"))
                        .font(.system(size: 11, weight: .semibold))
                    Text(L10n.tr("api.cli_subtitle"))
                        .font(.system(size: 10))
                        .foregroundStyle(.secondary)
                    Text("pcm · pcm-power · pcm-memory · pcm-core · pcm-msr · pcm-pcicfg · pcm-latency · pcm-mmio · pcm-raw")
                        .font(.system(size: 10, weight: .medium, design: .monospaced))
                        .foregroundStyle(palette.primaryAccent)
                }
            }
            .frame(minHeight: 165, alignment: .top)
        }
    }

    private func endpointRow(title: String, url: String, key: String) -> some View {
        HStack(spacing: 8) {
            VStack(alignment: .leading, spacing: 1.5) {
                Text(title)
                    .font(.system(size: 10.5, weight: .semibold))
                    .foregroundStyle(.secondary)
                Text(url)
                    .font(.system(size: 11, weight: .medium, design: .monospaced))
            }
            Spacer()
            Button(copiedKey == key ? L10n.tr("banner.copied") : L10n.tr("api.copy_url")) {
                NSPasteboard.general.clearContents()
                NSPasteboard.general.setString(url, forType: .string)
                copiedKey = key
                DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) {
                    if copiedKey == key { copiedKey = nil }
                }
            }
            .buttonStyle(.bordered)
            .controlSize(.small)

            Button(copiedKey == "\(key)_curl" ? L10n.tr("banner.copied") : L10n.tr("api.copy_curl")) {
                NSPasteboard.general.clearContents()
                NSPasteboard.general.setString("curl -s \(url)", forType: .string)
                copiedKey = "\(key)_curl"
                DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) {
                    if copiedKey == "\(key)_curl" { copiedKey = nil }
                }
            }
            .buttonStyle(.bordered)
            .controlSize(.small)
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 6)
        .background(palette.chipBackground, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
    }
}

private struct HorizontalBarRow: View {
    let label: String
    let value: Double
    let maxValue: Double
    let unit: String
    let color: Color
    let palette: ThemePalette
    let labelWidth: CGFloat

    init(
        label: String,
        value: Double,
        maxValue: Double,
        unit: String,
        color: Color,
        palette: ThemePalette,
        labelWidth: CGFloat = 72
    ) {
        self.label = label
        self.value = value
        self.maxValue = maxValue
        self.unit = unit
        self.color = color
        self.palette = palette
        self.labelWidth = labelWidth
    }

    var body: some View {
        let valid = value >= 0 && value.isFinite
        let pct = valid ? min(1.0, max(0.0, value / max(1e-6, maxValue))) : 0.0

        return HStack(spacing: 8) {
            Text(label)
                .font(.system(size: 10.5, weight: .medium))
                .foregroundStyle(.secondary)
                .frame(width: labelWidth, alignment: .leading)
                .lineLimit(1)

            GeometryReader { geo in
                ZStack(alignment: .leading) {
                    Capsule().fill(palette.chipBackground)
                    if valid {
                        Capsule()
                            .fill(color)
                            .frame(width: max(3, geo.size.width * pct))
                    }
                }
            }
            .frame(height: 6)

            Text(valid ? (unit == "%" ? String(format: "%.1f%%", value) : String(format: "%.2f %@", value, unit)) : "--")
                .font(.system(size: 10.5, weight: .semibold, design: .monospaced))
                .monospacedDigit()
                .frame(width: 78, alignment: .trailing)
        }
    }
}

private struct AboutOpenSourceCard: View {
    let palette: ThemePalette
    @ObservedObject private var updateChecker = UpdateChecker.shared

    private var isChecking: Bool {
        if case .checking = updateChecker.state { return true }
        return false
    }

    var body: some View {
        EngineeringCard(
            title: L10n.tr("about.title"),
            subtitle: L10n.tr("about.subtitle"),
            icon: "star.circle.fill",
            badgeText: "v\(updateChecker.currentVersion)",
            accent: palette.powerColor,
            palette: palette
        ) {
            VStack(alignment: .leading, spacing: 10) {
                HStack(alignment: .center, spacing: 14) {
                    Text(L10n.tr("about.body"))
                        .font(.system(size: 11.5))
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)

                    Spacer(minLength: 12)

                    HStack(spacing: 8) {
                        Button {
                            updateChecker.checkForUpdates(userInitiated: true)
                        } label: {
                            if isChecking {
                                ProgressView().controlSize(.small)
                            } else {
                                Label(L10n.tr("update.check_button"), systemImage: "arrow.triangle.2.circlepath")
                            }
                        }
                        .buttonStyle(.bordered)
                        .disabled(isChecking)
                        .fixedSize(horizontal: true, vertical: false)

                        Button {
                            NSWorkspace.shared.open(UpdateChecker.repoURL)
                        } label: {
                            Label(L10n.tr("about.star_button"), systemImage: "star.fill")
                        }
                        .buttonStyle(.borderedProminent)
                        .tint(palette.powerColor)
                        .fixedSize(horizontal: true, vertical: false)

                        Button {
                            NSWorkspace.shared.open(UpdateChecker.issuesURL)
                        } label: {
                            Label(L10n.tr("about.issue_button"), systemImage: "exclamationmark.bubble")
                        }
                        .buttonStyle(.bordered)
                        .fixedSize(horizontal: true, vertical: false)
                    }
                }

                if updateChecker.state != .idle {
                    updateStatusBanner
                }
            }
        }
    }

    @ViewBuilder
    private var updateStatusBanner: some View {
        HStack(spacing: 8) {
            switch updateChecker.state {
            case .idle:
                EmptyView()
            case .checking:
                ProgressView()
                    .controlSize(.small)
                Text(L10n.tr("update.checking"))
                    .font(.system(size: 11))
                    .foregroundStyle(.secondary)
                Spacer()
            case .upToDate(let latest):
                Image(systemName: "checkmark.circle.fill")
                    .font(.system(size: 12))
                    .foregroundStyle(palette.utilColor)
                Text(L10n.fmt("update.up_to_date_fmt", latest))
                    .font(.system(size: 11, weight: .medium))
                    .foregroundStyle(palette.utilColor)
                Spacer()
            case .updateAvailable(let info):
                Image(systemName: "arrow.down.circle.fill")
                    .font(.system(size: 12))
                    .foregroundStyle(palette.powerColor)
                Text(L10n.fmt("update.available_inline_fmt", info.version))
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(palette.powerColor)
                Spacer()
                Button(L10n.tr("update.view_details")) {
                    updateChecker.isSheetPresented = true
                }
                .buttonStyle(.bordered)
                .controlSize(.small)
                .fixedSize(horizontal: true, vertical: false)

                Button(L10n.tr("update.download_dmg")) {
                    updateChecker.openDownload(info)
                }
                .buttonStyle(.borderedProminent)
                .tint(palette.powerColor)
                .controlSize(.small)
                .fixedSize(horizontal: true, vertical: false)
            case .failed(let msg):
                Image(systemName: "exclamationmark.triangle.fill")
                    .font(.system(size: 12))
                    .foregroundStyle(palette.tempColor)
                Text(L10n.fmt("update.error.failed_fmt", msg))
                    .font(.system(size: 11))
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                Spacer()
            }
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 7)
        .background(palette.chipBackground, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
    }
}
