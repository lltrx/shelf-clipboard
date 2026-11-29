import SwiftUI

// The welcome guide's screens and the What's New screen. Their state is GuideModel (Guide.swift).
// The look follows the approved design: a dark window that echoes the icon, one idea per screen,
// and each screen asks you to do the thing rather than read about it.

private func rgb(_ hex: UInt32, _ opacity: Double = 1) -> Color {
    Color(.sRGB, red: Double((hex >> 16) & 0xFF) / 255, green: Double((hex >> 8) & 0xFF) / 255,
          blue: Double(hex & 0xFF) / 255, opacity: opacity)
}

enum GuideStyle {
    static let window = rgb(0x18191D)
    static let card = rgb(0x222328)
    static let cardLine = rgb(0x2F3036)
    static let key = rgb(0x2A2B30)
    static let keyLine = rgb(0x44454C)
    static let text = rgb(0xF5F5F7)
    static let soft = rgb(0xE5E5EA)
    static let secondary = rgb(0xA1A1AA)
    static let muted = rgb(0x8E8E96)
    static let dot = rgb(0x3A3B41)
    static let row = rgb(0x202126)
    static let rowOn = rgb(0x26272C)
    static let button = rgb(0x0071E3)
    static let accent = rgb(0x0A84FF)
    static let green = rgb(0x30D158)
    static let orange = rgb(0xFF9F0A)
    static let welcomeSize = CGSize(width: 760, height: 500)
    static let whatsNewSize = CGSize(width: 600, height: 480)
}

/// The guide at its designed size, scaled to the window (which shrinks it into the menu bar at the end).
struct GuideRoot: View {
    @ObservedObject var model: GuideModel

    var body: some View {
        let base = model.mode == .welcome ? GuideStyle.welcomeSize : GuideStyle.whatsNewSize
        GeometryReader { geo in
            let scale = max(0.01, min(geo.size.width / base.width, geo.size.height / base.height))
            Group {
                if model.mode == .welcome {
                    GuideFlowView(model: model)
                } else {
                    WhatsNewView(model: model)
                }
            }
            .frame(width: base.width, height: base.height)
            .scaleEffect(scale)
            .frame(width: geo.size.width, height: geo.size.height)
        }
        .ignoresSafeArea()   // the design runs under the transparent title bar; without this it was shrunk and framed
        .background(GuideStyle.window)
        .foregroundStyle(GuideStyle.text)
        .environment(\.colorScheme, .dark)
    }
}

// MARK: - Pieces

struct KeyCap: View {
    let label: String
    var large = false
    var pressed = false   // pushed down: the keys on "Try it" when the shelf opens

    init(_ label: String, large: Bool = false, pressed: Bool = false) {
        self.label = label
        self.large = large
        self.pressed = pressed
    }

    var body: some View {
        let radius: CGFloat = large ? 8 : 6
        let edge: CGFloat = large ? 2 : 1.5
        Text(label)
            .font(.system(size: large ? 17 : 12, weight: .medium))
            .foregroundStyle(GuideStyle.soft)
            .padding(.horizontal, large ? 8 : 6)
            .frame(minWidth: large ? 38 : 24, minHeight: large ? 36 : 22)
            .background(RoundedRectangle(cornerRadius: radius).fill(GuideStyle.key))
            .overlay(RoundedRectangle(cornerRadius: radius).strokeBorder(GuideStyle.keyLine, lineWidth: 1))
            .offset(y: pressed ? edge * 0.75 : 0)
            .background(RoundedRectangle(cornerRadius: radius).fill(GuideStyle.keyLine).offset(y: edge))
    }
}

private struct Heading: View {
    let title: String
    let subtitle: String
    var size: CGFloat = 34

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(title).font(.system(size: size, weight: .bold)).tracking(-0.5)
            Text(subtitle)
                .font(.system(size: 16))
                .foregroundStyle(GuideStyle.secondary)
                .lineSpacing(3)
                .fixedSize(horizontal: false, vertical: true)
        }
    }
}

/// A numbered step that turns into a green tick.
private struct StepBadge: View {
    let number: Int
    let done: Bool
    var celebrate = false   // a burst of little cards as it turns green

    var body: some View {
        ZStack {
            if done {
                if celebrate {
                    Burst(count: 14, distance: 46, piece: CGSize(width: 7, height: 9), spin: true)
                }
                Circle().fill(GuideStyle.green)
                Image(systemName: "checkmark").font(.system(size: 12, weight: .heavy)).foregroundStyle(rgb(0x0B2E16))
            } else {
                Circle().fill(GuideStyle.key)
                Circle().strokeBorder(GuideStyle.dot, lineWidth: 1)
                Text("\(number)").font(.system(size: 13, weight: .semibold))
            }
        }
        .frame(width: 28, height: 28)
        .transition(.scale(scale: 0.6).combined(with: .opacity))
        .id(done)
    }
}

private struct StepDots: View {
    let index: Int
    let count: Int

    var body: some View {
        HStack(spacing: 6) {
            ForEach(0..<count, id: \.self) { i in
                Capsule()
                    .fill(i == index ? GuideStyle.text : GuideStyle.dot)
                    .frame(width: i == index ? 18 : 6, height: 6)
            }
        }
        .animation(.spring(response: 0.35, dampingFraction: 0.8), value: index)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Step \(index + 1) of \(count)")
    }
}

/// White, with ↩ when Return presses it.
private struct PrimaryButtonStyle: ButtonStyle {
    var showsReturn = true
    var shimmer = false   // a glow, and light sweeping across now and then (Get Started)

    func makeBody(configuration: Configuration) -> some View {
        PrimaryButtonLabel(configuration: configuration, showsReturn: showsReturn, shimmer: shimmer)
    }
}

private struct PrimaryButtonLabel: View {
    let configuration: ButtonStyleConfiguration
    let showsReturn: Bool
    let shimmer: Bool
    @Environment(\.isEnabled) private var enabled

    var body: some View {
        HStack(spacing: 10) {
            configuration.label.font(.system(size: 15, weight: .semibold))
            if showsReturn && enabled {
                Text("↩")
                    .font(.system(size: 12))
                    .foregroundStyle(rgb(0x3A3B41))
                    .padding(.horizontal, 6)
                    .frame(height: 22)
                    .background(RoundedRectangle(cornerRadius: 5).fill(Color.black.opacity(0.08)))
            }
        }
        .foregroundStyle(enabled ? GuideStyle.window : GuideStyle.muted)
        .padding(.leading, 18)
        .padding(.trailing, showsReturn && enabled ? 11 : 18)
        .frame(height: 40)
        .background(RoundedRectangle(cornerRadius: 10).fill(
            !enabled ? GuideStyle.key : configuration.isPressed ? rgb(0xD5D5DA) : GuideStyle.text))
        .overlay {
            if shimmer && enabled {
                Sheen(width: 50, travel: 120, delay: 2.2, repeats: true, strength: 0.75)
                    .clipShape(RoundedRectangle(cornerRadius: 10))
            }
        }
        .shadow(color: rgb(0x508CFF).opacity(shimmer && enabled ? 0.35 : 0), radius: 15, y: 8)
        .scaleEffect(configuration.isPressed ? 0.97 : 1)
        .animation(.spring(response: 0.25, dampingFraction: 0.7), value: configuration.isPressed)
        .contentShape(Rectangle())
    }
}

