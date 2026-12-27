import AppKit
import Foundation
import UniformTypeIdentifiers

enum PMUPreset: String, CaseIterable, Identifiable, Sendable {
    case `default` = "default"
    case branch = "branch"
    case cacheTlb = "cache_tlb"
    case memoryRetired = "memory_retired"

    var id: String { rawValue }

    var localizedName: String {
        switch self {
        case .default: return L10n.tr("pmu.preset.default")
        case .branch: return L10n.tr("pmu.preset.branch")
        case .cacheTlb: return L10n.tr("pmu.preset.cache_tlb")
        case .memoryRetired: return L10n.tr("pmu.preset.memory_retired")
        }
    }

    var localizedDesc: String {
        switch self {
        case .default: return L10n.tr("pmu.preset.default.desc")
        case .branch: return L10n.tr("pmu.preset.branch.desc")
        case .cacheTlb: return L10n.tr("pmu.preset.cache_tlb.desc")
        case .memoryRetired: return L10n.tr("pmu.preset.memory_retired.desc")
        }
    }

    var demoEventNames: [String] {
        switch self {
        case .default: return []
        case .branch:
            return [
                "BR_INST_RETIRED.ALL_BRANCHES",
                "BR_MISP_RETIRED.ALL_BRANCHES",
                "BR_INST_RETIRED.COND",
                "BR_MISP_RETIRED.COND"
            ]
        case .cacheTlb:
            return [
                "MEM_LOAD_RETIRED.L1_HIT",
                "MEM_LOAD_RETIRED.L1_MISS",
                "DTLB_LOAD_MISSES.WALK",
                "ITLB_MISSES.WALK"
            ]
        case .memoryRetired:
            return [
                "MEM_LOAD_RETIRED.L1_HIT",
                "MEM_LOAD_RETIRED.L2_HIT",
                "MEM_LOAD_RETIRED.L3_HIT",
                "MEM_LOAD_RETIRED.L3_MISS"
            ]
        }
    }
}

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
    let pl1TauS: Double
    let pl2TauS: Double
    let plLocked: Bool
    let tdpWatts: Double
    let minPowerWatts: Double
    let maxPowerWatts: Double
    let hasPkgPower: Bool
    let hasPp0Power: Bool
    let hasPp1Power: Bool
    let hasDramPower: Bool
    let hasPsys: Bool
    let hasMemBw: Bool
    let hasTmaL1: Bool
    let hasTmaL2: Bool
    let hasVoltage: Bool
    let hwpEnabled: Bool
    let hwpHighest: Int
    let hwpGuaranteed: Int
    let hwpEfficient: Int
    let hwpLowest: Int
    let turboRatios: [Int]
    let pmuPreset: String
    let customEventNames: [String]
    let intervalMs: Int
    let httpPort: Int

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
        case pl1TauS = "pl1_tau_s"
        case pl2TauS = "pl2_tau_s"
        case plLocked = "pl_locked"
        case tdpWatts = "tdp_watts"
        case minPowerWatts = "min_power_watts"
        case maxPowerWatts = "max_power_watts"
        case hasPkgPower = "has_pkg_power"
        case hasPp0Power = "has_pp0_power"
        case hasPp1Power = "has_pp1_power"
        case hasDramPower = "has_dram_power"
        case hasPsys = "has_psys"
        case hasMemBw = "has_mem_bw"
        case hasTmaL1 = "has_tma_l1"
        case hasTmaL2 = "has_tma_l2"
        case hasVoltage = "has_voltage"
        case hwpEnabled = "hwp_enabled"
        case hwpHighest = "hwp_highest"
        case hwpGuaranteed = "hwp_guaranteed"
        case hwpEfficient = "hwp_efficient"
        case hwpLowest = "hwp_lowest"
        case turboRatios = "turbo_ratios"
        case pmuPreset = "pmu_preset"
        case customEventNames = "custom_event_names"
        case intervalMs = "interval_ms"
        case httpPort = "http_port"
    }

    init(
        type: String,
        cpuBrand: String,
        cpuFamily: Int,
        cpuModel: Int,
        isHybrid: Bool,
        numLogicalCores: Int,
        numPCores: Int,
        numECores: Int,
        nominalGhz: Double,
        tjMaxC: Int,
        pl1Watts: Double,
        pl2Watts: Double,
        pl1TauS: Double = -1,
        pl2TauS: Double = -1,
        plLocked: Bool = false,
        tdpWatts: Double = -1,
        minPowerWatts: Double = -1,
        maxPowerWatts: Double = -1,
        hasPkgPower: Bool,
        hasPp0Power: Bool,
        hasPp1Power: Bool,
        hasDramPower: Bool,
        hasPsys: Bool = false,
        hasMemBw: Bool,
        hasTmaL1: Bool = false,
        hasTmaL2: Bool = false,
        hasVoltage: Bool = false,
        hwpEnabled: Bool = false,
        hwpHighest: Int = -1,
        hwpGuaranteed: Int = -1,
        hwpEfficient: Int = -1,
        hwpLowest: Int = -1,
        turboRatios: [Int] = [],
        pmuPreset: String = "default",
        customEventNames: [String] = [],
        intervalMs: Int,
        httpPort: Int = 0
    ) {
        self.type = type
        self.cpuBrand = cpuBrand
        self.cpuFamily = cpuFamily
        self.cpuModel = cpuModel
        self.isHybrid = isHybrid
        self.numLogicalCores = numLogicalCores
        self.numPCores = numPCores
        self.numECores = numECores
        self.nominalGhz = nominalGhz
        self.tjMaxC = tjMaxC
        self.pl1Watts = pl1Watts
        self.pl2Watts = pl2Watts
        self.pl1TauS = pl1TauS
        self.pl2TauS = pl2TauS
        self.plLocked = plLocked
        self.tdpWatts = tdpWatts
        self.minPowerWatts = minPowerWatts
        self.maxPowerWatts = maxPowerWatts
        self.hasPkgPower = hasPkgPower
        self.hasPp0Power = hasPp0Power
        self.hasPp1Power = hasPp1Power
        self.hasDramPower = hasDramPower
        self.hasPsys = hasPsys
        self.hasMemBw = hasMemBw
        self.hasTmaL1 = hasTmaL1
        self.hasTmaL2 = hasTmaL2
        self.hasVoltage = hasVoltage
        self.hwpEnabled = hwpEnabled
        self.hwpHighest = hwpHighest
        self.hwpGuaranteed = hwpGuaranteed
        self.hwpEfficient = hwpEfficient
        self.hwpLowest = hwpLowest
        self.turboRatios = turboRatios
        self.pmuPreset = pmuPreset
        self.customEventNames = customEventNames
        self.intervalMs = intervalMs
        self.httpPort = httpPort
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        type = try c.decode(String.self, forKey: .type)
        cpuBrand = try c.decodeIfPresent(String.self, forKey: .cpuBrand) ?? "Intel Processor"
        cpuFamily = try c.decodeIfPresent(Int.self, forKey: .cpuFamily) ?? 6
        cpuModel = try c.decodeIfPresent(Int.self, forKey: .cpuModel) ?? 0
        isHybrid = try c.decodeIfPresent(Bool.self, forKey: .isHybrid) ?? false
        numLogicalCores = try c.decodeIfPresent(Int.self, forKey: .numLogicalCores) ?? 0
        numPCores = try c.decodeIfPresent(Int.self, forKey: .numPCores) ?? 0
        numECores = try c.decodeIfPresent(Int.self, forKey: .numECores) ?? 0
        nominalGhz = try c.decodeIfPresent(Double.self, forKey: .nominalGhz) ?? 0
        tjMaxC = try c.decodeIfPresent(Int.self, forKey: .tjMaxC) ?? 100
        pl1Watts = try c.decodeIfPresent(Double.self, forKey: .pl1Watts) ?? -1
        pl2Watts = try c.decodeIfPresent(Double.self, forKey: .pl2Watts) ?? -1
        pl1TauS = try c.decodeIfPresent(Double.self, forKey: .pl1TauS) ?? -1
        pl2TauS = try c.decodeIfPresent(Double.self, forKey: .pl2TauS) ?? -1
        plLocked = try c.decodeIfPresent(Bool.self, forKey: .plLocked) ?? false
        tdpWatts = try c.decodeIfPresent(Double.self, forKey: .tdpWatts) ?? -1
        minPowerWatts = try c.decodeIfPresent(Double.self, forKey: .minPowerWatts) ?? -1
        maxPowerWatts = try c.decodeIfPresent(Double.self, forKey: .maxPowerWatts) ?? -1
        hasPkgPower = try c.decodeIfPresent(Bool.self, forKey: .hasPkgPower) ?? false
        hasPp0Power = try c.decodeIfPresent(Bool.self, forKey: .hasPp0Power) ?? false
        hasPp1Power = try c.decodeIfPresent(Bool.self, forKey: .hasPp1Power) ?? false
        hasDramPower = try c.decodeIfPresent(Bool.self, forKey: .hasDramPower) ?? false
        hasPsys = try c.decodeIfPresent(Bool.self, forKey: .hasPsys) ?? false
        hasMemBw = try c.decodeIfPresent(Bool.self, forKey: .hasMemBw) ?? false
        hasTmaL1 = try c.decodeIfPresent(Bool.self, forKey: .hasTmaL1) ?? false
        hasTmaL2 = try c.decodeIfPresent(Bool.self, forKey: .hasTmaL2) ?? false
        hasVoltage = try c.decodeIfPresent(Bool.self, forKey: .hasVoltage) ?? false
        hwpEnabled = try c.decodeIfPresent(Bool.self, forKey: .hwpEnabled) ?? false
        hwpHighest = try c.decodeIfPresent(Int.self, forKey: .hwpHighest) ?? -1
        hwpGuaranteed = try c.decodeIfPresent(Int.self, forKey: .hwpGuaranteed) ?? -1
        hwpEfficient = try c.decodeIfPresent(Int.self, forKey: .hwpEfficient) ?? -1
        hwpLowest = try c.decodeIfPresent(Int.self, forKey: .hwpLowest) ?? -1
        turboRatios = try c.decodeIfPresent([Int].self, forKey: .turboRatios) ?? []
        pmuPreset = try c.decodeIfPresent(String.self, forKey: .pmuPreset) ?? "default"
        customEventNames = try c.decodeIfPresent([String].self, forKey: .customEventNames) ?? []
        intervalMs = try c.decodeIfPresent(Int.self, forKey: .intervalMs) ?? 1000
        httpPort = try c.decodeIfPresent(Int.self, forKey: .httpPort) ?? 0
    }
}

