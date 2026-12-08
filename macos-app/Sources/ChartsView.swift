import Charts
import SwiftUI

struct ChartCardContainer<Content: View>: View {
    let title: String
    let subtitle: String
    let icon: String
    let badgeText: String
    let badgeColor: Color
    let palette: ThemePalette
    @ViewBuilder let content: () -> Content

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .center, spacing: 10) {
                ZStack {
                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                        .fill(badgeColor.opacity(0.14))
                        .frame(width: 28, height: 28)
                    Image(systemName: icon)
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(badgeColor)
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

                Text(badgeText)
                    .font(.system(size: 12, weight: .semibold, design: .monospaced))
                    .monospacedDigit()
                    .padding(.horizontal, 9)
                    .padding(.vertical, 4)
                    .background(badgeColor.opacity(0.16), in: Capsule())
                    .overlay(
                        Capsule().strokeBorder(badgeColor.opacity(0.28), lineWidth: 0.75)
                    )
                    .foregroundStyle(badgeColor)
            }

            content()
                .frame(height: 178)
        }
        .padding(14)
        .background(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .fill(palette.cardBackground)
        )
        .overlay(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .strokeBorder(palette.cardBorder, lineWidth: 1)
        )
        .shadow(color: palette.cardShadow, radius: 8, x: 0, y: 3)
    }
}

private struct ChartEmptyStateView: View {
    let accent: Color

