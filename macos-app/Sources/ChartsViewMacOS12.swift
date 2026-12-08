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

private struct LegacyChartSeries {
    let name: String
    let color: Color
    let points: [(Double, Double)]
    let lineWidth: CGFloat
    let dash: [CGFloat]
    let fillArea: Bool

    init(
        name: String,
        color: Color,
        points: [(Double, Double)],
        lineWidth: CGFloat = 1.6,
        dash: [CGFloat] = [],
        fillArea: Bool = false
    ) {
        self.name = name
        self.color = color
        self.points = points
        self.lineWidth = lineWidth
        self.dash = dash
        self.fillArea = fillArea
    }
}

private struct LegacyRuleLine {
    let value: Double
    let label: String
    let color: Color
}

private struct LegacyLineChartView: View {
    let series: [LegacyChartSeries]
    let yMin: Double
    let yMax: Double
    let yLabelFormatter: (Double) -> String
    let ruleLine: LegacyRuleLine?

    private let gridSteps = 4

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(alignment: .center, spacing: 6) {
                yAxisColumn
                    .frame(width: 34)

                GeometryReader { geo in
                    ZStack(alignment: .topTrailing) {
                        Canvas { context, size in
                            drawGrid(context: &context, size: size)
                            drawRuleLine(context: &context, size: size)
                            drawSeries(context: &context, size: size)
                        }

                        if let rule = ruleLine,
                           let yPos = normalizedY(for: rule.value, height: geo.size.height) {
                            Text(rule.label)
                                .font(.system(size: 9, weight: .medium, design: .monospaced))
                                .foregroundStyle(rule.color)
                                .padding(.horizontal, 3)
                                .offset(y: max(0, min(geo.size.height - 14, yPos - 13)))
                        }
                    }
                }
            }