struct SocketSample: Codable, Sendable, Equatable, Identifiable {
    let id: Int
    let pkgW: Double
    let pkgTempC: Double
    let freqGhz: Double
    let memReadGbs: Double
    let memWriteGbs: Double

    enum CodingKeys: String, CodingKey {
        case id
        case pkgW = "pkg_w"
        case pkgTempC = "pkg_temp_c"
        case freqGhz = "freq_ghz"
        case memReadGbs = "mem_read_gbs"
        case memWriteGbs = "mem_write_gbs"
    }
}

struct CoreSample: Codable, Sendable, Identifiable, Equatable {
    let id: Int
    let coreId: Int
    let socketId: Int
    let type: String
    let freqGhz: Double
    let utilPct: Double
    let tempC: Double
    let ipc: Double
    let gips: Double
    let vcoreV: Double
    let l2HitPct: Double
    let l3HitPct: Double
    let cc1Pct: Double
    let cc3Pct: Double
    let cc6Pct: Double
    let cc7Pct: Double
    let tmaRetiringPct: Double
    let tmaFrontendPct: Double
    let tmaBackendPct: Double
    let tmaBadSpecPct: Double

    enum CodingKeys: String, CodingKey {
        case id
        case coreId = "core_id"
        case socketId = "socket"
        case type
        case freqGhz = "freq_ghz"
        case utilPct = "util_pct"
        case tempC = "temp_c"
        case ipc
        case gips
        case vcoreV = "vcore_v"
        case l2HitPct = "l2_hit_pct"
        case l3HitPct = "l3_hit_pct"
        case cc1Pct = "cc1_pct"
        case cc3Pct = "cc3_pct"
        case cc6Pct = "cc6_pct"
        case cc7Pct = "cc7_pct"
        case tmaRetiringPct = "tma_retiring_pct"
        case tmaFrontendPct = "tma_frontend_pct"
        case tmaBackendPct = "tma_backend_pct"
        case tmaBadSpecPct = "tma_bad_spec_pct"
    }

