import AppKit
import Foundation
import UniformTypeIdentifiers

struct HardwareInfo: Codable, Sendable, Equatable {
    let type: String
    let cpuBrand: String
    let cpuFamily: Int
    let cpuModel: Int
    let isHybrid: Bool
    let numLogicalCores: Int
    let numPCores: Int
    let numECores: Int
    let nominalGhz: Double
    let tjMaxC: Int
    let pl1Watts: Double
    let pl2Watts: Double
    let hasPkgPower: Bool
    let hasPp0Power: Bool
    let hasPp1Power: Bool
    let hasDramPower: Bool
    let hasMemBw: Bool
    let intervalMs: Int

    enum CodingKeys: String, CodingKey {
        case type
        case cpuBrand = "cpu_brand"
        case cpuFamily = "cpu_family"
        case cpuModel = "cpu_model"
        case isHybrid = "is_hybrid"
        case numLogicalCores = "num_logical_cores"
        case numPCores = "num_p_cores"
        case numECores = "num_e_cores"
        case nominalGhz = "nominal_ghz"
        case tjMaxC = "tj_max_c"
        case pl1Watts = "pl1_watts"
        case pl2Watts = "pl2_watts"
        case hasPkgPower = "has_pkg_power"
        case hasPp0Power = "has_pp0_power"
        case hasPp1Power = "has_pp1_power"
        case hasDramPower = "has_dram_power"
        case hasMemBw = "has_mem_bw"
        case intervalMs = "interval_ms"
    }
}

struct CoreSample: Codable, Sendable, Identifiable, Equatable {
    let id: Int
    let coreId: Int
    let type: String
    let freqGhz: Double
    let utilPct: Double
    let tempC: Double
    let ipc: Double

    enum CodingKeys: String, CodingKey {
        case id
        case coreId = "core_id"
        case type
        case freqGhz = "freq_ghz"
        case utilPct = "util_pct"
        case tempC = "temp_c"
        case ipc
    }
}

struct TelemetrySample: Codable, Sendable, Identifiable, Equatable {
    var id: Int64 { tsMs }

    let type: String
    let tsMs: Int64
    let elapsedS: Double
    let dtS: Double

    let pkgW: Double
    let iaW: Double
    let gtW: Double
    let dramW: Double
    let cumPkgJ: Double

    let freqAllGhz: Double
    let freqEffGhz: Double
    let freqPAvgGhz: Double
    let freqPMaxGhz: Double
    let freqEAvgGhz: Double
    let freqEMaxGhz: Double
    let freqMaxGhz: Double

    let pkgTempC: Double
    let maxCoreTempC: Double
    let pkgThermalHeadroomC: Int

    let utilPct: Double
    let ipc: Double
    let c0ResPct: Double
    let pc2Pct: Double
    let pc3Pct: Double
    let pc6Pct: Double
    let pc7Pct: Double
    let pc8Pct: Double
    let pc10Pct: Double

    let memReadGbs: Double
    let memWriteGbs: Double

    let cores: [CoreSample]

    enum CodingKeys: String, CodingKey {
        case type
        case tsMs = "ts_ms"
        case elapsedS = "elapsed_s"
        case dtS = "dt_s"
        case pkgW = "pkg_w"
        case iaW = "ia_w"
        case gtW = "gt_w"
        case dramW = "dram_w"
        case cumPkgJ = "cum_pkg_j"
        case freqAllGhz = "freq_all_ghz"
        case freqEffGhz = "freq_eff_ghz"
        case freqPAvgGhz = "freq_p_avg_ghz"
        case freqPMaxGhz = "freq_p_max_ghz"
        case freqEAvgGhz = "freq_e_avg_ghz"
        case freqEMaxGhz = "freq_e_max_ghz"
        case freqMaxGhz = "freq_max_ghz"
        case pkgTempC = "pkg_temp_c"
        case maxCoreTempC = "max_core_temp_c"
        case pkgThermalHeadroomC = "pkg_thermal_headroom_c"
        case utilPct = "util_pct"
        case ipc
        case c0ResPct = "c0_res_pct"
        case pc2Pct = "pc2_pct"
        case pc3Pct = "pc3_pct"
        case pc6Pct = "pc6_pct"
        case pc7Pct = "pc7_pct"
        case pc8Pct = "pc8_pct"
        case pc10Pct = "pc10_pct"
        case memReadGbs = "mem_read_gbs"
        case memWriteGbs = "mem_write_gbs"
        case cores
    }
}

struct StreamMessageType: Codable, Sendable {
    let type: String
    let message: String?
}

struct MetricStats: Sendable {
    let current: Double
    let min: Double
    let avg: Double
    let max: Double

    static let empty = MetricStats(current: 0, min: 0, avg: 0, max: 0)
}

enum ConnectionState: Equatable, Sendable {
    case disconnected
    case waitingForHelper
    case connectedLive
    case demoMode
    case error(String)

