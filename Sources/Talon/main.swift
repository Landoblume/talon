import AppKit

// `Talon --nudge` asks the running app for three haptic taps, then exits. For scripts and hooks.
if CommandLine.arguments.contains("--nudge") {
    DistributedNotificationCenter.default().postNotificationName(nudgeNotification, object: nil, userInfo: nil,
                                                                 deliverImmediately: true)
    exit(0)
}

let app = NSApplication.shared
let delegate = AppDelegate()
app.delegate = delegate
app.setActivationPolicy(.accessory) // menu bar only, no Dock icon
app.run()