    init(
        id: Int,
        coreId: Int,
        socketId: Int = 0,
        type: String,
        freqGhz: Double,
        utilPct: Double,
        tempC: Double,
        ipc: Double,
        gips: Double = 0,
        vcoreV: Double = -1,
        l2HitPct: Double = -1,
        l3HitPct: Double = -1,
        cc1Pct: Double = -1,
        cc3Pct: Double = -1,
        cc6Pct: Double = -1,
        cc7Pct: Double = -1,
        tmaRetiringPct: Double = -1,
        tmaFrontendPct: Double = -1,
        tmaBackendPct: Double = -1,
        tmaBadSpecPct: Double = -1
    ) {
        self.id = id
        self.coreId = coreId
        self.socketId = socketId
        self.type = type
        self.freqGhz = freqGhz
        self.utilPct = utilPct
        self.tempC = tempC
        self.ipc = ipc
        self.gips = gips
        self.vcoreV = vcoreV
        self.l2HitPct = l2HitPct
        self.l3HitPct = l3HitPct
        self.cc1Pct = cc1Pct
        self.cc3Pct = cc3Pct
        self.cc6Pct = cc6Pct
        self.cc7Pct = cc7Pct
        self.tmaRetiringPct = tmaRetiringPct
        self.tmaFrontendPct = tmaFrontendPct
        self.tmaBackendPct = tmaBackendPct
        self.tmaBadSpecPct = tmaBadSpecPct
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decode(Int.self, forKey: .id)
        coreId = try c.decodeIfPresent(Int.self, forKey: .coreId) ?? id
        socketId = try c.decodeIfPresent(Int.self, forKey: .socketId) ?? 0
        type = try c.decodeIfPresent(String.self, forKey: .type) ?? "C"
        freqGhz = try c.decodeIfPresent(Double.self, forKey: .freqGhz) ?? 0
        utilPct = try c.decodeIfPresent(Double.self, forKey: .utilPct) ?? 0
        tempC = try c.decodeIfPresent(Double.self, forKey: .tempC) ?? 0
        ipc = try c.decodeIfPresent(Double.self, forKey: .ipc) ?? 0
        gips = try c.decodeIfPresent(Double.self, forKey: .gips) ?? 0
        vcoreV = try c.decodeIfPresent(Double.self, forKey: .vcoreV) ?? -1
        l2HitPct = try c.decodeIfPresent(Double.self, forKey: .l2HitPct) ?? -1
        l3HitPct = try c.decodeIfPresent(Double.self, forKey: .l3HitPct) ?? -1
        cc1Pct = try c.decodeIfPresent(Double.self, forKey: .cc1Pct) ?? -1
        cc3Pct = try c.decodeIfPresent(Double.self, forKey: .cc3Pct) ?? -1
        cc6Pct = try c.decodeIfPresent(Double.self, forKey: .cc6Pct) ?? -1
        cc7Pct = try c.decodeIfPresent(Double.self, forKey: .cc7Pct) ?? -1
        tmaRetiringPct = try c.decodeIfPresent(Double.self, forKey: .tmaRetiringPct) ?? -1
        tmaFrontendPct = try c.decodeIfPresent(Double.self, forKey: .tmaFrontendPct) ?? -1
        tmaBackendPct = try c.decodeIfPresent(Double.self, forKey: .tmaBackendPct) ?? -1
        tmaBadSpecPct = try c.decodeIfPresent(Double.self, forKey: .tmaBadSpecPct) ?? -1
    }
}

struct TelemetrySample: Codable, Sendable, Identifiable, Equatable {
    var id: Int64 { tsMs }

    let type: String
    let tsMs: Int64
    let elapsedS: Double
    let dtS: Double

    var pkgW: Double
    let iaW: Double
    let gtW: Double
    let dramW: Double
    let psysW: Double
    let cumPkgJ: Double

    var freqAllGhz: Double
    let freqEffGhz: Double
    let freqPAvgGhz: Double
    let freqPMaxGhz: Double
    let freqEAvgGhz: Double
    let freqEMaxGhz: Double
    let freqMaxGhz: Double
    let uncoreGhz: Double
    let uncoreV: Double
    let uncoreThrottleMs: Double

    let vcoreV: Double
    let perfRatio: Double

    let hwpReqMin: Int
    let hwpReqMax: Int
    let hwpReqDesired: Int
    let hwpEpp: Int

    var pkgTempC: Double
    let maxCoreTempC: Double
    let pkgThermalHeadroomC: Int

    let utilPct: Double
    let ipc: Double
    let coreIpc: Double
    let gips: Double
    let c0ResPct: Double
    let cc1Pct: Double
    let cc3Pct: Double
    let cc6Pct: Double
    let cc7Pct: Double
    let pc2Pct: Double
    let pc3Pct: Double
    let pc6Pct: Double
    let pc7Pct: Double
    let pc8Pct: Double
    let pc10Pct: Double

    let l2HitPct: Double
    let l3HitPct: Double
    let l2MissesK: Double
    let l3MissesK: Double

    let tmaRetiringPct: Double
    let tmaFrontendPct: Double
    let tmaBackendPct: Double
    let tmaBadSpecPct: Double
    let tmaMemBoundPct: Double
    let tmaCoreBoundPct: Double
    let tmaFetchLatPct: Double
    let tmaFetchBwPct: Double
    let tmaBranchMispPct: Double
    let tmaMachClearsPct: Double
    let tmaHeavyOpsPct: Double
    let tmaLightOpsPct: Double

    let customEventsK: [Double]

    let smiCount: UInt64
    let cumSmiCount: UInt64

    var memReadGbs: Double
    var memWriteGbs: Double
    let memIaGbs: Double
    let memGtGbs: Double
    let memIoGbs: Double

    let throttleThermal: Bool
    let throttleProchot: Bool
    let throttlePower: Bool
    let throttleCurrent: Bool
    let throttleVrThermal: Bool
    let throttleLogThermal: Bool
    let throttleLogProchot: Bool
    let throttleLogPower: Bool
    let throttleLogCurrent: Bool
    let throttleLogVrThermal: Bool
    let throttleRawHex: String

    let cores: [CoreSample]
    let sockets: [SocketSample]

