import AppKit
import Foundation
import SwiftUI

struct ReleaseUpdateInfo: Equatable {
    let version: String
    let tagName: String
    let title: String
    let notes: String
    let releasePageURL: URL
    let directDownloadURL: URL?
    let assetName: String?
    let publishedAt: String?
}

enum UpdateCheckState: Equatable {
    case idle
    case checking
    case upToDate(latestVersion: String)
    case updateAvailable(ReleaseUpdateInfo)
    case failed(String)
}

private struct GitHubReleaseAssetDTO: Decodable {
    let name: String
    let browserDownloadURL: String

    enum CodingKeys: String, CodingKey {
        case name
        case browserDownloadURL = "browser_download_url"
    }
}

private struct GitHubReleaseDTO: Decodable {
    let tagName: String
    let name: String?
    let body: String?
    let htmlURL: String
    let draft: Bool?
    let prerelease: Bool?
    let publishedAt: String?
    let assets: [GitHubReleaseAssetDTO]?

    enum CodingKeys: String, CodingKey {
        case tagName = "tag_name"
        case name
        case body
        case htmlURL = "html_url"
        case draft
        case prerelease
        case publishedAt = "published_at"
        case assets
    }
}

@MainActor
final class UpdateChecker: ObservableObject {
    static let shared = UpdateChecker()

    static let repoURL = URL(string: "https://github.com/RuyimgByCN/pcm-power-gadget-macos")!
    static let issuesURL = URL(string: "https://github.com/RuyimgByCN/pcm-power-gadget-macos/issues")!
    static let latestReleaseAPIURL = URL(string: "https://api.github.com/repos/RuyimgByCN/pcm-power-gadget-macos/releases/latest")!

    @Published var state: UpdateCheckState = .idle
    @Published var isSheetPresented = false

    static let startupCheckKey = "pcm.checkUpdatesOnStartup"

    static var checksOnStartup: Bool {
        if UserDefaults.standard.object(forKey: startupCheckKey) == nil { return true }
        return UserDefaults.standard.bool(forKey: startupCheckKey)
    }

    private var hasCheckedOnStartup = false

    var currentVersion: String {
        let v = (Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String)?
            .trimmingCharacters(in: .whitespacesAndNewlines)
        return (v?.isEmpty == false) ? v! : "2.4.0"
    }

    var isMacOS12Build: Bool {
        let minOS = Bundle.main.infoDictionary?["LSMinimumSystemVersion"] as? String ?? ""
        return minOS.hasPrefix("12.")
    }

    private init() {}

    func checkOnStartupIfNeeded() {
        guard Self.checksOnStartup else { return }
        guard !hasCheckedOnStartup else { return }
        hasCheckedOnStartup = true
        Task { [weak self] in
            try? await Task.sleep(nanoseconds: 2_000_000_000)
            await self?.performCheck(userInitiated: false)
        }
    }

    func checkForUpdates(userInitiated: Bool = true) {
        Task { [weak self] in
            await self?.performCheck(userInitiated: userInitiated)
        }
    }

    func checkAndPresentSheet() {
        isSheetPresented = true
        checkForUpdates(userInitiated: true)
    }

    func openDownload(_ info: ReleaseUpdateInfo) {
        NSWorkspace.shared.open(info.directDownloadURL ?? info.releasePageURL)
    }

    func openReleasePage(_ info: ReleaseUpdateInfo) {
        NSWorkspace.shared.open(info.releasePageURL)
    }