            legendRow
        }
    }

    private var yAxisColumn: some View {
        let safeSpan = max(1e-6, yMax - yMin)
        return VStack {
            ForEach(0...gridSteps, id: \.self) { idx in
                let fraction = Double(gridSteps - idx) / Double(gridSteps)
                let val = yMin + safeSpan * fraction
                Text(yLabelFormatter(val))
                    .font(.system(size: 9, design: .monospaced))
                    .foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity, alignment: .trailing)
                if idx < gridSteps {
                    Spacer(minLength: 0)
                }
            }
        }
        .padding(.vertical, 2)
    }

    private var legendRow: some View {
        HStack(spacing: 12) {
            ForEach(Array(series.enumerated()), id: \.offset) { _, item in
                HStack(spacing: 4) {
                    Circle()
                        .fill(item.color)
                        .frame(width: 6, height: 6)
                    Text(item.name)
                        .font(.system(size: 10))
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
            }
            Spacer(minLength: 0)
        }
        .padding(.leading, 40)
    }

    private var xRange: (Double, Double) {
        let allX = series.flatMap { $0.points.map { $0.0 } }
        guard let minX = allX.min(), let maxX = allX.max() else {
            return (0, 1)
        }
        if maxX <= minX {
            return (minX, minX + 1.0)
        }
        return (minX, maxX)
    }

    private func normalizedY(for value: Double, height: CGFloat) -> CGFloat? {
        guard height > 1, yMax > yMin, value.isFinite else { return nil }
        let ratio = (value - yMin) / (yMax - yMin)
        let clamped = max(0.0, min(1.0, ratio))
        return height * (1.0 - CGFloat(clamped))
    }

    private func drawGrid(context: inout GraphicsContext, size: CGSize) {
        guard size.width > 1, size.height > 1 else { return }
        let gridStyle = StrokeStyle(lineWidth: 0.5, dash: [2, 3])
        let gridColor = Color.primary.opacity(0.14)
        for idx in 0...gridSteps {
            let y = size.height * CGFloat(idx) / CGFloat(gridSteps)
            var path = Path()
            path.move(to: CGPoint(x: 0, y: y))
            path.addLine(to: CGPoint(x: size.width, y: y))
            context.stroke(path, with: .color(gridColor), style: gridStyle)
        }
    }

    private func drawRuleLine(context: inout GraphicsContext, size: CGSize) {
        guard let rule = ruleLine,
              let y = normalizedY(for: rule.value, height: size.height),
              rule.value >= yMin && rule.value <= yMax else { return }
        var path = Path()
        path.move(to: CGPoint(x: 0, y: y))
        path.addLine(to: CGPoint(x: size.width, y: y))
        context.stroke(
            path,
            with: .color(rule.color.opacity(0.75)),
            style: StrokeStyle(lineWidth: 1, dash: [4, 4])
        )
    }

    private func drawSeries(context: inout GraphicsContext, size: CGSize) {
        guard size.width > 1, size.height > 1, yMax > yMin else { return }
        let (minX, maxX) = xRange
        let xSpan = max(1e-6, maxX - minX)
        let ySpan = yMax - yMin

        for item in series {
            let pts: [CGPoint] = item.points.compactMap { raw in
                guard raw.0.isFinite, raw.1.isFinite else { return nil }
                let x = size.width * CGFloat((raw.0 - minX) / xSpan)
                let yRatio = max(0.0, min(1.0, (raw.1 - yMin) / ySpan))
                let y = size.height * (1.0 - CGFloat(yRatio))
                return CGPoint(x: x, y: y)
            }
            guard !pts.isEmpty else { continue }

            if pts.count == 1 {
                let pt = pts[0]
                let dotRect = CGRect(x: pt.x - 2.5, y: pt.y - 2.5, width: 5, height: 5)
                context.fill(Path(ellipseIn: dotRect), with: .color(item.color))
                continue
            }

            var linePath = Path()
            linePath.move(to: pts[0])
            for pt in pts.dropFirst() {
                linePath.addLine(to: pt)
            }

            if item.fillArea, let first = pts.first, let last = pts.last {
                var areaPath = linePath
                areaPath.addLine(to: CGPoint(x: last.x, y: size.height))
                areaPath.addLine(to: CGPoint(x: first.x, y: size.height))
                areaPath.closeSubpath()
                context.fill(
                    areaPath,
                    with: .linearGradient(
                        Gradient(colors: [item.color.opacity(0.28), item.color.opacity(0.02)]),
                        startPoint: CGPoint(x: 0, y: 0),
                        endPoint: CGPoint(x: 0, y: size.height)
                    )
                )
            }

            context.stroke(
                linePath,
                with: .color(item.color),
                style: StrokeStyle(
                    lineWidth: item.lineWidth,
                    lineCap: .round,
                    lineJoin: .round,
                    dash: item.dash
                )
            )
        }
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
        let pkgPts = samples.compactMap { $0.pkgW >= 0 ? ($0.elapsedS, $0.pkgW) : nil }
        let iaPts = samples.compactMap { $0.iaW >= 0 ? ($0.elapsedS, $0.iaW) : nil }
        let gtPts = samples.compactMap { $0.gtW >= 0 ? ($0.elapsedS, $0.gtW) : nil }
        let dramPts = samples.compactMap { $0.dramW >= 0 ? ($0.elapsedS, $0.dramW) : nil }

        var allSeries: [LegacyChartSeries] = [
            LegacyChartSeries(name: L10n.tr("chart.series.package"), color: .orange, points: pkgPts, lineWidth: 2.0, fillArea: true),
            LegacyChartSeries(name: L10n.tr("chart.series.ia_cores"), color: .cyan, points: iaPts, lineWidth: 1.6)
        ]
        if !gtPts.isEmpty || samples.isEmpty {
            allSeries.append(LegacyChartSeries(name: L10n.tr("chart.series.gt_igpu"), color: .purple, points: gtPts, lineWidth: 1.4))
        }
        if !dramPts.isEmpty || samples.isEmpty {
            allSeries.append(LegacyChartSeries(name: L10n.tr("chart.series.dram"), color: .mint, points: dramPts, lineWidth: 1.4))
        }

        let rule: LegacyRuleLine? = {
            if let pl1 = hardware?.pl1Watts, pl1 > 0 {
                return LegacyRuleLine(value: pl1, label: L10n.fmt("chart.rule.pl1_fmt", pl1), color: .yellow)
            }
            return nil
        }()

        return ChartCardContainer(
            title: L10n.tr("chart.power.title"),
            subtitle: L10n.tr("chart.power.subtitle"),
            badgeText: currentPkgText,
            badgeColor: .orange
        ) {
            LegacyLineChartView(
                series: allSeries,
                yMin: 0,
                yMax: yMax,
                yLabelFormatter: { "\(Int($0))W" },
                ruleLine: rule
            )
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
        let hasP = samples.contains { $0.freqPAvgGhz >= 0 }
        let hasE = samples.contains { $0.freqEAvgGhz >= 0 }
        let pPts = samples.compactMap { $0.freqPAvgGhz >= 0 ? ($0.elapsedS, $0.freqPAvgGhz) : nil }
        let ePts = samples.compactMap { $0.freqEAvgGhz >= 0 ? ($0.elapsedS, $0.freqEAvgGhz) : nil }
        let allPts = samples.map { ($0.elapsedS, $0.freqAllGhz) }
        let peakPts = samples.map { ($0.elapsedS, $0.freqMaxGhz) }

        var allSeries: [LegacyChartSeries] = []
        if hasP || hardware?.isHybrid == true {
            allSeries.append(LegacyChartSeries(name: L10n.tr("chart.series.p_core_avg"), color: .blue, points: pPts, lineWidth: 2.0))
        } else {
            allSeries.append(LegacyChartSeries(name: L10n.tr("chart.series.all_core_avg"), color: .cyan, points: allPts, lineWidth: 2.0))
        }
        if hasE || hardware?.isHybrid == true {
            allSeries.append(LegacyChartSeries(name: L10n.tr("chart.series.e_core_avg"), color: .teal, points: ePts, lineWidth: 1.8))
        }
        allSeries.append(LegacyChartSeries(name: L10n.tr("chart.series.peak_core"), color: .yellow, points: peakPts, lineWidth: 1.3, dash: [3, 2]))

        let rule: LegacyRuleLine? = {
            if let nom = hardware?.nominalGhz, nom > 0 {
                return LegacyRuleLine(value: nom, label: L10n.fmt("chart.rule.base_fmt", nom), color: .secondary)
            }
            return nil
        }()

        return ChartCardContainer(
            title: L10n.tr("chart.freq.title"),
            subtitle: hardware?.isHybrid == true ? L10n.tr("chart.freq.subtitle_hybrid") : L10n.tr("chart.freq.subtitle_standard"),
            badgeText: currentFreqText,
            badgeColor: .cyan
        ) {
            LegacyLineChartView(
                series: allSeries,
                yMin: 0,
                yMax: yMax,
                yLabelFormatter: { String(format: "%.1f", $0) },
                ruleLine: rule
            )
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
        let pkgPts = samples.compactMap { $0.pkgTempC > 0 ? ($0.elapsedS, $0.pkgTempC) : nil }
        let hotPts = samples.compactMap { $0.maxCoreTempC > 0 ? ($0.elapsedS, $0.maxCoreTempC) : nil }

        let allSeries = [
            LegacyChartSeries(name: L10n.tr("chart.series.package"), color: .red, points: pkgPts, lineWidth: 2.0, fillArea: true),
            LegacyChartSeries(name: L10n.tr("chart.series.hottest_core"), color: .pink, points: hotPts, lineWidth: 1.5)
        ]

        let rule = LegacyRuleLine(
            value: tjMax,
            label: L10n.fmt("chart.rule.tjmax_fmt", Int(tjMax)),
            color: .red
        )

        return ChartCardContainer(
            title: L10n.tr("chart.temp.title"),
            subtitle: L10n.fmt("chart.temp.subtitle_fmt", Int(tjMax)),
            badgeText: currentTempText,
            badgeColor: .red
        ) {
            LegacyLineChartView(
                series: allSeries,
                yMin: 20,
                yMax: max(105.0, tjMax + 5.0),
                yLabelFormatter: { "\(Int($0))°" },
                ruleLine: rule
            )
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
        let utilPts = samples.map { ($0.elapsedS, $0.utilPct) }
        let allSeries = [
            LegacyChartSeries(name: L10n.tr("chart.series.util_pct"), color: .green, points: utilPts, lineWidth: 2.0, fillArea: true)
        ]

        return ChartCardContainer(
            title: L10n.tr("chart.util.title"),
            subtitle: L10n.tr("chart.util.subtitle"),
            badgeText: currentUtilText,
            badgeColor: .green
        ) {
            LegacyLineChartView(
                series: allSeries,
                yMin: 0,
                yMax: 100,
                yLabelFormatter: { "\(Int($0))%" },
                ruleLine: nil
            )
        }
    }
}
