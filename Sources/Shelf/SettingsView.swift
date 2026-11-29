import AppKit
import Combine
import ServiceManagement
import SwiftUI
import UniformTypeIdentifiers

/// An app's name from its bundle id ("Slack" for com.tinyspeck.slackmacgap), or the id if it isn't installed.
enum AppName {
    static func of(_ bundle: String) -> String {
        guard let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: bundle) else { return bundle }
        return FileManager.default.displayName(atPath: url.path).replacingOccurrences(of: ".app", with: "")
    }
}

/// What Settings needs from the app.
protocol SettingsActions: AnyObject {
    /// Registers the shortcuts saved in Settings and returns the ones that didn't work (another app
    /// already has those keys).
    func applyShortcuts() -> Set<GlobalShortcut>
    /// While a shortcut is being recorded, the current ones are let go, so pressing them records them.
    func pauseShortcuts()
    /// Something else in Settings changed: pick it up.
    func settingsChanged()
    /// Removes Shelf's old Accessibility entry and asks macOS again (see AppDelegate.fixAutoPaste).
    func fixAutoPaste()
    /// Check Now: asks GitHub for the newest version and says what it found.
    func checkForUpdatesNow()
    /// Opens the welcome guide.
    func showGuide()
    /// The window about the newer version (see Updater).
    func showUpdate()
    /// Deletes what was copied in the last 5 minutes (pinned cards stay).
    func forgetRecent()
    /// Asks, then deletes everything except pinned cards.
    func clearHistory()
}

/// The Settings window's state. Values live in UserDefaults (the same keys the app reads), so the
/// window always shows what's in effect, even if a menu changed it meanwhile. It uses no AppKit
/// windows or events itself: the app's key monitor hands it the keys while a shortcut is recorded.
final class SettingsModel: ObservableObject {
    typealias Shortcut = GlobalShortcut

    weak var actions: SettingsActions?
    @Published private(set) var recording: Shortcut?
    @Published var shortcutMessage: String?
    @Published var loginMessage: String?
    @Published var updateState: UpdateState = .idle
    @Published var availableUpdate: String?        // a newer version, as the app's Updater found it

    enum UpdateState { case idle, checking, failed }
    private let defaults = UserDefaults.standard
    private var observer: Any?

    static let historyChoices = [7, 14, 30, 90, 365, 0]
    static let secretChoices: [Double] = [1, 5, 15, 60, 0]

    init() {
        observer = NotificationCenter.default.addObserver(forName: UserDefaults.didChangeNotification, object: nil,
                                                          queue: .main) { [weak self] _ in
            self?.objectWillChange.send()
        }
    }

    deinit {
        if let observer { NotificationCenter.default.removeObserver(observer) }
    }

    private func set(_ value: Any?, _ key: String) {
        defaults.set(value, forKey: key)
        actions?.settingsChanged()
    }

    // MARK: Shortcuts

    /// The shortcut in effect, or nil when it's turned off.
    func spec(_ shortcut: Shortcut) -> ShortcutSpec? { shortcut.spec(stored: defaults.string(forKey: shortcut.key)) }

    func isDefault(_ shortcut: Shortcut) -> Bool { spec(shortcut) == ShortcutSpec(shortcut.fallback) }

    func startRecording(_ shortcut: Shortcut) {
        stopRecording()
        recording = shortcut
        shortcutMessage = "Press the new shortcut, or Esc to keep the old one."
        actions?.pauseShortcuts()
    }

    /// Esc, clicking the button again, closing Settings or switching away: the shortcuts as they were.
    func stopRecording() {
        guard recording != nil else { return }
        recording = nil
        shortcutMessage = nil
        _ = actions?.applyShortcuts()
    }

