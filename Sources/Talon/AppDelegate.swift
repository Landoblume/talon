import AppKit
import ApplicationServices
import SwiftUI
import TalonCore

/// Posted by `Talon --nudge`, so a script or a Claude Code hook can tap you on the finger.
let nudgeNotification = Notification.Name("local.talon.nudge")

final class AppDelegate: NSObject, NSApplicationDelegate, NSMenuDelegate {
    private let settings = Settings.shared
    private let keys = KeyMonitor()
    private let touches = TouchMonitor()
    private let hud = HUDController()
    private var engine = GestureEngine()

    private var statusItem: NSStatusItem?
    private var statusLines: [NSMenuItem] = []
    private var permissionItem: NSMenuItem?
    private var settingsWindow: NSWindow?
    private var permissionTimer: Timer?
    private var showHUD: DispatchWorkItem?
    private var cursorHeld = false
    /// The strip in use for this hold of the key.
    private var strip: [PadAction] = []
    private var touchFrames = 0
    private var lastTouch: Date?
    private var lastArmed: Date?
    private var sliderStep = -1
    /// The feature that owns the fingers right now, if any.
    private var owner: PadFeature?
    private var gestureBegan: TimeInterval = 0
    private var lastFrame: TimeInterval = 0
    private var lastRestart: TimeInterval = 0
    private var armedSince: TimeInterval = 0

    func applicationDidFinishLaunching(_ notification: Notification) {
        Log.write("launch, version \(Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "dev")")
        buildMenu()
        applySettings()
        settings.onChange = { [weak self] in self?.applySettings() }

        keys.onArmedChange = { [weak self] armed in self?.armedChanged(armed) }
        keys.shouldHoldPointer = { [weak self] in
            guard let self else { return false }
            return self.engine.isTracking || self.owner != nil
        }
        FeatureRegistry.active.forEach { $0.start() }
        TouchMonitor.handler = { [weak self] points in self?.touched(points) }
        keys.onPointerWhileArmed = { [weak self] in self?.healTouchFeed() }
        // The touch feed stops after sleep and does not resume on its own.
        let workspace = NSWorkspace.shared.notificationCenter
        for name in [NSWorkspace.didWakeNotification, NSWorkspace.screensDidWakeNotification,
                     NSWorkspace.sessionDidBecomeActiveNotification] {
            workspace.addObserver(forName: name, object: nil, queue: .main) { [weak self] _ in
                self?.restartTouches(why: "wake")
            }
        }
        touches.start()
        Log.write("trackpads found: \(touches.deviceCount)")
        Haptics.open(deviceID: touches.hapticDeviceID)
        startKeys(prompt: true)

        DistributedNotificationCenter.default().addObserver(forName: nudgeNotification, object: nil, queue: .main) { _ in
            Haptics.nudge()
        }
    }

    func applicationWillTerminate(_ notification: Notification) {
        holdCursor(false)
        Haptics.close()
        touches.stop()
        FeatureRegistry.active.forEach { $0.stop() }
    }

    // MARK: Setup

