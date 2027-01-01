import AppKit

/// Turns copied HTML into styled text.
enum HTMLText {
    static func attributed(_ html: Data) -> NSAttributedString? {
        NSAttributedString(html: html, documentAttributes: nil)
    }
}
