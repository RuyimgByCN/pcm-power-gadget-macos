import Charts
import SwiftUI

struct ChartCardContainer<Content: View>: View {
    let title: String
    let subtitle: String
    let badgeText: String
    let badgeColor: Color
    @ViewBuilder let content: () -> Content

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .firstTextBaseline) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(title)
                        .font(.system(size: 13, weight: .semibold))
                    Text(subtitle)
                        .font(.system(size: 11))
                        .foregroundStyle(.secondary)
                }
                Spacer()
                Text(badgeText)
                    .font(.system(size: 12, weight: .semibold, design: .monospaced))
                    .padding(.horizontal, 8)
                    .padding(.vertical, 3)
                    .background(badgeColor.opacity(0.16), in: Capsule())
                    .foregroundStyle(badgeColor)
            }

            content()
                .frame(height: 175)
        }
        .padding(14)
        .background(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .fill(Color(nsColor: .controlBackgroundColor).opacity(0.65))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .strokeBorder(Color.primary.opacity(0.08), lineWidth: 1)
        )
    }
}

struct PowerChartCard: View {
    let samples: [TelemetrySample]
    let hardware: HardwareInfo?

    private var currentPkgText: String {
        guard let last = samples.last, last.pkgW >= 0 else { return "-- W" }
        return String(format: "%.1f W", last.pkgW)
    }

    private var yMax: Double {
        let maxData = samples.map { max($0.pkgW, max($0.iaW, max($0.gtW, $0.dramW))) }.max() ?? 30.0
        let pl2 = (hardware?.pl2Watts ?? -1) > 0 ? (hardware?.pl2Watts ?? 0) : 0
        return max(25.0, ceil(max(maxData, pl2) / 10.0) * 10.0 + 5.0)
    }

    var body: some View {
        let sPkg = L10n.tr("chart.series.package")
        let sIA = L10n.tr("chart.series.ia_cores")
        let sGT = L10n.tr("chart.series.gt_igpu")
        let sDRAM = L10n.tr("chart.series.dram")

        return ChartCardContainer(
            title: L10n.tr("chart.power.title"),
            subtitle: L10n.tr("chart.power.subtitle"),
            badgeText: currentPkgText,
            badgeColor: .orange
        ) {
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
                                colors: [Color.orange.opacity(0.28), Color.orange.opacity(0.02)],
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
                        .foregroundStyle(Color.yellow.opacity(0.7))
                        .lineStyle(StrokeStyle(lineWidth: 1, dash: [4, 4]))
                        .annotation(position: .top, alignment: .trailing) {
                            Text(L10n.fmt("chart.rule.pl1_fmt", pl1))
                                .font(.system(size: 9, weight: .medium, design: .monospaced))
                                .foregroundStyle(.yellow)
                        }
                }
            }
            .chartForegroundStyleScale([
                sPkg: Color.orange,
                sIA: Color.cyan,
                sGT: Color.purple,
                sDRAM: Color.mint
            ])
            .chartLegend(position: .bottom, spacing: 10)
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
        }
    }
}

struct FrequencyChartCard: View {
    let samples: [TelemetrySample]
    let hardware: HardwareInfo?

    private var currentFreqText: String {
        guard let last = samples.last else { return "-- GHz" }
        return String(format: "%.2f GHz", last.freqAllGhz)
    }

    private var yMax: Double {
        let maxData = samples.map { max($0.freqMaxGhz, max($0.freqPAvgGhz, $0.freqAllGhz)) }.max() ?? 4.5
        return max(3.5, ceil(maxData * 2.0) / 2.0 + 0.5)
    }

