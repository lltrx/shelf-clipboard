import AppKit

/// Turns copied HTML into styled text, without loading anything from the web.
///
/// AppKit's HTML importer downloads the pictures and style sheets a page refers to, on the main
/// thread, and waits up to a minute for each server. That froze Shelf, and told those servers that the
/// copy was being looked at. A content security policy, put before the page, makes it skip them.
enum HTMLText {
    /// Only what's in the HTML itself: its styles, and pictures embedded as data.
    private static let policy = Data("""
        <meta http-equiv="Content-Security-Policy" content="default-src 'none'; style-src 'unsafe-inline'; img-src data:">
        """.utf8)

    static func attributed(_ html: Data) -> NSAttributedString? {
        var options: [NSAttributedString.DocumentReadingOptionKey: Any] = [
            .documentType: NSAttributedString.DocumentType.html,
            .timeout: 3,   // seconds; in case something still makes the importer wait
        ]
        var page = html
        if html.starts(with: [0xFF, 0xFE]) || html.starts(with: [0xFE, 0xFF]),
           let text = String(data: html, encoding: .utf16) {
            page = Data(text.utf8)   // the policy is ASCII, which can't go in front of UTF-16
        }
        if String(data: page, encoding: .utf8) != nil {
            options[.characterEncoding] = String.Encoding.utf8.rawValue
        }
        return try? NSAttributedString(data: policy + page, options: options, documentAttributes: nil)
    }
}
