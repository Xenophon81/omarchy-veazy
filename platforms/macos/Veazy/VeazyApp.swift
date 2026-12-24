// SPDX-License-Identifier: AGPL-3.0-only
import AppKit
import Combine
import SwiftUI

@main @MainActor
final class VeazyApp: NSObject, NSApplicationDelegate, NSPopoverDelegate {
    private let client = VeazyClient()
    private let popover = NSPopover()
    private var item: NSStatusItem!
    private var observer: AnyCancellable?
    private var keyMonitor: Any?

    static func main() {
        let app = NSApplication.shared
        let delegate = VeazyApp()
        app.delegate = delegate
        withExtendedLifetime(delegate) { app.run() }
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        item = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        guard let button = item.button else { return }
        let icon = NSImage(named: "MenuIcon")
        icon?.size = NSSize(width: 19, height: 19)
        icon?.isTemplate = true
        button.image = icon
        button.imagePosition = .imageLeading
        button.target = self
        button.action = #selector(togglePanel)
        button.font = .monospacedDigitSystemFont(ofSize: 12, weight: .medium)
        popover.behavior = .transient
        popover.delegate = self
        observer = client.objectWillChange.receive(on: DispatchQueue.main).sink { [weak self] _ in
            self?.updateLabel()
        }
        updateLabel()
        #if DEBUG
        if ProcessInfo.processInfo.arguments.contains("--check-panel") {
            runPanelChecks()
        }
        #endif
    }

    private func updateLabel() {
        guard let button = item.button else { return }
        let charge = client.fresh ? client.snapshot.batteryPercent.map { "\($0)%" } : nil
        let parts = [charge, client.demo ? "Demo" : nil].compactMap { $0 }
        let title = parts.joined(separator: " · ")
        if button.title != title { button.title = title }
        button.toolTip = ["Veazy", client.connectionText, charge].compactMap { $0 }.joined(separator: " · ")
        button.setAccessibilityLabel(button.toolTip)
    }

    @objc private func togglePanel() {
        if popover.isShown { popover.performClose(nil); return }
        guard let button = item.button else { return }
        let available = button.window?.screen?.visibleFrame.height ?? 700
        let panel = VeazyPanel(client: client, height: min(568, max(320, available - 42))) { [weak self] in
            self?.popover.performClose(nil)
        }
        popover.contentViewController = NSHostingController(rootView: panel)
        NSApp.activate()
        popover.show(relativeTo: button.bounds, of: button, preferredEdge: .minY)
        popover.contentViewController?.view.window?.makeKey()
        keyMonitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] event in
            guard event.keyCode == 53, let self, self.popover.isShown else { return event }
            self.popover.performClose(nil)
            return nil
        }
    }

    func popoverDidClose(_ notification: Notification) {
        if let keyMonitor { NSEvent.removeMonitor(keyMonitor); self.keyMonitor = nil }
        // Drop drafts, animation state and views, keeping the single app-level connection.
        popover.contentViewController = nil
    }

    func applicationWillTerminate(_ notification: Notification) {
        observer?.cancel()
        if let keyMonitor { NSEvent.removeMonitor(keyMonitor) }
        client.shutdown()
    }
}

#if DEBUG
// Smoke test in a real desktop session. Capture only our own popover, never the desktop.
extension VeazyApp {
    private func runPanelChecks() {
        Task { @MainActor in
            do {
                guard let folder = ProcessInfo.processInfo.environment["VEAZY_TEST_OUTPUT"] else {
                    throw CocoaError(.fileNoSuchFile)
                }
                let destination = URL(fileURLWithPath: folder, isDirectory: true)
                @MainActor func capture(_ name: String) async throws {
                    try await Task.sleep(for: .milliseconds(520))
                    guard popover.isShown, let view = popover.contentViewController?.view,
                          let bitmap = view.bitmapImageRepForCachingDisplay(in: view.bounds)
                    else { throw CocoaError(.fileReadUnknown) }
                    view.cacheDisplay(in: view.bounds, to: bitmap)
                    try bitmap.representation(using: .png, properties: [:])?.write(
                        to: destination.appendingPathComponent(name + ".png"))
                    print("PASS \(name) \(view.bounds.size)")
                }
                @MainActor func click(_ x: CGFloat, _ y: CGFloat) async throws {
                    guard client.demo, popover.isShown,
                          let view = popover.contentViewController?.view, let window = view.window,
                          view.bounds.height == 568 else { throw CocoaError(.fileReadUnknown) }
                    let point = view.convert(NSPoint(x: x, y: view.isFlipped ? y : view.bounds.height - y), to: nil)
                    for type in [NSEvent.EventType.leftMouseDown, .leftMouseUp] {
                        guard let event = NSEvent.mouseEvent(with: type, location: point, modifierFlags: [],
                            timestamp: ProcessInfo.processInfo.systemUptime, windowNumber: window.windowNumber,
                            context: nil, eventNumber: 1, clickCount: 1, pressure: 1) else {
                            throw CocoaError(.fileReadUnknown)
                        }
                        NSApp.postEvent(event, atStart: false)
                    }
                    try await Task.sleep(for: .milliseconds(210))
                }
                guard client.demo, item.button?.image != nil, item.button?.title.contains("Demo") == true
                else { throw CocoaError(.fileReadCorruptFile) }
                popover.animates = false
                NSApp.appearance = NSAppearance(named: .darkAqua)
                popover.appearance = NSApp.appearance
                togglePanel()
                try await capture("demo")
                try await click(321, 434)
                guard client.snapshot.targetTemperatureC == 185 else { throw CocoaError(.fileReadCorruptFile) }
                try await click(293, 468)
                guard client.snapshot.targetTemperatureC == 186, client.snapshot.heaterMode == 0
                else { throw CocoaError(.fileReadCorruptFile) }
                print("PASS draft and apply")
                try await click(222, 434)
                try await click(293, 468)
                try await click(224, 368)
                try await capture("boost")
                guard let window = popover.contentViewController?.view.window,
                      let escape = NSEvent.keyEvent(with: .keyDown, location: .zero, modifierFlags: [],
                          timestamp: ProcessInfo.processInfo.systemUptime, windowNumber: window.windowNumber,
                          context: nil, characters: "\u{1B}", charactersIgnoringModifiers: "\u{1B}", isARepeat: false,
                          keyCode: 53) else { throw CocoaError(.fileReadUnknown) }
                NSApp.postEvent(escape, atStart: false)
                try await Task.sleep(for: .milliseconds(180))
                guard !popover.isShown, client.demo, client.snapshot.heaterMode == 2, keyMonitor == nil
                else { throw CocoaError(.fileReadUnknown) }
                print("PASS boost and Escape")
                NSApp.appearance = NSAppearance(named: .aqua)
                popover.appearance = NSApp.appearance
                togglePanel()
                try await capture("light")
                try await click(56, 368)
                guard client.snapshot.heaterMode == 0 else { throw CocoaError(.fileReadUnknown) }
                try await click(180, 75)
                try await capture("settings")
                try await click(284, 75)
                try await capture("info")
                try await click(54, 545) // Switch to the idle worker, without scanning.
                try await capture("disconnected")
                guard !client.demo, client.canScan, client.devices.isEmpty, client.errorCode == nil,
                      item.button?.title == "", !client.fresh else { throw CocoaError(.fileReadUnknown) }
                print("PASS label, popover lifecycle, idle helper")
                NSApp.terminate(nil)
            } catch {
                client.shutdown()
                print("FAIL \(error)")
                exit(1)
            }
        }
    }
}
#endif
