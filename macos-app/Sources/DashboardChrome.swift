import AppKit
import SwiftUI

extension DashboardView {
    var headerToolbar: some View {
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

                    Button {
                        AppSettingsOpener.open(store: store, client: client, themeManager: themeManager)
                    } label: {
                        Image(systemName: "gearshape")
                    }
                    .buttonStyle(.bordered)
                    .help(L10n.tr("settings.title"))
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

    var githubStarPill: some View {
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

    func updateAvailablePill(_ info: ReleaseUpdateInfo) -> some View {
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

    var tabSwitcher: some View {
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

    var statusPill: some View {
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

    var connectionBanner: some View {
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
}
