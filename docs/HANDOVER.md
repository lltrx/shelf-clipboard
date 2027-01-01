# Shelf: maintainer handover

Everything needed to understand, change, build and ship Shelf. For using the app, see
[USER_GUIDE.md](USER_GUIDE.md); for installing it on other Macs, see [INSTALL.md](INSTALL.md).

## What it is

A native macOS clipboard manager built in October 2026 to replace Paste (pasteapp.io), whose history
synced to iCloud and required a subscription. Goals: local only, light, keyboard first, Apple-native look
(flat, no shadows or badges).

- Swift 5 language mode, SwiftUI + AppKit, Swift Package Manager. No third-party dependencies.
- Builds with Apple's Command Line Tools; full Xcode is not needed.
- macOS 14+, universal binary (arm64 + x86_64).
- Menu bar app (`LSUIElement`), no Dock icon. Bundle id `com.turkifaisal.shelf`.

## Source layout

```
shelf_clipboard/
├── Package.swift            SwiftPM manifest (links libsqlite3)
├── Info.plist               App bundle metadata and version
├── build.sh                 Build / install / package (see below)
├── Resources/AppIcon.icns   App icon (generated)
├── scripts/make_icon.swift  Draws the icon and builds the .icns
├── scripts/make_sounds.py  Synthesizes the welcome guide's sounds into Resources/Sounds
├── docs/                    USER_GUIDE, INSTALL, HANDOVER (this file)
├── Tests/ShelfTests/        XCTest unit tests: Store, Monitor, Backup, ShelfModel, Paste As, export naming,
│                            image edits, screenshots, secrets, search, snippets, shortcuts
└── Sources/Shelf/
    ├── main.swift           Entry point; accessory activation policy
    ├── App.swift            AppDelegate: panels, keyboard, paste, Paste As, Copy as File, stack, pinboards,
    │                        paste style per app, OCR queue, menu bar
    ├── ShelfView.swift      SwiftUI: ShelfModel, shelf, filters, tabs, cards, bottom bar, preview, thumbnails
    ├── ExportView.swift     SwiftUI: the paste box (rename, resize, convert) and its arrow shape
    ├── ImageEditorView.swift SwiftUI: Markup (arrows, boxes, highlights, text, blur, crop) in the paste box
    ├── Toast.swift          The short message at the bottom of the screen (Grab Text from Screen)
    ├── SettingsView.swift   Settings: SettingsModel (reads/writes UserDefaults), the tabs (SettingsTabs, an
    │                        NSTabViewController in the toolbar) and each tab in SwiftUI
    ├── Guide.swift          The welcome guide and What's New: GuideModel, and the window (GuideController)
    ├── GuideView.swift      SwiftUI: the guide's screens, What's New, "Shelf lives here", the update window
    ├── GuideFlow.swift      Which guide to show at launch, the guide's steps (Foundation only)
    ├── GuideEffects.swift   SwiftUI: the guide's effects (backdrop, sparkles, bursts, ripples, confetti, trail)
    ├── GuideSound.swift     The guide's sounds (Resources/Sounds, made by scripts/make_sounds.py)
    ├── ShortcutSheet.swift  SwiftUI: ? in the shelf, every shortcut in place of the cards
    ├── Updater.swift        The daily update check (Shelf's only network code) and installing an update
    ├── UpdateCheck.swift    Versions (AppVersion), reading GitHub's release list, what to tell you about (Foundation only)
    ├── PasteOptions.swift   Paste As options, text transforms, Markdown writer, hex colors (Foundation only)
    ├── ExportPlan.swift     Copy as File formats, file naming, paste box and editor state (Foundation only)
    ├── FileExport.swift     Image conversion (ImageIO), blur/crop, writing exports, pruning the Exports folder
    ├── SecretScanner.swift  Spots API keys, tokens, passwords and card numbers (Foundation only)
    ├── SearchQuery.swift    Search syntax: from:app, @today, @week… (Foundation only)
    ├── Snippet.swift        {{date}}, {{clipboard}}… in pinned text (Foundation only)
    ├── ShortcutSpec.swift   Shortcuts such as "cmd+shift+v", and the global ones (GlobalShortcut) (Foundation only)
    ├── QuickLook.swift      File thumbnails (QuickLookThumbnailing) and the Quick Look preview of a file
    ├── ScreenshotWatcher.swift  Adds screenshot files from the screenshot folder to History
    ├── Store.swift          SQLite storage, data model, schema migration
    ├── Monitor.swift        Pasteboard polling and capture
    ├── HTMLText.swift       Copied HTML to styled text, blocking everything the page would load from the web
    ├── HotKey.swift         Global shortcuts (Carbon RegisterEventHotKey)
    ├── OCR.swift            On-device text recognition (Apple Vision); Grab Text from Screen
    └── Backup.swift         Pinboard export / import / daily auto-backup
```