    enum CodingKeys: String, CodingKey {
        case type
        case tsMs = "ts_ms"
        case elapsedS = "elapsed_s"
        case dtS = "dt_s"
        case pkgW = "pkg_w"
        case iaW = "ia_w"
        case gtW = "gt_w"
        case dramW = "dram_w"
        case psysW = "psys_w"
        case cumPkgJ = "cum_pkg_j"
        case freqAllGhz = "freq_all_ghz"
        case freqEffGhz = "freq_eff_ghz"
        case freqPAvgGhz = "freq_p_avg_ghz"
        case freqPMaxGhz = "freq_p_max_ghz"
        case freqEAvgGhz = "freq_e_avg_ghz"
        case freqEMaxGhz = "freq_e_max_ghz"
        case freqMaxGhz = "freq_max_ghz"
        case uncoreGhz = "uncore_ghz"
        case uncoreV = "uncore_v"
        case uncoreThrottleMs = "uncore_throttle_ms"
        case vcoreV = "vcore_v"
        case perfRatio = "perf_ratio"
        case hwpReqMin = "hwp_req_min"
        case hwpReqMax = "hwp_req_max"
        case hwpReqDesired = "hwp_req_desired"
        case hwpEpp = "hwp_epp"
        case pkgTempC = "pkg_temp_c"
        case maxCoreTempC = "max_core_temp_c"
        case pkgThermalHeadroomC = "pkg_thermal_headroom_c"
        case utilPct = "util_pct"
        case ipc
        case coreIpc = "core_ipc"
        case gips
        case c0ResPct = "c0_res_pct"
        case cc1Pct = "cc1_pct"
        case cc3Pct = "cc3_pct"
        case cc6Pct = "cc6_pct"
        case cc7Pct = "cc7_pct"
        case pc2Pct = "pc2_pct"
        case pc3Pct = "pc3_pct"
        case pc6Pct = "pc6_pct"
        case pc7Pct = "pc7_pct"
        case pc8Pct = "pc8_pct"
        case pc10Pct = "pc10_pct"
        case l2HitPct = "l2_hit_pct"
        case l3HitPct = "l3_hit_pct"
        case l2MissesK = "l2_misses_k"
        case l3MissesK = "l3_misses_k"
        case tmaRetiringPct = "tma_retiring_pct"
        case tmaFrontendPct = "tma_frontend_pct"
        case tmaBackendPct = "tma_backend_pct"
        case tmaBadSpecPct = "tma_bad_spec_pct"
        case tmaMemBoundPct = "tma_mem_bound_pct"
        case tmaCoreBoundPct = "tma_core_bound_pct"
        case tmaFetchLatPct = "tma_fetch_lat_pct"
        case tmaFetchBwPct = "tma_fetch_bw_pct"
        case tmaBranchMispPct = "tma_branch_misp_pct"
        case tmaMachClearsPct = "tma_mach_clears_pct"
        case tmaHeavyOpsPct = "tma_heavy_ops_pct"
        case tmaLightOpsPct = "tma_light_ops_pct"
        case customEventsK = "custom_events_k"
        case smiCount = "smi_count"
        case cumSmiCount = "cum_smi_count"
        case memReadGbs = "mem_read_gbs"
        case memWriteGbs = "mem_write_gbs"
        case memIaGbs = "mem_ia_gbs"
        case memGtGbs = "mem_gt_gbs"
        case memIoGbs = "mem_io_gbs"
        case throttleThermal = "throttle_thermal"
        case throttleProchot = "throttle_prochot"
        case throttlePower = "throttle_power"
        case throttleCurrent = "throttle_current"
        case throttleVrThermal = "throttle_vr_thermal"
        case throttleLogThermal = "throttle_log_thermal"
        case throttleLogProchot = "throttle_log_prochot"
        case throttleLogPower = "throttle_log_power"
        case throttleLogCurrent = "throttle_log_current"
        case throttleLogVrThermal = "throttle_log_vr_thermal"
        case throttleRawHex = "throttle_raw_hex"
        case cores
        case sockets
    }