private struct BlueButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: 14, weight: .semibold))
            .foregroundStyle(.white)
            .padding(.horizontal, 13)
            .frame(height: 34)
            .background(RoundedRectangle(cornerRadius: 8).fill(GuideStyle.button.opacity(configuration.isPressed ? 0.8 : 1)))
            .contentShape(Rectangle())
    }
}

private struct LinkButton: View {
    let title: String
    let action: () -> Void
    @State private var hover = false

    init(_ title: String, action: @escaping () -> Void) {
        self.title = title
        self.action = action
    }

    var body: some View {
        Button(action: action) {
            Text(title).font(.system(size: 14)).foregroundStyle(hover ? GuideStyle.text : GuideStyle.secondary)
        }
        .buttonStyle(.plain)
        .onHover { hover = $0 }
    }
}

/// Fades in and rises a little, after a delay (only fades with Reduce Motion).
private struct Rise: ViewModifier {
    let shown: Bool
    let delay: Double
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func body(content: Content) -> some View {
        content
            .opacity(shown ? 1 : 0)
            .offset(y: shown || reduceMotion ? 0 : 12)
            .blur(radius: shown || reduceMotion ? 0 : 10)
            .animation(.spring(response: 0.6, dampingFraction: 0.85).delay(delay), value: shown)
    }
}

private extension View {
    func rise(_ shown: Bool, delay: Double) -> some View { modifier(Rise(shown: shown, delay: delay)) }

    func guideCard() -> some View {
        background(RoundedRectangle(cornerRadius: 12).fill(GuideStyle.card))
            .overlay(RoundedRectangle(cornerRadius: 12).strokeBorder(GuideStyle.cardLine, lineWidth: 1))
    }
}

/// Shelf's icon, built piece by piece: the shelf, then the three cards dropping onto it.
struct ShelfIconBuild: View {
    var play: Bool
    var size: CGFloat = 136
    var effects = false   // the welcome screen: a glow behind, a sheen across, sparkles around

    var body: some View {
        let s = size / 136
        ZStack(alignment: .topLeading) {
            RoundedRectangle(cornerRadius: 31 * s, style: .continuous)
                .fill(LinearGradient(colors: [rgb(0x4A4A4F), rgb(0x1F1F22)], startPoint: .top, endPoint: .bottom))
                .overlay(RoundedRectangle(cornerRadius: 31 * s, style: .continuous).strokeBorder(Color.white.opacity(0.08), lineWidth: 1))
                .shadow(color: .black.opacity(0.45), radius: 20 * s, y: 18 * s)
            Capsule()
                .fill(rgb(0xE0E0E3))
                .frame(width: 92 * s, height: 4 * s)
                .scaleEffect(x: play ? 1 : 0.001, y: 1, anchor: .leading)
                .offset(x: 22 * s, y: 102 * s)
                .animation(.easeOut(duration: 0.5).delay(0.15), value: play)
            card(rgb(0x5E5E62), x: 27, delay: 0.4, s: s)
            card(rgb(0xB1B1B5), x: 47, delay: 0.55, s: s)
            ZStack(alignment: .topLeading) {
                RoundedRectangle(cornerRadius: 8 * s).fill(Color.white)
                bar(rgb(0x2C2C2E), x: 6, y: 8, w: 18, h: 4, s: s)
                bar(rgb(0xD1D1D6), x: 6, y: 19, w: 29, h: 3, s: s)
                bar(rgb(0xD1D1D6), x: 6, y: 26, w: 25, h: 3, s: s)
                bar(rgb(0xD1D1D6), x: 6, y: 33, w: 28, h: 3, s: s)
                bar(rgb(0xD1D1D6), x: 6, y: 40, w: 20, h: 3, s: s)
            }
            .frame(width: 41 * s, height: 56 * s)
            .modifier(Drop(play: play, x: 67 * s, y: 42 * s, delay: 0.7, s: s))
        }
        .frame(width: size, height: size, alignment: .topLeading)
        .overlay {
            if effects {
                Sheen(width: 46 * s, travel: 120 * s, delay: 1.25)
                    .clipShape(RoundedRectangle(cornerRadius: 31 * s, style: .continuous))
            }
        }
        .background { if effects { IconGlow(size: 228 * s) } }
        .overlay(alignment: .topLeading) { if effects { sparkles(s) } }
        .accessibilityHidden(true)
    }

    /// Where the sparkles twinkle, around the icon: x, y, size, color, delay (after the cards land).
    private func sparkles(_ s: CGFloat) -> some View {
        let spots: [(CGFloat, CGFloat, CGFloat, UInt32, Double)] = [
            (-30, 12, 14, 0xFFFFFF, 1.12), (150, -8, 10, 0x8AB4FF, 1.2), (162, 70, 14, 0xFFFFFF, 1.28),
            (-38, 92, 10, 0xC4A8FF, 1.34), (40, -32, 8, 0xFFFFFF, 1.24), (104, 150, 9, 0x8AE9FF, 1.4),
            (-10, 150, 7, 0xFFFFFF, 1.32), (148, 132, 7, 0xFFFFFF, 1.16),
        ]
        return ZStack(alignment: .topLeading) {
            ForEach(spots.indices, id: \.self) { i in
                Sparkle(size: spots[i].2 * s, color: rgb(spots[i].3), delay: spots[i].4)
                    .offset(x: spots[i].0 * s, y: spots[i].1 * s)
            }
        }
    }

    private func card(_ color: Color, x: CGFloat, delay: Double, s: CGFloat) -> some View {
        RoundedRectangle(cornerRadius: 8 * s)
            .fill(color)
            .frame(width: 41 * s, height: 56 * s)
            .modifier(Drop(play: play, x: x * s, y: 42 * s, delay: delay, s: s))
    }

    private func bar(_ color: Color, x: CGFloat, y: CGFloat, w: CGFloat, h: CGFloat, s: CGFloat) -> some View {
        Capsule().fill(color).frame(width: w * s, height: h * s).offset(x: x * s, y: y * s)
    }
}

private struct Drop: ViewModifier {
    let play: Bool
    let x: CGFloat
    let y: CGFloat
    let delay: Double
    let s: CGFloat

    func body(content: Content) -> some View {
        content
            .offset(x: x, y: play ? y : y - 34 * s)
            .opacity(play ? 1 : 0)
            .animation(.spring(response: 0.5, dampingFraction: 0.62).delay(delay), value: play)
    }
}

// MARK: - The welcome guide

private struct GuideFlowView: View {
    @ObservedObject var model: GuideModel
    @State private var pointer: CGPoint?   // for the welcome screen's spotlight

