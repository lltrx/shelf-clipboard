import AppKit
import SwiftUI

/// The welcome guide (the first time Shelf starts, or Welcome Guide… in the menu) or the What's New
/// screen (once, after updating to a version that has one).
enum GuideMode {
    case welcome, whatsNew
}

/// What the guide needs from the app.
protocol GuideActions: AnyObject {
    /// Opens the shelf: the keys on "Try it" can be clicked as well as pressed.
    func openShelfFromGuide()
    /// Asks macOS for Accessibility and opens its settings (AppDelegate.fixAutoPaste).
    func fixAutoPaste()
    /// Where the menu bar icon is, for "Shelf lives here" and the window shrinking into it.
    func statusItemFrame() -> NSRect?
}

/// The guide's state. The screens are in GuideView.swift.
final class GuideModel: ObservableObject {
    /// The line "Try it" copies, and the paste test expects.
    static let sample = "Shelf remembers this, so you don't have to."

    @Published private(set) var mode: GuideMode = .welcome
    @Published private(set) var step: GuideStep = .welcome
    @Published private(set) var forward = true      // which way the screens slide
    @Published var copied = false                   // "Try it": the line is on the clipboard
    @Published var shelfOpen = false
    @Published var sawShelf = false                 // "Try it": the shelf was opened
    @Published var canAutoPaste = AXIsProcessTrusted()
    @Published var pasteTest = "" {                 // the box "Auto-paste" pastes into
        didSet { if oldValue.isEmpty && pasted { GuideSound.pop.play() } }
    }
    @Published var soundOn = GuideSound.enabled     // the speaker button
    @Published var tour = 0                         // which trick "Four more tricks" shows
    @Published var tourAuto = true                  // the tricks take turns until one is clicked
    @Published var shortcuts: [GlobalShortcut: String] = [:]   // what each shortcut is set to (absent: off)

    let settings: SettingsModel
    weak var controller: GuideController?
    /// The first run: reaching "Make it yours" turns on Open at Login, which its switch shows (and can undo).
    var firstRun = false
    private var turnedOnLogin = false

    init(settings: SettingsModel) {
        self.settings = settings
    }

    func reset(_ mode: GuideMode, firstRun: Bool) {
        self.mode = mode
        self.firstRun = firstRun
        step = .welcome
        forward = true
        copied = false
        shelfOpen = false
        sawShelf = false
        canAutoPaste = AXIsProcessTrusted()
        pasteTest = ""
        tour = 0
        tourAuto = true
    }

    func toggleSound() {
        soundOn.toggle()
        GuideSound.enabled = soundOn
        GuideSound.tick.play()
    }

    var openShortcut: String { shortcuts[.open] ?? "⇧⌘V" }
    var openKeys: [String] { GuideFlow.keycaps(openShortcut) }
    var pasted: Bool { !pasteTest.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }

    /// Continue works once the screen's one thing is done: the shelf opened, auto-paste allowed
    /// (the auto-paste screen also has Not Now).
    var canContinue: Bool {
        switch step {
        case .tryIt: return sawShelf
        case .autoPaste: return canAutoPaste
        default: return true
        }
    }

    func next() {
        guard let next = step.next else { finish(); return }
        go(next)
    }

    func back() {
        if let previous = step.previous { go(previous) }
    }

    /// Esc: to the last screen, which shows where Shelf lives; Esc there closes the guide.
    func skip() {
        step == .done ? close() : go(.done)
    }

    func go(_ target: GuideStep) {
        guard target != step else { return }
        forward = target > step
        let reduceMotion = NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
        let animation: Animation = reduceMotion ? .easeOut(duration: 0.15) : .spring(response: 0.42, dampingFraction: 0.88)
        GuideSound.tick.play()
        withAnimation(animation) {
            step = target
        }
        if target == .personalize, firstRun, !turnedOnLogin {
            turnedOnLogin = true
            if !settings.launchAtLogin { settings.launchAtLogin = true }
        }
        if target == .tour {
            tour = 0
            tourAuto = true
        }
        controller?.stepChanged(target)
    }

    func showWelcome() { controller?.show(.welcome) }

    func copySample() {
        let pb = NSPasteboard.general
        pb.clearContents()
        pb.setString(Self.sample, forType: .string)
        if !copied { GuideSound.pop.play() }
        withAnimation(.spring(response: 0.35, dampingFraction: 0.75)) { copied = true }
    }

    func openShelf() { controller?.actions?.openShelfFromGuide() }