    init(
        type: String,
        tsMs: Int64,
        elapsedS: Double,
        dtS: Double,
        pkgW: Double,
        iaW: Double,
        gtW: Double,
        dramW: Double,
        psysW: Double = -1,
        cumPkgJ: Double,
        freqAllGhz: Double,
        freqEffGhz: Double,
        freqPAvgGhz: Double,
        freqPMaxGhz: Double,
        freqEAvgGhz: Double,
        freqEMaxGhz: Double,
        freqMaxGhz: Double,
        uncoreGhz: Double = -1,
        uncoreV: Double = -1,
        uncoreThrottleMs: Double = -1,
        vcoreV: Double = -1,
        perfRatio: Double = -1,
        hwpReqMin: Int = -1,
        hwpReqMax: Int = -1,
        hwpReqDesired: Int = -1,
        hwpEpp: Int = -1,
        pkgTempC: Double,
        maxCoreTempC: Double,
        pkgThermalHeadroomC: Int,
        utilPct: Double,
        ipc: Double,
        coreIpc: Double = -1,
        gips: Double = 0,
        c0ResPct: Double,
        cc1Pct: Double = -1,
        cc3Pct: Double = -1,
        cc6Pct: Double = -1,
        cc7Pct: Double = -1,
        pc2Pct: Double,
        pc3Pct: Double,
        pc6Pct: Double,
        pc7Pct: Double,
        pc8Pct: Double,
        pc10Pct: Double,
        l2HitPct: Double = -1,
        l3HitPct: Double = -1,
        l2MissesK: Double = -1,
        l3MissesK: Double = -1,
        tmaRetiringPct: Double = -1,
        tmaFrontendPct: Double = -1,
        tmaBackendPct: Double = -1,
        tmaBadSpecPct: Double = -1,
        tmaMemBoundPct: Double = -1,
        tmaCoreBoundPct: Double = -1,
        tmaFetchLatPct: Double = -1,
        tmaFetchBwPct: Double = -1,
        tmaBranchMispPct: Double = -1,
        tmaMachClearsPct: Double = -1,
        tmaHeavyOpsPct: Double = -1,
        tmaLightOpsPct: Double = -1,
        customEventsK: [Double] = [],
        smiCount: UInt64 = 0,
        cumSmiCount: UInt64 = 0,
        memReadGbs: Double,
        memWriteGbs: Double,
        memIaGbs: Double = -1,
        memGtGbs: Double = -1,
        memIoGbs: Double = -1,
        throttleThermal: Bool = false,
        throttleProchot: Bool = false,
        throttlePower: Bool = false,
        throttleCurrent: Bool = false,
        throttleVrThermal: Bool = false,
        throttleLogThermal: Bool = false,
        throttleLogProchot: Bool = false,
        throttleLogPower: Bool = false,
        throttleLogCurrent: Bool = false,
        throttleLogVrThermal: Bool = false,
        throttleRawHex: String = "0x00000000",
        cores: [CoreSample],
        sockets: [SocketSample] = []
    ) {
        self.type = type
        self.tsMs = tsMs
        self.elapsedS = elapsedS
        self.dtS = dtS
        self.pkgW = pkgW
        self.iaW = iaW
        self.gtW = gtW
        self.dramW = dramW
        self.psysW = psysW
        self.cumPkgJ = cumPkgJ
        self.freqAllGhz = freqAllGhz
        self.freqEffGhz = freqEffGhz
        self.freqPAvgGhz = freqPAvgGhz
        self.freqPMaxGhz = freqPMaxGhz
        self.freqEAvgGhz = freqEAvgGhz
        self.freqEMaxGhz = freqEMaxGhz
        self.freqMaxGhz = freqMaxGhz
        self.uncoreGhz = uncoreGhz
        self.uncoreV = uncoreV
        self.uncoreThrottleMs = uncoreThrottleMs
        self.vcoreV = vcoreV
        self.perfRatio = perfRatio
        self.hwpReqMin = hwpReqMin
        self.hwpReqMax = hwpReqMax
        self.hwpReqDesired = hwpReqDesired
        self.hwpEpp = hwpEpp
        self.pkgTempC = pkgTempC
        self.maxCoreTempC = maxCoreTempC
        self.pkgThermalHeadroomC = pkgThermalHeadroomC
        self.utilPct = utilPct
        self.ipc = ipc
        self.coreIpc = coreIpc
        self.gips = gips
        self.c0ResPct = c0ResPct
        self.cc1Pct = cc1Pct
        self.cc3Pct = cc3Pct
        self.cc6Pct = cc6Pct
        self.cc7Pct = cc7Pct
        self.pc2Pct = pc2Pct
        self.pc3Pct = pc3Pct
        self.pc6Pct = pc6Pct
        self.pc7Pct = pc7Pct
        self.pc8Pct = pc8Pct
        self.pc10Pct = pc10Pct
        self.l2HitPct = l2HitPct
        self.l3HitPct = l3HitPct
        self.l2MissesK = l2MissesK
        self.l3MissesK = l3MissesK
        self.tmaRetiringPct = tmaRetiringPct
        self.tmaFrontendPct = tmaFrontendPct
        self.tmaBackendPct = tmaBackendPct
        self.tmaBadSpecPct = tmaBadSpecPct
        self.tmaMemBoundPct = tmaMemBoundPct
        self.tmaCoreBoundPct = tmaCoreBoundPct
        self.tmaFetchLatPct = tmaFetchLatPct
        self.tmaFetchBwPct = tmaFetchBwPct
        self.tmaBranchMispPct = tmaBranchMispPct
        self.tmaMachClearsPct = tmaMachClearsPct
        self.tmaHeavyOpsPct = tmaHeavyOpsPct
        self.tmaLightOpsPct = tmaLightOpsPct
        self.customEventsK = customEventsK
        self.smiCount = smiCount
        self.cumSmiCount = cumSmiCount
        self.memReadGbs = memReadGbs
        self.memWriteGbs = memWriteGbs
        self.memIaGbs = memIaGbs
        self.memGtGbs = memGtGbs
        self.memIoGbs = memIoGbs
        self.throttleThermal = throttleThermal
        self.throttleProchot = throttleProchot
        self.throttlePower = throttlePower
        self.throttleCurrent = throttleCurrent
        self.throttleVrThermal = throttleVrThermal
        self.throttleLogThermal = throttleLogThermal
        self.throttleLogProchot = throttleLogProchot
        self.throttleLogPower = throttleLogPower
        self.throttleLogCurrent = throttleLogCurrent
        self.throttleLogVrThermal = throttleLogVrThermal
        self.throttleRawHex = throttleRawHex
        self.cores = cores
        self.sockets = sockets
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        type = try c.decode(String.self, forKey: .type)
        tsMs = try c.decode(Int64.self, forKey: .tsMs)
        elapsedS = try c.decodeIfPresent(Double.self, forKey: .elapsedS) ?? 0
        dtS = try c.decodeIfPresent(Double.self, forKey: .dtS) ?? 1
        pkgW = try c.decodeIfPresent(Double.self, forKey: .pkgW) ?? -1
        iaW = try c.decodeIfPresent(Double.self, forKey: .iaW) ?? -1
        gtW = try c.decodeIfPresent(Double.self, forKey: .gtW) ?? -1
        dramW = try c.decodeIfPresent(Double.self, forKey: .dramW) ?? -1
        psysW = try c.decodeIfPresent(Double.self, forKey: .psysW) ?? -1
        cumPkgJ = try c.decodeIfPresent(Double.self, forKey: .cumPkgJ) ?? 0
        freqAllGhz = try c.decodeIfPresent(Double.self, forKey: .freqAllGhz) ?? 0
        freqEffGhz = try c.decodeIfPresent(Double.self, forKey: .freqEffGhz) ?? 0
        freqPAvgGhz = try c.decodeIfPresent(Double.self, forKey: .freqPAvgGhz) ?? -1
        freqPMaxGhz = try c.decodeIfPresent(Double.self, forKey: .freqPMaxGhz) ?? -1
        freqEAvgGhz = try c.decodeIfPresent(Double.self, forKey: .freqEAvgGhz) ?? -1
        freqEMaxGhz = try c.decodeIfPresent(Double.self, forKey: .freqEMaxGhz) ?? -1
        freqMaxGhz = try c.decodeIfPresent(Double.self, forKey: .freqMaxGhz) ?? 0
        uncoreGhz = try c.decodeIfPresent(Double.self, forKey: .uncoreGhz) ?? -1
        uncoreV = try c.decodeIfPresent(Double.self, forKey: .uncoreV) ?? -1
        uncoreThrottleMs = try c.decodeIfPresent(Double.self, forKey: .uncoreThrottleMs) ?? -1
        vcoreV = try c.decodeIfPresent(Double.self, forKey: .vcoreV) ?? -1
        perfRatio = try c.decodeIfPresent(Double.self, forKey: .perfRatio) ?? -1
        hwpReqMin = try c.decodeIfPresent(Int.self, forKey: .hwpReqMin) ?? -1
        hwpReqMax = try c.decodeIfPresent(Int.self, forKey: .hwpReqMax) ?? -1
        hwpReqDesired = try c.decodeIfPresent(Int.self, forKey: .hwpReqDesired) ?? -1
        hwpEpp = try c.decodeIfPresent(Int.self, forKey: .hwpEpp) ?? -1
        pkgTempC = try c.decodeIfPresent(Double.self, forKey: .pkgTempC) ?? 0
        maxCoreTempC = try c.decodeIfPresent(Double.self, forKey: .maxCoreTempC) ?? 0
        pkgThermalHeadroomC = try c.decodeIfPresent(Int.self, forKey: .pkgThermalHeadroomC) ?? 0
        utilPct = try c.decodeIfPresent(Double.self, forKey: .utilPct) ?? 0
        ipc = try c.decodeIfPresent(Double.self, forKey: .ipc) ?? 0
        coreIpc = try c.decodeIfPresent(Double.self, forKey: .coreIpc) ?? -1
        gips = try c.decodeIfPresent(Double.self, forKey: .gips) ?? 0
        c0ResPct = try c.decodeIfPresent(Double.self, forKey: .c0ResPct) ?? 0
        cc1Pct = try c.decodeIfPresent(Double.self, forKey: .cc1Pct) ?? -1
        cc3Pct = try c.decodeIfPresent(Double.self, forKey: .cc3Pct) ?? -1
        cc6Pct = try c.decodeIfPresent(Double.self, forKey: .cc6Pct) ?? -1
        cc7Pct = try c.decodeIfPresent(Double.self, forKey: .cc7Pct) ?? -1
        pc2Pct = try c.decodeIfPresent(Double.self, forKey: .pc2Pct) ?? -1
        pc3Pct = try c.decodeIfPresent(Double.self, forKey: .pc3Pct) ?? -1
        pc6Pct = try c.decodeIfPresent(Double.self, forKey: .pc6Pct) ?? -1
        pc7Pct = try c.decodeIfPresent(Double.self, forKey: .pc7Pct) ?? -1
        pc8Pct = try c.decodeIfPresent(Double.self, forKey: .pc8Pct) ?? -1
        pc10Pct = try c.decodeIfPresent(Double.self, forKey: .pc10Pct) ?? -1
        l2HitPct = try c.decodeIfPresent(Double.self, forKey: .l2HitPct) ?? -1
        l3HitPct = try c.decodeIfPresent(Double.self, forKey: .l3HitPct) ?? -1
        l2MissesK = try c.decodeIfPresent(Double.self, forKey: .l2MissesK) ?? -1
        l3MissesK = try c.decodeIfPresent(Double.self, forKey: .l3MissesK) ?? -1
        tmaRetiringPct = try c.decodeIfPresent(Double.self, forKey: .tmaRetiringPct) ?? -1
        tmaFrontendPct = try c.decodeIfPresent(Double.self, forKey: .tmaFrontendPct) ?? -1
        tmaBackendPct = try c.decodeIfPresent(Double.self, forKey: .tmaBackendPct) ?? -1
        tmaBadSpecPct = try c.decodeIfPresent(Double.self, forKey: .tmaBadSpecPct) ?? -1
        tmaMemBoundPct = try c.decodeIfPresent(Double.self, forKey: .tmaMemBoundPct) ?? -1
        tmaCoreBoundPct = try c.decodeIfPresent(Double.self, forKey: .tmaCoreBoundPct) ?? -1
        tmaFetchLatPct = try c.decodeIfPresent(Double.self, forKey: .tmaFetchLatPct) ?? -1
        tmaFetchBwPct = try c.decodeIfPresent(Double.self, forKey: .tmaFetchBwPct) ?? -1
        tmaBranchMispPct = try c.decodeIfPresent(Double.self, forKey: .tmaBranchMispPct) ?? -1
        tmaMachClearsPct = try c.decodeIfPresent(Double.self, forKey: .tmaMachClearsPct) ?? -1
        tmaHeavyOpsPct = try c.decodeIfPresent(Double.self, forKey: .tmaHeavyOpsPct) ?? -1
        tmaLightOpsPct = try c.decodeIfPresent(Double.self, forKey: .tmaLightOpsPct) ?? -1
        customEventsK = try c.decodeIfPresent([Double].self, forKey: .customEventsK) ?? []
        smiCount = try c.decodeIfPresent(UInt64.self, forKey: .smiCount) ?? 0
        cumSmiCount = try c.decodeIfPresent(UInt64.self, forKey: .cumSmiCount) ?? 0
        memReadGbs = try c.decodeIfPresent(Double.self, forKey: .memReadGbs) ?? -1
        memWriteGbs = try c.decodeIfPresent(Double.self, forKey: .memWriteGbs) ?? -1
        memIaGbs = try c.decodeIfPresent(Double.self, forKey: .memIaGbs) ?? -1
        memGtGbs = try c.decodeIfPresent(Double.self, forKey: .memGtGbs) ?? -1
        memIoGbs = try c.decodeIfPresent(Double.self, forKey: .memIoGbs) ?? -1
        sockets = try c.decodeIfPresent([SocketSample].self, forKey: .sockets) ?? []
        throttleThermal = try c.decodeIfPresent(Bool.self, forKey: .throttleThermal) ?? false
        throttleProchot = try c.decodeIfPresent(Bool.self, forKey: .throttleProchot) ?? false
        throttlePower = try c.decodeIfPresent(Bool.self, forKey: .throttlePower) ?? false
        throttleCurrent = try c.decodeIfPresent(Bool.self, forKey: .throttleCurrent) ?? false
        throttleVrThermal = try c.decodeIfPresent(Bool.self, forKey: .throttleVrThermal) ?? false
        throttleLogThermal = try c.decodeIfPresent(Bool.self, forKey: .throttleLogThermal) ?? false
        throttleLogProchot = try c.decodeIfPresent(Bool.self, forKey: .throttleLogProchot) ?? false
        throttleLogPower = try c.decodeIfPresent(Bool.self, forKey: .throttleLogPower) ?? false
        throttleLogCurrent = try c.decodeIfPresent(Bool.self, forKey: .throttleLogCurrent) ?? false
        throttleLogVrThermal = try c.decodeIfPresent(Bool.self, forKey: .throttleLogVrThermal) ?? false
        throttleRawHex = try c.decodeIfPresent(String.self, forKey: .throttleRawHex) ?? "0x00000000"
        cores = try c.decodeIfPresent([CoreSample].self, forKey: .cores) ?? []
    }
}