    var body: some View {
        ZStack(alignment: .topTrailing) {
            if model.step == .welcome {
                WelcomeBackdrop(pointer: pointer).transition(.opacity)
            }
            if model.step == .done {
                ConfettiRain().transition(.opacity)
            }
            VStack(spacing: 0) {
                screen
                    .id(model.step)
                    .transition(.asymmetric(
                        insertion: .opacity.combined(with: .offset(x: model.forward ? 28 : -28)),
                        removal: .opacity.combined(with: .offset(x: model.forward ? -28 : 28))))
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                GuideFooter(model: model)
                    .frame(height: 76)
            }
            if model.step == .done {
                // Esc on the last screen closes the guide.
                Button("") { model.close() }
                    .keyboardShortcut(.cancelAction)
                    .opacity(0)
                    .frame(width: 0, height: 0)
            } else {
                Button { model.skip() } label: {
                    HStack(spacing: 8) {
                        Text("Skip").font(.system(size: 13))
                        KeyCap("esc")
                    }
                }
                .buttonStyle(.plain)
                .foregroundStyle(GuideStyle.secondary)
                .keyboardShortcut(.cancelAction)
                .help("Jump to the end. Reopen the guide any time from the menu bar.")
                .padding(.top, 12)
                .padding(.trailing, 18)
            }
        }
        .overlay(alignment: .topLeading) {
            Button { model.toggleSound() } label: {
                Image(systemName: model.soundOn ? "speaker.wave.2" : "speaker.slash")
                    .font(.system(size: 12, weight: .medium))
                    .frame(width: 26, height: 26)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .foregroundStyle(GuideStyle.secondary)
            .help(model.soundOn ? "Turn sounds off" : "Turn sounds on")
            .accessibilityLabel(model.soundOn ? "Turn sounds off" : "Turn sounds on")
            .padding(.top, 8)
            .padding(.leading, 76)
        }
        .onContinuousHover { phase in
            switch phase {
            case .active(let location): pointer = location
            case .ended: pointer = nil
            }
        }
    }

    @ViewBuilder private var screen: some View {
        switch model.step {
        case .welcome: WelcomeScreen()
        case .tryIt: TryScreen(model: model)
        case .autoPaste: AutoPasteScreen(model: model)
        case .personalize: PersonalizeScreen(model: model, settings: model.settings)
        case .tour: TourScreen(model: model)
        case .done: DoneScreen(model: model)
        }
    }
}

private struct GuideFooter: View {
    @ObservedObject var model: GuideModel

    var body: some View {
        HStack(spacing: 0) {
            HStack {
                if model.step != .welcome { LinkButton("Back") { model.back() } }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            StepDots(index: model.step.rawValue, count: GuideStep.allCases.count)
            HStack(spacing: 16) { trailing }
                .frame(maxWidth: .infinity, alignment: .trailing)
        }
        .padding(.horizontal, 28)
    }

    @ViewBuilder private var trailing: some View {
        switch model.step {
        case .welcome:
            Button("Get started") { model.next() }
                .buttonStyle(PrimaryButtonStyle(shimmer: true))
                .keyboardShortcut(.defaultAction)
        case .done:
            Button("Start using Shelf") { model.finish() }
                .buttonStyle(PrimaryButtonStyle())
                .keyboardShortcut(.defaultAction)
        default:
            if model.step == .autoPaste && !model.canAutoPaste {
                LinkButton("Not now") { model.next() }
                    .help("Return will copy instead of paste. Turn auto-paste on later from the menu bar.")
            }
            Button("Continue") { model.next() }
                .buttonStyle(PrimaryButtonStyle(showsReturn: model.canContinue))
                .keyboardShortcut(.defaultAction)
                .disabled(!model.canContinue)
        }
    }
}

// MARK: 1 · Welcome

private struct WelcomeScreen: View {
    @State private var shown = false

    var body: some View {
        VStack(spacing: 0) {
            ShelfIconBuild(play: shown, effects: true)
                .padding(.bottom, 30)
            Text("WELCOME TO SHELF")
                .font(.system(size: 13, weight: .semibold))
                .tracking(1)
                .foregroundStyle(GuideStyle.muted)
                .padding(.bottom, 10)
                .rise(shown, delay: 0.95)
            Text("Everything you copy,\nready to paste.")
                .font(.system(size: 44, weight: .bold))
                .tracking(-0.8)
                .multilineTextAlignment(.center)
                .rise(shown, delay: 1.05)
            Text("Shelf keeps what you copy on this Mac and hands it back with one shortcut. Let's try it. It takes about a minute.")
                .font(.system(size: 16))
                .foregroundStyle(GuideStyle.secondary)
                .lineSpacing(3)
                .multilineTextAlignment(.center)
                .frame(maxWidth: 470)
                .padding(.top, 16)
                .rise(shown, delay: 1.2)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .padding(.top, 36)
        .onAppear {
            shown = true
            GuideSound.intro.play()   // timed to the shelf drawing and the three cards landing
        }
    }
}

// MARK: 2 · Try it

private struct TryScreen: View {
    @ObservedObject var model: GuideModel
    @State private var pressed = false   // the keycaps, pushed down as the shelf opens

    var body: some View {
        VStack(alignment: .leading, spacing: 26) {
            Heading(title: "Try it.", subtitle: "Two shortcuts. That's the whole trick.")

            HStack(alignment: .top, spacing: 16) {
                StepBadge(number: 1, done: model.copied)
                VStack(alignment: .leading, spacing: 10) {
                    Text("Copy this line").font(.system(size: 17, weight: .semibold)).frame(height: 28)
                    HStack(spacing: 16) {
                        Text(GuideModel.sample)
                            .font(.system(size: 15))
                            .foregroundStyle(GuideStyle.soft)
                            .textSelection(.enabled)
                        Spacer(minLength: 0)
                        if model.copied {
                            Label("Copied", systemImage: "checkmark")
                                .font(.system(size: 14, weight: .semibold))
                                .foregroundStyle(GuideStyle.green)
                                .frame(height: 34)
                                .padding(.trailing, 6)
                                .background(Burst(count: 8, distance: 26, colors: [GuideStyle.green, rgb(0x9BF0B4)]))
                                .transition(.scale(scale: 0.7).combined(with: .opacity))
                        } else {
                            Button { model.copySample() } label: {
                                HStack(spacing: 8) {
                                    Text("Copy")
                                    Text("⌘C").font(.system(size: 12)).opacity(0.85)
                                }
                            }
                            .buttonStyle(BlueButtonStyle())
                            .keyboardShortcut("c")
                        }
                    }
                    .padding(.leading, 16)
                    .padding(.trailing, 10)
                    .padding(.vertical, 10)
                    .guideCard()
                }
            }

            HStack(alignment: .top, spacing: 16) {
                StepBadge(number: 2, done: model.sawShelf, celebrate: true)
                VStack(alignment: .leading, spacing: 8) {
                    HStack(spacing: 14) {
                        Text("Now press").font(.system(size: 17, weight: .semibold))
                        Button { model.openShelf() } label: {
                            HStack(spacing: 6) {
                                ForEach(Array(model.openKeys.enumerated()), id: \.offset) { _, key in
                                    KeyCap(key, large: true, pressed: pressed)
                                }
                            }
                        }
                        .buttonStyle(.plain)
                        .help("Press these keys, or click them")
                        .accessibilityLabel("Open the shelf")
                    }
                    Text(note)
                        .font(.system(size: model.sawShelf ? 15 : 14))
                        .foregroundStyle(model.sawShelf ? GuideStyle.soft : GuideStyle.muted)
                        .lineSpacing(2)
                        .fixedSize(horizontal: false, vertical: true)
                        .id(note)
                        .transition(.opacity)
                }
                .opacity(model.copied || model.sawShelf ? 1 : 0.4)
            }
        }
        .padding(.horizontal, 64)
        .padding(.top, 58)
        .animation(.spring(response: 0.35, dampingFraction: 0.8), value: model.copied)
        .animation(.easeOut(duration: 0.25), value: model.shelfOpen)
        .onChange(of: model.shelfOpen) {
            guard model.shelfOpen else { return }
            withAnimation(.easeOut(duration: 0.08)) { pressed = true }
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.16) {
                withAnimation(.spring(response: 0.25, dampingFraction: 0.6)) { pressed = false }
            }
        }
    }