    func allowAutoPaste() { controller?.actions?.fixAutoPaste() }

    func finish() { controller?.finish() }

    func close() { controller?.close() }
}

/// The guide's window: shows it, follows the shelf and Accessibility while it's open, and closes it
/// by shrinking it into the menu bar icon.
final class GuideController: NSObject, NSWindowDelegate {
    let model: GuideModel
    weak var actions: GuideActions?
    private(set) var window: NSWindow?
    private var hint: NSPanel?          // "Shelf lives here", under the menu bar icon
    private var hintTimer: Timer?
    private var axTimer: Timer?
    private var homeFrame: NSRect?      // where the window was before the shelf pushed it up
    private var previousApp: NSRunningApplication?
    private var leaving = false

    init(settings: SettingsModel) {
        model = GuideModel(settings: settings)
        super.init()
        model.controller = self
    }

    var isVisible: Bool { window?.isVisible == true && !leaving }

    func show(_ mode: GuideMode, firstRun: Bool = false) {
        let front = NSWorkspace.shared.frontmostApplication
        if !isVisible, front?.bundleIdentifier != Bundle.main.bundleIdentifier { previousApp = front }
        leaving = false
        homeFrame = nil
        model.reset(mode, firstRun: firstRun)
        let window = self.window ?? makeWindow()
        let size = mode == .welcome ? GuideStyle.welcomeSize : GuideStyle.whatsNewSize
        // A new view each time, so the welcome animation plays again.
        let hosting = NSHostingView(rootView: GuideRoot(model: model))
        hosting.sizingOptions = []    // the window decides the size; the guide scales into it
        window.contentView = hosting
        window.alphaValue = 1
        for button in [NSWindow.ButtonType.closeButton, .miniaturizeButton, .zoomButton] {
            window.standardWindowButton(button)?.isHidden = false
        }
        let wasVisible = window.isVisible
        window.setContentSize(size)
        if !wasVisible { center(window) }
        if NSApp.isHidden { NSApp.unhide(nil) }
        NSApp.activate()
        window.makeKeyAndOrderFront(nil)
        startWatching()
    }

    private func makeWindow() -> NSWindow {
        let window = NSWindow(contentRect: NSRect(origin: .zero, size: GuideStyle.welcomeSize),
                              styleMask: [.titled, .closable, .fullSizeContentView], backing: .buffered, defer: false)
        window.title = "Welcome to Shelf"
        window.titleVisibility = .hidden
        window.titlebarAppearsTransparent = true
        window.isMovableByWindowBackground = true
        window.isReleasedWhenClosed = false
        window.appearance = NSAppearance(named: .darkAqua)
        window.backgroundColor = NSColor(srgbRed: 0x18 / 255, green: 0x19 / 255, blue: 0x1D / 255, alpha: 1)
        window.delegate = self
        self.window = window
        return window
    }

    /// A little above the middle of the screen with the mouse, as macOS places new windows.
    private func center(_ window: NSWindow) {
        let mouse = NSEvent.mouseLocation
        guard let screen = NSScreen.screens.first(where: { NSMouseInRect(mouse, $0.frame, false) }) ?? NSScreen.main else {
            window.center()
            return
        }
        let visible = screen.visibleFrame
        let size = window.frame.size
        let x = visible.midX - size.width / 2
        let y = visible.minY + (visible.height - size.height) * 0.58
        window.setFrameOrigin(NSPoint(x: x.rounded(), y: y.rounded()))
    }

    // MARK: Following the shelf and Accessibility

    /// Auto-paste turns green the moment it's allowed in System Settings, and the guide comes back.
    private func startWatching() {
        axTimer?.invalidate()
        axTimer = Timer.scheduledTimer(withTimeInterval: 0.5, repeats: true) { [weak self] _ in
            guard let self else { return }
            let allowed = AXIsProcessTrusted()
            guard allowed != model.canAutoPaste else { return }
            withAnimation(.spring(response: 0.35, dampingFraction: 0.75)) { self.model.canAutoPaste = allowed }
            if allowed, isVisible, model.mode == .welcome, model.step == .autoPaste { GuideSound.success.play() }
            if allowed, model.step == .autoPaste, isVisible {
                NSApp.activate()
                window?.makeKeyAndOrderFront(nil)
            }
        }
    }

