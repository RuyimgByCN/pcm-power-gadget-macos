import Darwin
import Foundation
import IOKit

final class TelemetryClient: @unchecked Sendable {
    static let defaultSocketPath = "/tmp/pcm-power-gadget.sock"
    static let autoStartDefaultsKey = "pcm.autoStartCollection"
    private static let driverClassName = "com_intel_driver_PcmMsr"

    static func shouldAutoStartCollection(enabled: Bool, helperRunning: Bool, isLive: Bool, inFlight: Bool) -> Bool {
        enabled && !helperRunning && !isLive && !inFlight
    }

    private static let autoStartSelfCheck: Void = {
        assert(shouldAutoStartCollection(enabled: true, helperRunning: false, isLive: false, inFlight: false))
        assert(!shouldAutoStartCollection(enabled: false, helperRunning: false, isLive: false, inFlight: false))
        assert(!shouldAutoStartCollection(enabled: true, helperRunning: true, isLive: false, inFlight: false))
        assert(!shouldAutoStartCollection(enabled: true, helperRunning: false, isLive: true, inFlight: false))
        assert(!shouldAutoStartCollection(enabled: true, helperRunning: false, isLive: false, inFlight: true))
    }()

    private let store: TelemetryStore
    private let queue = DispatchQueue(label: "com.pcm.powergadget.socket", qos: .utility)
    private let lock = NSLock()
    private var shouldRun = false
    private var currentSocketFD: Int32 = -1
    private var rootProcess: Process?
    private var driverCheckTimer: Timer?

    init(store: TelemetryStore) {
        self.store = store
    }

    static func isDriverLoaded() -> Bool {
        let matching = IOServiceMatching(driverClassName)
        let service = IOServiceGetMatchingService(kIOMainPortDefault, matching)
        if service != 0 {
            IOObjectRelease(service)
            return true
        }
        return false
    }

    static func isHelperSocketPresent() -> Bool {
        FileManager.default.fileExists(atPath: defaultSocketPath)
    }

    static func locateScript(named name: String) -> String? {
        if let resPath = Bundle.main.resourcePath {
            let bundled = (resPath as NSString).appendingPathComponent("scripts/\(name)")
            if FileManager.default.isExecutableFile(atPath: bundled) {
                return bundled
            }
        }
        let cwd = FileManager.default.currentDirectoryPath
        let candidates = [
            (cwd as NSString).appendingPathComponent("scripts/\(name)"),
            "/Applications/PCM Power Gadget.app/Contents/Resources/scripts/\(name)"
        ]
        for path in candidates {
            if FileManager.default.isExecutableFile(atPath: path) {
                return path
            }
        }
        return nil
    }

    static func locateCoreBinary() -> String? {
        let bundleExec = Bundle.main.bundlePath
        let bundled = (bundleExec as NSString).appendingPathComponent("Contents/Helpers/pcm-gadget-core")
        if FileManager.default.isExecutableFile(atPath: bundled) {
            return bundled
        }
        let cwd = FileManager.default.currentDirectoryPath
        let candidates = [
            (cwd as NSString).appendingPathComponent("build/bin/pcm-gadget-core"),
            "/Applications/PCM Power Gadget.app/Contents/Helpers/pcm-gadget-core"
        ]
        for path in candidates {
            if FileManager.default.isExecutableFile(atPath: path) {
                return path
            }
        }
        return nil
    }

    func start() {
        lock.lock()
        guard !shouldRun else {
            lock.unlock()
            return
        }
        shouldRun = true
        lock.unlock()

        Task { @MainActor in
            self.refreshEnvironmentStatus()
            self.driverCheckTimer?.invalidate()
            self.driverCheckTimer = Timer.scheduledTimer(withTimeInterval: 2.0, repeats: true) { [weak self] _ in
                Task { @MainActor in
                    self?.refreshEnvironmentStatus()
                }
            }
            self.installBootDaemonIfNeeded()
        }

        queue.async { [weak self] in
            self?.streamLoop()
        }
    }

    func stop() {
        lock.lock()
        shouldRun = false
        let fd = currentSocketFD
        currentSocketFD = -1
        let proc = rootProcess
        rootProcess = nil
        lock.unlock()

        if fd >= 0 {
            Darwin.shutdown(fd, SHUT_RDWR)
            Darwin.close(fd)
        }
        proc?.terminate()

        Task { @MainActor in
            self.driverCheckTimer?.invalidate()
            self.driverCheckTimer = nil
        }
    }

