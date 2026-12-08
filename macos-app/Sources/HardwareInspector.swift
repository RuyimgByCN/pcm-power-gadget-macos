import AppKit
import Foundation
import IOKit
import SwiftUI

struct PCIeDeviceInfo: Identifiable, Sendable {
    let id: String
    let busDevFunc: String
    let vendorId: UInt32
    let deviceId: UInt32
    let classCode: UInt32
    let ioName: String
    let displayName: String

    var vendorHex: String { String(format: "0x%04X", vendorId) }
    var deviceHex: String { String(format: "0x%04X", deviceId) }
    var idsLabel: String { String(format: "%04X:%04X", vendorId, deviceId) }

    var vendorName: String {
        switch vendorId {
        case 0x8086: return "Intel"
        case 0x1002: return "AMD"
        case 0x10DE: return "NVIDIA"
        case 0x144D: return "Samsung"
        case 0x15B7: return "SanDisk/WD"
        case 0x1E0F: return "Kioxia"
        case 0x14E4: return "Broadcom"
        case 0x10EC: return "Realtek"
        case 0x1B21: return "ASMedia"
        case 0x1022: return "AMD"
        case 0x106B: return "Apple"
        case 0x1179: return "Toshiba"
        case 0x126F: return "Silicon Motion"
        case 0x1987: return "Phison"
        case 0x2646: return "Kingston"
        default: return String(format: "VID 0x%04X", vendorId)
        }
    }

    var className: String {
        let base = (classCode >> 16) & 0xFF
        let sub = (classCode >> 8) & 0xFF
        switch (base, sub) {
        case (0x01, 0x08): return "NVMe SSD"
        case (0x01, 0x06): return "SATA AHCI"
        case (0x01, _):    return "Storage"
        case (0x02, 0x00): return "Ethernet"
        case (0x02, 0x80): return "Wi-Fi / Wireless"
        case (0x02, _):    return "Network"
        case (0x03, 0x00): return "VGA / GPU"
        case (0x03, 0x02): return "3D GPU"
        case (0x03, _):    return "Display"
        case (0x04, 0x03): return "HD Audio"
        case (0x04, _):    return "Multimedia"
        case (0x05, _):    return "Memory Ctrl"
        case (0x06, 0x00): return "Host Bridge"
        case (0x06, 0x01): return "ISA / LPC"
        case (0x06, 0x04): return "PCIe Bridge"
        case (0x06, _):    return "Bridge"
        case (0x07, _):    return "Comm Ctrl"
        case (0x08, _):    return "System Periph"
        case (0x0C, 0x03): return "USB xHCI"
        case (0x0C, 0x05): return "SMBus"
        case (0x0C, _):    return "Serial Bus"
        case (0x11, _):    return "Thermal / DSP"
        default:           return String(format: "Class %02X.%02X", base, sub)
        }
    }
}

enum PCIeScanner {
    static func scan() -> [PCIeDeviceInfo] {
        var iter: io_iterator_t = 0
        guard let matching = IOServiceMatching("IOPCIDevice") else { return [] }
        guard IOServiceGetMatchingServices(kIOMainPortDefault, matching, &iter) == KERN_SUCCESS else {
            return []
        }
        defer { IOObjectRelease(iter) }

        var devices: [PCIeDeviceInfo] = []
        var idx = 0

        while case let entry = IOIteratorNext(iter), entry != 0 {
            defer { IOObjectRelease(entry) }

            var propsRef: Unmanaged<CFMutableDictionary>?
            guard IORegistryEntryCreateCFProperties(entry, &propsRef, kCFAllocatorDefault, 0) == KERN_SUCCESS,
                  let dict = propsRef?.takeRetainedValue() as? [String: Any] else {
                continue
            }

            let vid = readLE32(dict["vendor-id"])
            let did = readLE32(dict["device-id"])
            let cls = readLE32(dict["class-code"])
            guard vid != 0 && vid != 0xFFFF else { continue }

            let bdf = (dict["pcidebug"] as? String) ?? "-"
            let ioName = (dict["IOName"] as? String) ?? "pci-device"
            let rawName: String = {
                if let m = dict["model"] as? Data, let s = decodeCString(m), !s.isEmpty { return s }
                if let n = dict["name"] as? Data, let s = decodeCString(n), !s.isEmpty { return s }
                if let s = dict["model"] as? String, !s.isEmpty { return s }
                return ioName
            }()

            idx += 1
            devices.append(
                PCIeDeviceInfo(
                    id: "\(idx)-\(bdf)-\(vid)-\(did)",
                    busDevFunc: bdf,
                    vendorId: vid,
                    deviceId: did,
                    classCode: cls,
                    ioName: ioName,
                    displayName: rawName
                )
            )
        }

        return devices.sorted { $0.busDevFunc < $1.busDevFunc }
    }