    /// The shelf opened: "Try it" is done, and the window moves up out of its way.
    func shelfOpened() {
        guard isVisible, let window else { return }
        let trying = model.mode == .welcome && model.step == .tryIt
        if trying { GuideSound.open.play() }
        withAnimation(.easeOut(duration: 0.25)) {
            model.shelfOpen = true
            if trying { model.sawShelf = true }
        }
        guard let screen = window.screen else { return }
        let shelfTop = screen.visibleFrame.minY + 8 + 312 + 16
        guard window.frame.minY < shelfTop else { return }
        if homeFrame == nil { homeFrame = window.frame }
        var frame = window.frame
        frame.origin.y = min(shelfTop, screen.visibleFrame.maxY - frame.height)
        move(window, to: frame)
    }

    /// The shelf closed: back into place, and the keys go to the guide again (Return in the shelf
    /// pastes into the guide's box, so it must be the key window before ⌘V arrives).
    func shelfClosed() {
        guard isVisible, let window else { return }
        if model.mode == .welcome && model.step == .tryIt && model.shelfOpen { GuideSound.close.play() }
        withAnimation(.easeOut(duration: 0.25)) { model.shelfOpen = false }
        if let home = homeFrame {
            homeFrame = nil
            move(window, to: home)
        }
        if NSApp.isActive { window.makeKeyAndOrderFront(nil) }
    }

    /// Something was copied: copying the sample line by hand counts as well as the Copy button.
    func captured(_ text: String?) {
        guard isVisible, model.mode == .welcome, !model.copied,
              text?.trimmingCharacters(in: .whitespacesAndNewlines) == GuideModel.sample else { return }
        GuideSound.pop.play()
        withAnimation(.spring(response: 0.35, dampingFraction: 0.75)) { model.copied = true }
    }

    private func move(_ window: NSWindow, to frame: NSRect) {
        guard !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion else {
            window.setFrame(frame, display: true)
            return
        }
        NSAnimationContext.runAnimationGroup { context in
            context.duration = 0.3
            context.timingFunction = CAMediaTimingFunction(controlPoints: 0.2, 0.8, 0.2, 1)
            window.animator().setFrame(frame, display: true)
        }
    }

    func stepChanged(_ step: GuideStep) {
        if step == .done && model.mode == .welcome { showHint() } else { hideHint() }
    }

    // MARK: Closing

    /// Start Using Shelf: the window shrinks into the menu bar icon, which "Shelf lives here" points at.
    func finish() {
        guard let window, isVisible else { return }
        leaving = true
        let reduceMotion = NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
        guard !reduceMotion, let icon = actions?.statusItemFrame() else {
            fadeOut(window)
            return
        }
        for button in [NSWindow.ButtonType.closeButton, .miniaturizeButton, .zoomButton] {
            window.standardWindowButton(button)?.isHidden = true
        }
        GuideSound.fly.play()
        showTrail(from: NSPoint(x: window.frame.maxX - 10, y: window.frame.maxY - 6), to: icon)
        let size = window.frame.size
        let target = NSRect(x: icon.midX - size.width * 0.03, y: icon.midY - size.height * 0.03,
                            width: size.width * 0.06, height: size.height * 0.06)
        NSAnimationContext.runAnimationGroup({ context in
            context.duration = 0.6
            context.timingFunction = CAMediaTimingFunction(controlPoints: 0.6, 0, 0.3, 1)
            window.animator().setFrame(target, display: true)
            window.animator().alphaValue = 0
        }, completionHandler: { [weak self] in
            self?.didLeave(keepHint: true)
        })
    }

    /// Esc on the last screen, Continue on What's New: a quick fade.
    func close() {
        guard let window, isVisible else { return }
        leaving = true
        fadeOut(window)
    }

    private func fadeOut(_ window: NSWindow) {
        NSAnimationContext.runAnimationGroup({ context in
            context.duration = 0.18
            window.animator().alphaValue = 0
        }, completionHandler: { [weak self] in
            self?.didLeave(keepHint: false)
        })
    }

    private func didLeave(keepHint: Bool) {
        guard let window else { return }
        window.orderOut(nil)
        window.alphaValue = 1
        window.contentView = nil   // stops the tour's timers and animations
        cleanUp(keepHint: keepHint)
    }

    /// The red button.
    func windowWillClose(_ notification: Notification) {
        leaving = true
        cleanUp(keepHint: false)
        DispatchQueue.main.async { [weak self] in
            guard let window = self?.window, !window.isVisible else { return }
            window.contentView = nil   // stops the tour's timers and animations
        }
    }

