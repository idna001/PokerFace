// Updates from GitHub Releases: check, announce, install, relaunch.
//
// The only network access PokerFace has. It asks GitHub for the latest release, and only
// after you click "Install" downloads PokerFace.zip, checks it and swaps the app in place.

import AppKit
import CryptoKit
import Security
import UserNotifications

struct Release {
    let version: String
    let notes: String
    let zip: URL
    let sha256: String
}

enum UpdateError: Error {
    case noRelease, network, badRelease, checksum, invalidApp, cannotReplace
}

// MARK: - Check, download, verify, replace (no UI)

enum UpdateCore {
    static let assetName = "PokerFace.zip"

    /// GitHub's "latest release" (drafts and pre-releases are never returned here).
    private static var feed: URL {
        #if UPDATE_TEST // never set in normal builds, see README "Testing"
        if let s = ProcessInfo.processInfo.environment["POKERFACE_FEED"], let u = URL(string: s) { return u }
        #endif
        return URL(string: "https://api.github.com/repos/idna001/PokerFace/releases/latest")!
    }

    private static func isTrustedSource(_ url: URL) -> Bool {
        #if UPDATE_TEST
        if url.host == "127.0.0.1" { return true }
        #endif
        return url.scheme == "https" && url.host == "github.com"
            && url.path.hasPrefix("/idna001/PokerFace/releases/download/")
    }

    static var currentVersion: String {
        Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "0"
    }

    /// "1.10.0" is newer than "1.9.2". Anything that isn't plain numbers is never newer.
    static func isNewer(_ a: String, than b: String) -> Bool {
        func parts(_ s: String) -> [Int]? {
            let p = s.split(separator: ".", omittingEmptySubsequences: false).map { Int($0) }
            return p.contains(nil) ? nil : p.compactMap { $0 }
        }
        guard let x = parts(a), let y = parts(b) else { return false }
        for i in 0..<max(x.count, y.count) {
            let l = i < x.count ? x[i] : 0, r = i < y.count ? y[i] : 0
            if l != r { return l > r }
        }
        return false
    }

    /// The latest release if it is newer than this app, otherwise nil.
    static func check() async throws -> Release? {
        struct Response: Decodable {
            struct Asset: Decodable { let name: String; let browser_download_url: URL; let digest: String? }
            let tag_name: String
            let body: String?
            let assets: [Asset]
        }
        var request = URLRequest(url: feed, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 20)
        request.setValue("application/vnd.github+json", forHTTPHeaderField: "Accept")
        guard let (data, response) = try? await URLSession.shared.data(for: request) else { throw UpdateError.network }
        let status = (response as? HTTPURLResponse)?.statusCode
        if status == 404 { throw UpdateError.noRelease }
        guard status == 200 else { throw UpdateError.network }
        guard let r = try? JSONDecoder().decode(Response.self, from: data) else { throw UpdateError.badRelease }

        let version = r.tag_name.hasPrefix("v") ? String(r.tag_name.dropFirst()) : r.tag_name
        guard isNewer(version, than: currentVersion) else { return nil }
        // GitHub computes the digest itself when the file is uploaded. No digest, no install.
        guard let asset = r.assets.first(where: { $0.name == assetName }),
              let digest = asset.digest, digest.hasPrefix("sha256:"),
              isTrustedSource(asset.browser_download_url) else { throw UpdateError.badRelease }
        return Release(version: version, notes: r.body ?? "", zip: asset.browser_download_url,
                       sha256: String(digest.dropFirst("sha256:".count)).lowercased())
    }