    /// A key pressed while recording. False when it can't be used (the app beeps).
    func record(keyCode: UInt16, command: Bool, option: Bool, shift: Bool, control: Bool) -> Bool {
        guard let shortcut = recording else { return true }
        if keyCode == 53 { stopRecording(); return true }                                    // esc
        if keyCode == 51 || keyCode == 117, !command, !option, !control {                    // ⌫
            stopRecording()
            if shortcut.canTurnOff { turnOff(shortcut) } else { reset(shortcut) }
            return true
        }
        guard let new = ShortcutSpec(keyCode: keyCode, command: command, option: option, shift: shift, control: control) else {
            shortcutMessage = "Use ⌘, ⌥ or ⌃ with a letter, a number or Space."
            return false
        }
        if let other = Shortcut.allCases.first(where: { $0 != shortcut && spec($0) == new }) {
            shortcutMessage = "\(new.display) is already \(other.title)."
            return false
        }
        let old = defaults.string(forKey: shortcut.key)
        defaults.set(new.spec, forKey: shortcut.key)
        recording = nil
        if actions?.applyShortcuts().contains(shortcut) == true {
            defaults.set(old, forKey: shortcut.key)   // put back the one that worked
            _ = actions?.applyShortcuts()
            shortcutMessage = "Another app already uses \(new.display). Try a different one."
        } else {
            shortcutMessage = nil
        }
        return true
    }

    func reset(_ shortcut: Shortcut) {
        stopRecording()
        defaults.removeObject(forKey: shortcut.key)
        let failed = actions?.applyShortcuts().contains(shortcut) == true
        shortcutMessage = failed ? "Another app already uses \(ShortcutSpec(shortcut.fallback)?.display ?? "it")." : nil
    }

    func turnOff(_ shortcut: Shortcut) {
        guard shortcut.canTurnOff else { return }
        stopRecording()
        defaults.set("", forKey: shortcut.key)
        _ = actions?.applyShortcuts()
        shortcutMessage = nil
    }

    // MARK: Pasting

    var plainByDefault: Bool {
        get { defaults.bool(forKey: "pastePlainByDefault") }
        set { set(newValue, "pastePlainByDefault") }
    }

    var askBeforePasting: Bool {
        get { defaults.object(forKey: "askBeforePasting") as? Bool ?? true }
        set { set(newValue, "askBeforePasting") }
    }

    var cleanLinks: Bool {
        get { defaults.object(forKey: "cleanLinks") as? Bool ?? true }
        set { set(newValue, "cleanLinks") }
    }

    struct AppStyle: Identifiable {
        let bundle: String
        let name: String
        let plain: Bool
        var id: String { bundle }
    }

    /// The apps whose paste style isn't the default.
    var appStyles: [AppStyle] {
        let styles = defaults.dictionary(forKey: "pasteStyleByApp") as? [String: Bool] ?? [:]
        return styles.map { AppStyle(bundle: $0.key, name: AppName.of($0.key), plain: $0.value) }
            .sorted { $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending }
    }

    func forgetStyle(_ bundle: String) {
        var styles = defaults.dictionary(forKey: "pasteStyleByApp") as? [String: Bool] ?? [:]
        styles[bundle] = nil
        set(styles, "pasteStyleByApp")
    }

    // MARK: History

    var historyDays: Int {
        get { defaults.object(forKey: "historyDays") as? Int ?? 30 }
        set { set(newValue, "historyDays") }
    }

    var secretMinutes: Double {
        get { defaults.object(forKey: "secretMinutes") as? Double ?? 5 }
        set { set(newValue, "secretMinutes") }
    }

    var addScreenshots: Bool {
        get { defaults.object(forKey: "addScreenshots") as? Bool ?? true }
        set { set(newValue, "addScreenshots") }
    }

    struct IgnoredApp: Identifiable {
        let bundle: String
        let name: String
        var id: String { bundle }
    }

    var ignoredApps: [IgnoredApp] {
        (defaults.stringArray(forKey: "ignoredApps") ?? []).map { IgnoredApp(bundle: $0, name: AppName.of($0)) }
    }

    func stopIgnoring(_ bundle: String) {
        set((defaults.stringArray(forKey: "ignoredApps") ?? []).filter { $0 != bundle }, "ignoredApps")
    }