## How it works

**Capture (Monitor.swift).** macOS has no clipboard-change notification, so a timer checks
`NSPasteboard.general.changeCount` every 0.4 s. On a change it reads, in this order of priority:
file URLs, then text (plus RTF / HTML / flat RTFD for formatted paste, up to 10 MB each), then images
(stored as PNG). Skipped (`Monitor.skipReason`): copies marked `org.nspasteboard.TransientType` or
`AutoGeneratedType`; concealed copies — marked `ConcealedType`, or copied while a known password manager
(`Monitor.passwordManagers`) is frontmost — which instead show an in-memory 🔒 Password card while
still on the clipboard; and copies from apps in the user's ignore list (`ignoredApps` in UserDefaults).
Shelf's own writes are skipped via `markOwnChange()`. The frontmost app is recorded as the source.
Each capture gets a SHA-256 hash; copying the same content again moves the existing card to the front.

**The shelf (App.swift, ShelfView.swift).** Two borderless `NSPanel`s with `.nonactivatingPanel`: the
shelf at the bottom of the screen and the preview above it. Non-activating means the app you were in
stays frontmost, so the paste lands there. Keys are handled in one local `NSEvent` monitor
(`handleKey` / `handleEditorKey`) using physical key codes, so shortcuts work in any keyboard layout
(including Arabic). The panels hide when focus leaves both of them. The preview's content exists only
while it's open (`model.previewing`). Always read copied HTML with `HTMLText.attributed`: AppKit's
`NSAttributedString(html:)` downloads the page's pictures on the main thread, up to a minute for each.

**Screenshots (ScreenshotWatcher.swift).** macOS saves screenshots as files, so they never reach the
pasteboard. A `DispatchSource` watches the screenshot folder (`location` in `com.apple.screencapture`,
else ~/Desktop) and, 0.5 s after a change, adds new files that carry the
`com.apple.metadata:kMDItemIsScreenCapture` attribute as image cards (converted to PNG, source app
`com.apple.screenshot.launcher`). Info.plist has the folder-access explanations macOS shows. The
setting is `addScreenshots` (default on); the folder is re-read each time the shelf opens.

**Motion.** `show()` slides and fades the shelf in with `NSAnimationContext`; `hide(animated:)` fades
it out, except after a paste (`hide(animated: false)`): the synthetic ⌘V must reach the app below, not
the fading panel. `shelfOpen` is the shelf's real state, since the panel stays on screen while it
fades, and `panelAnimation` stops a finished fade-out from hiding a shelf reopened meanwhile. SwiftUI
animations use the `Motion` constants and drop movement when Reduce Motion is on.

**Pasting.** The item is written to the pasteboard, the panel hides, and a synthetic ⌘V is posted
with `CGEvent` (tagged with `eventSourceUserData` so the paste stack can tell it from a real ⌘V).
Posting key events requires **Accessibility** permission. Without it, the item is still on the
clipboard and the user can press ⌘V.

