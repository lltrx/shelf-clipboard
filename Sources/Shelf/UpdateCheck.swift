import Foundation

/// A version like 2.1.0 or 2.1.0-beta.3 (a leading "v" is fine), ordered the way semantic versioning
/// orders them: 2.1.0-beta.2 < 2.1.0-beta.10 < 2.1.0 < 2.1.1. Foundation only, so it can be unit tested.
struct AppVersion: Comparable, CustomStringConvertible {
    let numbers: [Int]         // 2, 1, 0
    let prerelease: [String]   // "beta", "3"; empty for a release

    init?(_ string: String) {
        var text = string.trimmingCharacters(in: .whitespaces)
        if text.hasPrefix("v") || text.hasPrefix("V") { text.removeFirst() }
        text = String(text.split(separator: "+", maxSplits: 1, omittingEmptySubsequences: false).first ?? "")  // build metadata
        let parts = text.split(separator: "-", maxSplits: 1, omittingEmptySubsequences: false)
        guard let core = parts.first, !core.isEmpty else { return nil }
        var numbers: [Int] = []
        for piece in core.split(separator: ".", omittingEmptySubsequences: false) {
            guard let number = Int(piece), number >= 0 else { return nil }
            numbers.append(number)
        }
        guard (1...4).contains(numbers.count) else { return nil }
        self.numbers = numbers
        if parts.count == 2 {
            let identifiers = parts[1].split(separator: ".", omittingEmptySubsequences: false).map(String.init)
            guard !identifiers.contains(where: \.isEmpty) else { return nil }
            prerelease = identifiers
        } else {
            prerelease = []
        }
    }

    var isPrerelease: Bool { !prerelease.isEmpty }

    /// "2.1": the release series, which shares one What's New screen.
    var series: String { "\(numbers[0]).\(numbers.count > 1 ? numbers[1] : 0)" }

    var description: String {
        numbers.map(String.init).joined(separator: ".") + (prerelease.isEmpty ? "" : "-" + prerelease.joined(separator: "."))
    }

    private func number(_ i: Int) -> Int { i < numbers.count ? numbers[i] : 0 }

    static func == (a: AppVersion, b: AppVersion) -> Bool { !(a < b) && !(b < a) }

    static func < (a: AppVersion, b: AppVersion) -> Bool {
        for i in 0..<max(a.numbers.count, b.numbers.count) where a.number(i) != b.number(i) {
            return a.number(i) < b.number(i)
        }
        switch (a.isPrerelease, b.isPrerelease) {
        case (false, _): return false              // a release comes after its betas
        case (true, false): return true
        case (true, true):
            for (x, y) in zip(a.prerelease, b.prerelease) where x != y {
                switch (Int(x), Int(y)) {
                case let (i?, j?): return i < j
                case (.some, nil): return true     // numbers come before words
                case (nil, .some): return false
                case (nil, nil): return x < y
                }
            }
            return a.prerelease.count < b.prerelease.count
        }
    }
}

/// Which releases the update check tells you about.
enum UpdateChannel: String, CaseIterable {
    case stable, beta

    var title: String { self == .stable ? "Releases" : "Releases and betas" }
}

/// One release on GitHub, as the update check reads it.
struct Release: Equatable {
    let version: AppVersion
    let tag: String
    let page: URL
    let notes: String
}

/// The update check's decisions, without the network: what the GitHub releases list says, which
/// release is newer than this one, and when to ask again. The asking itself is in Updater.swift,
/// the only place in Shelf that uses the network.
enum UpdateCheck {
    /// The releases, newest first. One unauthenticated request; nothing about you or your Mac is sent.
    static let releasesURL = URL(string: "https://api.github.com/repos/lltrx/shelf-clipboard/releases?per_page=20")!
    static let releasesPage = URL(string: "https://github.com/lltrx/shelf-clipboard/releases")!
    static let interval: TimeInterval = 24 * 60 * 60

    private struct GitHubRelease: Decodable {
        let tag_name: String
        let html_url: String?
        let body: String?
        let draft: Bool?
        let prerelease: Bool?
    }

    /// The published releases in GitHub's answer (drafts and unreadable tags left out).
    static func releases(from data: Data) -> [Release] {
        guard let list = try? JSONDecoder().decode([GitHubRelease].self, from: data) else { return [] }
        return list.compactMap { release in
            guard release.draft != true, let version = AppVersion(release.tag_name) else { return nil }
            // GitHub's own flag wins: a tag like v2.1.0 marked pre-release is still a beta.
            if release.prerelease == true && !version.isPrerelease, let beta = AppVersion(release.tag_name + "-pre") {
                return Release(version: beta, tag: release.tag_name, page: page(release.html_url), notes: release.body ?? "")
            }
            return Release(version: version, tag: release.tag_name, page: page(release.html_url), notes: release.body ?? "")
        }
    }

    private static func page(_ string: String?) -> URL {
        string.flatMap(URL.init(string:)) ?? releasesPage
    }

    /// The newest release on the channel: betas count only on the beta channel.
    static func newest(in releases: [Release], channel: UpdateChannel) -> Release? {
        releases.filter { channel == .beta || !$0.version.isPrerelease }.max { $0.version < $1.version }
    }

    /// The release to tell you about: newer than this one, on your channel, and not one you skipped.
    static func available(current: AppVersion, releases: [Release], channel: UpdateChannel, skipped: String?) -> Release? {
        guard let newest = newest(in: releases, channel: channel), current < newest.version else { return nil }
        if let skipped, let version = AppVersion(skipped), version == newest.version { return nil }
        return newest
    }

    /// A day after the last check (or never checked, or a clock that went backwards).
    static func isDue(lastCheck: Date?, now: Date) -> Bool {
        guard let lastCheck else { return true }
        let elapsed = now.timeIntervalSince(lastCheck)
        return elapsed >= interval || elapsed < 0
    }

    /// Someone running a beta hears about betas, unless they choose otherwise.
    static func defaultChannel(for current: AppVersion) -> UpdateChannel {
        current.isPrerelease ? .beta : .stable
    }
}