    func ignore(_ bundle: String) {
        var apps = defaults.stringArray(forKey: "ignoredApps") ?? []
        guard !apps.contains(bundle) else { return }
        apps.append(bundle)
        set(apps, "ignoredApps")
    }

    // MARK: General

    var launchAtLogin: Bool {
        get { SMAppService.mainApp.status == .enabled }
        set {
            do {
                if newValue { try SMAppService.mainApp.register() } else { try SMAppService.mainApp.unregister() }
                loginMessage = nil
            } catch {
                loginMessage = error.localizedDescription
            }
            objectWillChange.send()
        }
    }

    var canAutoPaste: Bool { AXIsProcessTrusted() }

    var canCaptureScreen: Bool { CGPreflightScreenCaptureAccess() }

    func allowScreenCapture() { _ = Self.askForScreenCapture() }

    /// The first time, asks macOS, which shows its own prompt, and returns false. After that macOS
    /// doesn't ask again, and a "Shelf" left in the list by an earlier build can look switched on and
    /// still not count (each beta is a new app to macOS, as with Auto-paste). So the entry is cleared,
    /// macOS asks again, the Screen Recording settings open, and this returns true. (The request
    /// answers false right away, even while its prompt is up, so whether it was asked is remembered.)
    static func askForScreenCapture() -> Bool {
        let defaults = UserDefaults.standard
        guard defaults.bool(forKey: "askedScreenCapture") else {
            defaults.set(true, forKey: "askedScreenCapture")
            _ = CGRequestScreenCaptureAccess()
            return false
        }
        let reset = Process()
        reset.executableURL = URL(fileURLWithPath: "/usr/bin/tccutil")
        reset.arguments = ["reset", "ScreenCapture", Bundle.main.bundleIdentifier ?? "com.turkifaisal.shelf"]
        if (try? reset.run()) != nil { reset.waitUntilExit() }
        _ = CGRequestScreenCaptureAccess()
        if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_ScreenCapture") {
            NSWorkspace.shared.open(url)
        }
        return true
    }

    func allowAutoPaste() { actions?.fixAutoPaste() }

    func showGuide() { actions?.showGuide() }

    // MARK: Updates

    static var version: String { Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "?" }

    /// Once a day, ask GitHub for the newest version (see Updater). On unless turned off.
    var checkForUpdates: Bool {
        get { defaults.object(forKey: Updater.enabledKey) as? Bool ?? true }
        set { set(newValue, Updater.enabledKey) }
    }

    var updateChannel: UpdateChannel {
        get {
            defaults.string(forKey: Updater.channelKey).flatMap(UpdateChannel.init(rawValue:))
                ?? AppVersion(Self.version).map(UpdateCheck.defaultChannel(for:)) ?? .stable
        }
        set { set(newValue.rawValue, Updater.channelKey) }
    }

    var lastUpdateCheck: Date? { defaults.object(forKey: Updater.lastCheckKey) as? Date }

    func checkNow() {
        updateState = .checking
        actions?.checkForUpdatesNow()
    }

    func showUpdate() { actions?.showUpdate() }

    // MARK: History

    func forgetRecent() { actions?.forgetRecent() }

    func clearHistory() { actions?.clearHistory() }

    func binding<T>(_ key: ReferenceWritableKeyPath<SettingsModel, T>) -> Binding<T> {
        Binding(get: { self[keyPath: key] }, set: { self[keyPath: key] = $0 })
    }

    func refresh() { objectWillChange.send() }
}


// MARK: - The window

/// The Settings window's tabs, in the toolbar like other Mac apps: General, Shortcuts, Pasting,
/// Privacy and Updates. The window takes each tab's height, and follows it when a tab grows or
/// shrinks (the permissions card folding up once both are allowed, say).
final class SettingsTabs: NSTabViewController {
    static let width: CGFloat = 540
    private var measures: [() -> CGSize] = []   // each tab's natural size, from SwiftUI