    private var note: String {
        if model.shelfOpen { return "That's your shelf. Everything you copy lands here, newest first. Press Esc to put it away." }
        if model.sawShelf { return "Nice. \(model.openShortcut) works in every app, any time." }
        return "It opens your shelf from any app."
    }
}

// MARK: 3 · Auto-paste

private struct AutoPasteScreen: View {
    @ObservedObject var model: GuideModel
    @FocusState private var boxFocused: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 22) {
            Heading(title: "Let Return paste for you.",
                    subtitle: "macOS asks you to allow Shelf in Accessibility. Shelf only uses it to press ⌘V in the app you were in. Nothing else.")

            HStack(spacing: 14) {
                if model.canAutoPaste {
                    ZStack {
                        Ripple(color: GuideStyle.green)
                        Ripple(color: GuideStyle.green, delay: 0.25)
                        StepBadge(number: 0, done: true)
                    }
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Allowed").font(.system(size: 15, weight: .semibold))
                        Text("Return now pastes for you.").font(.system(size: 13)).foregroundStyle(GuideStyle.secondary)
                    }
                    Spacer(minLength: 0)
                } else {
                    Circle().fill(GuideStyle.orange).frame(width: 10, height: 10).frame(width: 28, height: 28)
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Not allowed yet").font(.system(size: 15, weight: .semibold))
                        Text("Shelf notices the moment you turn it on.").font(.system(size: 13)).foregroundStyle(GuideStyle.secondary)
                    }
                    Spacer(minLength: 0)
                    Button("Open System Settings") { model.allowAutoPaste() }
                        .buttonStyle(BlueButtonStyle())
                }
            }
            .padding(.leading, 16)
            .padding(.trailing, 14)
            .frame(height: 64)
            .background(RoundedRectangle(cornerRadius: 12).fill(GuideStyle.card))
            .overlay(RoundedRectangle(cornerRadius: 12).strokeBorder(
                model.canAutoPaste ? GuideStyle.green.opacity(0.55) : GuideStyle.cardLine, lineWidth: 1))
            .shadow(color: GuideStyle.green.opacity(model.canAutoPaste ? 0.22 : 0), radius: 20)

            VStack(alignment: .leading, spacing: 10) {
                HStack {
                    Text("Try it: press \(model.openShortcut), then Return").font(.system(size: 15, weight: .semibold))
                    Spacer()
                    if model.pasted {
                        Label("Pasted", systemImage: "checkmark")
                            .font(.system(size: 14, weight: .semibold))
                            .foregroundStyle(GuideStyle.green)
                            .transition(.scale(scale: 0.7).combined(with: .opacity))
                    }
                }
                TextField("", text: $model.pasteTest, prompt: Text("The line you copied lands here."))
                    .textFieldStyle(.plain)
                    .font(.system(size: 15))
                    .padding(.horizontal, 14)
                    .frame(height: 46)
                    .background(RoundedRectangle(cornerRadius: 8).fill(rgb(0x111215)))
                    .overlay(RoundedRectangle(cornerRadius: 8).strokeBorder(boxFocused ? GuideStyle.accent : rgb(0x34353B),
                                                                           lineWidth: boxFocused ? 2 : 1))
                    .focused($boxFocused)
                    .disabled(!model.canAutoPaste)
            }
            .opacity(model.canAutoPaste ? 1 : 0.4)
        }
        .padding(.horizontal, 64)
        .padding(.top, 58)
        .animation(.spring(response: 0.35, dampingFraction: 0.8), value: model.canAutoPaste)
        .animation(.spring(response: 0.35, dampingFraction: 0.8), value: model.pasted)
        .onAppear { if model.canAutoPaste { focusBox() } }
        .onChange(of: model.canAutoPaste) { if model.canAutoPaste { focusBox() } }
    }

    private func focusBox() {
        DispatchQueue.main.async { boxFocused = true }
    }
}

// MARK: 4 · Make it yours

private struct PersonalizeScreen: View {
    @ObservedObject var model: GuideModel
    @ObservedObject var settings: SettingsModel

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Heading(title: "Make it yours.", subtitle: "Change any of this later in Settings (⌘,).")
            VStack(spacing: 0) {
                row("Return pastes", "Bold, links and lists, or just the words. ⇧↩ always does the other.") {
                    GuideChoice(options: [("With formatting", "textformat"), ("Plain text", "text.alignleft")],
                                selection: Binding(get: { settings.plainByDefault ? 1 : 0 },
                                                   set: { settings.plainByDefault = $0 == 1 }))
                        .accessibilityLabel("Return pastes")
                }
                divider
                row("Open Shelf at login", "So \(model.openShortcut) is always there.") {
                    toggle("Open Shelf at login", binding(\.launchAtLogin))
                }
                divider
                row("Add screenshots to the shelf", "Screenshots you take show up as cards, ready to mark up and paste.") {
                    toggle("Add screenshots to the shelf", binding(\.addScreenshots))
                }
                divider
                row("Tell me when there's an update",
                    "Once a day Shelf asks GitHub for the newest version number. Nothing you copy ever leaves your Mac.") {
                    toggle("Tell me when there's an update", binding(\.checkForUpdates))
                }
            }
            .padding(.top, 14)
        }
        .padding(.horizontal, 64)
        .padding(.top, 54)
    }

    private var divider: some View {
        Rectangle().fill(rgb(0x2A2B30)).frame(height: 1)
    }

    private func row<Control: View>(_ title: String, _ detail: String, @ViewBuilder control: () -> Control) -> some View {
        HStack(spacing: 20) {
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(.system(size: 15, weight: .semibold))
                Text(detail)
                    .font(.system(size: 13))
                    .foregroundStyle(GuideStyle.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 0)
            control()
        }
        .padding(.vertical, 11)
    }

    private func toggle(_ label: String, _ isOn: Binding<Bool>) -> some View {
        Toggle(label, isOn: isOn)
            .toggleStyle(.switch)
            .labelsHidden()
            .tint(GuideStyle.accent)
    }

    private func binding<T>(_ key: ReferenceWritableKeyPath<SettingsModel, T>) -> Binding<T> {
        Binding(get: { settings[keyPath: key] }, set: {
            settings[keyPath: key] = $0
            GuideSound.tick.play()
        })
    }
}

/// A choice of two or three, in the guide's style: a dark track, and a lighter pill that slides to the
/// one chosen.
private struct GuideChoice: View {
    let options: [(title: String, symbol: String)]
    @Binding var selection: Int
    @Namespace private var pill