**Paste style per app.** When the shelf opens, the frontmost app is recorded as `model.target` (the
panel is non-activating, so that's where the paste goes). `model.plainByDefault` is that app's entry in
the `pasteStyleByApp` default (bundle id → plain), falling back to `pastePlainByDefault`. Choosing the
same style as the default removes the app's entry.

**Paste As (⌘K).** `PasteOption.sections(for:)` lists the options for a card; the same list feeds the
⌘K `NSMenu` (one-letter key equivalents with no modifiers) and the right-click submenu, so keep it cheap
(it runs for every visible card). Text transforms live in `TextTransform` / `TextTools`; Markdown is
built from the card's attributed string by `AppDelegate.markdown` (bold/italic/monospace from font
traits, links from `.link`) and `MarkdownWriter`. Transformed text is written to the pasteboard with
`markOwnChange()`, so it isn't recorded as a new card.

**The paste box (Return on an image or file, ⌘R on any card).** `pasteFromCard` decides: images and
files open the box when `askBeforePasting` is on, everything else pastes. `startExport` fills an
`ExportDraft` (names, formats, what can be converted; `startName`/`startFormat` remember how it
opened) and shows `ExportView` in its own panel (`popover`, plain-hosted so the SwiftUI view draws its
rounded shape and arrow), placed above the shelf with the arrow at the selected card's center
(`selectedCardMidX`, reported by a `GeometryReader` on that card). The box has a fixed height per card
(`popoverHeight`). `pastesOriginal` (an image or file with nothing changed) makes Return and ⌘C act on
the card itself, as before the box existed.
`ExportDraft.fileNames` (via `ExportNaming`) decides the final names. On Return / ⌘C / ⌘S, text is
turned into bytes on the main thread (AppKit's RTF/DOCX/HTML writers), then `FileExport.write` converts
images (ImageIO thumbnail API with the transform applied; JPEG is flattened onto white; the dpi is
scaled so the printed size stays the same) or copies files (an APFS clone) into
`Exports/<uuid>/` on a background queue. The resulting file URLs go on the pasteboard
(`markOwnChange()`) or are moved to a save panel's location. The form's size estimate encodes the image
for real, off the main thread, 0.25 s after the settings stop changing.

**Markup (⌘E on an image card or in the box, ImageEditorView.swift).** ⌘E on a card (`markup`) opens
the box straight into the editor (`openedForMarkup`: Esc then closes the whole box). Keyboard: the
editor has a selection (`EditSelection`: a mark, a blur or the crop); `addInMiddle`, `selectNext`,
`moveSelected` / `resizeSelected` (a run of them is one Undo step, `nudging`), `deleteSelected`,
`setColor` (recolors the selection) and `editSelectedText`; a click on an item picks it
(`item(at:aspect:)`, boxes and the crop by their edges, text by an estimated frame from `bounds(of:)`). `ExportDraft.editor` holds the tool, the color, the
edits to put back on Esc, an undo history and the text mark being typed; `ExportDraft.edits`
(`ImageEdits`: marks, blur rectangles and a crop, all as fractions of the image from the top left)
travels in `FileExport.Job`. Drags arrive as `addDrag(from:to:)`; a Text click adds an empty mark and
`typeText` / `finishTyping` fill it in (an empty one is dropped). `FileExport.apply` averages each
blurred area in blocks (a third of the area's short side, between 1% and 4% of the image) straight in
an RGBA buffer, draws the marks on the same context (Core Graphics; lines 0.35% and text 2.2% of the
longest side; text with Core Text, outlined), then crops with `CGImage.cropping`, after the resize and
before encoding. The editor shows a ≤1600 px copy run through the same function, so the preview is
what the file will be. An edited image whose format is Keep Format is written as PNG (`outputFormat`).
While the editor is open, `layoutExportForm` makes the box up to 640 × 480 and `handleImageEditorKey`
takes every key, except while text is typed, when the field gets them.

**Grab Text from Screen (⇧⌘2, OCR.swift, App.swift `grabText`).** Checks Screen Recording with
`CGPreflightScreenCaptureAccess` (asking with `CGRequestScreenCaptureAccess` and opening the
privacy pane if needed), then runs `/usr/sbin/screencapture -i -x` to a temporary PNG on a background
queue, recognizes its text with the same Vision request as screenshots, deletes the file, puts the
text on the clipboard (`markOwnChange()`) and records it as a card from "Text from Screen". `Toast`
shows the result in a small non-activating panel.

**Link cleaning.** `withoutTracking` runs on every captured link when `cleanLinks` is on (default):
if `TextTools.removeTracking` changes it, the card stores the clean link and the clipboard is
rewritten with it (`markOwnChange()`, so the Monitor doesn't record it twice).

**Dragging several cards.** SwiftUI's `onDrag` carries one item, so `ShelfPanel.sendEvent` asks
`ownsDrag` at each mouse-down whether the press is on a marked card (with two or more marked) or on a
multi-file card; `severalToDrag` finds the card from `model.cardFrames` (each card reports its frame
in the window, top-left origin). If so, the drag events are kept from SwiftUI and `dragSeveral` starts
an AppKit `NSDraggingSession` with one `NSDraggingItem` per file, image (as a PNG file), link or text.
Clicks still pass through.

**Several cards.** Marked cards are `model.stack` (⌘S, ⇧-click, ⇧← ⇧→ via `extendMarks`). With some
marked, ⌘P pins them all, ⌘⌫ deletes them all and ⌘J (`joinMarked`) makes one new text card from
them. Deletes go through `deleteItems`, which keeps an `ItemSnapshot` of each card (content, formats,
board, OCR, expiry) in `undoGroups` (the last 20); ⌘Z (`undoDelete`) restores the newest group with
`Store.restore`, at their original dates.

**The welcome guide (Guide.swift, GuideView.swift, GuideFlow.swift).** At launch, before anything
saves a setting, `guideAtLaunch` asks `GuideFlow.atLaunch`: no `guideSeenVersion` and no history or
settings → the whole guide; someone who used Shelf before and is now on a series with a What's New
screen (`GuideFlow.whatsNewSeries`, "2.1") → What's New, once per series; otherwise nothing. Then
`guideSeenVersion` is set to this version. Bump `whatsNewSeries` and rewrite `WhatsNewView` when a
release deserves a What's New. The guide is a dark 760 × 500 window drawn at that size and scaled to
fit the window, which lets it shrink into the menu bar icon at the end (`GuideController.finish`).
It follows the app through `GuideController`: `shelfOpened`/`shelfClosed` (from `show`/`hide`) tick
off "Try it" and move the window out of the shelf's way; `captured` notices the sample line being
copied by hand; a 0.5 s timer watches `AXIsProcessTrusted` so "Auto-paste" turns green on its own.
Shelf has no Edit menu, so `handleGuideKey` passes ⌘V/⌘C/⌘X/⌘A to the guide's text box; that is also
how Return in the shelf pastes into it. The first run turns on Open at Login when "Make it yours"
appears (its switch shows it, and can turn it off). Sounds: `GuideSound` plays the WAVs in
`Resources/Sounds` (copied into the app by `build.sh`), which `scripts/make_sounds.py` synthesizes
from tones and filtered noise; change a recipe there and run it again. They're off with the guide's
speaker button (`guideSounds`) or when the system's UI sound effects are off. Effects are in
`GuideEffects.swift`; each skips its movement with Reduce Motion.

**Updates (Updater.swift, UpdateCheck.swift).** The only network code. A minute after launch, then
hourly, if `checkForUpdates` is on (default) and a day has passed since `lastUpdateCheck`, one GET to
`api.github.com/repos/lltrx/shelf-clipboard/releases` (ephemeral session, `Shelf/<version>` user
agent). The answer is kept in `lastReleaseList`, so a restart knows about an update without asking
again. `UpdateCheck.available` picks the newest release on the channel (`updateChannel`: stable, or
beta, the default when running a beta) that is newer than this one and not `skippedUpdate`. A newer
one sets `ShelfModel.updateVersion` and the menu bar icon's dot (`iconWithDot`); the update window
(`UpdateView`) opens only from the menu, the shelf's footer or Check Now. **Update** writes
`Update Shelf.command` to the temp folder (wait for Shelf to quit, `brew update` since Homebrew
refreshes casks only daily, `brew upgrade --cask lltrx/tap/<cask>`, for the beta cask remove the
quarantine flag as its notes say, `open -a Shelf`), opens it in Terminal and quits; without a Homebrew Caskroom
entry it opens the release page. Releases need nothing extra: `release.sh` already publishes the
GitHub release (and the cask), and betas are GitHub pre-releases.

**Secrets (SecretScanner.swift).** Each new text or link capture is checked with a few regular
expressions (private keys, AWS/GitHub/Slack/Google/Stripe/OpenAI/Anthropic keys, JWTs,
`password=…`, URLs with a password) and a Luhn check for card numbers. A match sets `items.expires` to
now + `secretMinutes` (default 5, 0 = off); `Store.deleteExpired` runs every 30 s, and pinning clears
the expiry. Cards that are secrets show `SecretScanner.masked` and a countdown instead of the text.
**Forget Last 5 Minutes** (`Store.deleteRecent`) deletes unpinned cards created since then.

**Search (SearchQuery.swift).** `from:` and `@today` / `@yesterday` / `@week` / `@month` tokens are
taken out of the query; the remaining words are matched as one phrase against text, OCR text, app name
and kind. `ShelfModel.filtered` builds a `SearchQuery` with `model.now`.

**Snippets (Snippet.swift).** When a *pinned* text or link card is pasted, `{{date}}`, `{{time}}`,
`{{datetime}}`, `{{isodate}}`, `{{clipboard}}` (the clipboard at that moment) and `{{uuid}}` are
filled in (`Snippet.expand`). Unpinned cards are never expanded, so copied code keeps its braces.

**Settings (SettingsView.swift).** A normal titled window, created on first use (`showSettings`).
`SettingsModel` reads and writes the same UserDefaults keys the app uses and calls
`settingsChanged()`, which refreshes the app's cached copies (`model.plainEverywhere`,
`askBeforePasting`, `appStyles`, `monitor.ignoredApps`, the screenshot watcher) and prunes at once if
the history length changed. It re-renders on `UserDefaults.didChangeNotification`, so it always shows
what's in effect. Recording a shortcut: `pauseShortcuts()` lets the current hot keys go (otherwise
pressing them would trigger them), a local key monitor takes the next key, and `applyShortcuts()`
registers both and reports whether each worked; one another app holds is put back. Closing the window
hides Shelf so the previous app is frontmost again; `show()` unhides without activating.

**Paste stack.** Stacked items (`beginStack`: the marked cards, or a card's lines for Paste Lines One
by One, as in-memory cards that are never stored) are pasted one per ⌘V: Shelf pastes the first, then a global
key-down monitor watches for the user's ⌘V and, 0.2 s later, puts the next item on the clipboard.

**OCR (OCR.swift).** New images are queued; `VNRecognizeTextRequest` runs on a background queue
(English and Arabic where supported). Results go into `items.ocr` and are searched like text.
An empty string means "processed, no text", so images are not retried.

**Shortcuts (HotKey.swift, ShortcutSpec.swift).** Carbon `RegisterEventHotKey`, which does not need
Accessibility. One application event handler dispatches by hot key id, so several can be registered:
`hotkey` (open the shelf, default `cmd+shift+v`) and `pastePreviousHotkey` (default
`cmd+option+shift+v`, empty string = off), which pastes `store.all()[1]` in the frontmost app's style.
`grabTextHotkey` (default `cmd+shift+2`, empty = off) is the third. They're listed in `GlobalShortcut`,
set in Settings, and `registerHotKeys()` re-registers them all and returns the ones another app holds
(releasing a `HotKey` unregisters it).

## Data

All in `~/Library/Application Support/Shelf/` (folder mode 700, database mode 600):

```
history.sqlite   SQLite (WAL mode)
images/          <sha256>.png, one per image card
Backups/         pinboards-YYYY-MM-DD.json, last 7 kept
Exports/         <uuid>/<name>: files made by Copy as File and image drags, deleted after a day
```

Settings (UserDefaults, `com.turkifaisal.shelf`): `hotkey`, `pastePreviousHotkey`, `grabTextHotkey`,
`cleanLinks` (default on), `historyDays`
(default 30, 0 = forever), `secretMinutes` (default 5, 0 = off), `addScreenshots`, `pastePlainByDefault`,
`pasteStyleByApp` (bundle id → Bool, true = plain text), `askBeforePasting`, `ignoredApps`, and the last
paste box choices `exportTextFormat`, `exportQuality`.

Schema (`PRAGMA user_version = 3`):

| Table | Columns |
|---|---|
| `items` | `id`, `kind` (text/link/image/file), `text` (content, or newline-separated paths), `image` (PNG filename), `detail` (e.g. "1920 × 1080"), `hash` (unique), `source_bundle`, `source_name`, `created` (Unix time; last copied or pasted), `pinned` (0/1, kept in step with `board`), `board` (pinboard id or NULL), `ocr`, `expires` (Unix time a secret is deleted, or NULL) |
| `formats` | `item_id`, `type` (pasteboard UTI), `data` (blob) — rich-text representations |
| `boards` | `id`, `name`, `position` |

Rules:
- Unpinned items older than `historyDays` (30 unless changed) are deleted at launch, hourly and when the
  setting changes (`Store.prune`), with their images. Secrets past `expires` are deleted every 30 s.
- Deleting a pinboard moves its items to History with a fresh 30 days.
- Migrations live in `Store.migrate()`, gated on `user_version`. Add a new `if version < N` step;
  never edit an existing one.

**Never move this folder into a git repository or a synced folder** (iCloud Drive, Dropbox, a notes
vault that auto-commits): the history contains passwords and other secrets.

## Build, run, release

```sh
./build.sh             # build universal app into build/Shelf.app
./build.sh --install   # build, install to ~/Applications, relaunch
./build.sh --package   # build and zip to dist/Shelf-<version>.zip (+ INSTALL.md, USER_GUIDE.md) for sharing
swift scripts/make_icon.swift   # regenerate Resources/AppIcon.icns after changing the icon
swift test                      # unit tests (each uses a temp folder, never your real history)
```

`build/`, `.build/` and `dist/` are git-ignored.

**Releasing a new version:**
1. Bump `CFBundleShortVersionString` (and `CFBundleVersion`) in `Info.plist`.
2. `./build.sh --install` and check the change works on your Mac.
3. Commit the version bump and push to `main`.
4. `scripts/release.sh` — builds and packages the signed universal app, notarizes it (Developer ID
   builds), tags `v<version>`, pushes the tag, and creates the GitHub release with the zip,
   INSTALL.md and USER_GUIDE.md attached. The release notes start with this version's CHANGELOG
   section. Finally it updates the Homebrew cask in
   [lltrx/homebrew-tap](https://github.com/lltrx/homebrew-tap) (`Casks/shelf-clipboard.rb`) to the new
   version and checksum, and `Casks/shelf-clipboard@beta.rb` too unless it holds a beta of something
   newer (Shelf tells beta users about the release, and Update upgrades their beta cask). Requires
   `gh` authenticated as a maintainer.

**Beta builds** (for testing on another Mac without the source): change `.github/beta-version` (e.g.
to `1.6.0-beta.2`) and push it on any branch, or push a tag like `v1.6.0-beta.2`.
`.github/workflows/beta.yml` runs the tests, builds the universal app with that version, tags the
commit, and publishes it as a GitHub pre-release with the checksum in the notes. Then set `version` and `sha256` in
`Casks/shelf-clipboard@beta.rb` in the tap (`brew install --cask lltrx/tap/shelf-clipboard@beta`). CI
has no Developer ID, so betas are ad-hoc signed and not notarized: each one needs **Open Anyway** once
and Accessibility granted again. Stable users aren't affected (pre-releases aren't "latest").

Run releases from the maintainer's Mac: it holds the signing identity and the notarization
credentials. CI (`.github/workflows/ci.yml`) only tests and build-checks pull requests; it has no
signing key and does not publish releases. For a local zip without publishing,
`./build.sh --package` still writes `dist/Shelf-<version>.zip`.

### Code signing

`build.sh` picks the first available identity:

1. **Developer ID** — `SHELF_SIGN_IDENTITY`, or the first `Developer ID Application: …` identity in the
   keychain (currently `Developer ID Application: Turki almutairi (C66782F7SB)`). Signed with the
   hardened runtime; `--package` adds a secure timestamp, which notarization requires.
2. **Shelf Local Signing** — a self-signed certificate, for Macs without the Developer ID (see
   "Recreating the Shelf Local Signing certificate" below). Not trusted by Apple, so copies shared from it need
   **Open Anyway**.
3. **Ad-hoc** — works, but macOS asks for Accessibility again after every rebuild.

macOS ties the Accessibility permission to the signing identity, so keep using the same one. Changing
identity (for example Shelf Local Signing → Developer ID in 1.3.0) means every Mac grants Accessibility
once more.

**Notarization.** When the build is signed with a Developer ID, `release.sh` submits the zip to Apple
with the notarytool profile `SHELF_NOTARY_PROFILE` (default `shelf-notary`), stops if Apple doesn't
accept it, staples the ticket to the app, re-zips it and checks it with `spctl`. One-time setup on a
new Mac:

1. Xcode → Settings → Accounts → (team) → Manage Certificates → **+** → **Developer ID Application**.
   Only the team's Account Holder can create it; `security find-identity -v -p codesigning` lists it.
2. Create an app-specific password at account.apple.com → Sign-In and Security, then:
   ```sh
   xcrun notarytool store-credentials shelf-notary --apple-id <apple-id> --team-id C66782F7SB
   ```

Keep the Developer ID certificate's private key private and backed up (Keychain Access → export as
`.p12`, store it in a password manager); anyone holding it can sign apps as you.
If macOS asks whether `codesign` may use a key, choose **Always Allow**.