    private static func readLE32(_ value: Any?) -> UInt32 {
        if let num = value as? NSNumber {
            return num.uint32Value
        }
        if let data = value as? Data, !data.isEmpty {
            var out: UInt32 = 0
            for i in 0..<min(4, data.count) {
                out |= UInt32(data[i]) << UInt32(i * 8)
            }
            return out
        }
        return 0
    }

    private static func decodeCString(_ data: Data) -> String? {
        let trimmed = data.prefix { $0 != 0 }
        return String(data: trimmed, encoding: .utf8)?.trimmingCharacters(in: .whitespacesAndNewlines)
    }
}

struct MSRQueryResult: Codable, Sendable {
    let ok: Bool
    let addr: String?
    let core: Int?
    let hex: String?
    let dec: UInt64?
    let hi32: String?
    let lo32: String?
    let error: String?
}

struct ReadOnlyMSRInspectorCard: View {
    let hardware: HardwareInfo?
    let palette: ThemePalette

    @State private var msrAddrText: String = "0x1A2"
    @State private var selectedCore: Int = 0
    @State private var isQuerying: Bool = false
    @State private var result: MSRQueryResult?
    @State private var fetchError: String?

    private let presetMSRs: [(String, String)] = [
        ("0x1A2", "MSR_TEMPERATURE_TARGET (TjMax)"),
        ("0x1AD", "MSR_TURBO_RATIO_LIMIT"),
        ("0x198", "IA32_PERF_STATUS (Vcore/Ratio)"),
        ("0x19C", "IA32_THERM_STATUS"),
        ("0x1B1", "IA32_PACKAGE_THERM_STATUS"),
        ("0x610", "MSR_PKG_POWER_LIMIT (PL1/PL2)"),
        ("0x64F", "MSR_PERF_LIMIT_REASONS"),
        ("0x770", "IA32_PM_ENABLE (HWP)"),
        ("0x771", "IA32_HWP_CAPABILITIES"),
        ("0x774", "IA32_HWP_REQUEST (EPP)")
    ]