    var body: some View {
        HStack(spacing: 2) {
            ForEach(options.indices, id: \.self) { i in
                let on = selection == i
                Button {
                    guard !on else { return }
                    GuideSound.tick.play()
                    withAnimation(.spring(response: 0.3, dampingFraction: 0.8)) { selection = i }
                } label: {
                    HStack(spacing: 6) {
                        Image(systemName: options[i].symbol).font(.system(size: 12, weight: .semibold))
                        Text(options[i].title).font(.system(size: 13, weight: .semibold))
                    }
                    .foregroundStyle(on ? GuideStyle.text : GuideStyle.secondary)
                    .padding(.horizontal, 12)
                    .frame(height: 30)
                    .background {
                        if on {
                            RoundedRectangle(cornerRadius: 7, style: .continuous)
                                .fill(rgb(0x4A4B52))
                                .overlay(RoundedRectangle(cornerRadius: 7, style: .continuous)
                                    .strokeBorder(Color.white.opacity(0.1), lineWidth: 1))
                                .shadow(color: .black.opacity(0.35), radius: 3, y: 1)
                                .matchedGeometryEffect(id: "pill", in: pill)
                        }
                    }
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(on ? .isSelected : [])
            }
        }
        .padding(3)
        .background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(GuideStyle.key))
        .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous).strokeBorder(Color.white.opacity(0.06), lineWidth: 1))
        .fixedSize()
    }
}

// MARK: 5 · Four more tricks

private struct Trick {
    let keys: [String]
    let label: String
    let caption: String
}

private struct TourScreen: View {
    @ObservedObject var model: GuideModel

    private var tricks: [Trick] {
        let grab = model.shortcuts[.grabText].map(GuideFlow.keycaps) ?? ["⇧", "⌘", "2"]
        return [
            Trick(keys: ["⌘", "K"], label: "Paste it your way",
                  caption: "⌘K shows every way to paste the selected card: plain text, Markdown, formatted JSON, clean links, one line at a time."),
            Trick(keys: ["⌘", "E"], label: "Mark up images",
                  caption: "⌘E opens any image for arrows, boxes, text, blur and crop, all from the keyboard. Then paste it anywhere."),
            Trick(keys: grab, label: "Grab text from screen",
                  caption: "\(grab.joined()) copies the words from anything on screen: a video, a photo, someone else's shared screen."),
            Trick(keys: ["abc"], label: "Find anything",
                  caption: "Just start typing. Shelf searches the text inside images too, and from:app or @today narrow it down."),
        ]
    }

    var body: some View {
        let list = self.tricks
        HStack(alignment: .top, spacing: 28) {
            VStack(alignment: .leading, spacing: 0) {
                Heading(title: "Four more tricks.", subtitle: "Each one is a shortcut away.", size: 30)
                    .padding(.bottom, 18)
                VStack(spacing: 4) {
                    ForEach(list.indices, id: \.self) { i in
                        tab(list[i], index: i)
                    }
                }
            }
            .frame(width: 268)

            VStack(alignment: .leading, spacing: 12) {
                ZStack {
                    switch model.tour {
                    case 0: PasteAsArt()
                    case 1: MarkupArt()
                    case 2: GrabTextArt()
                    default: SearchArt()
                    }
                }
                .id(model.tour)
                .transition(.opacity.combined(with: .offset(y: 10)))
                .frame(height: 290)
                .frame(maxWidth: .infinity)
                .clipShape(RoundedRectangle(cornerRadius: 14))
                .overlay(RoundedRectangle(cornerRadius: 14).strokeBorder(GuideStyle.cardLine, lineWidth: 1))
                .accessibilityHidden(true)
                Text(list[model.tour].caption)
                    .font(.system(size: 14))
                    .foregroundStyle(GuideStyle.secondary)
                    .lineSpacing(2)
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(minHeight: 42, alignment: .topLeading)
            }
        }
        .padding(.horizontal, 52)
        .padding(.top, 56)
        // The tricks take turns, like short looping clips, until you pick one.
        .task(id: model.tour) {
            try? await Task.sleep(nanoseconds: 5_000_000_000)
            guard !Task.isCancelled, model.tourAuto, model.step == .tour else { return }
            withAnimation(.easeInOut(duration: 0.35)) { model.tour = (model.tour + 1) % 4 }
        }
    }