    private func performCheck(userInitiated: Bool) async {
        if case .checking = state {
            return
        }
        if userInitiated {
            state = .checking
        }

        var request = URLRequest(
            url: Self.latestReleaseAPIURL,
            cachePolicy: .reloadIgnoringLocalCacheData,
            timeoutInterval: 10
        )
        request.setValue("application/vnd.github+json", forHTTPHeaderField: "Accept")
        request.setValue("PCM-Power-Gadget/\(currentVersion)", forHTTPHeaderField: "User-Agent")

        do {
            let (data, response) = try await URLSession.shared.data(for: request)
            guard let http = response as? HTTPURLResponse else {
                if userInitiated {
                    state = .failed(L10n.tr("update.error.invalid_response"))
                }
                return
            }

            guard http.statusCode == 200 else {
                if userInitiated {
                    if http.statusCode == 403 || http.statusCode == 429 {
                        state = .failed(L10n.tr("update.error.rate_limit"))
                    } else {
                        state = .failed(L10n.fmt("update.error.http_fmt", http.statusCode))
                    }
                }
                return
            }

            let dto = try JSONDecoder().decode(GitHubReleaseDTO.self, from: data)
            if dto.draft == true {
                if userInitiated {
                    state = .upToDate(latestVersion: currentVersion)
                }
                return
            }

            let remoteVersion = Self.normalizeVersionString(dto.tagName)
            guard !remoteVersion.isEmpty,
                  let releaseURL = URL(string: dto.htmlURL) else {
                if userInitiated {
                    state = .failed(L10n.tr("update.error.invalid_response"))
                }
                return
            }

            if Self.isNewerVersion(remoteVersion, than: currentVersion) {
                let selectedAsset = Self.selectMatchingDMGAsset(
                    from: dto.assets ?? [],
                    preferMacOS12: isMacOS12Build
                )
                let downloadURL = selectedAsset.flatMap { URL(string: $0.browserDownloadURL) }
                let trimmedTitle = (dto.name ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
                let trimmedNotes = (dto.body ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
                let info = ReleaseUpdateInfo(
                    version: remoteVersion,
                    tagName: dto.tagName,
                    title: trimmedTitle.isEmpty ? "PCM Power Gadget v\(remoteVersion)" : trimmedTitle,
                    notes: trimmedNotes,
                    releasePageURL: releaseURL,
                    directDownloadURL: downloadURL,
                    assetName: selectedAsset?.name,
                    publishedAt: dto.publishedAt
                )
                state = .updateAvailable(info)
            } else {
                state = .upToDate(latestVersion: remoteVersion)
            }
        } catch {
            if userInitiated {
                state = .failed(error.localizedDescription)
            }
        }
    }

    static func normalizeVersionString(_ raw: String) -> String {
        var s = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        if s.hasPrefix("v") || s.hasPrefix("V") {
            s.removeFirst()
        }
        return s
    }

    static func parseNumericComponents(_ version: String) -> [Int] {
        let cleaned = normalizeVersionString(version)
            .split(separator: "-", maxSplits: 1, omittingEmptySubsequences: true)
            .first
            .map(String.init) ?? ""
        guard !cleaned.isEmpty else { return [] }
        return cleaned.split(separator: ".").map { Int($0) ?? 0 }
    }

    static func isNewerVersion(_ candidate: String, than current: String) -> Bool {
        let lhs = parseNumericComponents(candidate)
        let rhs = parseNumericComponents(current)
        let count = max(lhs.count, rhs.count)
        guard count > 0 else { return false }
        for i in 0..<count {
            let a = i < lhs.count ? lhs[i] : 0
            let b = i < rhs.count ? rhs[i] : 0
            if a != b {
                return a > b
            }
        }
        return false
    }

    private static func selectMatchingDMGAsset(
        from assets: [GitHubReleaseAssetDTO],
        preferMacOS12: Bool
    ) -> GitHubReleaseAssetDTO? {
        let dmgs = assets.filter { $0.name.lowercased().hasSuffix(".dmg") }
        let preferredToken = preferMacOS12 ? "macos12" : "macos14"
        if let exact = dmgs.first(where: { $0.name.lowercased().contains(preferredToken) }) {
            return exact
        }
        return dmgs.first
    }
}

struct UpdateCheckSheet: View {
    @ObservedObject var checker: UpdateChecker
    let palette: ThemePalette

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(spacing: 10) {
                ZStack {
                    RoundedRectangle(cornerRadius: 9, style: .continuous)
                        .fill(palette.primaryAccent.opacity(0.15))
                        .frame(width: 32, height: 32)
                    Image(systemName: headerIconName)
                        .font(.system(size: 15, weight: .semibold))
                        .foregroundStyle(headerAccent)
                }

                VStack(alignment: .leading, spacing: 2) {
                    Text(L10n.tr("update.sheet.title"))
                        .font(.system(size: 15, weight: .semibold))
                    Text("v\(checker.currentVersion)")
                        .font(.system(size: 11, design: .monospaced))
                        .foregroundStyle(.secondary)
                }

                Spacer()

                Button(L10n.tr("update.close")) {
                    checker.isSheetPresented = false
                }
                .buttonStyle(.bordered)
                .keyboardShortcut(.cancelAction)
            }

            Divider()

            contentBody

            Spacer(minLength: 0)
        }
        .padding(18)
        .frame(width: 480)
        .frame(minHeight: 240, maxHeight: 460)
        .background(palette.windowBackground)
        .preferredColorScheme(ThemeManager.shared.current.preferredColorScheme)
    }

    private var headerIconName: String {
        switch checker.state {
        case .updateAvailable: return "arrow.down.circle.fill"
        case .upToDate: return "checkmark.circle.fill"
        case .failed: return "exclamationmark.triangle.fill"
        case .idle, .checking: return "arrow.triangle.2.circlepath.circle.fill"
        }
    }

    private var headerAccent: Color {
        switch checker.state {
        case .updateAvailable: return palette.powerColor
        case .upToDate: return palette.utilColor
        case .failed: return palette.tempColor
        case .idle, .checking: return palette.primaryAccent
        }
    }