    var body: some View {
        let port = hardware?.httpPort ?? 0
        let maxCore = max(1, hardware?.numLogicalCores ?? 1)

        VStack(alignment: .leading, spacing: 11) {
            HStack(spacing: 10) {
                ZStack {
                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                        .fill(palette.powerColor.opacity(0.14))
                        .frame(width: 28, height: 28)
                    Image(systemName: "magnifyingglass")
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(palette.powerColor)
                }

                VStack(alignment: .leading, spacing: 2) {
                    Text(L10n.tr("msr.title"))
                        .font(.system(size: 13, weight: .semibold))
                    Text(L10n.tr("msr.subtitle"))
                        .font(.system(size: 11))
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
                Spacer()
                Menu {
                    ForEach(presetMSRs, id: \.0) { addr, desc in
                        Button("\(addr) — \(desc)") {
                            msrAddrText = addr
                            if port > 0 { readMSR(port: port) }
                        }
                    }
                } label: {
                    Text(L10n.tr("msr.presets"))
                        .font(.system(size: 11, weight: .medium))
                }
                .menuStyle(.borderedButton)
                .fixedSize(horizontal: true, vertical: false)
            }

            HStack(spacing: 8) {
                TextField(L10n.tr("msr.addr_placeholder"), text: $msrAddrText)
                    .textFieldStyle(.roundedBorder)
                    .font(.system(size: 12, weight: .medium, design: .monospaced))
                    .frame(width: 150)

                Picker("", selection: $selectedCore) {
                    ForEach(0..<maxCore, id: \.self) { idx in
                        Text(L10n.fmt("msr.core_fmt", idx)).tag(idx)
                    }
                }
                .labelsHidden()
                .frame(width: 96)

                Button {
                    readMSR(port: port)
                } label: {
                    if isQuerying {
                        ProgressView().controlSize(.small)
                    } else {
                        Text(L10n.tr("msr.read_btn"))
                    }
                }
                .buttonStyle(.borderedProminent)
                .tint(palette.primaryAccent)
                .disabled(port <= 0 || isQuerying)

                Spacer()
            }

            if port <= 0 {
                Text(L10n.tr("msr.need_helper"))
                    .font(.system(size: 11.5))
                    .foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity, minHeight: 82, alignment: .center)
            } else if let err = fetchError {
                Text(err)
                    .font(.system(size: 11.5))
                    .foregroundStyle(palette.tempColor)
                    .frame(maxWidth: .infinity, minHeight: 82, alignment: .leading)
            } else if let res = result {
                if res.ok, let hexStr = res.hex {
                    VStack(alignment: .leading, spacing: 7) {
                        HStack {
                            Text("\(res.addr ?? msrAddrText) · Core \(res.core ?? selectedCore)")
                                .font(.system(size: 11, weight: .semibold))
                                .foregroundStyle(.secondary)
                            Spacer()
                            Text(hexStr)
                                .font(.system(size: 15, weight: .bold, design: .monospaced))
                                .monospacedDigit()
                                .foregroundStyle(palette.primaryAccent)
                                .textSelection(.enabled)
                        }

                        if let hi = res.hi32, let lo = res.lo32, let dec = res.dec {
                            Text(L10n.fmt("msr.hi_lo_fmt", hi, lo, dec))
                                .font(.system(size: 10.5, design: .monospaced))
                                .monospacedDigit()
                                .foregroundStyle(.secondary)
                                .textSelection(.enabled)
                        }

                        if let dec = res.dec {
                            bitPatternRow(value: dec)
                        }
                    }
                    .padding(9)
                    .background(palette.chipBackground, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
                } else {
                    Text(res.error ?? L10n.tr("msr.demo_hint"))
                        .font(.system(size: 11.5))
                        .foregroundStyle(palette.tempColor)
                }
            } else {
                Text(L10n.tr("msr.presets") + ": 0x1A2, 0x1AD, 0x610, 0x64F, 0x771, 0x774")
                    .font(.system(size: 11, design: .monospaced))
                    .foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity, minHeight: 82, alignment: .leading)
            }
        }
        .padding(14)
        .frame(maxWidth: .infinity, minHeight: 205, alignment: .topLeading)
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

    private func bitPatternRow(value: UInt64) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            HStack(spacing: 3) {
                ForEach(0..<16, id: \.self) { nibbleIdx in
                    let shift = (15 - nibbleIdx) * 4
                    let nibble = Int((value >> UInt64(shift)) & 0xF)
                    VStack(spacing: 1) {
                        Text(String(format: "%X", nibble))
                            .font(.system(size: 9.5, weight: .bold, design: .monospaced))
                            .foregroundStyle(nibble != 0 ? palette.powerColor : .secondary)
                        Text("\(shift + 3)-\(shift)")
                            .font(.system(size: 7.5, design: .monospaced))
                            .foregroundStyle(.secondary.opacity(0.7))
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 2)
                    .background(
                        (nibble != 0 ? palette.powerColor.opacity(0.14) : Color.primary.opacity(0.04)),
                        in: RoundedRectangle(cornerRadius: 4, style: .continuous)
                    )
                }
            }
        }
    }

    private func readMSR(port: Int) {
        let cleaned = msrAddrText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !cleaned.isEmpty, port > 0 else { return }
        let encodedAddr = cleaned.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) ?? cleaned
        guard let url = URL(string: "http://127.0.0.1:\(port)/msr?addr=\(encodedAddr)&core=\(selectedCore)") else {
            return
        }
        isQuerying = true
        fetchError = nil
        URLSession.shared.dataTask(with: url) { data, _, err in
            DispatchQueue.main.async {
                isQuerying = false
                if let err {
                    fetchError = err.localizedDescription
                    return
                }
                guard let data,
                      let decoded = try? JSONDecoder().decode(MSRQueryResult.self, from: data) else {
                    fetchError = L10n.tr("msr.demo_hint")
                    return
                }
                result = decoded
            }
        }.resume()
    }
}

struct PCIeBrowserCard: View {
    let palette: ThemePalette

    @State private var devices: [PCIeDeviceInfo] = []
    @State private var searchText: String = ""