    private func tab(_ trick: Trick, index: Int) -> some View {
        let on = model.tour == index
        return Button {
            model.tourAuto = false
            GuideSound.tick.play()
            withAnimation(.easeInOut(duration: 0.3)) { model.tour = index }
        } label: {
            HStack(spacing: 12) {
                HStack(spacing: 4) {
                    ForEach(Array(trick.keys.enumerated()), id: \.offset) { _, key in KeyCap(key) }
                }
                .frame(width: 84, alignment: .leading)
                Text(trick.label).font(.system(size: 15, weight: .semibold))
                Spacer(minLength: 0)
            }
            .foregroundStyle(on ? GuideStyle.text : GuideStyle.secondary)
            .padding(.horizontal, 12)
            .frame(height: 50)
            .background(RoundedRectangle(cornerRadius: 10).fill(on ? GuideStyle.rowOn : Color.clear))
            .overlay(alignment: .bottomLeading) {
                if on && model.tourAuto {
                    TourProgress().padding(.horizontal, 12).padding(.bottom, 6)
                }
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}

/// The line under the trick that's playing, filling up until the next one.
private struct TourProgress: View {
    @State private var full = false

    var body: some View {
        Capsule()
            .fill(GuideStyle.accent)
            .frame(height: 2)
            .scaleEffect(x: full ? 1 : 0.001, y: 1, anchor: .leading)
            .onAppear { withAnimation(.linear(duration: 5)) { full = true } }
    }
}

// The tricks' pictures: small, drawn versions of the real thing.

private struct PasteAsArt: View {
    @State private var shown = false

    var body: some View {
        ZStack(alignment: .topLeading) {
            rgb(0xD6D6DA)
            Text(#"{"app":"Shelf", "version":"2.1.0", "local":true}"#)
                .font(.system(size: 10, design: .monospaced))
                .foregroundStyle(rgb(0x3A3A3C))
                .padding(.horizontal, 10)
                .padding(.vertical, 8)
                .frame(width: 130, height: 150, alignment: .topLeading)
                .background(RoundedRectangle(cornerRadius: 10).fill(rgb(0xE8E8EA)))
                .overlay(RoundedRectangle(cornerRadius: 10).strokeBorder(GuideStyle.accent, lineWidth: 2))
                .offset(x: -60, y: 34)
            VStack(spacing: 0) {
                item("Paste", "V")
                item("Paste as Plain Text", "T")
                item("Paste as Markdown", "M")
                Rectangle().fill(rgb(0xDADADE)).frame(height: 1).padding(.horizontal, 8).padding(.vertical, 4)
                item("Format JSON", "P", on: true)
                item("Join Lines", "J")
                item("Remove Tracking from Link", "R")
                item("Paste Lines One by One", "S")
            }
            .padding(5)
            .frame(width: 240)
            .background(RoundedRectangle(cornerRadius: 10).fill(rgb(0xF6F6F8)))
            .overlay(RoundedRectangle(cornerRadius: 10).strokeBorder(Color.black.opacity(0.12), lineWidth: 1))
            .shadow(color: .black.opacity(0.22), radius: 15, y: 12)
            .scaleEffect(shown ? 1 : 0.94, anchor: .topLeading)
            .opacity(shown ? 1 : 0)
            .offset(x: 56, y: 30)
        }
        .onAppear { withAnimation(.spring(response: 0.4, dampingFraction: 0.8).delay(0.2)) { shown = true } }
    }

    private func item(_ title: String, _ key: String, on: Bool = false) -> some View {
        HStack {
            Text(title)
            Spacer()
            Text(key).foregroundStyle(on ? Color.white : rgb(0x6E6E73))
        }
        .font(.system(size: 13))
        .foregroundStyle(on ? Color.white : rgb(0x1D1D1F))
        .padding(.horizontal, 10)
        .frame(height: 26)
        .background(RoundedRectangle(cornerRadius: 6).fill(on ? GuideStyle.accent : Color.clear))
    }
}

private struct MarkupArt: View {
    @State private var shown = false
    private let red = rgb(0xFF3B30)

    var body: some View {
        ZStack {
            rgb(0x2A2B30)
            VStack(spacing: 14) {
                ZStack(alignment: .topLeading) {
                    VStack(alignment: .leading, spacing: 0) {
                        Text("Order confirmation").font(.system(size: 15, weight: .bold))
                        Grid(alignment: .leading, horizontalSpacing: 18, verticalSpacing: 5) {
                            GridRow { label("Order"); Text("#4821-7733") }
                            GridRow {
                                label("Email")
                                Mosaic().frame(width: 110, height: 13).clipShape(RoundedRectangle(cornerRadius: 2))
                                    .opacity(shown ? 1 : 0)
                                    .animation(.easeOut(duration: 0.3).delay(0.5), value: shown)
                            }
                            GridRow { label("Ships"); Text("Friday, 21 November") }
                        }
                        .font(.system(size: 11))
                        .padding(.top, 10)
                        Rectangle().fill(rgb(0xDFE2E8)).frame(height: 1).padding(.top, 12)
                        HStack {
                            Text("Total due")
                            Spacer()
                            Text("$42.00")
                        }
                        .font(.system(size: 13, weight: .bold))
                        .padding(.top, 10)
                    }
                    .foregroundStyle(rgb(0x16181D))
                    .padding(.horizontal, 16)
                    .padding(.top, 14)
                    .frame(width: 290, height: 178, alignment: .topLeading)
                    .background(Color.white)
                    .overlay(alignment: .top) { Rectangle().fill(rgb(0x2F6FEB)).frame(height: 3) }
                    .clipShape(RoundedRectangle(cornerRadius: 6))

                    // The marks: a box around the total, an arrow to it, and a note.
                    RoundedRectangle(cornerRadius: 4)
                        .strokeBorder(red, lineWidth: 2)
                        .frame(width: 64, height: 26)
                        .offset(x: 218, y: 146)
                        .scaleEffect(shown ? 1 : 0.6)
                        .opacity(shown ? 1 : 0)
                        .animation(.spring(response: 0.35, dampingFraction: 0.7).delay(0.7), value: shown)
                    ArrowShape()
                        .trim(from: 0, to: shown ? 1 : 0)
                        .stroke(red, style: StrokeStyle(lineWidth: 3, lineCap: .round, lineJoin: .round))
                        .frame(width: 110, height: 70)
                        .offset(x: 112, y: 80)
                        .animation(.easeOut(duration: 0.7).delay(0.9), value: shown)
                    Text("Due Friday")
                        .font(.system(size: 13, weight: .bold))
                        .foregroundStyle(red)
                        .offset(x: 150, y: 46)
                        .opacity(shown ? 1 : 0)
                        .animation(.easeOut(duration: 0.3).delay(1.3), value: shown)
                }
                .frame(width: 290, height: 178)

                HStack(spacing: 6) {
                    tool("A", "Arrow", on: true)
                    tool("R", "Box")
                    tool("T", "Text")
                    tool("B", "Blur")
                    tool("C", "Crop")
                }
            }
        }
        .onAppear { shown = true }
    }

    private func label(_ s: String) -> some View { Text(s).foregroundStyle(rgb(0x5B6270)) }

    private func tool(_ key: String, _ name: String, on: Bool = false) -> some View {
        HStack(spacing: 5) {
            Text(key).font(.system(size: 12, weight: .bold))
            Text(name).font(.system(size: 12))
        }
        .foregroundStyle(on ? Color.white : GuideStyle.soft)
        .padding(.horizontal, 8)
        .frame(height: 26)
        .background(RoundedRectangle(cornerRadius: 6).fill(on ? GuideStyle.accent : rgb(0x3A3B41)))
    }
}

/// From the note toward the total, with a head.
private struct ArrowShape: Shape {
    func path(in rect: CGRect) -> Path {
        var p = Path()
        let start = CGPoint(x: rect.minX + 4, y: rect.minY + 6)
        let end = CGPoint(x: rect.maxX - 4, y: rect.maxY - 6)
        p.move(to: start)
        p.addQuadCurve(to: end, control: CGPoint(x: rect.midX + 20, y: rect.minY + 4))
        p.move(to: CGPoint(x: end.x - 13, y: end.y - 1))
        p.addLine(to: end)
        p.addLine(to: CGPoint(x: end.x - 2, y: end.y - 13))
        return p
    }
}

/// The blur, as Shelf draws it: big soft pixels.
private struct Mosaic: View {
    private static let shades: [Color] = [rgb(0xB9BDC6), rgb(0xD5D8DE), rgb(0xE1E3E8), rgb(0xC9CCD3)]

    var body: some View {
        Canvas(renderer: Self.draw)
    }

    private static func draw(_ context: inout GraphicsContext, _ size: CGSize) {
        let cell: CGFloat = 4
        let rows = Int(size.height / cell)
        let columns = Int(size.width / cell)
        for row in 0...rows {
            for column in 0...columns {
                let index: Int = (row * 3 + column * 7 + column / 3) % shades.count
                let rect = CGRect(x: CGFloat(column) * cell, y: CGFloat(row) * cell, width: cell, height: cell)
                context.fill(Path(rect), with: .color(shades[index]))
            }
        }
    }
}

private struct GrabTextArt: View {
    @State private var shown = false

    var body: some View {
        ZStack {
            rgb(0x0F1115)
            ZStack(alignment: .topLeading) {
                VStack(alignment: .leading, spacing: 0) {
                    Text("Q4 roadmap").font(.system(size: 18, weight: .bold)).foregroundStyle(.white)
                    VStack(alignment: .leading, spacing: 6) {
                        Text("•  Welcome guide for new users")
                        Text("•  Tell people about updates")
                        Text("•  Faster search in big histories")
                    }
                    .font(.system(size: 13))
                    .foregroundStyle(rgb(0xC9D6F2))
                    .padding(.top, 10)
                }
                .padding(.horizontal, 20)
                .padding(.top, 18)
                .padding(.bottom, 22)
                .frame(width: 300, alignment: .leading)
                .background(RoundedRectangle(cornerRadius: 10).fill(rgb(0x1B2A4A)))

                RoundedRectangle(cornerRadius: 3)
                    .fill(GuideStyle.accent.opacity(0.18))
                    .overlay(RoundedRectangle(cornerRadius: 3).strokeBorder(Color.white, style: StrokeStyle(lineWidth: 1.5, dash: [5, 4])))
                    .frame(width: 262, height: 78)
                    .scaleEffect(shown ? 1 : 0.05, anchor: .topLeading)
                    .opacity(shown ? 1 : 0)
                    .offset(x: 12, y: 46)
                    .animation(.easeOut(duration: 0.6).delay(0.4), value: shown)
            }
            VStack {
                Spacer()
                HStack(spacing: 8) {
                    Image(systemName: "checkmark").font(.system(size: 11, weight: .heavy)).foregroundStyle(GuideStyle.green)
                    Text("Copied 15 words").font(.system(size: 13))
                }
                .padding(.horizontal, 14)
                .frame(height: 34)
                .background(Capsule().fill(rgb(0x2C2C30, 0.96)))
                .overlay(Capsule().strokeBorder(Color.white.opacity(0.1), lineWidth: 1))
                .scaleEffect(shown ? 1 : 0.7)
                .opacity(shown ? 1 : 0)
                .animation(.spring(response: 0.35, dampingFraction: 0.7).delay(1.1), value: shown)
                .padding(.bottom, 16)
            }
        }
        .onAppear { shown = true }
    }
}

private struct SearchArt: View {
    @State private var typed = 0
    private let query = "total due from:safari"

    var body: some View {
        ZStack(alignment: .topLeading) {
            rgb(0xD6D6DA)
            VStack(alignment: .leading, spacing: 12) {
                HStack(spacing: 8) {
                    Image(systemName: "magnifyingglass").font(.system(size: 13)).foregroundStyle(rgb(0x55555A))
                    Text(String(query.prefix(typed))).font(.system(size: 14)).foregroundStyle(rgb(0x1D1D1F))
                    Rectangle().fill(GuideStyle.accent).frame(width: 2, height: 16)
                    Spacer()
                }
                .padding(.horizontal, 10)
                .frame(height: 34)
                .background(RoundedRectangle(cornerRadius: 8).fill(rgb(0xEDEDF0)))

                HStack(spacing: 10) {
                    VStack(alignment: .leading, spacing: 0) {
                        VStack(alignment: .leading, spacing: 1) {
                            Text("Image").font(.system(size: 12, weight: .semibold))
                            Text("9 minutes ago").font(.system(size: 10.5)).foregroundStyle(rgb(0x55555A))
                        }
                        .padding(.horizontal, 9)
                        .padding(.vertical, 7)
                        Rectangle().fill(rgb(0xCFCFD3)).frame(height: 1)
                        VStack {
                            Spacer()
                            HStack {
                                Text("Total due").background(rgb(0xFFE58A))
                                Spacer()
                                Text("$42.00")
                            }
                            .font(.system(size: 8.5, weight: .bold))
                        }
                        .padding(6)
                        .frame(height: 70)
                        .background(Color.white)
                        .overlay(alignment: .top) { Rectangle().fill(rgb(0x2F6FEB)).frame(height: 2) }
                        .clipShape(RoundedRectangle(cornerRadius: 4))
                        .padding(8)
                        Spacer(minLength: 0)
                        Text("Contains text").font(.system(size: 10.5)).foregroundStyle(rgb(0x55555A)).padding(.horizontal, 9).padding(.bottom, 7)
                    }
                    .foregroundStyle(rgb(0x1D1D1F))
                    .frame(width: 150, height: 170)
                    .background(RoundedRectangle(cornerRadius: 10).fill(rgb(0xE8E8EA)))
                    .overlay(RoundedRectangle(cornerRadius: 10).strokeBorder(GuideStyle.accent, lineWidth: 2))
                    .opacity(typed >= 9 ? 1 : 0.35)
                    .animation(.easeOut(duration: 0.3), value: typed >= 9)

                    VStack(alignment: .leading, spacing: 8) {
                        syntax("from:app", "cards from one app")
                        syntax("@today", "copied today")
                        syntax("@week", "the last 7 days")
                    }
                    .font(.system(size: 12.5))
                    .foregroundStyle(rgb(0x3A3A3C))
                }
            }
            .padding(16)
        }
        .task {
            // Types the search, a letter at a time.
            for i in 1...query.count {
                try? await Task.sleep(nanoseconds: 70_000_000)
                if Task.isCancelled { return }
                typed = i
            }
        }
    }

    private func syntax(_ code: String, _ meaning: String) -> some View {
        HStack(spacing: 6) {
            Text(code).font(.system(size: 12, weight: .bold, design: .monospaced))
            Text(meaning)
        }
    }
}

// MARK: 6 · All set

private struct DoneScreen: View {
    @ObservedObject var model: GuideModel

    private var rows: [(keys: [String], label: String)] {
        var rows: [(keys: [String], label: String)] = [(model.openKeys, "Open the shelf"), (["↩"], "Paste the selected card"),
                                                       (["⌘", "K"], "More ways to paste"), (["⌘", "E"], "Mark up an image")]
        if let grab = model.shortcuts[.grabText] { rows.append((GuideFlow.keycaps(grab), "Grab text from screen")) }
        if let previous = model.shortcuts[.previous] { rows.append((GuideFlow.keycaps(previous), "Paste the one before")) }
        return rows
    }

    var body: some View {
        let list = self.rows
        VStack(alignment: .leading, spacing: 0) {
            Heading(title: "You're all set.", subtitle: "Shelf lives in your menu bar. Press \(model.openShortcut) in any app.")
            LazyVGrid(columns: [GridItem(.flexible(), spacing: 28), GridItem(.flexible(), spacing: 28)], alignment: .leading, spacing: 14) {
                ForEach(list.indices, id: \.self) { i in
                    HStack(spacing: 14) {
                        HStack(spacing: 4) {
                            ForEach(Array(list[i].keys.enumerated()), id: \.offset) { _, key in KeyCap(key) }
                        }
                        .frame(width: 104, alignment: .leading)
                        Text(list[i].label).font(.system(size: 14)).foregroundStyle(GuideStyle.soft)
                        Spacer(minLength: 0)
                    }
                    .padding(.horizontal, 12)
                    .frame(height: 40)
                    .background(RoundedRectangle(cornerRadius: 10).fill(GuideStyle.row))
                }
            }
            .padding(.top, 26)
            HStack(spacing: 5) {
                Text("Forgot one? Press")
                KeyCap("?")
                Text("in the shelf to see them all, or reopen this guide from the menu bar.")
            }
            .font(.system(size: 14))
            .foregroundStyle(GuideStyle.secondary)
            .padding(.top, 22)
        }
        .padding(.horizontal, 64)
        .padding(.top, 58)
    }
}

// MARK: - What's New

private struct WhatsNewView: View {
    @ObservedObject var model: GuideModel
    @ObservedObject private var settings: SettingsModel
    @State private var shown = false

    init(model: GuideModel) {
        self.model = model
        settings = model.settings
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 16) {
                ShelfIconBuild(play: true, size: 56)
                VStack(alignment: .leading, spacing: 4) {
                    Text("What's new in Shelf \(GuideFlow.whatsNewSeries)").font(.system(size: 28, weight: .bold)).tracking(-0.5)
                    Text("Thanks for updating.").font(.system(size: 15)).foregroundStyle(GuideStyle.secondary)
                }
            }
            VStack(alignment: .leading, spacing: 18) {
                feature("book", "A welcome guide",
                        "A short tour of the basics. Find it any time in the menu bar: Welcome Guide…")
                    .rise(shown, delay: 0.25)
                HStack(alignment: .top, spacing: 14) {
                    icon("keyboard")
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Every shortcut, one key away").font(.system(size: 15, weight: .semibold))
                        HStack(spacing: 5) {
                            Text("Press")
                            KeyCap("?")
                            Text("in the shelf to see them all.")
                        }
                        .font(.system(size: 14))
                        .foregroundStyle(GuideStyle.secondary)
                    }
                }
                .rise(shown, delay: 0.4)
                HStack(alignment: .top, spacing: 14) {
                    icon("arrow.down.circle")
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Update notices").font(.system(size: 15, weight: .semibold))
                        Text("Once a day Shelf can ask GitHub for the newest version number and tell you when one is out. Nothing you copy leaves your Mac.")
                            .font(.system(size: 14))
                            .foregroundStyle(GuideStyle.secondary)
                            .lineSpacing(2)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    Spacer(minLength: 0)
                    Toggle("Tell me when there's an update", isOn: Binding(get: { settings.checkForUpdates },
                                                                           set: { settings.checkForUpdates = $0 }))
                        .toggleStyle(.switch)
                        .labelsHidden()
                        .tint(GuideStyle.accent)
                }
                .rise(shown, delay: 0.55)
            }
            .padding(.top, 26)
            Spacer(minLength: 0)
            HStack {
                LinkButton("Show the welcome guide") { model.showWelcome() }
                Spacer()
                Button("Continue") { model.close() }
                    .buttonStyle(PrimaryButtonStyle())
                    .keyboardShortcut(.defaultAction)
                Button("") { model.close() }
                    .keyboardShortcut(.cancelAction)
                    .opacity(0)
                    .frame(width: 0, height: 0)
            }
            .frame(height: 76)
            .padding(.horizontal, -24)
        }
        .padding(.horizontal, 52)
        .padding(.top, 54)
        .onAppear { shown = true }
    }

    private func icon(_ symbol: String) -> some View {
        Image(systemName: symbol)
            .font(.system(size: 16))
            .frame(width: 36, height: 36)
            .background(RoundedRectangle(cornerRadius: 9).fill(GuideStyle.rowOn))
    }

    private func feature(_ symbol: String, _ title: String, _ detail: String) -> some View {
        HStack(alignment: .top, spacing: 14) {
            icon(symbol)
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(.system(size: 15, weight: .semibold))
                Text(detail)
                    .font(.system(size: 14))
                    .foregroundStyle(GuideStyle.secondary)
                    .lineSpacing(2)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }
}

// MARK: - "Shelf lives here"

/// The bubble under the menu bar icon at the end of the guide.
struct MenuBarHint: View {
    var arrowX: CGFloat = 95
    @State private var bob = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        ZStack(alignment: .topLeading) {
            Text("Shelf lives here")
                .font(.system(size: 14, weight: .semibold))
                .foregroundStyle(GuideStyle.text)
                .padding(.horizontal, 14)
                .frame(height: 40)
                .background(RoundedRectangle(cornerRadius: 10).fill(GuideStyle.window))
                .overlay(RoundedRectangle(cornerRadius: 10).strokeBorder(Color.white.opacity(0.12), lineWidth: 1))
                .frame(width: 190)
                .padding(.top, 8)
            Rectangle()
                .fill(GuideStyle.window)
                .frame(width: 12, height: 12)
                .rotationEffect(.degrees(45))
                .position(x: min(max(arrowX, 36), 154), y: 9)
        }
        .frame(width: 190, height: 64, alignment: .top)
        .shadow(color: .black.opacity(0.3), radius: 10, y: 6)
        .offset(y: bob ? 4 : 0)
        .animation(reduceMotion ? nil : .easeInOut(duration: 0.9).repeatForever(autoreverses: true), value: bob)
        .onAppear { bob = true }
        .environment(\.colorScheme, .dark)
    }
}

// MARK: - An update

private struct SecondaryButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: 15, weight: .semibold))
            .foregroundStyle(GuideStyle.text)
            .padding(.horizontal, 18)
            .frame(height: 40)
            .background(RoundedRectangle(cornerRadius: 10).fill(configuration.isPressed ? GuideStyle.dot : GuideStyle.key))
            .contentShape(Rectangle())
    }
}

