# Eyeline

Eyeline is a native macOS teleprompter. The script sits in a black panel under the camera, in the notch, so you can read while looking into the lens. It also runs on displays without a notch, and it can detach into a floating window for a classic teleprompter rig.

Everything stays on the Mac. There is no account and no network.

Eyeline is distributed as a direct download, not through the Mac App Store. This build is ad-hoc signed so Apple Silicon can launch it. Gatekeeper still treats it as an unidentified developer until you notarize it.

## Features

- **Notch prompter.** A black panel anchored to the top center of the screen, flush with a MacBook notch so it blends into the camera housing. On other displays it sits in the same place. It stays above normal windows, on every Space, and over full-screen apps.
- **Open and close.** The panel springs open from a small pill and springs shut again, in the spirit of the Dynamic Island.
- **Hidden from capture.** The prompter and the editor set `NSWindow.sharingType = .none`, so screen sharing, screenshots, and screen recordings should not include them.
- **Scripts.** A library with search, pins, folders, tags, and sort. Duplicate, rename, and delete, with undo. Autosave on this Mac, in `~/Library/Application Support/Eyeline/scripts.json`. Import and export txt, Markdown, RTF, Word, and PDF, including by drag and drop.
- **History.** Each script keeps earlier versions you can restore, and a log of sessions (when, how long, how far, average pace). Recent sessions are in the editor.
- **Cues.** A line that starts with `#`, or a divider line of `---`, `***`, or `___`, starts a section. Jump from the cue list or with the keyboard.
- **Scrolling.** Voice, continuous, or manual. Voice mode advances while you speak and waits when you stop, with optional adaptive tempo. Hover the panel to pause immediately, click pause to hold, or collapse it to a tab under the notch. Trackpad scrolling moves the script by hand and rubber-bands at the ends.
- **Text.** The script wraps to the panel on every resize, at word boundaries, with side padding. Long words hyphenate or the type scales down, then scales back up when the window grows. Auto-fit is on by default. Font, weight, spacing, alignment, margins, colors, a reading guide, and saved looks (Investor pitch, Video call, Rig, and your own).
- **Voice.** Loudness, not speech recognition. Sensitivity, a live meter, noise suppression, and a glow that lives inside the panel. The glow color comes from Eyeline’s palette.
- **Countdown.** Choose the length in Settings. ⌘↩ starts. Control-Option-Space skips a countdown that is already running.
- **Window.** Drag any edge to resize, continuously. Drag the floating window from its background and park it on any display. A size preset from 90% to 140% sits next to the freeform size. Both are remembered.
- **Capture.** The prompter, including its glow, is one window with `sharingType = .none`, so screen sharing, screenshots, and recordings should not include it. Turn that off in Settings if you need the panel in a recording.
- **Shortcuts.** Global, and editable in Settings. Arrow keys change pace while the prompter is focused.
- **Menu bar and Dock.** A status item starts the prompter, opens the editor, and quits. The editor is a normal Dock app.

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

## Updates

About in Settings has Check for Updates. It asks GitHub for the latest release only when you press the button. It does not download or install the update. Sparkle is still the path if you later want automatic updates.

## Privacy

Scripts, versions, session history, settings, and microphone samples stay on the machine. Voice detection is a level gate on `AVAudioEngine`. It does not transcribe speech and it does not keep audio. The meter in Settings listens only while you preview, or while the prompter is running. The update check is the only network call.

## Not in this version

- An iPhone remote
- Screen recording or a camera recording
- Speech recognition (scroll speed follows loudness, including an adaptive tempo, not a transcript)
- Sparkle automatic updates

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
