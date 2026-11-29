import AppKit

/// The welcome guide's sounds: short WAV files in Resources/Sounds, made by scripts/make_sounds.py
/// (synthesized, nothing recorded or licensed). Only the guide plays them, never the shelf. They're off
/// when the guide's speaker button is, and when macOS's "Play user interface sound effects" is off.
enum GuideSound: String {
    case tick       // a step, a switch, a tab
    case pop        // copied; pasted
    case open       // the shelf slides up ("Try it")
    case close      // the shelf goes away
    case success    // auto-paste allowed
    case intro      // the welcome screen: the shelf draws, three cards land, the title appears
    case fly        // the guide shrinks into the menu bar icon

    static let enabledKey = "guideSounds"

    /// The guide's speaker button. On unless turned off.
    static var enabled: Bool {
        get { UserDefaults.standard.object(forKey: enabledKey) as? Bool ?? true }
        set { UserDefaults.standard.set(newValue, forKey: enabledKey) }
    }

    /// System Settings → Sound → "Play user interface sound effects" (a global setting; on by default).
    private static var systemAllows: Bool {
        UserDefaults.standard.object(forKey: "com.apple.sound.uiaudio.enabled") as? Bool ?? true
    }

    private static var loaded: [GuideSound: NSSound] = [:]

    func play() {
        guard Self.enabled, Self.systemAllows else { return }
        let sound: NSSound
        if let cached = Self.loaded[self] {
            sound = cached
        } else {
            guard let url = Bundle.main.url(forResource: rawValue, withExtension: "wav", subdirectory: "Sounds"),
                  let made = NSSound(contentsOf: url, byReference: true) else { return }
            made.volume = 0.8
            Self.loaded[self] = made
            sound = made
        }
        // A copy, so a sound can play again before the last one has finished (quick toggles).
        if sound.isPlaying, let again = sound.copy() as? NSSound {
            again.play()
        } else {
            sound.play()
        }
    }
}