    var body: some View {
        let sP = L10n.tr("chart.series.p_core_avg")
        let sE = L10n.tr("chart.series.e_core_avg")
        let sAll = L10n.tr("chart.series.all_core_avg")
        let sPeak = L10n.tr("chart.series.peak_core")

        return ChartCardContainer(
            title: L10n.tr("chart.freq.title"),
            subtitle: hardware?.isHybrid == true ? L10n.tr("chart.freq.subtitle_hybrid") : L10n.tr("chart.freq.subtitle_standard"),
            badgeText: currentFreqText,
            badgeColor: .cyan
        ) {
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
                        .foregroundStyle(Color.secondary.opacity(0.6))
                        .lineStyle(StrokeStyle(lineWidth: 1, dash: [4, 4]))
                        .annotation(position: .top, alignment: .trailing) {
                            Text(L10n.fmt("chart.rule.base_fmt", nom))
                                .font(.system(size: 9, weight: .medium, design: .monospaced))
                                .foregroundStyle(.secondary)
                        }
                }
            }
            .chartForegroundStyleScale([
                sP: Color.blue,
                sE: Color.teal,
                sAll: Color.cyan,
                sPeak: Color.yellow
            ])
            .chartLegend(position: .bottom, spacing: 10)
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
        }
    }
}

struct TemperatureChartCard: View {
    let samples: [TelemetrySample]
    let hardware: HardwareInfo?

    private var currentTempText: String {
        guard let last = samples.last, last.pkgTempC > 0 else { return "-- °C" }
        return String(format: "%.0f °C", last.pkgTempC)
    }

    private var tjMax: Double {
        Double(hardware?.tjMaxC ?? 100)
    }

    var body: some View {
        let sPkg = L10n.tr("chart.series.package")
        let sHot = L10n.tr("chart.series.hottest_core")

        return ChartCardContainer(
            title: L10n.tr("chart.temp.title"),
            subtitle: L10n.fmt("chart.temp.subtitle_fmt", Int(tjMax)),
            badgeText: currentTempText,
            badgeColor: .red
        ) {
            Chart {
                ForEach(samples) { s in
                    AreaMark(
                        x: .value("Time", s.elapsedS),
                        y: .value("Temp", s.pkgTempC),
                        series: .value("Sensor", sPkg)
                    )
                    .foregroundStyle(
                        LinearGradient(
                            colors: [Color.red.opacity(0.25), Color.red.opacity(0.02)],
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
                    .foregroundStyle(Color.red.opacity(0.75))
                    .lineStyle(StrokeStyle(lineWidth: 1, dash: [4, 4]))
                    .annotation(position: .top, alignment: .trailing) {
                        Text(L10n.fmt("chart.rule.tjmax_fmt", Int(tjMax)))
                            .font(.system(size: 9, weight: .medium, design: .monospaced))
                            .foregroundStyle(.red)
                    }
            }
            .chartForegroundStyleScale([
                sPkg: Color.red,
                sHot: Color.pink
            ])
            .chartLegend(position: .bottom, spacing: 10)
            .chartYScale(domain: 20...max(105.0, tjMax + 5.0))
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
        }
    }
}

struct UtilizationIPCChartCard: View {
    let samples: [TelemetrySample]

    private var currentUtilText: String {
        guard let last = samples.last else { return "-- %" }
        return String(format: "%.1f%%", last.utilPct)
    }

    var body: some View {
        let sUtil = L10n.tr("chart.series.util_pct")

        return ChartCardContainer(
            title: L10n.tr("chart.util.title"),
            subtitle: L10n.tr("chart.util.subtitle"),
            badgeText: currentUtilText,
            badgeColor: .green
        ) {
            Chart {
                ForEach(samples) { s in
                    AreaMark(
                        x: .value("Time", s.elapsedS),
                        y: .value("Percent", s.utilPct),
                        series: .value("Metric", sUtil)
                    )
                    .foregroundStyle(
                        LinearGradient(
                            colors: [Color.green.opacity(0.28), Color.green.opacity(0.02)],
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
                sUtil: Color.green
            ])
            .chartLegend(position: .bottom, spacing: 10)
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
        }
    }
}