    init(settings: SettingsModel) {
        super.init(nibName: nil, bundle: nil)
        tabStyle = .toolbar
        transitionOptions = [.allowUserInteraction]
        add("General", "gearshape", GeneralSettings(settings: settings))
        add("Shortcuts", "keyboard", ShortcutSettings(settings: settings))
        add("Pasting", "doc.on.clipboard", PastingSettings(settings: settings))
        add("Privacy", "hand.raised", PrivacySettings(settings: settings))
        add("Updates", "arrow.down.circle", UpdateSettings(settings: settings))
    }

    required init?(coder: NSCoder) { fatalError("not used") }

    private func add<Tab: View>(_ title: String, _ symbol: String, _ tab: Tab) {
        let hosting = NSHostingController(rootView: tab.frame(width: Self.width))
        hosting.sizingOptions = [.preferredContentSize]
        measures.append { [weak hosting] in
            hosting?.sizeThatFits(in: CGSize(width: Self.width, height: 10_000)) ?? .zero
        }
        hosting.title = title   // the window shows it as its title
        let item = NSTabViewItem(viewController: hosting)
        item.label = title
        item.image = NSImage(systemSymbolName: symbol, accessibilityDescription: title)
        addTabViewItem(item)
    }

    override func tabView(_ tabView: NSTabView, didSelect tabViewItem: NSTabViewItem?) {
        super.tabView(tabView, didSelect: tabViewItem)
        fitWindow(animated: true)
    }

    override func preferredContentSizeDidChange(for viewController: NSViewController) {
        super.preferredContentSizeDidChange(for: viewController)
        guard tabViewItems.indices.contains(selectedTabViewItemIndex),
              viewController === tabViewItems[selectedTabViewItemIndex].viewController else { return }
        fitWindow(animated: true)
    }

    /// The window's height for the tab on show, keeping its top edge where it is.
    func fitWindow(animated: Bool) {
        guard let window = view.window, measures.indices.contains(selectedTabViewItemIndex) else { return }
        let size = measures[selectedTabViewItemIndex]()
        guard size.height > 1 else { return }
        let frame = window.frameRect(forContentRect: NSRect(x: 0, y: 0, width: Self.width, height: ceil(size.height)))
        let target = NSRect(x: window.frame.minX, y: window.frame.maxY - frame.height, width: frame.width, height: frame.height)
        guard abs(target.height - window.frame.height) > 0.5 || abs(target.width - window.frame.width) > 0.5 else { return }
        let animate = animated && window.isVisible && !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
        window.setFrame(target, display: true, animate: animate)
    }
}

// MARK: - Pieces

/// The rows' background: white in Light Mode, a little lighter than the window in Dark Mode.
private let rowFill = Color(nsColor: NSColor(name: nil) { appearance in
    appearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua ? NSColor(white: 1, alpha: 0.055) : NSColor.white
})

/// A rounded group of rows, with an optional heading above and a note below.
private struct SettingsSection<Content: View>: View {
    var header: String? = nil
    var footer: String? = nil
    @ViewBuilder var content: Content

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            if let header {
                Text(header)
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(.secondary)
                    .padding(.horizontal, 4)
            }
            VStack(alignment: .leading, spacing: 0) { content }
                .background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(rowFill))
                .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous).strokeBorder(Color.primary.opacity(0.08), lineWidth: 1))
            if let footer {
                Text(footer)
                    .font(.system(size: 12))
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.horizontal, 4)
            }
        }
    }
}

/// A setting: its name, what it does underneath, and its control on the right.
private struct SettingsRow<Control: View>: View {
    let title: String
    var detail: String? = nil
    @ViewBuilder var control: Control

