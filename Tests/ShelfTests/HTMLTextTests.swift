import AppKit
import SwiftUI
import XCTest
@testable import Shelf

/// Showing a copied web page must not load anything from the web (Shelf promises it never does), and
/// must not wait for a server: Shelf froze on cards whose pictures came from one that didn't answer.
final class HTMLTextTests: XCTestCase {
    func testPicturesAndStylesAreNotLoaded() throws {
        let server = try SilentServer()
        let pages = [
            "picture": "<meta charset='utf-8'><p>Hello <b>bold</b></p><img src=\"\(server.url)/a.png\">",
            "style sheet": "<html><head><link rel=\"stylesheet\" href=\"\(server.url)/a.css\"></head><body>Hello <b>bold</b></body></html>",
            "style import": "<style>@import url(\(server.url)/b.css);</style><p>Hello <b>bold</b></p>",
            "background": "<div style=\"background-image:url(\(server.url)/b.png)\">Hello <b>bold</b></div>",
            "frame": "<p>Hello <b>bold</b></p><iframe src=\"\(server.url)/f.html\"></iframe>",
        ]
        for (name, page) in pages.sorted(by: { $0.key < $1.key }) {
            let start = Date()
            let text = HTMLText.attributed(Data(page.utf8))
            let seconds = Date().timeIntervalSince(start)
            XCTAssertEqual(text?.string.contains("Hello bold"), true, name)
            XCTAssertFalse(server.wasContacted(), "\(name): loaded from the web")
            XCTAssertLessThan(seconds, 2.5, "\(name): waited for the server")
        }
    }

    func testFormattingIsKept() throws {
        let page = "<meta charset='utf-8'><p style=\"color:#ff0000\">Red <b>bold</b> <a href=\"https://example.com/\">link</a> مرحبا</p>"
        let text = try XCTUnwrap(HTMLText.attributed(Data(page.utf8)))
        XCTAssertTrue(text.string.contains("Red bold link مرحبا"), text.string)
        let string = text.string as NSString
        let bold = text.attribute(.font, at: string.range(of: "bold").location, effectiveRange: nil) as? NSFont
        XCTAssertEqual(bold?.fontDescriptor.symbolicTraits.contains(.bold), true)
        XCTAssertNotNil(text.attribute(.link, at: string.range(of: "link").location, effectiveRange: nil))
        let red = text.attribute(.foregroundColor, at: 0, effectiveRange: nil) as? NSColor
        XCTAssertEqual(red?.usingColorSpace(.sRGB)?.redComponent ?? 0, 1, accuracy: 0.05)
        XCTAssertEqual(red?.usingColorSpace(.sRGB)?.greenComponent ?? 1, 0, accuracy: 0.2)
    }

    func testUTF16Pages() throws {
        let page = try XCTUnwrap("<p>Hello مرحبا</p>".data(using: .utf16))   // starts with a byte order mark
        XCTAssertEqual(HTMLText.attributed(page)?.string.contains("Hello مرحبا"), true)
    }

    /// Moving along the cards with the preview closed must not build previews of them.
    func testClosedPreviewDoesNotReadCards() {
        let model = ShelfModel()
        let actions = CountingActions()
        model.actions = actions
        model.items = (1...3).map {
            ClipItem(id: $0, kind: .text, text: "card \($0)", image: nil, detail: nil, sourceBundle: nil, sourceName: nil,
                     created: Date(), board: nil, formatted: true, ocr: nil)
        }
        let panel = ShelfPanel()
        panel.setFrame(NSRect(x: 0, y: 0, width: 600, height: 400), display: false)
        panel.host(PreviewView(model: model))
        func settle() { RunLoop.main.run(until: Date().addingTimeInterval(0.3)) }
        settle()
        for i in 0..<3 { model.selection = i; settle() }
        XCTAssertEqual(actions.read, [], "closed, never opened")

        model.previewing = true
        panel.orderFront(nil)
        settle()
        XCTAssertEqual(actions.read, [3], "open")
        model.previewing = false
        panel.orderOut(nil)
        settle()
        actions.read = []
        for i in 0..<3 { model.selection = i; settle() }
        XCTAssertEqual(actions.read, [], "closed again")
    }
}

/// Listens on this Mac, lets clients connect, and never answers.
private final class SilentServer {
    private let fd: Int32
    private var clients: [Int32] = []
    let url: String

    init() throws {
        let fd = socket(AF_INET, SOCK_STREAM, 0)
        self.fd = fd
        var address = sockaddr_in()
        address.sin_len = UInt8(MemoryLayout<sockaddr_in>.size)
        address.sin_family = sa_family_t(AF_INET)
        address.sin_addr.s_addr = inet_addr("127.0.0.1")
        var size = socklen_t(MemoryLayout<sockaddr_in>.size)
        let listening = withUnsafeMutablePointer(to: &address) {
            $0.withMemoryRebound(to: sockaddr.self, capacity: 1) {
                bind(fd, $0, size) == 0 && listen(fd, 32) == 0 && getsockname(fd, $0, &size) == 0
            }
        }
        guard listening else { throw POSIXError(.EADDRNOTAVAIL) }
        _ = fcntl(fd, F_SETFL, O_NONBLOCK)
        url = "http://127.0.0.1:\(UInt16(bigEndian: address.sin_port))"
    }

    /// Whether anyone connected since the last call.
    func wasContacted() -> Bool {
        var contacted = false
        while case let client = accept(fd, nil, nil), client >= 0 { clients.append(client); contacted = true }
        return contacted
    }

    deinit { (clients + [fd]).forEach { close($0) } }
}

/// Notes which cards' text was asked for; does nothing else.
private final class CountingActions: ShelfActions {
    var read: [Int64] = []
    func attributed(_ item: ClipItem) -> NSAttributedString { read.append(item.id); return NSAttributedString(string: item.text ?? "") }
    func imageURL(_ item: ClipItem) -> URL? { nil }
    func paste(_ item: ClipItem, plain: Bool) {}
    func pasteFromCard(_ item: ClipItem) {}
    func pasteAs(_ item: ClipItem, _ option: PasteOption) {}
    func copy(_ item: ClipItem) {}
    func delete(_ item: ClipItem) {}
    func setBoard(_ item: ClipItem, _ board: Int64?) {}
    func togglePreview() {}
    func edit(_ item: ClipItem) {}
    func startExport(_ item: ClipItem) {}
    func markup(_ item: ClipItem) {}
    func fixAutoPaste() {}
    func finishExport(_ action: ExportAction) {}
    func cancelExport() {}
    func openImageEditor() {}
    func closeImageEditor(keep: Bool) {}
    func dragItem(_ item: ClipItem) -> NSItemProvider? { nil }
    func commitName() {}
    func deleteBoard(_ board: Board) {}
    func ignoreApp(_ item: ClipItem) {}
    func showMenu() {}
    func showStyleMenu() {}
    func showUpdate() {}
}
