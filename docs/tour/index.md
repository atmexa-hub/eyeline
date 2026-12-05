# Eyeline screenshot tour

Captured by the [Screenshot tour](https://github.com/atmexa-hub/eyeline/actions/runs/47576792894) workflow on a notchless 1024×768 display (menu bar 31 pt, no `auxiliaryTopLeftArea` / `auxiliaryTopRightArea`). Each state has a full-screen PNG and a top-center crop (`-top`).

There is no separate onboarding screen. First launch is the editor with the sample Welcome script.

## How the notch panel sits when there is no notch

`ScreenAnchor.hasNotch` is false when the screen has no auxiliary top areas, or the gap between them is 24 pt or less. On this display the open panel is still anchored to the top center of the full screen frame, not to the visible frame under the menu bar:

- Open panel: `(172, 468, 680, 300)`. Its top edge is `y = 768`, flush with the top of the screen, so it covers the menu bar in the center.
- Top corner radius stays 18 pt (a notch display uses 0 so the panel can sit square against the camera housing).
- The closed pill is `(428, 732, 168, 36)`, also flush with the top.
- The countdown window is `(388, 596, 248, 172)`, same top edge.
- The floating window leaves the top and centers in the visible frame: `(172, 248, 680, 301)`.

## Frames

| File | State |
| --- | --- |
| `editor-first-launch-full.png` / `-top.png` | First launch. Editor with the Welcome script, sidebar, and cue list. No onboarding step. |
| `countdown-full.png` / `-top.png` | Countdown window open at the top center. The digit is not painted; the panel is black. |
| `notch-idle-full.png` / `-top.png` | Live notch panel, paused at the start of the script. |
| `notch-scrolling-1-full.png` / `-top.png` | Same panel scrolling. First of two shots. |
| `notch-scrolling-2-full.png` / `-top.png` | Same scroll one second later. The text has moved. |
| `voice-beam-full.png` / `-top.png` | Intended voice-beam state. Pixel-identical to `notch-idle-full.png`; the beam is not visible. |
| `hover-controls-full.png` / `-top.png` | Intended hover controls. Pixel-identical to the idle panel; the buttons are not visible. |
| `floating-full.png` / `-top.png` | Floating window, centered. The top crop is only the menu bar because the window is not at the top. |
| `editor-cues-full.png` / `-top.png` | Editor again after the prompter closes, Welcome script and four cues. |
| `settings-prompter-full.png` / `-top.png` | Settings, Prompter tab. |
| `settings-voice-full.png` / `-top.png` | Settings, Voice tab. |
| `settings-shortcuts-full.png` / `-top.png` | Settings, Shortcuts tab. |
| `settings-privacy-full.png` / `-top.png` | Settings, Privacy tab. |
| `menu-bar-full.png` / `-top.png` | Menu bar eye icon, menu closed. |
| `menu-open-full.png` / `-top.png` | Status menu open: Open Editor, Start Prompter, Pause, Floating Window, Settings, Quit. |

Geometry for each state is in `notes/`.

## What looks wrong

- Countdown shows a black rounded panel and no numeral.
- The voice beam does not appear, even with voice enabled and a level of 0.82 applied for the shot.
- Hover controls do not appear. The hover frame matches the idle frame exactly.
- The Prompter settings tab is taller than the window, so the lower rows (loop, countdown, trackpad) sit under the scrollbar.
- The editor is clamped to the 1024×768 visible frame, so this tour does not show the 1100×720 default size.
- On the black CI desktop the floating material has nothing to refract, so the glass reads as a dark rounded card with a hairline edge.
- The long second line of the script is wider than the panel. The top-center crop cuts it further because that crop is narrower than the 680 pt panel.