    var label: String {
        switch self {
        case .disconnected: return L10n.tr("status.disconnected")
        case .waitingForHelper: return L10n.tr("status.waiting_helper")
        case .connectedLive: return L10n.tr("status.connected_live")
        case .demoMode: return L10n.tr("status.demo_mode")
        case .error(let msg): return L10n.fmt("status.error_fmt", msg)
        }
    }

    var isLive: Bool {
        if case .connectedLive = self { return true }
        return false
    }
}

@MainActor
final class TelemetryStore: ObservableObject {
    @Published var hardwareInfo: HardwareInfo?
    @Published var samples: [TelemetrySample] = []
    @Published var latest: TelemetrySample?
    @Published var connectionState: ConnectionState = .disconnected
    @Published var driverLoaded: Bool = false
    @Published var helperRunning: Bool = false
    @Published var isPaused: Bool = false
    @Published var isDemoMode: Bool = false
    @Published var isRecordingCSV: Bool = false
    @Published var recordedRowsCount: Int = 0
    @Published var lastSavedCSVPath: String?
    @Published var lastActionError: String?
    @Published var isAdminActionInFlight: Bool = false
    @Published var samplingIntervalMs: Int = 1000
    @Published var historyCapacity: Int = 120

    private var csvLines: [String] = []
    private var demoTimer: Timer?
    private var demoStep: Int = 0
    private var demoStartTime: Date = Date()
    private var demoCumJoules: Double = 0

    func setHardwareInfo(_ info: HardwareInfo) {
        self.hardwareInfo = info
    }

    func appendSample(_ sample: TelemetrySample) {
        if isRecordingCSV {
            csvLines.append(Self.formatCSVRow(sample))
            recordedRowsCount = max(0, csvLines.count - 1)
        }
        guard !isPaused else { return }
        latest = sample
        samples.append(sample)
        if samples.count > historyCapacity {
            samples.removeFirst(samples.count - historyCapacity)
        }
    }

    func trimHistory(to newCapacity: Int) {
        historyCapacity = newCapacity
        if samples.count > historyCapacity {
            samples.removeFirst(samples.count - historyCapacity)
        }
    }

    func clear() {
        samples.removeAll()
        latest = nil
    }

    func stats(for keyPath: KeyPath<TelemetrySample, Double>) -> MetricStats {
        let valid = samples.map { $0[keyPath: keyPath] }.filter { $0 >= 0 && $0.isFinite }
        guard let last = valid.last else { return .empty }
        let mn = valid.min() ?? last
        let mx = valid.max() ?? last
        let av = valid.reduce(0, +) / Double(valid.count)
        return MetricStats(current: last, min: mn, avg: av, max: mx)
    }

    func toggleRecordingCSV() {
        if isRecordingCSV {
            stopAndSaveCSV()
        } else {
            startRecordingCSV()
        }
    }

    func startRecordingCSV() {
        csvLines = [
            "TimestampMs,Elapsed(s),PackagePower(W),IAPower(W),GTPower(W),DRAMPower(W),AllCoreFreq(GHz),PCoreAvg(GHz),ECoreAvg(GHz),MaxFreq(GHz),PackageTemp(C),MaxCoreTemp(C),Utilization(%),IPC,MemRead(GB/s),MemWrite(GB/s)"
        ]
        recordedRowsCount = 0
        isRecordingCSV = true
    }

    func stopAndSaveCSV() {
        isRecordingCSV = false
        let content = csvLines.joined(separator: "\n") + "\n"
        csvLines.removeAll()

        let formatter = DateFormatter()
        formatter.dateFormat = "yyyyMMdd-HHmmss"
        let defaultName = "PCM-PowerLog-\(formatter.string(from: Date())).csv"

        let panel = NSSavePanel()
        panel.title = L10n.tr("csv.export_title")
        panel.nameFieldStringValue = defaultName
        panel.allowedContentTypes = [.commaSeparatedText]
        panel.canCreateDirectories = true

        if panel.runModal() == .OK, let url = panel.url {
            do {
                try content.write(to: url, atomically: true, encoding: .utf8)
                lastSavedCSVPath = url.path
            } catch {
                lastActionError = L10n.fmt("error.save_csv_fmt", error.localizedDescription)
            }
        }
    }

    private static func formatCSVRow(_ s: TelemetrySample) -> String {
        String(
            format: "%lld,%.3f,%.3f,%.3f,%.3f,%.3f,%.3f,%.3f,%.3f,%.3f,%.2f,%.2f,%.2f,%.3f,%.3f,%.3f",
            s.tsMs, s.elapsedS,
            s.pkgW, s.iaW, s.gtW, s.dramW,
            s.freqAllGhz, s.freqPAvgGhz, s.freqEAvgGhz, s.freqMaxGhz,
            s.pkgTempC, s.maxCoreTempC, s.utilPct, s.ipc,
            s.memReadGbs, s.memWriteGbs
        )
    }