extension TelemetrySample {
    func focused(_ choice: Int) -> TelemetrySample {
        guard sockets.count > 1 else { return self }
        var copy = self
        if choice < 0 {
            let powers = sockets.map(\.pkgW).filter { $0 >= 0 }
            let temps = sockets.map(\.pkgTempC).filter { $0 > 0 }
            let freqs = sockets.map(\.freqGhz).filter { $0 > 0 }
            let reads = sockets.map(\.memReadGbs).filter { $0 >= 0 }
            let writes = sockets.map(\.memWriteGbs).filter { $0 >= 0 }
            if !powers.isEmpty { copy.pkgW = powers.reduce(0, +) }
            if let temp = temps.max() { copy.pkgTempC = temp }
            if let freq = freqs.max() { copy.freqAllGhz = freq }
            if !reads.isEmpty { copy.memReadGbs = reads.reduce(0, +) }
            if !writes.isEmpty { copy.memWriteGbs = writes.reduce(0, +) }
            return copy
        }
        guard let sock = sockets.first(where: { $0.id == choice }) else { return self }
        if sock.pkgW >= 0 { copy.pkgW = sock.pkgW }
        if sock.pkgTempC > 0 { copy.pkgTempC = sock.pkgTempC }
        if sock.freqGhz > 0 { copy.freqAllGhz = sock.freqGhz }
        if sock.memReadGbs >= 0 { copy.memReadGbs = sock.memReadGbs }
        if sock.memWriteGbs >= 0 { copy.memWriteGbs = sock.memWriteGbs }
        return copy
    }

