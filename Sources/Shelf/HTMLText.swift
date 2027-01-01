import AppKit

/// Turns copied HTML into styled text, without loading anything from the web.
///
/// AppKit's HTML importer downloads the pictures and style sheets a page refers to, on the main
/// thread, and waits up to a minute for each server. That froze Shelf, and told those servers that the
/// copy was being looked at. `LoadBlocker` refuses each of those loads before it starts.
enum HTMLText {
    private static let blocker = LoadBlocker()

    static func attributed(_ html: Data) -> NSAttributedString? {
        try? NSAttributedString(data: html, options: [
            .documentType: NSAttributedString.DocumentType.html,
            .webResourceLoadDelegate: blocker,
            .timeout: 3,   // seconds; in case something still makes the importer wait
        ], documentAttributes: nil)
    }

    /// The importer asks this before each load. Only the page itself, and what's embedded in it, may go on.
    private final class LoadBlocker: NSObject {
        private static let local: Set<String> = ["about", "data", "applewebdata"]

        /// WebResourceLoadDelegate's method, written with plain objects so that no network type is named here.
        @objc(webView:resource:willSendRequest:redirectResponse:fromDataSource:)
        func willSend(_ view: AnyObject?, resource: AnyObject?, request: NSObject?, redirect: AnyObject?,
                      source: AnyObject?) -> NSObject? {
            guard let url = request?.value(forKey: "URL") as? URL, let scheme = url.scheme?.lowercased() else { return request }
            return Self.local.contains(scheme) ? request : nil
        }
    }
}