    // Explicit opt-in Demo Mode for previewing UI charts without loaded KEXT
    func startDemoMode() {
        stopDemoMode()
        clear()
        isDemoMode = true
        connectionState = .demoMode
        demoStartTime = Date()
        demoStep = 0
        demoCumJoules = 0

        hardwareInfo = HardwareInfo(
            type: "hello",
            cpuBrand: L10n.tr("demo.cpu_brand"),
            cpuFamily: 6,
            cpuModel: 154,
            isHybrid: true,
            numLogicalCores: 20,
            numPCores: 6,
            numECores: 8,
            nominalGhz: 2.9,
            tjMaxC: 100,
            pl1Watts: 45.0,
            pl2Watts: 95.0,
            hasPkgPower: true,
            hasPp0Power: true,
            hasPp1Power: true,
            hasDramPower: true,
            hasMemBw: true,
            intervalMs: samplingIntervalMs
        )

        emitDemoSample()
        let interval = Double(samplingIntervalMs) / 1000.0
        demoTimer = Timer.scheduledTimer(withTimeInterval: interval, repeats: true) { [weak self] _ in
            Task { @MainActor in
                self?.emitDemoSample()
            }
        }
    }

    func stopDemoMode() {
        demoTimer?.invalidate()
        demoTimer = nil
        if isDemoMode {
            isDemoMode = false
            clear()
            hardwareInfo = nil
            connectionState = .disconnected
        }
    }

    private func emitDemoSample() {
        guard isDemoMode else { return }
        demoStep += 1
        let t = Double(demoStep) * (Double(samplingIntervalMs) / 1000.0)
        let burst = max(0.0, sin(t * 0.45)) * 0.65 + max(0.0, sin(t * 1.3)) * 0.35
        let pkgW = 14.0 + burst * 44.0
        let iaW = pkgW * 0.72
        let gtW = 1.2 + burst * 4.5
        let dramW = 2.1 + burst * 2.8
        let dt = Double(samplingIntervalMs) / 1000.0
        demoCumJoules += pkgW * dt

        let pAvg = 2.4 + burst * 2.2
        let eAvg = 1.8 + burst * 1.5
        let pMax = min(5.0, pAvg + 0.45)
        let eMax = min(3.8, eAvg + 0.25)
        let allAvg = (pAvg * 12.0 + eAvg * 8.0) / 20.0
        let pkgTemp = 48.0 + burst * 36.0
        let util = 12.0 + burst * 68.0
        let ipc = 1.15 + burst * 1.1

        var coreSamples: [CoreSample] = []
        for idx in 0..<20 {
            let isP = idx < 12
            let jitter = sin(t * 1.7 + Double(idx) * 0.6) * 0.25
            let cf = max(0.8, (isP ? pAvg : eAvg) + jitter)
            let cu = max(2.0, min(100.0, util + jitter * 22.0))
            let ct = pkgTemp - 3.0 + (isP ? 2.5 : -2.0) + jitter * 4.0
            coreSamples.append(
                CoreSample(
                    id: idx,
                    coreId: isP ? (idx / 2) : (idx - 6),
                    type: isP ? "P" : "E",
                    freqGhz: cf,
                    utilPct: cu,
                    tempC: ct,
                    ipc: max(0.3, ipc + jitter * 0.3)
                )
            )
        }

        let sample = TelemetrySample(
            type: "sample",
            tsMs: Int64(Date().timeIntervalSince1970 * 1000),
            elapsedS: Date().timeIntervalSince(demoStartTime),
            dtS: dt,
            pkgW: pkgW,
            iaW: iaW,
            gtW: gtW,
            dramW: dramW,
            cumPkgJ: demoCumJoules,
            freqAllGhz: allAvg,
            freqEffGhz: allAvg * (util / 100.0),
            freqPAvgGhz: pAvg,
            freqPMaxGhz: pMax,
            freqEAvgGhz: eAvg,
            freqEMaxGhz: eMax,
            freqMaxGhz: max(pMax, eMax),
            pkgTempC: pkgTemp,
            maxCoreTempC: pkgTemp + 3.5,
            pkgThermalHeadroomC: Int(100.0 - pkgTemp),
            utilPct: util,
            ipc: ipc,
            c0ResPct: util,
            pc2Pct: max(0, 45.0 - burst * 30.0),
            pc3Pct: max(0, 18.0 - burst * 15.0),
            pc6Pct: max(0, 20.0 - burst * 18.0),
            pc7Pct: 0.0,
            pc8Pct: max(0, 8.0 - burst * 8.0),
            pc10Pct: 0.0,
            memReadGbs: 6.2 + burst * 18.4,
            memWriteGbs: 3.1 + burst * 10.2,
            cores: coreSamples
        )
        appendSample(sample)
    }
}