## Troubleshooting

| Symptom | Cause and fix |
|---|---|
| Accessibility prompt on every paste although Shelf is enabled | The permission entry belongs to an old signature. Run `tccutil reset Accessibility com.turkifaisal.shelf`, then paste once and allow it. |
| ⇧⌘V does nothing | Another app registered it first (Paste does). Pick another shortcut in Settings, or quit that app and relaunch Shelf. |
| `security import` fails with "MAC verification failed" | Homebrew OpenSSL 3 creates PKCS#12 files the keychain can't read. Add `-legacy` to `openssl pkcs12 -export`. |
| Build hangs at `codesign` | A keychain prompt is waiting on screen. Choose **Always Allow**. |
| Searching a fresh screenshot finds nothing | OCR runs in the background; give it a few seconds. |

Recreating the Shelf Local Signing certificate (only for Macs without the Developer ID):

```sh
T=$(mktemp -d) && cd "$T"
openssl req -x509 -newkey rsa:2048 -keyout key.pem -out cert.pem -days 3650 -nodes \
  -subj "/CN=Shelf Local Signing" -addext "extendedKeyUsage=critical,codeSigning" \
  -addext "keyUsage=critical,digitalSignature" -addext "basicConstraints=critical,CA:false"
openssl pkcs12 -export -legacy -inkey key.pem -in cert.pem -out shelf.p12 -passout pass:temp
security import shelf.p12 -k ~/Library/Keychains/login.keychain-db -P temp -T /usr/bin/codesign
cd / && rm -rf "$T"
```

A new certificate is a new identity: every Mac has to grant Accessibility once more.

## Known limitations

- Only standard rich text (RTF, HTML, RTFD) is kept. App-specific formats (Word styles, Excel cell
  formulas) are not, so a few details may not carry over.
- Text over 2 million characters and formats over 10 MB are not recorded.
- History is not backed up (pinboards are).

## Ideas not yet built

- Copy as File for a link as a `.webloc`.
- Markup for several images at once; moving or resizing a mark after it's drawn.
- Signed and notarized betas from CI (needs the Developer ID and notary credentials as repository secrets).