    var body: some View {
        HStack(alignment: .center, spacing: 14) {
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(.system(size: 13))
                if let detail {
                    Text(detail)
                        .font(.system(size: 12))
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            Spacer(minLength: 8)
            control
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 10)
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

private struct RowDivider: View {
    var body: some View { Divider().padding(.leading, 14) }
}

/// "None yet", in a list that's empty.
private struct EmptyRow: View {
    var body: some View {
        Text("None yet")
            .font(.system(size: 13))
            .foregroundStyle(.secondary)
            .padding(.horizontal, 14)
            .padding(.vertical, 10)
            .frame(maxWidth: .infinity, alignment: .leading)
    }
}

private struct Keycap: View {
    let key: String
    var body: some View {
        Text(key)
            .font(.system(size: 11, weight: .medium))
            .padding(.horizontal, 5)
            .frame(minWidth: 18, minHeight: 18)
            .background(RoundedRectangle(cornerRadius: 4).fill(Color.primary.opacity(0.1)))
    }
}

private func settingsToggle(_ label: String, _ isOn: Binding<Bool>) -> some View {
    Toggle(label, isOn: isOn).toggleStyle(.switch).labelsHidden()
}

private func removeButton(_ help: String, _ action: @escaping () -> Void) -> some View {
    Button(action: action) { Image(systemName: "xmark.circle.fill").foregroundStyle(.secondary) }
        .buttonStyle(.borderless)
        .help(help)
}

private func allowedLabel() -> some View {
    Label("Allowed", systemImage: "checkmark.circle.fill")
        .font(.system(size: 13))
        .foregroundStyle(.green)
}

// MARK: - General

private struct GeneralSettings: View {
    @ObservedObject var settings: SettingsModel

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            PermissionsCard(settings: settings)

            SettingsSection {
                SettingsRow(title: "Open Shelf at login",
                            detail: "So \(settings.spec(.open)?.display ?? "⇧⌘V") always works.") {
                    settingsToggle("Open Shelf at login", settings.binding(\.launchAtLogin))
                }
                if let message = settings.loginMessage {
                    Text(message).font(.system(size: 12)).foregroundStyle(.red).padding(.horizontal, 14).padding(.bottom, 10)
                }
                RowDivider()
                SettingsRow(title: "Add screenshots to the shelf",
                            detail: "Screenshots you take (⇧⌘3, ⇧⌘4, ⇧⌘5) show up as cards, ready to paste.") {
                    settingsToggle("Add screenshots to the shelf", settings.binding(\.addScreenshots))
                }
            }

            SettingsSection {
                SettingsRow(title: "Welcome guide", detail: "The one-minute tour from the first time Shelf started.") {
                    Button("Show…") { settings.showGuide() }
                }
                RowDivider()
                SettingsRow(title: "Every shortcut") {
                    HStack(spacing: 4) {
                        Text("Press")
                        Keycap(key: "?")
                        Text("in the shelf")
                    }
                    .font(.system(size: 12))
                    .foregroundStyle(.secondary)
                }
            }

            HStack(spacing: 8) {
                Image(nsImage: NSApp.applicationIconImage).resizable().frame(width: 22, height: 22)
                Text("Shelf \(SettingsModel.version) · free and open source")
                Spacer()
                Link("GitHub", destination: URL(string: "https://github.com/lltrx/shelf-clipboard")!)
            }
            .font(.system(size: 12))
            .foregroundStyle(.secondary)
            .padding(.horizontal, 4)
        }
        .padding(20)
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in
            settings.refresh()   // a permission may have been allowed in System Settings meanwhile
        }
    }
}

/// Auto-paste and Screen Recording, the two things that quietly break features when they're off.
/// Once both are allowed, the card folds into one line.
private struct PermissionsCard: View {
    @ObservedObject var settings: SettingsModel

