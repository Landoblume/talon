# Talon

Hold a key and the edges of your trackpad become controls. Let go and it is a normal trackpad again.

| While holding the key | What it does |
|---|---|
| Slide on the **right edge** | Volume |
| Slide on the **left edge** | Brightness (built-in display) |
| **Bottom edge**: tap left, middle, right, or swipe | Previous, play/pause, next |
| Slide along the **top edge**, lift to pick | Notes, Screenshot, Show Desktop, Play/Pause, Mute (you choose) |

A map of the trackpad shows on screen while the key is held, with a dot where each finger is.

> A personal project, shared as is. Talon uses undocumented macOS calls for touch positions,
> brightness and a few actions, so a macOS update can break parts of it. It is not on the App
> Store and cannot be. MIT licensed: use it at your own risk.
Turn it off or move it (bottom center by default) in Settings. On the top edge, slide down and
off the strip before lifting to cancel.

## More than the edges

| Do this while holding the key | And this happens |
|---|---|
| Put **two fingers** down as opposite corners, then lift | The front window takes exactly that rectangle of the screen, previewed as you move |
| Pick **Sign** on the strip, write on the pad, let go of the key | Your signature, with thicker lines where you pressed harder, is pasted where you were typing |
| Pick **Clipboard**, slide down, lift | An earlier copy is pasted. Kept in memory only; password managers are skipped |
| Pick **Shortcuts**, slide left for the next page | A cheat sheet of macOS shortcuts, opening on the page for the app you are in |
| Pick **Scale**, rest a finger, set something on the pad | Its weight in grams. A party trick: roughly right, not to be trusted |

Each one has a switch under Settings → Features. Scale is not on the strip until you give it a
slot (Settings → Top strip).

Also in Settings:

- **A strip per app.** Terminal, iTerm and Ghostty start with a Claude Code strip: Interrupt,
  Switch Mode, Accept, Shot → Path (grab an area, its file path lands on the clipboard), New
  Claude. Add any other app with "Add an app…".
- **Clicks you can feel** as you slide. On by default.
- **Window flicks.** Off by default. Hold the key and flick in the middle of the pad: left and
  right snap to half the screen, up fills it, down centers it.

The default key is **right Command**. Change it in Settings (the hand in the menu bar) to left
Command, either Option, Control, or Fn. Pressing any other key while holding it means a normal
shortcut, so ⌘C and friends are untouched.

## Every strip action

Any of these can go in any slot (Settings → Top strip). Slide to it and lift to run it.

| Action | What happens when you lift |
|---|---|
| Notes | Notes opens with a new, empty note |
| Screenshot | The crosshair appears, as if you pressed ⇧⌘4. Drag an area; the picture is saved the way your Mac normally saves screenshots |
| Shot → Path | Drag an area. The picture is saved in `~/Pictures/Talon/`, and the **file's path** (text like `/Users/you/Pictures/Talon/shot-20270105-101500.png`) is copied, not the picture. Paste that into a Claude Code prompt and Claude can open the file. Press Esc to cancel; nothing is saved or copied |
| Clipboard | A list of your last 12 text copies. Touch the pad again, slide down to an older one, lift to paste it |
| Sign | The pad becomes paper. Write with a finger, let go of the key, and the drawing is pasted where you were typing |
| Shortcuts | The cheat sheet. Slide left for the next page, let go of the key to close |
| Scale | Rest one finger, wait for 0 g, set something small on the pad. A party trick |
| Show Desktop | Windows slide away to show the desktop. Run it again to bring them back |
| Mission Control | Every open window, spread out |
| Desktop ← and Desktop → | Move one desktop (Space) over |
| Window Left, Right, Full | The front window takes the left half, the right half, or the whole screen |
| Play/Pause | The same as the ⏯ key |
| Mute | Speakers off and on |
| Mic Mute | Microphone off and on, for the whole Mac. An app in a call may still show you as unmuted |
| Dark Mode | Switches between light and dark |
| Keep Awake | The display stays on until you run it again or quit Talon |
| Lock | Locks the screen |
| New Claude | A new Claude Code session where you normally work: a new terminal tab in VS Code or Cursor if one is open, otherwise iTerm, Ghostty or Terminal. Pick the app and the starting folder under Settings → Claude Code. If your editor window holds several project folders, choose a starting folder so Talon does not have to guess |
| Interrupt | Presses Esc, which stops Claude Code mid-answer |
| Switch Mode | Presses ⇧Tab, which cycles Claude Code's mode |
| Accept | Presses Return |

The first time you use Screenshot or Shot → Path, macOS may ask to let Talon record the screen.
Notes, Dark Mode and New Claude ask once for permission to control those apps.

## Install it

You need a MacBook (or a Magic Trackpad) on macOS 14 or later. About five minutes.

1. Get Apple's developer tools, if you never have: `xcode-select --install`
2. Get the code and build your own copy:
   ```sh
   git clone https://github.com/Landoblume/talon.git
   cd talon
   scripts/build-app.sh
   open build/Talon.app
   ```