    private func cleanUp(keepHint: Bool) {
        axTimer?.invalidate()
        axTimer = nil
        homeFrame = nil
        if keepHint {
            hintTimer?.invalidate()
            hintTimer = Timer.scheduledTimer(withTimeInterval: 2.5, repeats: false) { [weak self] _ in self?.hideHint() }
        } else {
            hideHint()
        }
        // Back to the app you were in, so ⇧⌘V pastes there.
        if let previousApp, !previousApp.isTerminated {
            previousApp.activate()
        } else {
            NSApp.deactivate()
        }
        previousApp = nil
    }

    // MARK: The trail into the menu bar

    private var trail: NSPanel?

    /// Glowing dots from the guide's corner to the menu bar icon, and a ring on the icon as it lands,
    /// in a click-through panel that goes away by itself.
    private func showTrail(from start: NSPoint, to icon: NSRect) {
        let end = NSPoint(x: icon.midX, y: icon.midY)
        let control = NSPoint(x: end.x - 14, y: start.y + (end.y - start.y) * 0.33)
        let rect = NSRect(x: min(start.x, end.x) - 60, y: min(start.y, end.y) - 60,
                          width: abs(end.x - start.x) + 120, height: abs(end.y - start.y) + 120)
        let local = { (p: NSPoint) in CGPoint(x: p.x - rect.minX, y: rect.maxY - p.y) }   // top-left origin
        let points = (0...8).map { i -> CGPoint in
            let t = CGFloat(i) / 8
            let x = (1 - t) * (1 - t) * start.x + 2 * (1 - t) * t * control.x + t * t * end.x
            let y = (1 - t) * (1 - t) * start.y + 2 * (1 - t) * t * control.y + t * t * end.y
            return local(NSPoint(x: x, y: y))
        }
        let iconRect = CGRect(origin: local(NSPoint(x: icon.minX, y: icon.maxY)), size: icon.size)
        let panel = NSPanel(contentRect: rect, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = false
        panel.level = .statusBar
        panel.ignoresMouseEvents = true
        panel.collectionBehavior = [.canJoinAllSpaces, .stationary]
        let hosting = NSHostingView(rootView: FlyTrail(points: points, icon: iconRect))
        hosting.sizingOptions = []
        panel.contentView = hosting
        panel.orderFrontRegardless()
        trail?.orderOut(nil)
        trail = panel
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.8) { [weak self, weak panel] in
            panel?.orderOut(nil)
            if self?.trail === panel { self?.trail = nil }
        }
    }

    // MARK: "Shelf lives here"

    private func showHint() {
        hintTimer?.invalidate()
        guard let icon = actions?.statusItemFrame() else { return }
        let size = NSSize(width: 190, height: 64)
        let panel = hint ?? {
            let panel = NSPanel(contentRect: NSRect(origin: .zero, size: size), styleMask: [.borderless, .nonactivatingPanel],
                                backing: .buffered, defer: false)
            panel.isOpaque = false
            panel.backgroundColor = .clear
            panel.hasShadow = false
            panel.level = .statusBar
            panel.ignoresMouseEvents = true
            panel.hidesOnDeactivate = false
            panel.collectionBehavior = [.canJoinAllSpaces, .stationary]
            let hosting = NSHostingView(rootView: MenuBarHint())
            hosting.sizingOptions = []
            panel.contentView = hosting
            self.hint = panel
            return panel
        }()
        var x = icon.midX - size.width / 2
        if let screen = NSScreen.screens.first(where: { $0.frame.intersects(icon) }) {
            x = min(max(x, screen.frame.minX + 8), screen.frame.maxX - size.width - 8)
        }
        panel.setFrame(NSRect(x: x, y: icon.minY - size.height - 2, width: size.width, height: size.height), display: true)
        // The bubble's arrow points at the icon even when the bubble is pushed in from the screen's edge.
        (panel.contentView as? NSHostingView<MenuBarHint>)?.rootView = MenuBarHint(arrowX: icon.midX - x)
        panel.alphaValue = 0
        panel.orderFrontRegardless()
        NSAnimationContext.runAnimationGroup { context in
            context.duration = 0.25
            panel.animator().alphaValue = 1
        }
    }

    private func hideHint() {
        hintTimer?.invalidate()
        hintTimer = nil
        guard let panel = hint, panel.isVisible else { return }
        NSAnimationContext.runAnimationGroup({ context in
            context.duration = 0.25
            panel.animator().alphaValue = 0
        }, completionHandler: {
            panel.orderOut(nil)
        })
    }
}
