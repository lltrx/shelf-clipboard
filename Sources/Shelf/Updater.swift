import AppKit

/// The update check, and the only network code in Shelf (a test makes sure it stays that way).
///
/// Once a day, if "Tell me when there's an update" is on (it is unless you turn it off), Shelf asks
/// GitHub for the list of Shelf's releases: one HTTPS request to api.github.com, with no cookies, no
/// account and nothing about you or your Mac in it beyond "Shelf/2.1.0" as the user agent, which
/// GitHub requires. Nothing you copy is ever sent anywhere. When there's a newer release, the menu bar
/// icon gets a dot and the menu and the shelf say so; installing it is always your click.
final class Updater {
    static let enabledKey = "checkForUpdates"
    static let channelKey = "updateChannel"
    static let skippedKey = "skippedUpdate"
    static let lastCheckKey = "lastUpdateCheck"
    private static let cacheKey = "lastReleaseList"   // GitHub's last answer, so a restart remembers it

    let current: AppVersion
    /// The newer release to tell you about, if any. Changes call `onChange`.
    private(set) var available: Release?
    var onChange: (Release?) -> Void = { _ in }
    private var timer: Timer?
    private var checking = false
    private var waiting: [(Release?, Bool) -> Void] = []

    init(currentVersion: String) {
        current = AppVersion(currentVersion) ?? AppVersion("0")!
    }

    static var enabled: Bool { UserDefaults.standard.object(forKey: enabledKey) as? Bool ?? true }

    var channel: UpdateChannel {
        UserDefaults.standard.string(forKey: Self.channelKey).flatMap(UpdateChannel.init(rawValue:))
            ?? UpdateCheck.defaultChannel(for: current)
    }

    /// At launch: what the last check found (no network), a check a minute later if a day has
    /// passed, and a look every hour after that.
    func start() {
        evaluate(cached(), force: false)
        timer?.invalidate()
        timer = Timer.scheduledTimer(withTimeInterval: 3600, repeats: true) { [weak self] _ in self?.checkIfDue() }
        timer?.tolerance = 300
        DispatchQueue.main.asyncAfter(deadline: .now() + 60) { [weak self] in self?.checkIfDue() }
    }

    private func checkIfDue() {
        guard Self.enabled,
              UpdateCheck.isDue(lastCheck: UserDefaults.standard.object(forKey: Self.lastCheckKey) as? Date, now: Date())
        else { return }
        check { _, _ in }
    }

    /// Asks GitHub now. `done` gets the newer release (if any) and whether GitHub answered. Check Now
    /// in Settings calls this even when the daily check is off.
    func check(done: @escaping (Release?, Bool) -> Void) {
        waiting.append(done)
        guard !checking else { return }   // the answer to the check under way goes to both
        checking = true
        var request = URLRequest(url: UpdateCheck.releasesURL, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 20)
        request.setValue("application/vnd.github+json", forHTTPHeaderField: "Accept")
        request.setValue("Shelf/\(current)", forHTTPHeaderField: "User-Agent")
        let session = URLSession(configuration: .ephemeral)   // no cookies, no cache
        session.dataTask(with: request) { [weak self] data, response, _ in
            DispatchQueue.main.async {
                guard let self else { return }
                self.checking = false
                let waiting = self.waiting
                self.waiting = []
                guard (response as? HTTPURLResponse)?.statusCode == 200, let data,
                      !UpdateCheck.releases(from: data).isEmpty else {
                    waiting.forEach { $0(nil, false) }
                    return
                }
                UserDefaults.standard.set(Date(), forKey: Self.lastCheckKey)
                UserDefaults.standard.set(data, forKey: Self.cacheKey)
                let found = self.evaluate(data, force: true)
                waiting.forEach { $0(found, true) }
            }
        }.resume()
        session.finishTasksAndInvalidate()
    }

    /// Settings changed (on or off, the channel) or a version was skipped: decide again from the last answer.
    func refresh() {
        evaluate(cached(), force: false)
    }

    func skip(_ release: Release) {
        UserDefaults.standard.set(release.version.description, forKey: Self.skippedKey)
        refresh()
    }

    private func cached() -> Data? { UserDefaults.standard.data(forKey: Self.cacheKey) }

    /// `force`: a check you asked for counts even with the daily check off.
    @discardableResult
    private func evaluate(_ data: Data?, force: Bool) -> Release? {
        var found: Release?
        if let data, Self.enabled || force {
            found = UpdateCheck.available(current: current, releases: UpdateCheck.releases(from: data), channel: channel,
                                          skipped: UserDefaults.standard.string(forKey: Self.skippedKey))
        }
        if found != available {
            available = found
            onChange(found)
        }
        return found
    }

    // MARK: Installing

    /// The Homebrew cask Shelf was installed with, if it was.
    static var homebrewCask: String? {
        for prefix in ["/opt/homebrew", "/usr/local"] {
            for cask in ["shelf-clipboard@beta", "shelf-clipboard"]
            where FileManager.default.fileExists(atPath: "\(prefix)/Caskroom/\(cask)") {
                return cask
            }
        }
        return nil
    }

    /// Installed with Homebrew: Terminal runs `brew upgrade` for Shelf's cask once Shelf has quit,
    /// then opens the new Shelf. Otherwise the release's page opens, to download it.
    func install(_ release: Release) {
        guard let cask = Self.homebrewCask else {
            NSWorkspace.shared.open(release.page)
            return
        }
        // Betas aren't notarized, so macOS would block the new one; the beta cask's notes say to do this.
        let unquarantine = cask.hasSuffix("@beta") ? "xattr -dr com.apple.quarantine /Applications/Shelf.app 2>/dev/null\n" : ""
        let script = """
        #!/bin/zsh
        # Written by Shelf to update itself with Homebrew. It's safe to delete.
        echo "Updating Shelf to \(release.version)…"
        for i in {1..40}; do pgrep -xq Shelf || break; sleep 0.25; done
        BREW=/opt/homebrew/bin/brew
        [ -x "$BREW" ] || BREW=/usr/local/bin/brew
        "$BREW" update        # Homebrew refreshes its casks only once a day on its own
        "$BREW" upgrade --cask lltrx/tap/\(cask)
        \(unquarantine)open -a Shelf
        """
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("Update Shelf.command")
        do {
            try script.write(to: url, atomically: true, encoding: .utf8)
            try FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: url.path)
        } catch {
            NSWorkspace.shared.open(release.page)
            return
        }
        NSWorkspace.shared.open(url)
        // Quit, so Homebrew can replace Shelf and `open` starts the new one.
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.8) { NSApp.terminate(nil) }
    }
}