    @MainActor
    func refreshEnvironmentStatus() {
        let loaded = Self.isDriverLoaded()
        let sockExists = Self.isHelperSocketPresent()
        store.driverLoaded = loaded
        store.helperRunning = sockExists
    }


    func startDriverAndHelper(intervalMs: Int, pmuPreset: String = "default") {
        guard let scriptPath = Self.locateScript(named: "run-helper.sh") else {
            Task { @MainActor in
                self.store.lastActionError = L10n.tr("error.script_not_found")
            }
            return
        }

        let safePreset: String = {
            switch pmuPreset {
            case "branch", "cache_tlb", "memory_retired": return pmuPreset
            default: return "default"
            }
        }()

        Task { @MainActor in
            self.store.stopDemoMode()
            self.store.isAdminActionInFlight = true
            self.store.lastActionError = nil
        }

        DispatchQueue.global(qos: .userInitiated).async { [weak self] in
            let escaped = scriptPath.replacingOccurrences(of: "'", with: "'\\''")
            let shellCmd = "'\(escaped)' start \(intervalMs) 9738 \(safePreset)"
            let appleCmd = shellCmd.replacingOccurrences(of: "\\", with: "\\\\").replacingOccurrences(of: "\"", with: "\\\"")
            let osa = "do shell script \"\(appleCmd)\" with administrator privileges"

            let proc = Process()
            proc.executableURL = URL(fileURLWithPath: "/usr/bin/osascript")
            proc.arguments = ["-e", osa]
            let errPipe = Pipe()
            proc.standardError = errPipe
            proc.standardOutput = Pipe()

            var actionErr: String?
            do {
                try proc.run()
                proc.waitUntilExit()
                if proc.terminationStatus != 0 {
                    let errData = errPipe.fileHandleForReading.readDataToEndOfFile()
                    let errStr = String(data: errData, encoding: .utf8)?.trimmingCharacters(in: .whitespacesAndNewlines) ?? L10n.tr("error.auth_failed")
                    if !errStr.localizedCaseInsensitiveContains("User canceled") {
                        actionErr = errStr
                    }
                }
            } catch {
                actionErr = error.localizedDescription
            }

            Task { @MainActor in
                guard let self else { return }
                self.store.isAdminActionInFlight = false
                self.store.lastActionError = actionErr
                self.refreshEnvironmentStatus()
            }
        }
    }

    func stopHelper() {
        guard let scriptPath = Self.locateScript(named: "run-helper.sh") else { return }
        Task { @MainActor in
            self.store.isAdminActionInFlight = true
            self.store.lastActionError = nil
        }

        DispatchQueue.global(qos: .userInitiated).async { [weak self] in
            let escaped = scriptPath.replacingOccurrences(of: "'", with: "'\\''")
            let shellCmd = "'\(escaped)' stop"
            let appleCmd = shellCmd.replacingOccurrences(of: "\\", with: "\\\\").replacingOccurrences(of: "\"", with: "\\\"")
            let osa = "do shell script \"\(appleCmd)\" with administrator privileges"

            let proc = Process()
            proc.executableURL = URL(fileURLWithPath: "/usr/bin/osascript")
            proc.arguments = ["-e", osa]
            proc.standardError = Pipe()
            proc.standardOutput = Pipe()
            try? proc.run()
            proc.waitUntilExit()

            Task { @MainActor in
                guard let self else { return }
                self.store.isAdminActionInFlight = false
                self.refreshEnvironmentStatus()
            }
        }
    }

    private func isRunning() -> Bool {
        lock.lock()
        let running = shouldRun
        lock.unlock()
        return running
    }

    private func streamLoop() {
        while isRunning() {
            if geteuid() == 0, Self.isDriverLoaded(), let bin = Self.locateCoreBinary() {
                runDirectCoreProcess(binaryPath: bin)
            } else {
                connectAndReadUnixSocket()
            }
            if isRunning() {
                Thread.sleep(forTimeInterval: 1.0)
            }
        }
    }