    private func buildMenu() {
        let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        item.button?.image = NSImage(systemSymbolName: "hand.point.up.left.fill", accessibilityDescription: "Talon")
        let menu = NSMenu()
        menu.delegate = self
        // Three lines that say whether each thing Talon depends on is working.
        for _ in 0..<3 {
            let line = NSMenuItem(title: "", action: nil, keyEquivalent: "")
            line.isEnabled = false
            menu.addItem(line)
            statusLines.append(line)
        }
        let permission = NSMenuItem(title: "Grant Accessibility access…", action: #selector(openAccessibility), keyEquivalent: "")
        permission.target = self
        permission.isHidden = true
        menu.addItem(permission)
        permissionItem = permission
        menu.addItem(.separator())
        let open = NSMenuItem(title: "Settings…", action: #selector(openSettings), keyEquivalent: ",")
        open.target = self
        menu.addItem(open)
        menu.addItem(NSMenuItem(title: "Quit Talon", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q"))
        item.menu = menu
        statusItem = item
    }

    func menuWillOpen(_ menu: NSMenu) {
        func ago(_ date: Date?) -> String {
            guard let date else { return "not yet" }
            let seconds = Int(Date().timeIntervalSince(date))
            return seconds < 60 ? "\(seconds)s ago" : "\(seconds / 60) min ago"
        }
        statusLines[0].title = keys.isRunning ? "✓ Accessibility is on" : "✗ Accessibility is off, so the key is not seen"
        statusLines[1].title = touches.deviceCount == 0
            ? "✗ No trackpad found"
            : "\(lastTouch == nil ? "…" : "✓") Trackpad touch seen: \(ago(lastTouch))"
        statusLines[2].title = "\(lastArmed == nil ? "…" : "✓") \(settings.trigger.label) seen: \(ago(lastArmed))"
    }

    /// The key watcher only works once Accessibility is granted, so keep trying until it is.
    private func startKeys(prompt: Bool) {
        if prompt {
            let options = [kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String: true] as CFDictionary
            _ = AXIsProcessTrustedWithOptions(options)
        }
        if AXIsProcessTrusted(), keys.start() {
            Log.write("accessibility on, key watcher started")
            permissionItem?.isHidden = true
            permissionTimer?.invalidate()
            permissionTimer = nil
            return
        }
        if prompt { Log.write("accessibility off, waiting for it") }
        permissionItem?.isHidden = false
        if permissionTimer == nil {
            permissionTimer = Timer.scheduledTimer(withTimeInterval: 2, repeats: true) { [weak self] _ in
                self?.startKeys(prompt: false)
            }
        }
    }

    private func applySettings() {
        keys.trigger = settings.trigger
        engine.layout = ZoneLayout(scale: settings.edgeScale)
        engine.flicksEnabled = settings.flicks
        hud.model.layout = engine.layout
        hud.model.flicks = settings.flicks
        if !settings.enabled { keys.reset() }
        if !settings.showMap { hud.hide() }
    }

    // MARK: Gestures

    private func restartTouches(why: String) {
        lastRestart = ProcessInfo.processInfo.systemUptime
        touches.restart()
        Haptics.close()
        Haptics.open(deviceID: touches.hapticDeviceID)
        Log.write("touch feed restarted (\(why)), trackpads found: \(touches.deviceCount)")
    }

    /// The key is held and the pointer is moving, yet no touch has arrived for a second: the
    /// feed has gone quiet, so start it again. With a mouse this fires too, which is harmless.
    private func healTouchFeed() {
        let now = ProcessInfo.processInfo.systemUptime
        guard now - armedSince > 1, now - lastFrame > 1, now - lastRestart > 5 else { return }
        restartTouches(why: "key held, pointer moving, no touches")
    }

    private func touched(_ points: [TouchPoint]) {
        lastFrame = ProcessInfo.processInfo.systemUptime
        if !points.isEmpty {
            if touchFrames == 0 { Log.write("first trackpad touch seen") }
            touchFrames += 1
            lastTouch = Date()
        }
        guard settings.enabled else { return }
        route(points)
        if hud.isVisible { hud.model.fingers = points }
    }

    /// Decides who gets a touch frame: a feature that has taken the whole pad, then the edge
    /// zones, then the features in order. See `PadFeature`.
    private func route(_ points: [TouchPoint]) {
        let features = FeatureRegistry.active
        if keys.armed, let exclusive = features.first(where: { $0.isExclusive }) {
            // The feature has its own picture on screen; the edge map would only sit behind it.
            showHUD?.cancel()
            hud.hide()
            engine.observe(points)
            setOwner(exclusive.touches(points) ? exclusive : nil)
            return
        }
        if let current = owner {
            engine.observe(points)
            if !current.touches(points) { setOwner(nil) }
            return
        }
        // Two fingers rarely land in the same instant. If a second joins right after an edge
        // gesture began, it was never an edge slide: drop it and let the features have a look.
        if engine.isTracking, points.count >= 2, ProcessInfo.processInfo.systemUptime - gestureBegan < 0.3 {
            apply(engine.abandon())
            engine.observe(points)
        } else {
            apply(engine.frame(points))
        }
        guard keys.armed, !engine.isTracking else { return }
        for feature in features where feature.touches(points) {
            setOwner(feature)
            break
        }
    }

    private func setOwner(_ feature: PadFeature?) {
        guard feature !== owner else { return }
        if let feature { Log.write("feature took the pad: \(feature.id)") }
        owner = feature
        holdCursor(feature != nil || engine.isTracking)
    }

    private func armedChanged(_ armed: Bool) {
        showHUD?.cancel()
        guard settings.enabled else { return }
        apply(engine.setArmed(armed))
        FeatureRegistry.active.forEach { $0.armedChanged(armed) }
        if !armed { setOwner(nil) }
        guard armed else {
            hud.hide()
            hud.model.fingers = []
            return
        }
        armedSince = ProcessInfo.processInfo.systemUptime
        if lastArmed == nil { Log.write("first trigger key hold seen") }
        lastArmed = Date()
        // Each app can have its own strip.
        strip = settings.actions(for: NSWorkspace.shared.frontmostApplication?.bundleIdentifier)
        engine.actionCount = strip.count
        hud.model.actions = strip
        hud.model.volume = Audio.volume() ?? 0
        hud.model.brightness = Brightness.get() ?? 0
        hud.model.zone = nil
        hud.model.highlight = nil
        hud.model.media = nil
        // A short wait, so a quick ⌘C does not flash the map.
        let work = DispatchWorkItem { [weak self] in self?.showMap() }
        showHUD = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.2, execute: work)
    }

    private func showMap() {
        if settings.showMap { hud.show(at: settings.mapPosition) }
    }

    private func apply(_ effects: [Effect]) {
        for effect in effects {
            switch effect {
            case .began(let zone):
                Log.write("gesture began: \(zone.rawValue)")
                gestureBegan = ProcessInfo.processInfo.systemUptime
                holdCursor(true)
                hud.model.zone = zone
                hud.model.media = nil
                sliderStep = -1
                showMap()
            case .slider(.right, let delta):
                let value = min(1, max(0, hud.model.volume + delta))
                hud.model.volume = value
                Audio.setVolume(value)
                tickSlider(value)
            case .slider(.left, let delta):
                let value = min(1, max(0, hud.model.brightness + delta))
                hud.model.brightness = value
                Brightness.set(value)
                tickSlider(value)
            case .slider:
                break
            case .highlight(let index):
                hud.model.highlight = index
                if index != nil, settings.haptics { Haptics.tick() }
            case .fire(let index):
                if strip.indices.contains(index), !FeatureRegistry.perform(strip[index].id) {
                    ActionCatalog.perform(strip[index])
                }
            case .media(let command):
                hud.model.media = command
                Keys.media(command)
            case .flick(let flick):
                switch flick {
                case .left: Windows.snap(.left)
                case .right: Windows.snap(.right)
                case .up: Windows.snap(.full)
                case .down: Windows.snap(.center)
                }
            case .ended, .cancelled:
                holdCursor(owner != nil)
                hud.model.zone = nil
                hud.model.highlight = nil
            }
        }
    }

    /// One click per sixteenth of the slider, like the volume keys' steps.
    private func tickSlider(_ value: Double) {
        let step = Int(value * 16)
        if step != sliderStep, sliderStep != -1, settings.haptics { Haptics.tick() }
        sliderStep = step
    }

    /// Keeps the cursor still while a finger is working a zone.
    private func holdCursor(_ hold: Bool) {
        guard hold != cursorHeld else { return }
        cursorHeld = hold
        CGAssociateMouseAndMouseCursorPosition(hold ? 0 : 1)
    }

    // MARK: Menu

    @objc private func openAccessibility() {
        if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility") {
            NSWorkspace.shared.open(url)
        }
    }

    @objc private func openSettings() {
        if settingsWindow == nil {
            let window = NSWindow(contentRect: .zero, styleMask: [.titled, .closable], backing: .buffered, defer: false)
            window.title = "Talon"
            window.isReleasedWhenClosed = false
            window.contentView = NSHostingView(rootView: SettingsView(settings: settings))
            window.setContentSize(NSSize(width: 480, height: 540))
            window.center()
            settingsWindow = window
        }
        NSApp.activate(ignoringOtherApps: true)
        settingsWindow?.makeKeyAndOrderFront(nil)
    }
}