    var body: some View {
        let autoPaste = settings.canAutoPaste
        let screen = settings.canCaptureScreen
        if autoPaste && screen {
            HStack(spacing: 10) {
                Image(systemName: "checkmark.circle.fill").foregroundStyle(.green)
                Text("Auto-paste and Screen Recording are allowed.")
            }
            .font(.system(size: 13))
            .padding(.horizontal, 14)
            .padding(.vertical, 11)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(rowFill))
            .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous).strokeBorder(Color.primary.opacity(0.08), lineWidth: 1))
        } else {
            VStack(alignment: .leading, spacing: 0) {
                HStack(spacing: 8) {
                    Image(systemName: "exclamationmark.circle")
                    Text(autoPaste || screen ? "One permission is off" : "Shelf works best with two permissions")
                }
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(Color.orange)
                .padding(.horizontal, 14)
                .padding(.vertical, 9)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(Color.orange.opacity(0.1))
                Divider()
                SettingsRow(title: "Auto-paste", detail: "Return pastes into the app you're in. Without it, Return only copies.") {
                    if autoPaste {
                        allowedLabel()
                    } else {
                        Button("Turn On…") { settings.allowAutoPaste() }
                            .buttonStyle(.borderedProminent)
                            .help("Opens Privacy & Security → Accessibility. Also clears an old Shelf entry that looks on but no longer counts.")
                    }
                }
                RowDivider()
                SettingsRow(title: "Screen Recording",
                            detail: "Grab Text from Screen (\(settings.spec(.grabText)?.display ?? "⇧⌘2")) reads the words on screen with it. Nothing is recorded.") {
                    if screen {
                        allowedLabel()
                    } else {
                        Button("Allow…") { settings.allowScreenCapture() }
                            .help("Opens Privacy & Security → Screen & System Audio Recording. Also clears an old Shelf entry that looks on but no longer counts. macOS reopens Shelf after you switch it on.")
                    }
                }
            }
            .background(rowFill)
            .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous).strokeBorder(Color.orange.opacity(0.45), lineWidth: 1))
        }
    }
}

// MARK: - Shortcuts

private struct ShortcutSettings: View {
    @ObservedObject var settings: SettingsModel

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            SettingsSection(footer: "Click a shortcut, then press the new keys (with ⌘, ⌥ or ⌃). ⌫ turns it off. In the shelf, press ? to see every shortcut there.") {
                row("Open the shelf", "From any app.", .open)
                RowDivider()
                row("Paste the previous copy", "Without opening the shelf. Press it again to swap back.", .previous)
                RowDivider()
                row("Grab text from screen", "Drag over anything; the words in it are copied.", .grabText)
            }
            if let message = settings.shortcutMessage {
                Text(message)
                    .font(.system(size: 12, weight: .medium))
                    .padding(.horizontal, 4)
            }
        }
        .padding(20)
    }

    private func row(_ title: String, _ detail: String, _ shortcut: SettingsModel.Shortcut) -> some View {
        SettingsRow(title: title, detail: detail) {
            HStack(spacing: 6) {
                let recording = settings.recording == shortcut
                Button { recording ? settings.stopRecording() : settings.startRecording(shortcut) } label: {
                    Text(recording ? "Type shortcut…" : settings.spec(shortcut)?.display ?? "Off")
                        .font(.system(size: 12.5, weight: recording ? .regular : .medium))
                        .foregroundStyle(recording ? Color.accentColor : Color.primary)
                        .frame(minWidth: 110)
                }
                .help("Click, then press the new shortcut. ⌫ \(shortcut.canTurnOff ? "turns it off" : "goes back to the default").")
                Group {
                    if !settings.isDefault(shortcut) && !recording {
                        Button { settings.reset(shortcut) } label: { Image(systemName: "arrow.counterclockwise") }
                            .buttonStyle(.borderless)
                            .help("Back to \(ShortcutSpec(shortcut.fallback)?.display ?? "the default")")
                    } else if shortcut.canTurnOff && settings.spec(shortcut) != nil && !recording {
                        removeButton("Turn off") { settings.turnOff(shortcut) }
                    } else {
                        Color.clear
                    }
                }
                .frame(width: 18)
            }
        }
    }
}

// MARK: - Pasting