    private var filteredDevices: [PCIeDeviceInfo] {
        let q = searchText.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard !q.isEmpty else { return devices }
        return devices.filter {
            $0.displayName.lowercased().contains(q)
            || $0.vendorName.lowercased().contains(q)
            || $0.className.lowercased().contains(q)
            || $0.idsLabel.lowercased().contains(q)
            || $0.busDevFunc.lowercased().contains(q)
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 10) {
                ZStack {
                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                        .fill(palette.iaColor.opacity(0.14))
                        .frame(width: 28, height: 28)
                    Image(systemName: "square.grid.2x2")
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(palette.iaColor)
                }

                VStack(alignment: .leading, spacing: 2) {
                    Text(L10n.tr("pcie.title"))
                        .font(.system(size: 13, weight: .semibold))
                    Text(L10n.tr("pcie.subtitle"))
                        .font(.system(size: 11))
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }

                Spacer()

                Text(L10n.fmt("pcie.count_fmt", filteredDevices.count))
                    .font(.system(size: 10.5, weight: .semibold, design: .monospaced))
                    .monospacedDigit()
                    .padding(.horizontal, 8)
                    .padding(.vertical, 3)
                    .background(palette.iaColor.opacity(0.15), in: Capsule())
                    .foregroundStyle(palette.iaColor)

                Button(L10n.tr("pcie.refresh")) {
                    devices = PCIeScanner.scan()
                }
                .buttonStyle(.bordered)
                .controlSize(.small)
            }

            TextField(L10n.tr("pcie.search_placeholder"), text: $searchText)
                .textFieldStyle(.roundedBorder)
                .font(.system(size: 11.5))

            ScrollView {
                VStack(spacing: 4) {
                    ForEach(filteredDevices) { dev in
                        HStack(spacing: 8) {
                            Text(dev.busDevFunc)
                                .font(.system(size: 10, weight: .medium, design: .monospaced))
                                .foregroundStyle(.secondary)
                                .frame(width: 68, alignment: .leading)
                                .lineLimit(1)

                            Text(dev.idsLabel)
                                .font(.system(size: 10, weight: .semibold, design: .monospaced))
                                .foregroundStyle(palette.primaryAccent)
                                .frame(width: 72, alignment: .leading)

                            Text(dev.vendorName)
                                .font(.system(size: 10.5, weight: .semibold))
                                .frame(width: 72, alignment: .leading)
                                .lineLimit(1)

                            Text(dev.className)
                                .font(.system(size: 10, weight: .medium))
                                .foregroundStyle(palette.dramColor)
                                .padding(.horizontal, 6)
                                .padding(.vertical, 1.5)
                                .background(palette.dramColor.opacity(0.12), in: Capsule())
                                .frame(width: 90, alignment: .leading)

                            Text(dev.displayName)
                                .font(.system(size: 10.5))
                                .foregroundStyle(.primary)
                                .lineLimit(1)

                            Spacer(minLength: 4)
                        }
                        .padding(.horizontal, 8)
                        .padding(.vertical, 4)
                        .background(palette.chipBackground, in: RoundedRectangle(cornerRadius: 6, style: .continuous))
                    }
                }
            }
            .frame(height: 120)
        }
        .padding(14)
        .frame(maxWidth: .infinity, minHeight: 205, alignment: .topLeading)
        .background(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .fill(palette.cardBackground)
        )
        .overlay(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .strokeBorder(palette.cardBorder, lineWidth: 1)
        )
        .shadow(color: palette.cardShadow, radius: 7, x: 0, y: 2)
        .onAppear {
            if devices.isEmpty {
                devices = PCIeScanner.scan()
            }
        }
    }
}

struct CoreDetailSheet: View {
    @ObservedObject var store: TelemetryStore
    let coreId: Int
    let palette: ThemePalette
    @Environment(\.dismiss) private var dismiss

    private var core: CoreSample? {
        store.latest?.cores.first(where: { $0.id == coreId })
    }

