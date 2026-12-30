# Ideas

Built so far: the four edges, the map, per-app strips, haptic ticks, window flicks, the
Claude Code terminal strip, Shot → Path, and `--nudge`. The rest of this list is not built.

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
| Force press on a strip item | A second action per slot (Screenshot: area, press harder: whole screen) |
| Two-finger edge slides | Right edge with two fingers: mic level. Left with two: keyboard backlight |
| Corner taps | Four more one-tap actions |
| External monitor brightness | The left edge works on the display the cursor is on (DDC) |
| More toggles | Mic mute, dark mode, Focus, Night Shift, keep awake |
| Clipboard scrub | Slide to move through recent copies, lift to paste |

## With Claude Code

| Idea | What you would get |
|---|---|
| Push to talk | Hold a corner to dictate into the prompt |
| Allow or deny by touch | Talon's own Claude Code permission hook: the strip becomes Allow and Deny, the map shows the command |
| Session scrub | Slide along the top to move through running sessions, lift to jump to one |
| Slash commands | Ready-made strip actions for /wrap, kickoff, spin-off, handoff |
| Claude adds actions | Ask Claude Code to "add a Talon action that…" and it edits `actions.json` |
