import XCTest
@testable import Shelf

final class UpdateCheckTests: XCTestCase {
    private func v(_ s: String) -> AppVersion { AppVersion(s)! }

    func testParsesVersions() {
        XCTAssertEqual(v("2.1.0").numbers, [2, 1, 0])
        XCTAssertEqual(v("v2.1.0-beta.3").prerelease, ["beta", "3"])
        XCTAssertEqual(v("2.1.0+12").description, "2.1.0")
        XCTAssertEqual(v("2.1.0-beta.3").description, "2.1.0-beta.3")
        XCTAssertEqual(v("2.1.0-beta.3").series, "2.1")
        XCTAssertNil(AppVersion(""))
        XCTAssertNil(AppVersion("two"))
        XCTAssertNil(AppVersion("2..1"))
        XCTAssertNil(AppVersion("2.1.0-"))
        XCTAssertNil(AppVersion("2.1.0-beta..1"))
    }

    func testOrdersVersionsLikeSemver() {
        let ordered = ["1.9.9", "2.0.0-beta.1", "2.0.0-beta.2", "2.0.0-beta.10", "2.0.0-rc.1", "2.0.0", "2.0.1", "2.1.0-beta.1", "2.1.0", "10.0.0"]
        for (a, b) in zip(ordered, ordered.dropFirst()) {
            XCTAssertLessThan(v(a), v(b), "\(a) < \(b)")
            XCTAssertFalse(v(b) < v(a), "not \(b) < \(a)")
        }
        XCTAssertEqual(v("2.1"), v("2.1.0"))
        XCTAssertEqual(v("v2.1.0"), v("2.1.0"))
        XCTAssertLessThan(v("2.0.0-beta"), v("2.0.0-beta.1"))   // fewer identifiers first
        XCTAssertLessThan(v("2.0.0-1"), v("2.0.0-beta"))        // numbers before words
    }

    private let json = """
    [
      {"tag_name": "v2.2.0-beta.1", "html_url": "https://github.com/lltrx/shelf-clipboard/releases/tag/v2.2.0-beta.1",
       "body": "Beta notes", "draft": false, "prerelease": true},
      {"tag_name": "v2.1.1", "html_url": "https://github.com/lltrx/shelf-clipboard/releases/tag/v2.1.1",
       "body": "## Fixed\\n- Things", "draft": false, "prerelease": false},
      {"tag_name": "v2.3.0", "html_url": null, "body": null, "draft": true, "prerelease": false},
      {"tag_name": "nightly", "draft": false, "prerelease": true},
      {"tag_name": "v2.1.0", "html_url": "https://github.com/lltrx/shelf-clipboard/releases/tag/v2.1.0",
       "body": "", "draft": false, "prerelease": false}
    ]
    """

    func testReadsGitHubReleases() {
        let releases = UpdateCheck.releases(from: Data(json.utf8))
        XCTAssertEqual(releases.map(\.tag), ["v2.2.0-beta.1", "v2.1.1", "v2.1.0"])   // no draft, no unreadable tag
        XCTAssertEqual(releases[1].notes, "## Fixed\n- Things")
        XCTAssertEqual(releases[1].page.absoluteString, "https://github.com/lltrx/shelf-clipboard/releases/tag/v2.1.1")
        XCTAssertTrue(UpdateCheck.releases(from: Data("not json".utf8)).isEmpty)
        XCTAssertTrue(UpdateCheck.releases(from: Data(#"{"message": "API rate limit exceeded"}"#.utf8)).isEmpty)
    }

    func testAPreReleaseFlagMakesItABeta() {
        let data = Data(#"[{"tag_name": "v2.4.0", "draft": false, "prerelease": true}]"#.utf8)
        let releases = UpdateCheck.releases(from: data)
        XCTAssertEqual(releases.count, 1)
        XCTAssertTrue(releases[0].version.isPrerelease)
        XCTAssertNil(UpdateCheck.newest(in: releases, channel: .stable))
        XCTAssertEqual(releases[0].page, UpdateCheck.releasesPage)
    }

    func testPicksTheNewestOnEachChannel() {
        let releases = UpdateCheck.releases(from: Data(json.utf8))
        XCTAssertEqual(UpdateCheck.newest(in: releases, channel: .stable)?.tag, "v2.1.1")
        XCTAssertEqual(UpdateCheck.newest(in: releases, channel: .beta)?.tag, "v2.2.0-beta.1")
    }

    func testTellsAboutNewerReleasesOnly() {
        let releases = UpdateCheck.releases(from: Data(json.utf8))
        XCTAssertEqual(UpdateCheck.available(current: v("2.1.0"), releases: releases, channel: .stable, skipped: nil)?.tag, "v2.1.1")
        XCTAssertNil(UpdateCheck.available(current: v("2.1.1"), releases: releases, channel: .stable, skipped: nil))
        XCTAssertNil(UpdateCheck.available(current: v("2.2.0"), releases: releases, channel: .beta, skipped: nil))
        // A beta of 2.1.1 hears about 2.1.1 itself.
        XCTAssertEqual(UpdateCheck.available(current: v("2.1.1-beta.2"), releases: releases, channel: .stable, skipped: nil)?.tag, "v2.1.1")
        XCTAssertEqual(UpdateCheck.available(current: v("2.1.1"), releases: releases, channel: .beta, skipped: nil)?.tag, "v2.2.0-beta.1")
        XCTAssertNil(UpdateCheck.available(current: v("2.1.0"), releases: [], channel: .stable, skipped: nil))
    }

    func testSkippedVersionIsQuietUntilANewerOne() {
        let releases = UpdateCheck.releases(from: Data(json.utf8))
        XCTAssertNil(UpdateCheck.available(current: v("2.1.0"), releases: releases, channel: .stable, skipped: "2.1.1"))
        XCTAssertNil(UpdateCheck.available(current: v("2.1.0"), releases: releases, channel: .stable, skipped: "v2.1.1"))
        // Skipping 2.1.1 doesn't hide the beta after it.
        XCTAssertEqual(UpdateCheck.available(current: v("2.1.0"), releases: releases, channel: .beta, skipped: "2.1.1")?.tag, "v2.2.0-beta.1")
    }

    func testChecksOnceADay() {
        let now = Date(timeIntervalSince1970: 1_800_000_000)
        XCTAssertTrue(UpdateCheck.isDue(lastCheck: nil, now: now))
        XCTAssertFalse(UpdateCheck.isDue(lastCheck: now.addingTimeInterval(-3600), now: now))
        XCTAssertTrue(UpdateCheck.isDue(lastCheck: now.addingTimeInterval(-UpdateCheck.interval), now: now))
        XCTAssertTrue(UpdateCheck.isDue(lastCheck: now.addingTimeInterval(3600), now: now))   // the clock went back
    }

    func testBetaUsersDefaultToTheBetaChannel() {
        XCTAssertEqual(UpdateCheck.defaultChannel(for: v("2.1.0")), .stable)
        XCTAssertEqual(UpdateCheck.defaultChannel(for: v("2.1.0-beta.1")), .beta)
    }
}
