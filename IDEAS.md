# Ideas

Nothing here is built. v0 is the four edges in the README.

## What the trackpad gives an app

| Capability | How | Public API? |
|---|---|---|
| Every finger's position, size, angle, and contact shape, from any app | MultitouchSupport | No (private) |
| Pinch, rotate, swipe, smart zoom, Force Touch pressure and stages | `NSEvent` gestures | Yes, but only inside your own window |
| Finger positions as 0...1 | `NSTouch` | Yes, but only inside your own window |
| Haptic taps you can feel | `NSHapticFeedbackManager` | Yes |
| Custom haptic patterns | MultitouchSupport actuator | No (private) |
| See, change, or hold back clicks, scrolls and keys system-wide | Event taps (needs Accessibility) | Yes |

## Trackpad ideas

| Idea | What you would get |
|---|---|
| Haptic ticks | A click you feel at each volume step and each strip item |
| Force press on a strip item | A second action per slot (Screenshot: area, press harder: whole screen) |
| Two-finger edge slides | Right edge with two fingers: mic level. Left with two: keyboard backlight |
| Corner taps | Four more one-tap actions |
| Per-app strips | The strip changes with the front app: Terminal, browser, Teams or Zoom (mute mic, camera) |
| Centre swipes | Hold the key and flick in the middle to snap the window left, right, or full |
| External monitor brightness | The left edge works on the display the cursor is on (DDC) |
| More toggles | Mic mute, dark mode, Focus, Night Shift, keep awake |
| Clipboard scrub | Slide to move through recent copies, lift to paste |

## With Perch

Perch already knows which Claude Code sessions are waiting and can allow or deny a permission
prompt. Talon could be its hands:

| Idea | What you would get |
|---|---|
| Allow or deny by touch | When a session is waiting, the strip becomes Allow, Deny, Open |
| Session scrub | Slide along the top to move through running sessions, lift to jump to one |
| Volume and brightness in the notch | Talon drives Perch's existing display, not its own map |

## With Claude Code

| Idea | What you would get |
|---|---|
| Slash commands on the strip | One touch for /wrap, kickoff, spin-off, handoff. Works today through `actions.json` |
| Terminal strip | With a terminal in front: interrupt, switch mode, accept, new session |
| Screenshot to prompt | Grab an area and its file path lands in the clipboard, ready to paste to Claude |
| Push to talk | Hold a corner to dictate into the prompt |
| Feel it finish | A haptic tap when a session finishes or needs you (a Claude Code hook calls Talon) |
| Claude adds actions | Ask Claude Code to "add a Talon action that…" and it edits `actions.json` |