    /// Downloads and checks the release, then swaps it in for the running app.
    /// Any failure before the swap leaves the installed app untouched.
    static func install(_ release: Release) async throws {
        let target = Bundle.main.bundleURL
        let fm = FileManager.default
        // Same volume as the app, so the swap is a rename. Also fails early without write access.
        guard target.pathExtension == "app", !target.path.contains("/AppTranslocation/"),
              fm.isWritableFile(atPath: target.deletingLastPathComponent().path),
              let work = try? fm.url(for: .itemReplacementDirectory, in: .userDomainMask,
                                     appropriateFor: target, create: true) else { throw UpdateError.cannotReplace }
        defer { try? fm.removeItem(at: work) }

        guard let (file, response) = try? await URLSession.shared.download(from: release.zip),
              (response as? HTTPURLResponse)?.statusCode == 200 else { throw UpdateError.network }
        defer { try? fm.removeItem(at: file) }
        guard let data = try? Data(contentsOf: file, options: .mappedIfSafe) else { throw UpdateError.network }
        let sum = SHA256.hash(data: data).map { String(format: "%02x", $0) }.joined()
        guard sum == release.sha256 else { throw UpdateError.checksum }

        let unpacked = work.appendingPathComponent("unpacked")
        guard await run("/usr/bin/ditto", ["-x", "-k", file.path, unpacked.path]) else { throw UpdateError.invalidApp }
        let newApp = unpacked.appendingPathComponent("PokerFace.app")
        guard isValid(newApp, version: release.version) else { throw UpdateError.invalidApp }

        do { _ = try fm.replaceItemAt(target, withItemAt: newApp) } catch {
            NSLog("PokerFace: replacing the app failed: \(error)")
            throw UpdateError.cannotReplace
        }
    }

    /// Same app, expected version, intact code signature.
    private static func isValid(_ app: URL, version: String) -> Bool {
        // Read the plist directly: Bundle caches by path.
        guard let info = NSDictionary(contentsOf: app.appendingPathComponent("Contents/Info.plist")),
              info["CFBundleIdentifier"] as? String == Bundle.main.bundleIdentifier,
              info["CFBundleShortVersionString"] as? String == version else { return false }
        var code: SecStaticCode?
        guard SecStaticCodeCreateWithPath(app as CFURL, [], &code) == errSecSuccess, let code else { return false }
        let flags = SecCSFlags(rawValue: kSecCSCheckAllArchitectures | kSecCSStrictValidate | kSecCSCheckNestedCode)
        return SecStaticCodeCheckValidity(code, flags, nil) == errSecSuccess
    }

    @discardableResult
    static func run(_ tool: String, _ arguments: [String]) async -> Bool {
        await withCheckedContinuation { done in
            let p = Process()
            p.executableURL = URL(fileURLWithPath: tool)
            p.arguments = arguments
            p.terminationHandler = { done.resume(returning: $0.terminationStatus == 0) }
            do { try p.run() } catch {
                p.terminationHandler = nil
                done.resume(returning: false)
            }
        }
    }
}

// MARK: - Menu, notification, dialogs

@MainActor
final class Updater: NSObject, UNUserNotificationCenterDelegate {
    /// False while the Mac pretends to be off: nothing may pop up or restart then.
    var isIdle: () -> Bool = { true }
    /// Called right before PokerFace restarts into the new version.
    var willRelaunch: () -> Void = {}

    private let item: NSMenuItem
    private var available: Release? { didSet { updateItem() } }
    private var checking = false
    private var installing = false // from the install question until the restart
    private var busy: Bool { checking || installing }
    private var lastCheck = Date.distantPast
    private var announced: String?
    private var timer: Timer?

    init(item: NSMenuItem) {
        self.item = item
        super.init()
        item.target = self
        item.action = #selector(menuClicked)
        updateItem()
    }