    var menuPackageWatts: Double {
        guard sockets.count > 1 else { return pkgW }
        let powers = sockets.map(\.pkgW).filter { $0 >= 0 }
        return powers.isEmpty ? pkgW : powers.reduce(0, +)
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

let samplingIntervalDefaultsKey = "pcm.samplingIntervalMs"
let pmuPresetDefaultsKey = "pcm.pmuPreset"

func initialPmuPreset() -> PMUPreset {
    PMUPreset(rawValue: UserDefaults.standard.string(forKey: pmuPresetDefaultsKey) ?? "") ?? .default
}

let historyCapacityDefaultsKey = "pcm.historyCapacity"

func initialHistoryCapacity() -> Int {
    let saved = UserDefaults.standard.integer(forKey: historyCapacityDefaultsKey)
    return [60, 120, 300, 600].contains(saved) ? saved : 120
}

func initialSamplingIntervalMs() -> Int {
    let saved = UserDefaults.standard.integer(forKey: samplingIntervalDefaultsKey)
    return [250, 500, 1000, 2000].contains(saved) ? saved : 1000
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
    @Published var samplingIntervalMs: Int = initialSamplingIntervalMs()
    @Published var historyCapacity: Int = initialHistoryCapacity()
    @Published var selectedPmuPreset: PMUPreset = initialPmuPreset()

    private var csvLines: [String] = []
    private var demoTimer: Timer?
    private var demoStep: Int = 0
    private var demoStartTime: Date = Date()
    private var demoCumJoules: Double = 0

    func setHardwareInfo(_ info: HardwareInfo) {
        self.hardwareInfo = info
        if let matched = PMUPreset(rawValue: info.pmuPreset) {
            self.selectedPmuPreset = matched
        }
    }

    func appendSample(_ sample: TelemetrySample) {
        if isRecordingCSV {
            csvLines.append(Self.formatCSVRow(sample))
            recordedRowsCount = max(0, csvLines.count - 1)
        }
        guard !isPaused else { return }
        if let prev = samples.last, sample.elapsedS < prev.elapsedS {
            samples.removeAll()
        }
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
            "TimestampMs,Elapsed(s),PackagePower(W),IAPower(W),GTPower(W),DRAMPower(W),PSYS(W),AllCoreFreq(GHz),PCoreAvg(GHz),ECoreAvg(GHz),MaxFreq(GHz),PackageTemp(C),MaxCoreTemp(C),Utilization(%),IPC,GIPS,MemRead(GB/s),MemWrite(GB/s),Vcore(V),EPP,L2Hit(%),L3Hit(%),UncoreFreq(GHz),TMARetiring(%),TMAFrontend(%),TMABackend(%),TMABadSpec(%),SMI,UncoreVolt(V),UncoreThrottle(ms)"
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
            format: "%lld,%.3f,%.3f,%.3f,%.3f,%.3f,%.3f,%.3f,%.3f,%.3f,%.3f,%.2f,%.2f,%.2f,%.3f,%.3f,%.3f,%.3f,%.3f,%d,%.2f,%.2f,%.3f,%.2f,%.2f,%.2f,%.2f,%llu,%.3f,%.0f",
            s.tsMs, s.elapsedS,
            s.pkgW, s.iaW, s.gtW, s.dramW, s.psysW,
            s.freqAllGhz, s.freqPAvgGhz, s.freqEAvgGhz, s.freqMaxGhz,
            s.pkgTempC, s.maxCoreTempC, s.utilPct, s.ipc, s.gips,
            s.memReadGbs, s.memWriteGbs,
            s.vcoreV, s.hwpEpp, s.l2HitPct, s.l3HitPct, s.uncoreGhz,
            s.tmaRetiringPct, s.tmaFrontendPct, s.tmaBackendPct, s.tmaBadSpecPct,
            s.smiCount, s.uncoreV, s.uncoreThrottleMs
        )
    }

    // Explicit opt-in Demo Mode for previewing UI charts without loaded KEXT
    func startDemoMode(preset: PMUPreset? = nil) {
        let activePreset = preset ?? selectedPmuPreset
        stopDemoMode()
        clear()
        selectedPmuPreset = activePreset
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
            pl1TauS: 28.0,
            pl2TauS: 0.002,
            plLocked: false,
            tdpWatts: 45.0,
            minPowerWatts: 15.0,
            maxPowerWatts: 115.0,
            hasPkgPower: true,
            hasPp0Power: true,
            hasPp1Power: true,
            hasDramPower: true,
            hasPsys: true,
            hasMemBw: true,
            hasTmaL1: activePreset == .default,
            hasTmaL2: activePreset == .default,
            hasVoltage: true,
            hwpEnabled: true,
            hwpHighest: 50,
            hwpGuaranteed: 29,
            hwpEfficient: 14,
            hwpLowest: 4,
            turboRatios: [50, 50, 48, 48, 46, 46, 44, 44],
            pmuPreset: activePreset.rawValue,
            customEventNames: activePreset.demoEventNames,
            intervalMs: samplingIntervalMs,
            httpPort: 9738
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
        let psysW = pkgW + dramW + 6.4 + burst * 2.2
        let dt = Double(samplingIntervalMs) / 1000.0
        demoCumJoules += pkgW * dt

        let pAvg = 2.4 + burst * 2.2
        let eAvg = 1.8 + burst * 1.5
        let pMax = min(5.0, pAvg + 0.45)
        let eMax = min(3.8, eAvg + 0.25)
        let allAvg = (pAvg * 12.0 + eAvg * 8.0) / 20.0
        let uncoreGhz = 2.2 + burst * 1.6
        let vcoreV = 0.86 + burst * 0.36
        let pkgTemp = 48.0 + burst * 36.0
        let util = 12.0 + burst * 68.0
        let ipc = 1.15 + burst * 1.1
        let gips = (allAvg * 20.0 * (util / 100.0) * ipc)

        let isDefault = (selectedPmuPreset == .default)
        let l2Hit = isDefault ? (96.5 + (1.0 - burst) * 2.3) : -1.0
        let l3Hit = isDefault ? (89.0 + (1.0 - burst) * 7.2) : -1.0
        let tmaRet = isDefault ? (36.0 + burst * 18.0) : -1.0
        let tmaFe = isDefault ? (22.0 - burst * 6.0) : -1.0
        let tmaBad = isDefault ? (8.0 + sin(t * 0.8) * 2.0) : -1.0
        let tmaBe = isDefault ? max(10.0, 100.0 - tmaRet - tmaFe - tmaBad) : -1.0
        let tmaMem = isDefault ? (tmaBe * 0.62) : -1.0
        let tmaCore = isDefault ? (tmaBe - tmaMem) : -1.0
        let tmaFeLat = isDefault ? (tmaFe * 0.58) : -1.0
        let tmaFeBw = isDefault ? (tmaFe - tmaFeLat) : -1.0
        let tmaBr = isDefault ? (tmaBad * 0.82) : -1.0
        let tmaMc = isDefault ? (tmaBad - tmaBr) : -1.0
        let tmaHvy = isDefault ? (tmaRet * 0.24) : -1.0
        let tmaLgt = isDefault ? (tmaRet - tmaHvy) : -1.0

        let customRates: [Double] = {
            switch selectedPmuPreset {
            case .default:
                return []
            case .branch:
                let totalBr = 1400000.0 + burst * 3200000.0
                return [totalBr, totalBr * 0.014, totalBr * 0.72, totalBr * 0.011]
            case .cacheTlb:
                let l1Hit = 4800000.0 + burst * 9500000.0
                return [l1Hit, l1Hit * 0.036, 4200.0 + burst * 18000.0, 1400.0 + burst * 5200.0]
            case .memoryRetired:
                let l1Hit = 4800000.0 + burst * 9500000.0
                return [l1Hit, l1Hit * 0.045, l1Hit * 0.018, l1Hit * 0.004]
            }
        }()

        let memRead = 6.2 + burst * 18.4
        let memWrite = 3.1 + burst * 10.2
        let memIa = (memRead + memWrite) * 0.78
        let memGt = (memRead + memWrite) * 0.14
        let memIo = max(0.2, (memRead + memWrite) - memIa - memGt)

        var coreSamples: [CoreSample] = []
        for idx in 0..<20 {
            let isP = idx < 12
            let jitter = sin(t * 1.7 + Double(idx) * 0.6) * 0.25
            let cf = max(0.8, (isP ? pAvg : eAvg) + jitter)
            let cu = max(2.0, min(100.0, util + jitter * 22.0))
            let ct = pkgTemp - 3.0 + (isP ? 2.5 : -2.0) + jitter * 4.0
            let cIpc = max(0.3, ipc + jitter * 0.3)
            let cGips = cf * (cu / 100.0) * cIpc
            let idle = max(0.0, 100.0 - cu)
            coreSamples.append(
                CoreSample(
                    id: idx,
                    coreId: isP ? (idx / 2) : (idx - 6),
                    type: isP ? "P" : "E",
                    freqGhz: cf,
                    utilPct: cu,
                    tempC: ct,
                    ipc: cIpc,
                    gips: cGips,
                    vcoreV: max(0.70, vcoreV + jitter * 0.06),
                    l2HitPct: isDefault ? min(99.9, max(85.0, l2Hit + jitter * 1.2)) : -1,
                    l3HitPct: isDefault ? min(99.9, max(75.0, l3Hit + jitter * 2.0)) : -1,
                    cc1Pct: idle * 0.26,
                    cc3Pct: idle * 0.14,
                    cc6Pct: idle * 0.42,
                    cc7Pct: idle * 0.18,
                    tmaRetiringPct: (isDefault && isP) ? max(10, min(80, tmaRet + jitter * 6)) : -1,
                    tmaFrontendPct: (isDefault && isP) ? max(5, min(60, tmaFe - jitter * 3)) : -1,
                    tmaBackendPct: (isDefault && isP) ? max(5, min(70, tmaBe - jitter * 2)) : -1,
                    tmaBadSpecPct: (isDefault && isP) ? max(1, min(30, tmaBad - jitter)) : -1
                )
            )
        }

        let isPowerLimited = pkgW > 45.0
        let sample = TelemetrySample(
            type: "sample",
            tsMs: Int64(Date().timeIntervalSince1970 * 1000),
            elapsedS: Date().timeIntervalSince(demoStartTime),
            dtS: dt,
            pkgW: pkgW,
            iaW: iaW,
            gtW: gtW,
            dramW: dramW,
            psysW: psysW,
            cumPkgJ: demoCumJoules,
            freqAllGhz: allAvg,
            freqEffGhz: allAvg * (util / 100.0),
            freqPAvgGhz: pAvg,
            freqPMaxGhz: pMax,
            freqEAvgGhz: eAvg,
            freqEMaxGhz: eMax,
            freqMaxGhz: max(pMax, eMax),
            uncoreGhz: uncoreGhz,
            uncoreV: 0.85 + burst * 0.12,
            uncoreThrottleMs: burst > 0.85 ? (burst - 0.85) * 40.0 : 0,
            vcoreV: vcoreV,
            perfRatio: pAvg * 10.0,
            hwpReqMin: 4,
            hwpReqMax: 50,
            hwpReqDesired: 0,
            hwpEpp: 128,
            pkgTempC: pkgTemp,
            maxCoreTempC: pkgTemp + 3.5,
            pkgThermalHeadroomC: Int(100.0 - pkgTemp),
            utilPct: util,
            ipc: ipc,
            coreIpc: ipc * 1.4,
            gips: gips,
            c0ResPct: util,
            cc1Pct: max(0, (100.0 - util) * 0.25),
            cc3Pct: max(0, (100.0 - util) * 0.12),
            cc6Pct: max(0, (100.0 - util) * 0.45),
            cc7Pct: max(0, (100.0 - util) * 0.18),
            pc2Pct: max(0, 45.0 - burst * 30.0),
            pc3Pct: max(0, 18.0 - burst * 15.0),
            pc6Pct: max(0, 20.0 - burst * 18.0),
            pc7Pct: 0.0,
            pc8Pct: max(0, 8.0 - burst * 8.0),
            pc10Pct: 0.0,
            l2HitPct: l2Hit,
            l3HitPct: l3Hit,
            l2MissesK: isDefault ? (140.0 + burst * 420.0) : -1,
            l3MissesK: isDefault ? (28.0 + burst * 95.0) : -1,
            tmaRetiringPct: tmaRet,
            tmaFrontendPct: tmaFe,
            tmaBackendPct: tmaBe,
            tmaBadSpecPct: tmaBad,
            tmaMemBoundPct: tmaMem,
            tmaCoreBoundPct: tmaCore,
            tmaFetchLatPct: tmaFeLat,
            tmaFetchBwPct: tmaFeBw,
            tmaBranchMispPct: tmaBr,
            tmaMachClearsPct: tmaMc,
            tmaHeavyOpsPct: tmaHvy,
            tmaLightOpsPct: tmaLgt,
            customEventsK: customRates,
            smiCount: 0,
            cumSmiCount: 0,
            memReadGbs: memRead,
            memWriteGbs: memWrite,
            memIaGbs: memIa,
            memGtGbs: memGt,
            memIoGbs: memIo,
            throttleThermal: pkgTemp > 92.0,
            throttleProchot: false,
            throttlePower: isPowerLimited,
            throttleCurrent: false,
            throttleVrThermal: false,
            throttleLogThermal: false,
            throttleLogProchot: false,
            throttleLogPower: true,
            throttleLogCurrent: false,
            throttleLogVrThermal: false,
            throttleRawHex: isPowerLimited ? "0x04000400" : "0x04000000",
            cores: coreSamples
        )
        appendSample(sample)
    }
}
