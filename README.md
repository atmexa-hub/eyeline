# Eyeline

Eyeline is a native macOS teleprompter. The script sits in a black panel under the camera, in the notch, so you can read while looking into the lens. It also runs on displays without a notch, and it can detach into a floating window for a classic teleprompter rig.

Everything stays on the Mac. There is no account and no network.

Eyeline is distributed as a direct download, not through the Mac App Store. This build is ad-hoc signed so Apple Silicon can launch it. Gatekeeper still treats it as an unidentified developer until you notarize it.

## Features

- **Notch prompter.** A black panel anchored to the top center of the screen, flush with a MacBook notch so it blends into the camera housing. On other displays it sits in the same place. It stays above normal windows, on every Space, and over full-screen apps.
- **Open and close.** The panel springs open from a small pill and springs shut again, in the spirit of the Dynamic Island.
- **Hidden from capture.** The prompter and the editor set `NSWindow.sharingType = .none`, so screen sharing, screenshots, and screen recordings should not include them.
- **Scripts.** Create, edit, duplicate, import, and export scripts. They are stored in `~/Library/Application Support/Eyeline/scripts.json`.
- **Cues.** A line that starts with `#`, or a divider line of `---`, `***`, or `___`, starts a section. Jump from the cue list or with the keyboard.
- **Scrolling.** Smooth auto-scroll at a stepped speed, driven by the display refresh. Hover the panel to pause immediately, move away to continue, or click pause to hold. Trackpad scrolling moves the script by hand and rubber-bands at the ends.
- **Voice.** While you speak, the script advances. When you go quiet, it waits. Sensitivity and a quiet-mic boost are in Settings. A beam at the bottom of the panel reacts to the level. This version uses loudness, not speech recognition.
- **Countdown.** 3, 2, 1, then the script. Control-Option-Space skips it.
- **Appearance.** Width and height (drag the edges, or use the sliders), a 90–140% size preset, text size, font, spacing, color, alignment, margins, and saved style presets. Text wraps to the panel and auto-fits when the window is narrow. Settings persist.
- **Floating window.** Drag it from the background to any screen. Resize from the edges. It remembers its place. Switch with the notch control, the toolbar, or the menu bar.
- **Speaking light.** A voice-reactive glow inside the panel, clipped to its shape, in a color you pick. It is part of the same capture-excluded window.
- **Library.** Search, pin, folders, tags, sort, duplicate, rename, and delete with undo. Each script keeps session history and earlier drafts.
- **Shortcuts.** Global, and editable in Settings.
- **Menu bar and Dock.** A status item starts the prompter, opens the editor, and quits. The editor is a normal Dock app, which matches a teleprompter you open on purpose rather than a faceless agent.

### Shortcuts

| Action | Keys |
| --- | --- |
| Start, or pause and resume | Control-Option-Space |
| Faster | Control-Option-Up Arrow |
| Slower | Control-Option-Down Arrow |
| Next cue | Control-Option-Right Arrow |
| Previous cue | Control-Option-Left Arrow |
| Show or hide the prompter | Control-Option-P |

In the editor, Command-Return starts and Command-Shift-O imports.

### Glass

On macOS 26 and later, when the app is built with the macOS 26 SDK, controls, the floating window, settings, and the voice beam use SwiftUI Liquid Glass (`.glassEffect`, `GlassEffectContainer`, and the glass button styles). The notch panel itself stays solid black where it meets the camera.

On macOS 15 the same surfaces use `NSVisualEffectView` and SwiftUI materials, with a light rim and a soft shadow. Motion uses a damped spring (about 0.4s, damping around 0.84) and a display link, including on 120Hz displays.

`scripts/build-dmg.sh` turns on native Liquid Glass automatically when the selected SDK is macOS 26 or newer (`-D EYELINE_LIQUID_GLASS`).

## Requirements

- macOS 15 or later
- Apple silicon or Intel
- Xcode 16 or newer, with the command-line tools, to build

## Build the disk image

From the repository root, on a Mac:

```bash
swift test
bash scripts/build-dmg.sh
```

`swift test` checks the script parser, scroll physics, voice gate, and spring. The shell script compiles a universal Release binary, wraps it in `Eyeline.app` (Info.plist, icon, entitlements), ad-hoc signs it, and writes:

```text
dist/Eyeline.dmg
```

The disk image contains Eyeline and a shortcut to Applications.

You do not need to open the Xcode project window. The project is a Swift package; the script is the build.

## Open an unsigned copy

1. Open `Eyeline.dmg` and drag Eyeline to Applications.
2. If macOS says the app cannot be opened, Control-click Eyeline in Finder and choose **Open**, then **Open** again.
3. The first time you start with voice on, allow the microphone.

If a copy was downloaded and quarantined, this clears that flag:

```bash
xattr -dr com.apple.quarantine /Applications/Eyeline.app
```

## Notarization later

When you have an Apple Developer account, sign with a Developer ID Application certificate and submit the disk image. `Resources/Eyeline.entitlements` does not turn on the App Sandbox. Microphone access comes from `NSMicrophoneUsageDescription` and the system prompt. The audio-input entitlement is there for a later sandboxed build; an unsandboxed app does not need it.

```bash
codesign --force --options runtime --timestamp \
  --sign "Developer ID Application: Your Name (TEAMID)" \
  --entitlements Resources/Eyeline.entitlements \
  dist/Eyeline.app

codesign --verify --deep --strict --verbose=2 dist/Eyeline.app

# Rebuild the dmg from the signed app (or sign, then package).
xcrun notarytool submit dist/Eyeline.dmg \
  --apple-id "you@example.com" \
  --team-id "TEAMID" \
  --password "app-specific-password" \
  --wait

xcrun stapler staple dist/Eyeline.dmg
xcrun stapler validate dist/Eyeline.dmg
```

Use a keychain profile (`notarytool store-credentials`) instead of putting the password on the command line. Hardened runtime (`--options runtime`) is required for notarization. Change `CFBundleIdentifier` in `Resources/Info.plist` if `com.eyeline.app` is not the identifier you register.

## Updates later

Sparkle is the usual path for a direct-download Mac app. It is not linked in this version. About can ask GitHub whether a newer release exists; that request runs only when you click Check for Updates.

When you add it:

- Ship Sparkle as a signed framework inside the app.
- Add `SUFeedURL` and `SUPublicEDKey` to Info.plist, and publish an appcast over HTTPS.
- Sign each update with the EdDSA key Sparkle generates, and sign the build with the same Developer ID used for notarization.
- Keep release notes and the appcast on a host you control. Scripts and microphone audio should stay off that host.

## Privacy

Scripts, settings, and microphone samples never leave the machine. Voice detection is a level gate on `AVAudioEngine`. It does not transcribe speech and it does not keep audio. The meter in Settings listens only while you preview, or while the prompter is running.

## Not in this version

- An iPhone remote
- Screen recording
- Speech recognition (scroll speed follows a loudness gate, with an optional adaptive tempo, not a transcript)
- Sparkle’s automatic updater (About can check GitHub for a newer release when you ask)

Import and export cover plain text, Markdown, RTF, Word (.docx), and PDF.

## Project layout

```text
Package.swift                 Swift package, macOS 15, Swift 6
Sources/EyelineCore           Parser, scroll, voice gate, settings model
Sources/Eyeline               AppKit and SwiftUI app
Resources                     Info.plist, entitlements, app icon
scripts/build-dmg.sh          Universal app and disk image
scripts/generate-icon.py      Redraws the icon
.github/workflows/build.yml   macOS build that uploads Eyeline.dmg
```