    func start() {
        UNUserNotificationCenter.current().delegate = self
        timer = Timer.scheduledTimer(withTimeInterval: Config.updateTick, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.checkInBackground() }
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + Config.updateFirstCheck) { [weak self] in
            self?.checkInBackground()
        }
    }

    private func updateItem() {
        item.title = available.map { L10n.installUpdate($0.version) } ?? L10n.checkForUpdates
    }

    private var mayInterrupt: Bool { isIdle() && !System.isScreenLocked }

    /// Silent unless there is something new. Being offline is not worth a message.
    func checkInBackground() {
        guard Prefs.autoCheckUpdates, !busy, mayInterrupt,
              Date().timeIntervalSince(lastCheck) >= Config.updateInterval else { return }
        checking = true
        Task {
            defer { checking = false }
            do {
                available = try await UpdateCore.check()
                lastCheck = Date()
            } catch {
                NSLog("PokerFace: update check failed: \(error)")
                return
            }
            if let release = available, announced != release.version { await announce(release) }
        }
    }

    private func announce(_ release: Release) async {
        let center = UNUserNotificationCenter.current()
        let allowed = (try? await center.requestAuthorization(options: [.alert])) ?? false
        guard mayInterrupt else { return } // the menu item is there; try again next time
        announced = release.version
        guard allowed else { offer(release); return }
        let content = UNMutableNotificationContent()
        content.title = L10n.updateTitle(release.version)
        content.body = L10n.updateClick
        try? await center.add(UNNotificationRequest(identifier: "update", content: content, trigger: nil))
    }

    /// From the menu or pokerface://update: always answers, also with "up to date".
    @objc func menuClicked() {
        guard !busy, isIdle() else { return }
        if let available { offer(available); return }
        checking = true
        Task {
            var failure: Error?
            do {
                available = try await UpdateCore.check()
                lastCheck = Date()
            } catch { failure = error }
            checking = false
            guard isIdle() else { return }
            if let failure {
                show(L10n.updateFailed, L10n.reason(failure))
            } else if let available {
                announced = available.version
                offer(available)
            } else {
                show(L10n.upToDate, L10n.upToDateText(UpdateCore.currentVersion))
            }
        }
    }

    private func offer(_ release: Release) {
        guard !installing, isIdle() else { return }
        installing = true
        let notes = release.notes.trimmingCharacters(in: .whitespacesAndNewlines)
        let install = ask(L10n.updateTitle(release.version),
                          L10n.updateText(UpdateCore.currentVersion) + (notes.isEmpty ? "" : "\n\n" + String(notes.prefix(600))),
                          L10n.installNow, L10n.later)
        guard install else { installing = false; return }
        item.title = L10n.installing
        item.action = nil // greyed out meanwhile
        Task {
            do {
                try await UpdateCore.install(release)
                relaunch()
            } catch {
                NSLog("PokerFace: update failed: \(error)")
                installing = false
                item.action = #selector(menuClicked)
                updateItem()
                if isIdle() { show(L10n.updateFailed, L10n.reason(error)) }
            }
        }
    }

    /// The new version is already in place. Never restart in the middle of a bluff.
    private func relaunch() {
        guard isIdle() else {
            DispatchQueue.main.asyncAfter(deadline: .now() + 5) { [weak self] in self?.relaunch() }
            return
        }
        willRelaunch()
        let configuration = NSWorkspace.OpenConfiguration()
        configuration.createsNewApplicationInstance = true
        configuration.activates = false
        NSWorkspace.shared.openApplication(at: Bundle.main.bundleURL, configuration: configuration) { _, error in
            DispatchQueue.main.async {
                guard let error else { NSApp.terminate(nil); return }
                // Keep running (still the old version) instead of silently disappearing.
                NSLog("PokerFace: relaunch failed: \(error)")
                self.item.title = L10n.relaunchFailed
                self.show(L10n.relaunchFailed, L10n.relaunchFailedText)
            }
        }
    }

    // MARK: Dialogs

    @discardableResult
    private func ask(_ title: String, _ text: String, _ buttons: String...) -> Bool {
        NSApp.activate(ignoringOtherApps: true)
        let alert = NSAlert()
        alert.messageText = title
        alert.informativeText = text
        buttons.forEach { alert.addButton(withTitle: $0) }
        return alert.runModal() == .alertFirstButtonReturn
    }

    private func show(_ title: String, _ text: String) { ask(title, text, "OK") }

    // MARK: Notification clicked

    nonisolated func userNotificationCenter(_ center: UNUserNotificationCenter,
                                            didReceive response: UNNotificationResponse) async {
        await MainActor.run { DispatchQueue.main.async { self.menuClicked() } }
    }

    nonisolated func userNotificationCenter(_ center: UNUserNotificationCenter,
                                            willPresent notification: UNNotification) async -> UNNotificationPresentationOptions {
        [.banner, .list]
    }
}
