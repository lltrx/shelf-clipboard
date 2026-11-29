import Foundation

/// The welcome guide's screens, in order.
enum GuideStep: Int, CaseIterable, Comparable {
    case welcome, tryIt, autoPaste, personalize, tour, done

    var next: GuideStep? { GuideStep(rawValue: rawValue + 1) }
    var previous: GuideStep? { GuideStep(rawValue: rawValue - 1) }

    static func < (a: GuideStep, b: GuideStep) -> Bool { a.rawValue < b.rawValue }
}

/// What Shelf shows when it starts.
enum LaunchGuide: Equatable {
    case welcome     // the first time: the whole guide
    case whatsNew    // updated to a version with something to tell: one screen
    case nothing
}

/// Decides which guide to show at launch. Foundation only, so it can be unit tested.
enum GuideFlow {
    /// UserDefaults: the version that last showed (or skipped) a guide.
    static let seenKey = "guideSeenVersion"

    /// The release series with a What's New screen. Versions of other series show nothing on update.
    static let whatsNewSeries = "2.1"

    /// - Parameters:
    ///   - current: this version (CFBundleShortVersionString).
    ///   - lastSeen: the version that last showed a guide; nil before 2.1, which added the guide.
    ///   - existingUser: Shelf was used before this launch (see `isExistingUser`).
    static func atLaunch(current: String, lastSeen: String?, existingUser: Bool) -> LaunchGuide {
        guard let now = AppVersion(current) else { return .nothing }
        guard let lastSeen, let seen = AppVersion(lastSeen) else {
            return existingUser ? whatsNew(now, after: nil) : .welcome
        }
        return whatsNew(now, after: seen)
    }

    private static func whatsNew(_ now: AppVersion, after seen: AppVersion?) -> LaunchGuide {
        guard now.series == whatsNewSeries else { return .nothing }
        // Already shown for this series (a beta of it counts), or this is an older version than one used before.
        if let seen, seen.series == now.series || now < seen { return .nothing }
        return .whatsNew
    }

    /// Someone who used Shelf before: there's history, or a setting was saved. macOS's own keys
    /// (window and menu bar positions) don't count.
    static func isExistingUser(historyCount: Int, defaultsKeys: [String]) -> Bool {
        historyCount > 0 || defaultsKeys.contains { key in
            key != seenKey && !key.hasPrefix("NS") && !key.hasPrefix("Apple") && !key.hasPrefix("com.apple")
        }
    }

    /// The keys of a shortcut as keycaps: "⌥⇧⌘V" → ⌥ ⇧ ⌘ V, "⌘Space" → ⌘ Space.
    static func keycaps(_ display: String) -> [String] {
        var caps: [String] = []
        var rest = Substring(display)
        while let first = rest.first, "⌃⌥⇧⌘".contains(first) {
            caps.append(String(first))
            rest = rest.dropFirst()
        }
        if !rest.isEmpty { caps.append(String(rest)) }
        return caps
    }
}