    var body: some View {
        let tjMax = Double(store.hardwareInfo?.tjMaxC ?? 100)
        VStack(alignment: .leading, spacing: 14) {
            HStack {
                if let c = core {
                    Text(L10n.fmt("percore.detail.title_fmt", c.type, c.id, c.coreId))
                        .font(.system(size: 15, weight: .bold))
                } else {
                    Text("Core #\(coreId)")
                        .font(.system(size: 15, weight: .bold))
                }
                Spacer()
                Button(L10n.tr("percore.detail.close")) {
                    dismiss()
                }
                .buttonStyle(.bordered)
            }

            if let c = core {
                Text(L10n.tr("percore.detail.metrics"))
                    .font(.system(size: 11.5, weight: .semibold))
                    .foregroundStyle(.secondary)

                HStack(spacing: 10) {
                    statTile(L10n.tr("kpi.core_freq"), String(format: "%.2f GHz", c.freqGhz), palette.freqColor)
                    statTile(L10n.tr("kpi.pkg_temp"), String(format: "%.0f / %.0f °C", c.tempC, tjMax), palette.tempColor)
                    statTile(L10n.tr("metric.vcore"), c.vcoreV > 0 ? String(format: "%.3f V", c.vcoreV) : "--", palette.powerColor)
                    statTile(L10n.tr("kpi.util_ipc"), String(format: "%.1f%% · %.2f", c.utilPct, c.ipc), palette.utilColor)
                }

                HStack(spacing: 10) {
                    statTile(L10n.tr("metric.gips"), String(format: "%.2f GIPS", c.gips), palette.pCoreColor)
                    statTile(L10n.tr("metric.l2_hit"), c.l2HitPct >= 0 ? String(format: "%.1f%%", c.l2HitPct) : "--", palette.iaColor)
                    statTile(L10n.tr("metric.l3_hit"), c.l3HitPct >= 0 ? String(format: "%.1f%%", c.l3HitPct) : "--", palette.dramColor)
                }

                if c.tmaRetiringPct >= 0 && c.tmaFrontendPct >= 0 && c.tmaBackendPct >= 0 && c.tmaBadSpecPct >= 0 {
                    Rectangle().fill(palette.dividerColor).frame(height: 1)
                    Text(L10n.tr("percore.detail.tma"))
                        .font(.system(size: 11.5, weight: .semibold))
                        .foregroundStyle(.secondary)

                    let sum = max(1.0, c.tmaRetiringPct + c.tmaFrontendPct + c.tmaBadSpecPct + c.tmaBackendPct)
                    GeometryReader { geo in
                        HStack(spacing: 2) {
                            Rectangle().fill(palette.utilColor).frame(width: max(2, geo.size.width * (c.tmaRetiringPct / sum)))
                            Rectangle().fill(palette.freqColor).frame(width: max(2, geo.size.width * (c.tmaFrontendPct / sum)))
                            Rectangle().fill(palette.powerColor).frame(width: max(2, geo.size.width * (c.tmaBadSpecPct / sum)))
                            Rectangle().fill(palette.tempColor).frame(width: max(2, geo.size.width * (c.tmaBackendPct / sum)))
                        }
                    }
                    .frame(height: 10)
                    .clipShape(Capsule())

                    HStack(spacing: 8) {
                        statTile(L10n.tr("tma.retiring"), String(format: "%.1f%%", c.tmaRetiringPct), palette.utilColor)
                        statTile(L10n.tr("tma.frontend"), String(format: "%.1f%%", c.tmaFrontendPct), palette.freqColor)
                        statTile(L10n.tr("tma.bad_spec"), String(format: "%.1f%%", c.tmaBadSpecPct), palette.powerColor)
                        statTile(L10n.tr("tma.backend"), String(format: "%.1f%%", c.tmaBackendPct), palette.tempColor)
                    }
                }

                Rectangle().fill(palette.dividerColor).frame(height: 1)
                Text(L10n.tr("percore.detail.cstates"))
                    .font(.system(size: 11.5, weight: .semibold))
                    .foregroundStyle(.secondary)

                VStack(spacing: 6) {
                    cstateBar("C0 Active", c.utilPct, palette.utilColor)
                    cstateBar("CC1", c.cc1Pct, palette.freqColor)
                    cstateBar("CC3", c.cc3Pct, palette.pCoreColor)
                    cstateBar("CC6", c.cc6Pct, palette.eCoreColor)
                    cstateBar("CC7", c.cc7Pct, palette.dramColor)
                }
            } else {
                Text(L10n.tr("kpi.awaiting"))
                    .foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity, minHeight: 180)
            }
        }
        .padding(18)
        .frame(width: 560)
        .background(palette.windowBackground)
    }

    private func statTile(_ title: String, _ value: String, _ color: Color) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(title)
                .font(.system(size: 9.5))
                .foregroundStyle(.secondary)
                .lineLimit(1)
            Text(value)
                .font(.system(size: 13, weight: .bold, design: .monospaced))
                .monospacedDigit()
                .foregroundStyle(color)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 8)
        .padding(.vertical, 6)
        .background(palette.chipBackground, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
    }

    private func cstateBar(_ label: String, _ pct: Double, _ color: Color) -> some View {
        let valid = pct >= 0 && pct.isFinite
        return HStack(spacing: 8) {
            Text(label)
                .font(.system(size: 11, weight: .medium, design: .monospaced))
                .foregroundStyle(.secondary)
                .frame(width: 72, alignment: .leading)
            GeometryReader { geo in
                ZStack(alignment: .leading) {
                    Capsule().fill(palette.chipBackground)
                    if valid {
                        Capsule()
                            .fill(color)
                            .frame(width: max(3, geo.size.width * min(1.0, max(0.0, pct / 100.0))))
                    }
                }
            }
            .frame(height: 6)
            Text(valid ? String(format: "%.1f%%", pct) : "--")
                .font(.system(size: 11, weight: .semibold, design: .monospaced))
                .monospacedDigit()
                .frame(width: 54, alignment: .trailing)
        }
    }
}
