import SwiftUI

/// ? in the shelf: every shortcut, in place of the cards. ? or Esc puts the cards back (so does any
/// other key, which then does what it always does).
struct ShortcutSheet: View {
    @ObservedObject var model: ShelfModel

    private struct Entry: Hashable {
        let keys: String
        let label: String

        init(_ keys: String, _ label: String) {
            self.keys = keys
            self.label = label
        }
    }

    private struct Column: Identifiable {
        let title: String
        let entries: [Entry]
        var id: String { title }
    }

    private var columns: [Column] {
        let anywhere: [Entry] = [
            model.shortcutKeys[.open].map { Entry($0, "Open the shelf") },
            model.shortcutKeys[.previous].map { Entry($0, "Paste the copy before") },
            model.shortcutKeys[.grabText].map { Entry($0, "Grab text from screen") },
        ].compactMap { $0 }
        return [
            Column(title: "Paste", entries: [
                Entry("↩", "Paste"), Entry("⇧↩", "Paste the other way"), Entry("⌘1–9", "Paste card 1 to 9"),
                Entry("⌘K", "Paste As…"), Entry("⌘S", "Mark for a paste stack"), Entry("⌥↩", "Paste the marked at once"),
                Entry("⌘J", "Join the marked cards"),
            ]),
            Column(title: "Cards", entries: [
                Entry("← →", "Move"), Entry("⇧← →", "Mark more"), Entry("Space", "Preview"), Entry("⌘E", "Edit · Markup"),
                Entry("⌘R", "Copy as File…"), Entry("⌘C", "Copy"), Entry("⌘P", "Pin"), Entry("⌘⌫  ⌘Z", "Delete · Undo"),
            ]),
            Column(title: "Find", entries: [
                Entry("abc", "Search, even text in images"), Entry("from:app", "Cards from one app"),
                Entry("@today", "Or @yesterday, @week"), Entry("↑↓", "One kind: text, links…"),
                Entry("⇥", "Next pinboard"), Entry("⌘N", "New pinboard"),
            ]),
            Column(title: "Anywhere", entries: anywhere + [Entry("⌘,", "Settings"), Entry("esc", "Close the shelf")]),
        ]
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text("Keyboard shortcuts").font(.system(size: 13, weight: .semibold))
                Spacer()
                Text("Press ? or Esc to close").font(.system(size: 11)).foregroundStyle(.secondary)
            }
            HStack(alignment: .top, spacing: 28) {
                ForEach(columns) { column in
                    VStack(alignment: .leading, spacing: 5) {
                        Text(column.title.uppercased())
                            .font(.system(size: 10, weight: .semibold))
                            .foregroundStyle(.secondary)
                            .padding(.bottom, 2)
                        ForEach(column.entries, id: \.self) { entry in
                            HStack(spacing: 8) {
                                Text(entry.keys)
                                    .font(.system(size: 11.5, weight: .semibold))
                                    .frame(width: 66, alignment: .leading)
                                Text(entry.label)
                                    .font(.system(size: 11.5))
                                    .foregroundStyle(.secondary)
                            }
                            .lineLimit(1)
                        }
                    }
                    .fixedSize()
                }
            }
        }
        .padding(.horizontal, 22)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Keyboard shortcuts")
    }
}