/// "Shelf 2.2 is available": what's in it, and Update (Homebrew) or Download. Opened from the menu
/// bar menu, the line at the bottom of the shelf, or Check Now in Settings; never by itself.
struct UpdateView: View {
    let release: Release
    let current: AppVersion
    let homebrew: Bool
    let update: () -> Void
    let later: () -> Void
    let skip: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 16) {
                ShelfIconBuild(play: true, size: 56)
                VStack(alignment: .leading, spacing: 4) {
                    Text("Shelf \(release.version.description) is available").font(.system(size: 24, weight: .bold)).tracking(-0.4)
                    Text("You have \(current.description).").font(.system(size: 15)).foregroundStyle(GuideStyle.secondary)
                }
            }
            ScrollView {
                ReleaseNotes(markdown: release.notes)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(16)
            }
            .frame(maxHeight: .infinity)
            .guideCard()
            .padding(.top, 22)
            Text(homebrew ? "Shelf quits, Terminal updates it with Homebrew, and the new Shelf opens."
                          : "The download page opens in your browser.")
                .font(.system(size: 13))
                .foregroundStyle(GuideStyle.muted)
                .padding(.top, 12)
            HStack(spacing: 12) {
                LinkButton("Skip This Version", action: skip)
                Spacer()
                Button("Later", action: later)
                    .buttonStyle(SecondaryButtonStyle())
                    .keyboardShortcut(.cancelAction)
                Button(homebrew ? "Update" : "Download", action: update)
                    .buttonStyle(PrimaryButtonStyle())
                    .keyboardShortcut(.defaultAction)
            }
            .frame(height: 76)
        }
        .padding(.horizontal, 40)
        .padding(.top, 46)
        .frame(width: 560, height: 520)
        .background(GuideStyle.window)
        .ignoresSafeArea()
        .foregroundStyle(GuideStyle.text)
        .environment(\.colorScheme, .dark)
    }
}

