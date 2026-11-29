import XCTest

/// Shelf promises that nothing you copy leaves your Mac and that its only network request is the
/// update check. This keeps all network code in one file, Updater.swift, where it can be read at a glance.
final class NetworkCodeTests: XCTestCase {
    func testOnlyTheUpdaterUsesTheNetwork() throws {
        let sources = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
            .appendingPathComponent("Sources/Shelf")
        let files = try FileManager.default.contentsOfDirectory(at: sources, includingPropertiesForKeys: nil)
            .filter { $0.pathExtension == "swift" }
        XCTAssertFalse(files.isEmpty)
        let networkAPIs = ["URLSession", "URLRequest", "NSURLConnection", "import Network", "NWConnection", "NWPathMonitor",
                           "CFStream", "CFSocket", "WKWebView", "import WebKit", "SCNetworkReachability"]
        for file in files where file.lastPathComponent != "Updater.swift" {
            let text = try String(contentsOf: file, encoding: .utf8)
            for api in networkAPIs {
                XCTAssertFalse(text.contains(api), "\(file.lastPathComponent) uses \(api): network code belongs in Updater.swift")
            }
        }
    }
}