    private func runDirectCoreProcess(binaryPath: String) {
        let proc = Process()
        proc.executableURL = URL(fileURLWithPath: binaryPath)
        let interval = DispatchQueue.main.sync { store.samplingIntervalMs }
        proc.arguments = ["--interval", "\(interval)", "--stdout"]
        let pipe = Pipe()
        proc.standardOutput = pipe
        proc.standardError = Pipe()

        do {
            try proc.run()
        } catch {
            return
        }

        lock.lock()
        rootProcess = proc
        lock.unlock()

        let handle = pipe.fileHandleForReading
        var buffer = Data()

        while isRunning() && proc.isRunning {
            let chunk = handle.availableData
            if chunk.isEmpty { break }
            buffer.append(chunk)
            drainNDJSONLines(&buffer)
        }

        proc.terminate()
        lock.lock()
        rootProcess = nil
        lock.unlock()
    }

    private func connectAndReadUnixSocket() {
        let fd = Darwin.socket(AF_UNIX, SOCK_STREAM, 0)
        guard fd >= 0 else { return }

        var rcvBuf: Int32 = 262_144
        _ = withUnsafePointer(to: &rcvBuf) { ptr in
            Darwin.setsockopt(fd, SOL_SOCKET, SO_RCVBUF, ptr, socklen_t(MemoryLayout<Int32>.size))
        }

        var addr = sockaddr_un()
        addr.sun_family = sa_family_t(AF_UNIX)
        let pathBytes = Self.defaultSocketPath.utf8CString
        guard pathBytes.count <= MemoryLayout.size(ofValue: addr.sun_path) else {
            Darwin.close(fd)
            return
        }
        _ = pathBytes.withUnsafeBufferPointer { src in
            withUnsafeMutableBytes(of: &addr.sun_path) { dst in
                memcpy(dst.baseAddress!, src.baseAddress!, src.count)
            }
        }

        let addrLen = socklen_t(MemoryLayout<sa_family_t>.size + pathBytes.count)
        let rc = withUnsafePointer(to: &addr) { ptr in
            ptr.withMemoryRebound(to: sockaddr.self, capacity: 1) { saPtr in
                Darwin.connect(fd, saPtr, addrLen)
            }
        }

        if rc != 0 {
            Darwin.close(fd)
            Task { @MainActor in
                if !self.store.isDemoMode {
                    self.store.connectionState = Self.isDriverLoaded() ? .waitingForHelper : .disconnected
                }
            }
            return
        }

        lock.lock()
        currentSocketFD = fd
        lock.unlock()

        Task { @MainActor in
            self.store.stopDemoMode()
            self.store.connectionState = .connectedLive
            self.store.helperRunning = true
        }

        var buffer = Data()
        var readBuf = [UInt8](repeating: 0, count: 65536)

        while isRunning() {
            let byteCount = Darwin.read(fd, &readBuf, readBuf.count)
            if byteCount > 0 {
                buffer.append(readBuf, count: byteCount)
                drainNDJSONLines(&buffer)
            } else if byteCount < 0 && errno == EINTR {
                continue
            } else {
                break
            }
        }

        lock.lock()
        if currentSocketFD == fd {
            currentSocketFD = -1
        }
        lock.unlock()
        Darwin.close(fd)

        Task { @MainActor in
            if !self.store.isDemoMode && self.store.connectionState.isLive {
                self.store.connectionState = Self.isDriverLoaded() ? .waitingForHelper : .disconnected
            }
        }
    }

    private func drainNDJSONLines(_ buffer: inout Data) {
        let newline = UInt8(ascii: "\n")
        while let idx = buffer.firstIndex(of: newline) {
            let lineData = buffer.subdata(in: buffer.startIndex..<idx)
            buffer.removeSubrange(buffer.startIndex...idx)
            guard !lineData.isEmpty else { continue }
            parseLine(lineData)
        }
    }

    private func parseLine(_ data: Data) {
        let decoder = JSONDecoder()
        guard let envelope = try? decoder.decode(StreamMessageType.self, from: data) else { return }

        switch envelope.type {
        case "hello":
            if let hw = try? decoder.decode(HardwareInfo.self, from: data) {
                Task { @MainActor in
                    self.store.setHardwareInfo(hw)
                    self.store.connectionState = .connectedLive
                }
            }
        case "sample":
            if let sample = try? decoder.decode(TelemetrySample.self, from: data) {
                Task { @MainActor in
                    if !self.store.isDemoMode {
                        self.store.connectionState = .connectedLive
                        self.store.appendSample(sample)
                    }
                }
            }
        case "error":
            let msg = envelope.message ?? L10n.tr("error.unknown_telemetry")
            Task { @MainActor in
                self.store.connectionState = .error(msg)
            }
        default:
            break
        }
    }
}