private struct PastingSettings: View {
    @ObservedObject var settings: SettingsModel

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            SettingsSection {
                SettingsRow(title: "Return pastes", detail: "⇧Return always does the other.") {
                    Picker("Return pastes", selection: settings.binding(\.plainByDefault)) {
                        Text("With formatting").tag(false)
                        Text("Plain text").tag(true)
                    }
                    .pickerStyle(.segmented)
                    .labelsHidden()
                    .fixedSize()
                }
            }

            SettingsSection(header: "Apps with their own style",
                            footer: "To add one, open the shelf in that app and choose at its bottom right.") {
                let styles = settings.appStyles
                if styles.isEmpty { EmptyRow() }
                ForEach(Array(styles.enumerated()), id: \.element.id) { index, style in
                    if index > 0 { RowDivider() }
                    HStack(spacing: 10) {
                        if let icon = AppIcons.icon(for: style.bundle) {
                            Image(nsImage: icon).resizable().frame(width: 18, height: 18)
                        }
                        Text(style.name).font(.system(size: 13))
                        Spacer()
                        Text(style.plain ? "Plain text" : "With formatting").font(.system(size: 12)).foregroundStyle(.secondary)
                        removeButton("Use the default in \(style.name)") { settings.forgetStyle(style.bundle) }
                    }
                    .padding(.horizontal, 14)
                    .padding(.vertical, 9)
                }
            }

            SettingsSection {
                SettingsRow(title: "Ask before pasting images and files",
                            detail: "Return opens a box to rename, resize, convert or mark up first. ⇧Return pastes right away.") {
                    settingsToggle("Ask before pasting images and files", settings.binding(\.askBeforePasting))
                }
                RowDivider()
                SettingsRow(title: "Remove tracking from copied links",
                            detail: "utm_…, fbclid and the like come off as you copy, so ⌘V pastes the clean link too.") {
                    settingsToggle("Remove tracking from copied links", settings.binding(\.cleanLinks))
                }
            }
        }
        .padding(20)
    }
}

// MARK: - Privacy

private struct PrivacySettings: View {
    @ObservedObject var settings: SettingsModel

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            SettingsSection {
                SettingsRow(title: "Keep history for", detail: "Pinned cards are kept until you delete them.") {
                    Picker("Keep history for", selection: settings.binding(\.historyDays)) {
                        ForEach(SettingsModel.historyChoices, id: \.self) { days in
                            Text(Self.historyTitle(days)).tag(days)
                        }
                    }
                    .labelsHidden()
                    .fixedSize()
                }
                RowDivider()
                SettingsRow(title: "Delete passwords and keys after",
                            detail: "API keys, tokens and card numbers are hidden on their cards, then deleted. Pin one to keep it.") {
                    Picker("Delete passwords and keys after", selection: settings.binding(\.secretMinutes)) {
                        ForEach(SettingsModel.secretChoices, id: \.self) { minutes in
                            Text(Self.secretTitle(minutes)).tag(minutes)
                        }
                    }
                    .labelsHidden()
                    .fixedSize()
                }
            }

            SettingsSection(header: "Ignored apps",
                            footer: "Nothing copied in these apps is recorded. Password managers are always skipped.") {
                let apps = settings.ignoredApps
                if apps.isEmpty { EmptyRow() }
                ForEach(Array(apps.enumerated()), id: \.element.id) { index, app in
                    if index > 0 { RowDivider() }
                    HStack(spacing: 10) {
                        if let icon = AppIcons.icon(for: app.bundle) {
                            Image(nsImage: icon).resizable().frame(width: 18, height: 18)
                        }
                        Text(app.name).font(.system(size: 13))
                        Spacer()
                        removeButton("Record copies from \(app.name) again") { settings.stopIgnoring(app.bundle) }
                    }
                    .padding(.horizontal, 14)
                    .padding(.vertical, 9)
                }
                RowDivider()
                HStack {
                    Spacer()
                    Button("Add App…") { addApp() }
                }
                .padding(.horizontal, 14)
                .padding(.vertical, 8)
            }