3. A hand appears in the menu bar and macOS asks for Accessibility. Open System Settings →
   Privacy & Security → **Accessibility** and switch **Talon** on. Read
   [what that allows](#what-talon-can-and-cannot-do) first if you like.
4. Hold right Command for a moment. A map of your trackpad appears. Touch an edge.

To update later: `git pull && scripts/build-app.sh`, then quit Talon from the hand menu and
open it again.

macOS asks for **Accessibility** the first time: Talon needs it to see the key and to hold the
cursor still during a gesture. The menu bar item shows "Grant Accessibility access…" until it is
on. The default build is signed for your Mac only, so macOS asks again after a rebuild. To
avoid that, sign with a certificate (`security find-identity -v -p codesigning` lists yours):

```sh
SIGN_IDENTITY="Apple Development: you@example.com (ABCDE12345)" scripts/build-app.sh
```

The Notes and New Claude actions ask once for permission to control Notes and Terminal.

## Claude Code sessions

Off until you switch it on under Settings → Features. Then:

| You | Talon |
|---|---|
| Rest a finger on the pad while a session works | One thud when it finishes, two firm taps when it needs you |
| Hold the key | A list of your sessions: needs you, done, working, with the project and how long ago |
| Hold the key while a session waits on a permission prompt | Shows the tool and the whole command. Press firmly in the middle of the pad for most of a second to allow that one request |

There is no deny gesture: deny in the terminal, where the prompt still shows. A command too
long to show in full can only be answered in the terminal.

Switching it on adds five hooks to `~/.claude/settings.json` (a copy of the file as it was is
kept beside it as `settings.json.talon-backup`, and the file's keys come out in alphabetical
order). Switching it off removes them. The hooks do nothing unless Talon is running, and they
store only each session's id, folder and last event, never your prompts.

## What Talon can and cannot do

Talon asks for **Accessibility**, which is a big permission, so here is exactly what it is for.

| Talon does | Why it needs Accessibility |
|---|---|
| Notices when you hold the trigger key | To know when the edges are live |
| Holds the pointer still during a gesture | So a slide does not click or scroll what is under it |
| Presses a few keys for you (screenshot, switch desktop, paste) | Those actions have no other way in |
| Moves the front window | For the window gestures |

| Talon never does | How you can check |
|---|---|
| Talk to any other computer. It has no networking code | `swift test` fails if any is ever added (`NoNetworkTests`) |
| Record what you type. It looks only for the trigger key | `KeyMonitor.swift` is 90 lines; the log holds setup and gesture names |
| Give anyone else access to your Mac | The permission is for this app, on this Mac, for your user. Nobody is on the other end |
| Run commands you did not write | Shell actions come only from your own `~/.config/talon/actions.json` |

You build your own copy from this source, so you are not trusting a download. To take the
permission back, switch Talon off under System Settings → Privacy & Security → Accessibility.

## If nothing happens

Open the hand menu. The top three lines say what Talon can see:

| Line | If it shows ✗ or "not yet" |
|---|---|
| Accessibility is on | Pick "Grant Accessibility access…" and turn Talon on. After a rebuild, remove the old Talon entry there first |
| Trackpad touch seen | Touch the pad, reopen the menu. Still "not yet" means this macOS changed the private touch calls |
| Right ⌘ Command seen | Hold the key alone for a moment, reopen the menu |

`~/Library/Logs/Talon.log` has the same facts with times. It never records what you type.

## Tap from a script

```sh
build/Talon.app/Contents/MacOS/Talon --nudge
```

The trackpad clicks three times under your finger. Put it at the end of a long command, or in a
Claude Code `Stop` or `Notification` hook to feel when a session finishes or needs you.

## Your own actions

Put shell commands in `~/.config/talon/actions.json`, press Reload in Settings, then pick them
for a slot. They run in a login shell, so `claude`, `gh` and the rest of your PATH work.

```json
[
  { "id": "standup", "label": "Standup", "symbol": "text.bubble", "command": "open -a Slack" },
  { "id": "review", "label": "Review PR", "symbol": "checkmark.seal",
    "command": "osascript -e 'tell application \"Terminal\" to do script \"cd ~/CODE && claude /code-review\"'" }
]
```

`symbol` is an [SF Symbol](https://developer.apple.com/sf-symbols/) name and is optional.

## How it works

| Piece | File | Notes |
|---|---|---|
| Zones and gestures | `Sources/TalonCore` | Plain logic, unit tested (`swift test`) |
| Finger positions | `TouchMonitor.swift` | Apple's private MultitouchSupport framework |
| Trigger key, pointer hold | `KeyMonitor.swift` | A keyboard and mouse event tap |
| Volume, brightness, keys | `SystemControl.swift` | CoreAudio, private DisplayServices, posted key events |
| Top strip actions | `Actions.swift` | Built-ins plus `actions.json` |
| On-screen map | `HUD.swift` | A panel that never takes focus or clicks |
| Window moves | `Windows.swift` | Accessibility, on the front window |

Two things to know before relying on it:

- **Private frameworks.** macOS has no public way to read finger positions outside your own
  window, or to set display brightness. Talon uses the same private calls other trackpad tools
  use. Apple can change them in any macOS update, and the app cannot go on the Mac App Store.
- **Not sandboxed.** It watches the keyboard and runs your shell commands. Share it with people
  you trust, as source.

## Known limits

- A finger already resting on the pad when you press the key does not start a gesture. Lift and
  touch again.
- External monitor brightness is not supported yet.
- The key must be a modifier key.