    @ViewBuilder
    private var contentBody: some View {
        switch checker.state {
        case .idle, .checking:
            VStack(spacing: 12) {
                ProgressView()
                Text(L10n.tr("update.checking"))
                    .font(.system(size: 12.5))
                    .foregroundStyle(.secondary)
            }
            .frame(maxWidth: .infinity, minHeight: 150)

        case .upToDate(let latest):
            VStack(spacing: 12) {
                Image(systemName: "checkmark.seal.fill")
                    .font(.system(size: 32))
                    .foregroundStyle(palette.utilColor)
                Text(L10n.fmt("update.up_to_date_fmt", latest))
                    .font(.system(size: 13.5, weight: .semibold))
                Button {
                    checker.checkForUpdates(userInitiated: true)
                } label: {
                    Label(L10n.tr("update.check_button"), systemImage: "arrow.triangle.2.circlepath")
                }
                .buttonStyle(.bordered)
            }
            .frame(maxWidth: .infinity, minHeight: 150)

        case .failed(let message):
            VStack(spacing: 12) {
                Image(systemName: "exclamationmark.triangle.fill")
                    .font(.system(size: 28))
                    .foregroundStyle(palette.tempColor)
                Text(L10n.fmt("update.error.failed_fmt", message))
                    .font(.system(size: 12.5))
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
                HStack(spacing: 10) {
                    Button {
                        checker.checkForUpdates(userInitiated: true)
                    } label: {
                        Label(L10n.tr("update.retry"), systemImage: "arrow.triangle.2.circlepath")
                    }
                    .buttonStyle(.borderedProminent)
                    .tint(palette.primaryAccent)

                    Button(L10n.tr("update.view_release")) {
                        NSWorkspace.shared.open(UpdateChecker.repoURL.appendingPathComponent("releases"))
                    }
                    .buttonStyle(.bordered)
                }
            }
            .frame(maxWidth: .infinity, minHeight: 150)

        case .updateAvailable(let info):
            VStack(alignment: .leading, spacing: 10) {
                HStack(spacing: 8) {
                    Text(L10n.fmt("update.available_title_fmt", info.version))
                        .font(.system(size: 14, weight: .semibold))
                    Spacer()
                    Text(L10n.fmt("update.version_compare_fmt", checker.currentVersion, info.version))
                        .font(.system(size: 10.5, weight: .medium, design: .monospaced))
                        .monospacedDigit()
                        .foregroundStyle(palette.powerColor)
                        .padding(.horizontal, 8)
                        .padding(.vertical, 3)
                        .background(palette.powerColor.opacity(0.14), in: Capsule())
                }

                if let assetName = info.assetName {
                    Text(assetName)
                        .font(.system(size: 11, design: .monospaced))
                        .foregroundStyle(.secondary)
                }

                if !info.notes.isEmpty {
                    Text(L10n.tr("update.release_notes"))
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(.secondary)

                    ScrollView {
                        Text(info.notes)
                            .font(.system(size: 11.5))
                            .foregroundStyle(.primary)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .textSelection(.enabled)
                    }
                    .padding(10)
                    .frame(maxHeight: 210)
                    .background(palette.cardBackground, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                    .overlay(
                        RoundedRectangle(cornerRadius: 10, style: .continuous)
                            .strokeBorder(palette.cardBorder, lineWidth: 1)
                    )
                }

                HStack(spacing: 10) {
                    Button {
                        checker.openDownload(info)
                    } label: {
                        Label(L10n.tr("update.download_dmg"), systemImage: "arrow.down.circle.fill")
                    }
                    .buttonStyle(.borderedProminent)
                    .tint(palette.powerColor)

                    Button {
                        checker.openReleasePage(info)
                    } label: {
                        Label(L10n.tr("update.view_release"), systemImage: "safari")
                    }
                    .buttonStyle(.bordered)

                    Spacer()
                }
                .padding(.top, 2)
            }
        }
    }
}

struct MenuBarUpdateBanner: View {
    let info: ReleaseUpdateInfo
    let palette: ThemePalette
    let onOpen: () -> Void

    var body: some View {
        Button(action: onOpen) {
            HStack(spacing: 6) {
                Image(systemName: "arrow.down.circle.fill")
                    .font(.system(size: 11, weight: .semibold))
                Text(L10n.fmt("update.available_inline_fmt", info.version))
                    .font(.system(size: 11, weight: .semibold))
                Spacer()
                Image(systemName: "chevron.right")
                    .font(.system(size: 10, weight: .semibold))
            }
            .foregroundStyle(palette.powerColor)
            .padding(.horizontal, 9)
            .padding(.vertical, 6)
            .background(palette.powerColor.opacity(0.12), in: RoundedRectangle(cornerRadius: 8, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .strokeBorder(palette.powerColor.opacity(0.28), lineWidth: 0.8)
            )
            .contentShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
        }
        .buttonStyle(.plain)
    }
}
