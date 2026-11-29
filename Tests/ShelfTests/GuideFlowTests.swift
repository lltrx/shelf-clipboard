import XCTest
@testable import Shelf

final class GuideFlowTests: XCTestCase {
    func testNewUserGetsTheWelcome() {
        XCTAssertEqual(GuideFlow.atLaunch(current: "2.1.0", lastSeen: nil, existingUser: false), .welcome)
        // Whatever the version: the guide is for anyone new.
        XCTAssertEqual(GuideFlow.atLaunch(current: "2.4.0", lastSeen: nil, existingUser: false), .welcome)
    }

    func testUpdatingFromBeforeTheGuideShowsWhatsNew() {
        XCTAssertEqual(GuideFlow.atLaunch(current: "2.1.0", lastSeen: nil, existingUser: true), .whatsNew)
        XCTAssertEqual(GuideFlow.atLaunch(current: "2.1.0-beta.1", lastSeen: nil, existingUser: true), .whatsNew)
    }

    func testWhatsNewOncePerSeries() {
        XCTAssertEqual(GuideFlow.atLaunch(current: "2.1.0", lastSeen: "2.1.0", existingUser: true), .nothing)
        XCTAssertEqual(GuideFlow.atLaunch(current: "2.1.0", lastSeen: "2.1.0-beta.2", existingUser: true), .nothing)
        XCTAssertEqual(GuideFlow.atLaunch(current: "2.1.3", lastSeen: "2.1.0", existingUser: true), .nothing)
    }

    func testLaterSeriesWithoutNotesShowNothing() {
        XCTAssertEqual(GuideFlow.atLaunch(current: "2.2.0", lastSeen: "2.1.0", existingUser: true), .nothing)
        XCTAssertEqual(GuideFlow.atLaunch(current: "2.2.0", lastSeen: nil, existingUser: true), .nothing)
    }

    func testGoingBackToAnOlderVersionShowsNothing() {
        XCTAssertEqual(GuideFlow.atLaunch(current: "2.1.0", lastSeen: "2.3.0", existingUser: true), .nothing)
    }

    func testUnreadableVersionShowsNothing() {
        XCTAssertEqual(GuideFlow.atLaunch(current: "?", lastSeen: nil, existingUser: false), .nothing)
    }

    func testExistingUser() {
        XCTAssertTrue(GuideFlow.isExistingUser(historyCount: 3, defaultsKeys: []))
        XCTAssertTrue(GuideFlow.isExistingUser(historyCount: 0, defaultsKeys: ["hotkey", "NSStatusItem Visible Item-0"]))
        XCTAssertFalse(GuideFlow.isExistingUser(historyCount: 0, defaultsKeys: [
            "NSStatusItem Preferred Position Item-0", "AppleLanguages", "com.apple.something", GuideFlow.seenKey,
        ]))
    }

    func testSteps() {
        XCTAssertEqual(GuideStep.allCases.first, .welcome)
        XCTAssertEqual(GuideStep.welcome.next, .tryIt)
        XCTAssertNil(GuideStep.done.next)
        XCTAssertNil(GuideStep.welcome.previous)
        XCTAssertEqual(GuideStep.done.previous, .tour)
        XCTAssertLessThan(GuideStep.tryIt, GuideStep.done)
    }

    func testKeycaps() {
        XCTAssertEqual(GuideFlow.keycaps("⇧⌘V"), ["⇧", "⌘", "V"])
        XCTAssertEqual(GuideFlow.keycaps("⌃⌥⇧⌘2"), ["⌃", "⌥", "⇧", "⌘", "2"])
        XCTAssertEqual(GuideFlow.keycaps("⌘Space"), ["⌘", "Space"])
        XCTAssertEqual(GuideFlow.keycaps(""), [])
    }
}