            SettingsSection {
                SettingsRow(title: "Copied something you shouldn't have?") {
                    HStack(spacing: 8) {
                        Button("Forget Last 5 Minutes") { settings.forgetRecent() }
                        Button { settings.clearHistory() } label: { Text("Clear History…").foregroundStyle(.red) }
                    }
                }
            }
        }
        .padding(20)
    }

    private func addApp() {
        let open = NSOpenPanel()
        open.allowedContentTypes = [.application]
        open.directoryURL = URL(fileURLWithPath: "/Applications")
        open.prompt = "Ignore"
        open.message = "Shelf won't record anything copied in this app."
        if open.runModal() == .OK, let url = open.url, let bundle = Bundle(url: url)?.bundleIdentifier {
            settings.ignore(bundle)
        }
    }

    static func historyTitle(_ days: Int) -> String {
        switch days {
        case 0: return "Forever"
        case 7: return "1 week"
        case 14: return "2 weeks"
        case 30: return "1 month"
        case 90: return "3 months"
        case 365: return "1 year"
        default: return "\(days) days"
        }
    }

    static func secretTitle(_ minutes: Double) -> String {
        switch minutes {
        case 0: return "Never"
        case 1: return "1 minute"
        case 60: return "1 hour"
        default: return "\(Int(minutes)) minutes"
        }
    }
}

// MARK: - Updates

private struct UpdateSettings: View {
    @ObservedObject var settings: SettingsModel

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack(spacing: 14) {
                Image(nsImage: NSApp.applicationIconImage).resizable().frame(width: 48, height: 48)
                VStack(alignment: .leading, spacing: 3) {
                    Text("Shelf \(SettingsModel.version)").font(.system(size: 15, weight: .semibold))
                    HStack(spacing: 6) {
                        Circle().fill(statusColor).frame(width: 7, height: 7)
                        status
                    }
                    .font(.system(size: 12))
                    .foregroundStyle(.secondary)
                }
                Spacer()
                if settings.availableUpdate != nil {
                    Button("See What's New…") { settings.showUpdate() }
                        .buttonStyle(.borderedProminent)
                } else {
                    Button("Check Now") { settings.checkNow() }
                        .disabled(settings.updateState == .checking)
                }
            }
            .padding(14)
            .background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(rowFill))
            .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous).strokeBorder(Color.primary.opacity(0.08), lineWidth: 1))

            SettingsSection(footer: "Shelf asks GitHub for the list of its releases. Nothing else is sent, and nothing you copy ever leaves your Mac.") {
                SettingsRow(title: "Check for updates automatically",
                            detail: "Once a day. A newer version puts a dot on the menu bar icon; nothing opens by itself.") {
                    settingsToggle("Check for updates automatically", settings.binding(\.checkForUpdates))
                }
                RowDivider()
                SettingsRow(title: "Tell me about") {
                    Picker("Tell me about", selection: settings.binding(\.updateChannel)) {
                        ForEach(UpdateChannel.allCases, id: \.self) { channel in
                            Text(channel.title).tag(channel)
                        }
                    }
                    .pickerStyle(.segmented)
                    .labelsHidden()
                    .fixedSize()
                }
                .disabled(!settings.checkForUpdates)
            }

            Link("Release notes on GitHub", destination: UpdateCheck.releasesPage)
                .font(.system(size: 12))
                .padding(.horizontal, 4)
        }
        .padding(20)
    }

    private var statusColor: Color {
        if settings.updateState == .checking { return .gray }
        if settings.updateState == .failed { return .orange }
        if settings.availableUpdate != nil { return .blue }
        return settings.lastUpdateCheck == nil ? .gray : .green
    }

    private var status: Text {
        if settings.updateState == .checking { return Text("Checking…") }
        if settings.updateState == .failed { return Text("Couldn't reach GitHub. Try again later.") }
        if let version = settings.availableUpdate { return Text("Shelf \(version) is available.") }
        guard let last = settings.lastUpdateCheck else { return Text("Not checked yet.") }
        return Text("You have the newest version · checked ") + Text(last, format: .relative(presentation: .named))
    }
}