extension TelemetryClient {
    static let bootDaemonPlistPath = "/Library/LaunchDaemons/com.pcm.powergadget.helper.plist"

    @MainActor
    func installBootDaemonIfNeeded() {
        _ = Self.autoStartSelfCheck
        guard UserDefaults.standard.bool(forKey: Self.autoStartDefaultsKey) else { return }
        guard !FileManager.default.fileExists(atPath: Self.bootDaemonPlistPath) else { return }
        installBootDaemon(intervalMs: store.samplingIntervalMs, pmuPreset: store.selectedPmuPreset.rawValue)
    }

    @MainActor
    func applyCollectionPreference(intervalMs: Int, preset: PMUPreset) {
        UserDefaults.standard.set(intervalMs, forKey: samplingIntervalDefaultsKey)
        UserDefaults.standard.set(preset.rawValue, forKey: pmuPresetDefaultsKey)
        if UserDefaults.standard.bool(forKey: Self.autoStartDefaultsKey) {
            installBootDaemon(intervalMs: intervalMs, pmuPreset: preset.rawValue)
        } else if store.isDemoMode {
            store.startDemoMode(preset: preset)
        } else if store.connectionState.isLive {
            startDriverAndHelper(intervalMs: intervalMs, pmuPreset: preset.rawValue)
        }
    }

    @MainActor
    func installBootDaemon(intervalMs: Int, pmuPreset: String) {
        runPrivileged(
            args: "install-daemon \(intervalMs) 9738 \(Self.safePreset(pmuPreset))",
            bootDaemonEnabled: true
        )
    }

    @MainActor
    func removeBootDaemon() {
        runPrivileged(args: "uninstall-daemon", bootDaemonEnabled: false)
    }

    @MainActor
    private func runPrivileged(args: String, bootDaemonEnabled: Bool) {
        guard !store.isAdminActionInFlight else { return }
        guard let scriptPath = Self.locateScript(named: "run-helper.sh") else {
            store.lastActionError = L10n.tr("error.script_not_found")
            return
        }
        store.stopDemoMode()
        store.isAdminActionInFlight = true
        store.lastActionError = nil

        DispatchQueue.global(qos: .userInitiated).async { [weak self] in
            let escaped = scriptPath.replacingOccurrences(of: "'", with: "'\\''")
            let shellCmd = "'\(escaped)' \(args)"
            let appleCmd = shellCmd.replacingOccurrences(of: "\\", with: "\\\\").replacingOccurrences(of: "\"", with: "\\\"")
            let osa = "do shell script \"\(appleCmd)\" with administrator privileges"
            let proc = Process()
            proc.executableURL = URL(fileURLWithPath: "/usr/bin/osascript")
            proc.arguments = ["-e", osa]
            let errPipe = Pipe()
            proc.standardError = errPipe
            proc.standardOutput = Pipe()
            var actionErr: String?
            var ok = false
            do {
                try proc.run()
                proc.waitUntilExit()
                ok = proc.terminationStatus == 0
                if !ok {
                    let errData = errPipe.fileHandleForReading.readDataToEndOfFile()
                    let errStr = String(data: errData, encoding: .utf8)?.trimmingCharacters(in: .whitespacesAndNewlines) ?? L10n.tr("error.auth_failed")
                    if !errStr.localizedCaseInsensitiveContains("User canceled") {
                        actionErr = errStr
                    }
                }
            } catch {
                actionErr = error.localizedDescription
            }
            Task { @MainActor in
                guard let self else { return }
                self.store.isAdminActionInFlight = false
                self.store.lastActionError = actionErr
                if ok {
                    UserDefaults.standard.set(bootDaemonEnabled, forKey: Self.autoStartDefaultsKey)
                }
                self.refreshEnvironmentStatus()
            }
        }
    }

    private static func safePreset(_ pmuPreset: String) -> String {
        switch pmuPreset {
        case "branch", "cache_tlb", "memory_retired": return pmuPreset
        default: return "default"
        }
    }
}
