import AppKit
import ApplicationServices
import SwiftUI
import TalonCore

final class AppDelegate: NSObject, NSApplicationDelegate {
    private let settings = Settings.shared
    private let keys = KeyMonitor()
    private let touches = TouchMonitor()
    private let hud = HUDController()
    private var engine = GestureEngine()

    private var statusItem: NSStatusItem?
    private var permissionItem: NSMenuItem?
    private var settingsWindow: NSWindow?
    private var permissionTimer: Timer?
    private var showHUD: DispatchWorkItem?
    private var cursorHeld = false

    func applicationDidFinishLaunching(_ notification: Notification) {
        buildMenu()
        applySettings()
        settings.onChange = { [weak self] in self?.applySettings() }

        keys.onArmedChange = { [weak self] armed in self?.armedChanged(armed) }
        keys.shouldHoldPointer = { [weak self] in self?.engine.isTracking ?? false }
        TouchMonitor.handler = { [weak self] points in
            guard let self, self.settings.enabled else { return }
            self.apply(self.engine.frame(points))
        }
        touches.start()
        startKeys(prompt: true)
    }

    func applicationWillTerminate(_ notification: Notification) {
        holdCursor(false)
        touches.stop()
    }

    // MARK: Setup

    private func buildMenu() {
        let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        item.button?.image = NSImage(systemSymbolName: "hand.point.up.left.fill", accessibilityDescription: "Talon")
        let menu = NSMenu()
        let permission = NSMenuItem(title: "Grant Accessibility access…", action: #selector(openAccessibility), keyEquivalent: "")
        permission.target = self
        permission.isHidden = true
        menu.addItem(permission)
        permissionItem = permission
        let open = NSMenuItem(title: "Settings…", action: #selector(openSettings), keyEquivalent: ",")
        open.target = self
        menu.addItem(open)
        menu.addItem(.separator())
        menu.addItem(NSMenuItem(title: "Quit Talon", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q"))
        item.menu = menu
        statusItem = item
    }

    /// The key watcher only works once Accessibility is granted, so keep trying until it is.
    private func startKeys(prompt: Bool) {
        if prompt {
            let options = [kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String: true] as CFDictionary
            _ = AXIsProcessTrustedWithOptions(options)
        }
        if AXIsProcessTrusted(), keys.start() {
            permissionItem?.isHidden = true
            permissionTimer?.invalidate()
            permissionTimer = nil
            return
        }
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
        engine.actionCount = settings.actions.count
        hud.model.actions = settings.actions
        if !settings.enabled {
            keys.reset()
        }
    }

    // MARK: Gestures

    private func armedChanged(_ armed: Bool) {
        showHUD?.cancel()
        guard settings.enabled else { return }
        apply(engine.setArmed(armed))
        if armed {
            hud.model.volume = Audio.volume() ?? 0
            hud.model.brightness = Brightness.get() ?? 0
            hud.model.zone = nil
            hud.model.highlight = nil
            hud.model.media = nil
            // A short wait, so a quick ⌘C does not flash the map.
            let work = DispatchWorkItem { [weak self] in self?.hud.show() }
            showHUD = work
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.2, execute: work)
        } else {
            hud.hide()
        }
    }

    private func apply(_ effects: [Effect]) {
        for effect in effects {
            switch effect {
            case .began(let zone):
                holdCursor(true)
                hud.model.zone = zone
                hud.model.media = nil
                hud.show()
            case .slider(.right, let delta):
                let value = min(1, max(0, hud.model.volume + delta))
                hud.model.volume = value
                Audio.setVolume(value)
            case .slider(.left, let delta):
                let value = min(1, max(0, hud.model.brightness + delta))
                hud.model.brightness = value
                Brightness.set(value)
            case .slider:
                break
            case .highlight(let index):
                hud.model.highlight = index
            case .fire(let index):
                let actions = settings.actions
                if actions.indices.contains(index) { ActionCatalog.perform(actions[index]) }
            case .media(let command):
                hud.model.media = command
                Keys.media(command)
            case .ended, .cancelled:
                holdCursor(false)
                hud.model.zone = nil
                hud.model.highlight = nil
            }
        }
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
            window.setContentSize(NSSize(width: 440, height: 520))
            window.center()
            settingsWindow = window
        }
        NSApp.activate(ignoringOtherApps: true)
        settingsWindow?.makeKeyAndOrderFront(nil)
    }
}