/// A release's notes (Markdown from GitHub): headings, bullets, and **bold**, `code` and links inside lines.
private struct ReleaseNotes: View {
    let markdown: String

    var body: some View {
        let lines = markdown.split(separator: "\n", omittingEmptySubsequences: true).map(String.init)
        VStack(alignment: .leading, spacing: 6) {
            if lines.allSatisfy({ $0.trimmingCharacters(in: .whitespaces).isEmpty }) {
                Text("The release page has the details.").font(.system(size: 14)).foregroundStyle(GuideStyle.secondary)
            }
            ForEach(lines.indices, id: \.self) { i in
                line(lines[i].trimmingCharacters(in: .whitespaces))
            }
        }
        .textSelection(.enabled)
    }

    @ViewBuilder private func line(_ text: String) -> some View {
        if text.hasPrefix("#") {
            Text(inline(text.drop(while: { $0 == "#" }).trimmingCharacters(in: .whitespaces)))
                .font(.system(size: 15, weight: .semibold))
                .padding(.top, 6)
        } else if text.hasPrefix("- ") || text.hasPrefix("* ") {
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                Text("•")
                Text(inline(String(text.dropFirst(2))))
                    .fixedSize(horizontal: false, vertical: true)
            }
            .font(.system(size: 14))
            .foregroundStyle(GuideStyle.soft)
        } else if !text.isEmpty {
            Text(inline(text))
                .font(.system(size: 14))
                .foregroundStyle(GuideStyle.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    private func inline(_ text: String) -> AttributedString {
        (try? AttributedString(markdown: text, options: .init(interpretedSyntax: .inlineOnlyPreservingWhitespace)))
            ?? AttributedString(text)
    }
}