    var body: some View {
        VStack(spacing: 8) {
            Image(systemName: "waveform.path.ecg")
                .font(.system(size: 22, weight: .medium))
                .foregroundStyle(accent.opacity(0.65))
            Text(L10n.tr("chart.empty"))
                .font(.system(size: 11, weight: .medium))
                .foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

struct PowerChartCard: View {
    let samples: [TelemetrySample]
    let hardware: HardwareInfo?
    let palette: ThemePalette

    private var currentPkgText: String {
        guard let last = samples.last, last.pkgW >= 0 else { return "-- W" }
        return String(format: "%.1f W", last.pkgW)
    }

    private var yMax: Double {
        let maxData = samples.map { max($0.pkgW, max($0.iaW, max($0.gtW, $0.dramW))) }.max() ?? 30.0
        let pl1 = (hardware?.pl1Watts ?? -1) > 0 ? (hardware?.pl1Watts ?? 0) : 0
        let pl2 = (hardware?.pl2Watts ?? -1) > 0 ? (hardware?.pl2Watts ?? 0) : 0
        return max(25.0, ceil(max(maxData, max(pl1, pl2)) / 10.0) * 10.0 + 10.0)
    }

    private var xDomain: ClosedRange<Double> {
        let xs = samples.map(\.elapsedS).filter(\.isFinite)
        let lo = xs.min() ?? 0
        let hi = xs.max() ?? 1
        return lo...max(lo + 1.0, hi)
    }

    var body: some View {
        let sPkg = L10n.tr("chart.series.package")
        let sIA = L10n.tr("chart.series.ia_cores")
        let sGT = L10n.tr("chart.series.gt_igpu")
        let sDRAM = L10n.tr("chart.series.dram")

        return ChartCardContainer(
            title: L10n.tr("chart.power.title"),
            subtitle: L10n.tr("chart.power.subtitle"),
            icon: "bolt.fill",
            badgeText: currentPkgText,
            badgeColor: palette.powerColor,
            palette: palette
        ) {
            if samples.isEmpty {
                ChartEmptyStateView(accent: palette.powerColor)
            } else {
                Chart {
                    ForEach(samples) { s in
                        if s.pkgW >= 0 {
                            AreaMark(
                                x: .value("Time", s.elapsedS),
                                y: .value("Watts", s.pkgW),
                                series: .value("Domain", sPkg)
                            )
                            .foregroundStyle(
                                LinearGradient(
                                    colors: [palette.powerColor.opacity(0.28), palette.powerColor.opacity(0.02)],
                                    startPoint: .top,
                                    endPoint: .bottom
                                )
                            )
                            LineMark(
                                x: .value("Time", s.elapsedS),
                                y: .value("Watts", s.pkgW),
                                series: .value("Domain", sPkg)
                            )
                            .foregroundStyle(by: .value("Domain", sPkg))
                            .lineStyle(StrokeStyle(lineWidth: 2.0))
                        }
                        if s.iaW >= 0 {
                            LineMark(
                                x: .value("Time", s.elapsedS),
                                y: .value("Watts", s.iaW),
                                series: .value("Domain", sIA)
                            )
                            .foregroundStyle(by: .value("Domain", sIA))
                            .lineStyle(StrokeStyle(lineWidth: 1.6))
                        }
                        if s.gtW >= 0 {
                            LineMark(
                                x: .value("Time", s.elapsedS),
                                y: .value("Watts", s.gtW),
                                series: .value("Domain", sGT)
                            )
                            .foregroundStyle(by: .value("Domain", sGT))
                            .lineStyle(StrokeStyle(lineWidth: 1.4))
                        }
                        if s.dramW >= 0 {
                            LineMark(
                                x: .value("Time", s.elapsedS),
                                y: .value("Watts", s.dramW),
                                series: .value("Domain", sDRAM)
                            )
                            .foregroundStyle(by: .value("Domain", sDRAM))
                            .lineStyle(StrokeStyle(lineWidth: 1.4))
                        }
                    }

                    if let pl1 = hardware?.pl1Watts, pl1 > 0 {
                        RuleMark(y: .value("PL1", pl1))
                            .foregroundStyle(palette.pl1Color.opacity(0.75))
                            .lineStyle(StrokeStyle(lineWidth: 1, dash: [4, 4]))
                            .annotation(position: .top, alignment: .trailing, spacing: 2) {
                                Text(L10n.fmt("chart.rule.pl1_fmt", pl1))
                                    .font(.system(size: 9, weight: .medium, design: .monospaced))
                                    .foregroundStyle(palette.pl1Color)
                            }
                    }
                }
                .chartForegroundStyleScale([
                    sPkg: palette.powerColor,
                    sIA: palette.iaColor,
                    sGT: palette.gtColor,
                    sDRAM: palette.dramColor
                ])
                .chartLegend(position: .bottom, spacing: 10)
                .chartXScale(domain: xDomain)
                .chartYScale(domain: 0...yMax)
                .chartXAxis(.hidden)
                .chartYAxis {
                    AxisMarks(position: .leading) { val in
                        AxisGridLine(stroke: StrokeStyle(lineWidth: 0.5, dash: [2, 3]))
                        AxisValueLabel {
                            if let v = val.as(Double.self) {
                                Text("\(Int(v))W").font(.system(size: 9, design: .monospaced))
                            }
                        }
                    }
                }
                .chartPlotStyle { plotArea in
                    plotArea.clipped()
                }
                .padding(.top, 4)
            }
        }
    }
}

struct FrequencyChartCard: View {
    let samples: [TelemetrySample]
    let hardware: HardwareInfo?
    let palette: ThemePalette

    private var currentFreqText: String {
        guard let last = samples.last else { return "-- GHz" }
        return String(format: "%.2f GHz", last.freqAllGhz)
    }

    private var yMax: Double {
        let maxData = samples.map { max($0.freqMaxGhz, max($0.freqPAvgGhz, $0.freqAllGhz)) }.max() ?? 4.5
        let nom = (hardware?.nominalGhz ?? 0) > 0 ? (hardware?.nominalGhz ?? 0) : 0
        return max(3.5, ceil(max(maxData, nom) * 2.0) / 2.0 + 0.5)
    }

    private var xDomain: ClosedRange<Double> {
        let xs = samples.map(\.elapsedS).filter(\.isFinite)
        let lo = xs.min() ?? 0
        let hi = xs.max() ?? 1
        return lo...max(lo + 1.0, hi)
    }

    var body: some View {
        let sP = L10n.tr("chart.series.p_core_avg")
        let sE = L10n.tr("chart.series.e_core_avg")
        let sAll = L10n.tr("chart.series.all_core_avg")
        let sPeak = L10n.tr("chart.series.peak_core")

        return ChartCardContainer(
            title: L10n.tr("chart.freq.title"),
            subtitle: hardware?.isHybrid == true ? L10n.tr("chart.freq.subtitle_hybrid") : L10n.tr("chart.freq.subtitle_standard"),
            icon: "speedometer",
            badgeText: currentFreqText,
            badgeColor: palette.freqColor,
            palette: palette
        ) {
            if samples.isEmpty {
                ChartEmptyStateView(accent: palette.freqColor)
            } else {
                Chart {
                    ForEach(samples) { s in
                        if s.freqPAvgGhz >= 0 {
                            LineMark(
                                x: .value("Time", s.elapsedS),
                                y: .value("GHz", s.freqPAvgGhz),
                                series: .value("Clock", sP)
                            )
                            .foregroundStyle(by: .value("Clock", sP))
                            .lineStyle(StrokeStyle(lineWidth: 2.0))
                        } else {
                            LineMark(
                                x: .value("Time", s.elapsedS),
                                y: .value("GHz", s.freqAllGhz),
                                series: .value("Clock", sAll)
                            )
                            .foregroundStyle(by: .value("Clock", sAll))
                            .lineStyle(StrokeStyle(lineWidth: 2.0))
                        }

                        if s.freqEAvgGhz >= 0 {
                            LineMark(
                                x: .value("Time", s.elapsedS),
                                y: .value("GHz", s.freqEAvgGhz),
                                series: .value("Clock", sE)
                            )
                            .foregroundStyle(by: .value("Clock", sE))
                            .lineStyle(StrokeStyle(lineWidth: 1.8))
                        }

                        LineMark(
                            x: .value("Time", s.elapsedS),
                            y: .value("GHz", s.freqMaxGhz),
                            series: .value("Clock", sPeak)
                        )
                        .foregroundStyle(by: .value("Clock", sPeak))
                        .lineStyle(StrokeStyle(lineWidth: 1.3, dash: [3, 2]))
                    }

                    if let nom = hardware?.nominalGhz, nom > 0 {
                        RuleMark(y: .value("Base", nom))
                            .foregroundStyle(palette.baseClockColor.opacity(0.65))
                            .lineStyle(StrokeStyle(lineWidth: 1, dash: [4, 4]))
                            .annotation(position: .top, alignment: .trailing, spacing: 2) {
                                Text(L10n.fmt("chart.rule.base_fmt", nom))
                                    .font(.system(size: 9, weight: .medium, design: .monospaced))
                                    .foregroundStyle(palette.baseClockColor)
                            }
                    }
                }
                .chartForegroundStyleScale([
                    sP: palette.pCoreColor,
                    sE: palette.eCoreColor,
                    sAll: palette.freqColor,
                    sPeak: palette.peakColor
                ])
                .chartLegend(position: .bottom, spacing: 10)
                .chartXScale(domain: xDomain)
                .chartYScale(domain: 0...yMax)
                .chartXAxis(.hidden)
                .chartYAxis {
                    AxisMarks(position: .leading) { val in
                        AxisGridLine(stroke: StrokeStyle(lineWidth: 0.5, dash: [2, 3]))
                        AxisValueLabel {
                            if let v = val.as(Double.self) {
                                Text(String(format: "%.1f", v)).font(.system(size: 9, design: .monospaced))
                            }
                        }
                    }
                }
                .chartPlotStyle { plotArea in
                    plotArea.clipped()
                }
                .padding(.top, 4)
            }
        }
    }
}

struct TemperatureChartCard: View {
    let samples: [TelemetrySample]
    let hardware: HardwareInfo?
    let palette: ThemePalette

    private var currentTempText: String {
        guard let last = samples.last, last.pkgTempC > 0 else { return "-- °C" }
        return String(format: "%.0f °C", last.pkgTempC)
    }

    private var tjMax: Double {
        Double(hardware?.tjMaxC ?? 100)
    }

    private var xDomain: ClosedRange<Double> {
        let xs = samples.map(\.elapsedS).filter(\.isFinite)
        let lo = xs.min() ?? 0
        let hi = xs.max() ?? 1
        return lo...max(lo + 1.0, hi)
    }

    var body: some View {
        let sPkg = L10n.tr("chart.series.package")
        let sHot = L10n.tr("chart.series.hottest_core")

        return ChartCardContainer(
            title: L10n.tr("chart.temp.title"),
            subtitle: L10n.fmt("chart.temp.subtitle_fmt", Int(tjMax)),
            icon: "thermometer",
            badgeText: currentTempText,
            badgeColor: palette.tempColor,
            palette: palette
        ) {
            if samples.isEmpty {
                ChartEmptyStateView(accent: palette.tempColor)
            } else {
                Chart {
                    ForEach(samples) { s in
                        AreaMark(
                            x: .value("Time", s.elapsedS),
                            y: .value("Temp", s.pkgTempC),
                            series: .value("Sensor", sPkg)
                        )
                        .foregroundStyle(
                            LinearGradient(
                                colors: [palette.tempColor.opacity(0.25), palette.tempColor.opacity(0.02)],
                                startPoint: .top,
                                endPoint: .bottom
                            )
                        )
                        LineMark(
                            x: .value("Time", s.elapsedS),
                            y: .value("Temp", s.pkgTempC),
                            series: .value("Sensor", sPkg)
                        )
                        .foregroundStyle(by: .value("Sensor", sPkg))
                        .lineStyle(StrokeStyle(lineWidth: 2.0))

                        LineMark(
                            x: .value("Time", s.elapsedS),
                            y: .value("Temp", s.maxCoreTempC),
                            series: .value("Sensor", sHot)
                        )
                        .foregroundStyle(by: .value("Sensor", sHot))
                        .lineStyle(StrokeStyle(lineWidth: 1.5))
                    }

                    RuleMark(y: .value("TjMax", tjMax))
                        .foregroundStyle(palette.tjMaxColor.opacity(0.75))
                        .lineStyle(StrokeStyle(lineWidth: 1, dash: [4, 4]))
                        .annotation(position: .top, alignment: .trailing, spacing: 2) {
                            Text(L10n.fmt("chart.rule.tjmax_fmt", Int(tjMax)))
                                .font(.system(size: 9, weight: .medium, design: .monospaced))
                                .foregroundStyle(palette.tjMaxColor)
                        }
                }
                .chartForegroundStyleScale([
                    sPkg: palette.tempColor,
                    sHot: palette.hotCoreColor
                ])
                .chartLegend(position: .bottom, spacing: 10)
                .chartXScale(domain: xDomain)
                .chartYScale(domain: 20...max(115.0, tjMax + 15.0))
                .chartXAxis(.hidden)
                .chartYAxis {
                    AxisMarks(position: .leading) { val in
                        AxisGridLine(stroke: StrokeStyle(lineWidth: 0.5, dash: [2, 3]))
                        AxisValueLabel {
                            if let v = val.as(Double.self) {
                                Text("\(Int(v))°").font(.system(size: 9, design: .monospaced))
                            }
                        }
                    }
                }
                .chartPlotStyle { plotArea in
                    plotArea.clipped()
                }
                .padding(.top, 4)
            }
        }
    }
}

struct UtilizationIPCChartCard: View {
    let samples: [TelemetrySample]
    let palette: ThemePalette

    private var currentUtilText: String {
        guard let last = samples.last else { return "-- %" }
        return String(format: "%.1f%%", last.utilPct)
    }

    private var xDomain: ClosedRange<Double> {
        let xs = samples.map(\.elapsedS).filter(\.isFinite)
        let lo = xs.min() ?? 0
        let hi = xs.max() ?? 1
        return lo...max(lo + 1.0, hi)
    }

    var body: some View {
        let sUtil = L10n.tr("chart.series.util_pct")

        return ChartCardContainer(
            title: L10n.tr("chart.util.title"),
            subtitle: L10n.tr("chart.util.subtitle"),
            icon: "gauge",
            badgeText: currentUtilText,
            badgeColor: palette.utilColor,
            palette: palette
        ) {
            if samples.isEmpty {
                ChartEmptyStateView(accent: palette.utilColor)
            } else {
                Chart {
                    ForEach(samples) { s in
                        AreaMark(
                            x: .value("Time", s.elapsedS),
                            y: .value("Percent", s.utilPct),
                            series: .value("Metric", sUtil)
                        )
                        .foregroundStyle(
                            LinearGradient(
                                colors: [palette.utilColor.opacity(0.28), palette.utilColor.opacity(0.02)],
                                startPoint: .top,
                                endPoint: .bottom
                            )
                        )
                        LineMark(
                            x: .value("Time", s.elapsedS),
                            y: .value("Percent", s.utilPct),
                            series: .value("Metric", sUtil)
                        )
                        .foregroundStyle(by: .value("Metric", sUtil))
                        .lineStyle(StrokeStyle(lineWidth: 2.0))
                    }
                }
                .chartForegroundStyleScale([
                    sUtil: palette.utilColor
                ])
                .chartLegend(position: .bottom, spacing: 10)
                .chartXScale(domain: xDomain)
                .chartYScale(domain: 0...100)
                .chartXAxis(.hidden)
                .chartYAxis {
                    AxisMarks(position: .leading) { val in
                        AxisGridLine(stroke: StrokeStyle(lineWidth: 0.5, dash: [2, 3]))
                        AxisValueLabel {
                            if let v = val.as(Double.self) {
                                Text("\(Int(v))%").font(.system(size: 9, design: .monospaced))
                            }
                        }
                    }
                }
                .chartPlotStyle { plotArea in
                    plotArea.clipped()
                }
                .padding(.top, 4)
            }
        }
    }
}
