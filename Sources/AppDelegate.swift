import AppKit
import SwiftUI
import Carbon.HIToolbox

@main struct Main {
    @MainActor static func main() {
        let app = NSApplication.shared, delegate = AppDelegate()
        app.delegate = delegate
        app.setActivationPolicy(.accessory)
        withExtendedLifetime(delegate) { app.run() }
    }
}

final class KeyPanel: NSPanel { override var canBecomeKey: Bool { true } }

final class AppDelegate: NSObject, NSApplicationDelegate {
    private let monitor = ClipboardMonitor()
    private var item: NSStatusItem!
    private var panel: NSPanel?
    private var eventMonitors: [Any] = []
    private var hotKey: EventHotKeyRef?
    private var queueKey: EventHotKeyRef?

    func applicationDidFinishLaunching(_ n: Notification) {
        item = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        item.button?.image = NSImage(systemSymbolName: "doc.on.clipboard", accessibilityDescription: "Clipboard")
        item.button?.target = self
        item.button?.action = #selector(toggle)
        registerHotKey()
    }
    func applicationWillTerminate(_ n: Notification) { monitor.wipeAll() }

    @objc func toggle() { panel == nil ? show() : hide() }

    private func show() {
        guard let button = item.button, let window = button.window else { return }
        let p = KeyPanel(contentRect: NSRect(x: 0, y: 0, width: 310, height: 460),
                         styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        p.level = .popUpMenu
        p.isOpaque = false
        p.backgroundColor = .clear
        p.hasShadow = true
        p.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
        let root = DeckView(monitor: monitor) { [weak self] in self?.use($0) }
            .frame(width: 310, height: 460)
        let host = NSHostingView(rootView: root)
        host.frame = NSRect(x: 0, y: 0, width: 310, height: 460)
        host.sizingOptions = []
        p.contentView = backdrop(host)

        let anchor = window.convertToScreen(button.convert(button.bounds, to: nil))
        let area = window.screen?.visibleFrame ?? anchor
        let x = min(max(anchor.midX - 155, area.minX + 8), area.maxX - 318)
        p.setFrameTopLeftPoint(NSPoint(x: x, y: anchor.minY - 4))
        p.makeKeyAndOrderFront(nil)
        panel = p

        eventMonitors = [
            NSEvent.addGlobalMonitorForEvents(matching: [.leftMouseDown, .rightMouseDown]) { [weak self] _ in self?.hide() },
            NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] e in
                guard e.keyCode == UInt16(kVK_Escape) else { return e }
                self?.hide()
                return nil
            }
        ].compactMap { $0 }
    }

    /// Liquid Glass on macOS 26, the standard blur on anything older.
    private func backdrop(_ content: NSView) -> NSView {
        #if compiler(>=6.2)
        if #available(macOS 26.0, *) {
            let glass = NSGlassEffectView(frame: content.frame)
            glass.cornerRadius = 22
            glass.contentView = content
            return glass
        }
        #endif
        let blur = NSVisualEffectView(frame: content.frame)
        blur.material = .popover
        blur.state = .active
        blur.wantsLayer = true
        blur.layer?.cornerRadius = 16
        blur.layer?.masksToBounds = true
        blur.addSubview(content)
        return blur
    }

    private func hide() {
        eventMonitors.forEach { NSEvent.removeMonitor($0) }
        eventMonitors = []
        panel?.orderOut(nil)
        panel = nil
    }

    private func use(_ card: Card) {
        monitor.copy(card)
        hide()
        if UserDefaults.standard.bool(forKey: "paste") { pressPaste() }
    }

    private func pasteNext() {
        guard let card = monitor.nextQueued() else { return }
        monitor.copy(card)
        pressPaste()
        if monitor.queue.isEmpty { monitor.queueing = false }
    }

    private func pressPaste() {
        guard AXIsProcessTrustedWithOptions(["AXTrustedCheckOptionPrompt": true] as CFDictionary) else { return }
        // The panel never activates this app, so the previous app still has focus.
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.2) {
            let source = CGEventSource(stateID: .combinedSessionState)
            for down in [true, false] {
                let e = CGEvent(keyboardEventSource: source, virtualKey: CGKeyCode(kVK_ANSI_V), keyDown: down)
                e?.flags = .maskCommand
                e?.post(tap: .cghidEventTap)
            }
        }
    }

    private func registerHotKey() {
        var spec = EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyPressed))
        InstallEventHandler(GetApplicationEventTarget(), { _, event, data in
            var key = EventHotKeyID()
            GetEventParameter(event, EventParamName(kEventParamDirectObject), EventParamType(typeEventHotKeyID),
                              nil, MemoryLayout<EventHotKeyID>.size, nil, &key)
            let me = Unmanaged<AppDelegate>.fromOpaque(data!).takeUnretainedValue()
            let number = key.id
            DispatchQueue.main.async {
                if number == 2 { me.pasteNext() } else { me.toggle() }
            }
            return noErr
        }, 1, &spec, Unmanaged.passUnretained(self).toOpaque(), nil)
        RegisterEventHotKey(UInt32(kVK_ANSI_V), UInt32(controlKey | optionKey),
            EventHotKeyID(signature: 0x424E5459, id: 2), GetApplicationEventTarget(), 0, &queueKey)
        let status = RegisterEventHotKey(UInt32(kVK_ANSI_V), UInt32(cmdKey | shiftKey),
            EventHotKeyID(signature: 0x424E5459, id: 1), GetApplicationEventTarget(), 0, &hotKey)
        if status != noErr { NSLog("Could not register ⌘⇧V (%d)", status) }
    }
}
