import AppKit
import SwiftUI
import Carbon.HIToolbox
import QuartzCore

@main struct Main {
    @MainActor static func main() {
        let app = NSApplication.shared, delegate = AppDelegate()
        app.delegate = delegate
        app.setActivationPolicy(.accessory)
        withExtendedLifetime(delegate) { app.run() }
    }
}

extension Notification.Name { static let rookMove = Notification.Name("rookMove")
    static let rookKey = Notification.Name("rookKey") }

final class KeyPanel: NSPanel { override var canBecomeKey: Bool { true } }

final class AppDelegate: NSObject, NSApplicationDelegate {
    private let monitor = ClipboardMonitor()
    private var item: NSStatusItem!
    private var panel: NSPanel?
    private var eventMonitors: [Any] = []
    private var iconX: CGFloat = 0

    func applicationDidFinishLaunching(_ n: Notification) {
        item = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        item.button?.image = rookIcon()
        item.button?.target = self
        item.button?.action = #selector(toggle)
        registerHotKey()
    }
    func applicationWillTerminate(_ n: Notification) {
        monitor.commit()
        monitor.wipeAll()
    }

    /// A template image, so macOS tints it for light and dark menu bars.
    private func rookIcon() -> NSImage {
        let image = NSImage(size: NSSize(width: 18, height: 18), flipped: true) { _ in
            NSColor.black.setFill()
            for x in [4.0, 7.75, 11.5] { NSRect(x: x, y: 2, width: 2.5, height: 3).fill() }
            NSRect(x: 4, y: 4.5, width: 10, height: 2.5).fill()
            let body = NSBezierPath()
            body.move(to: NSPoint(x: 5.75, y: 7))
            body.line(to: NSPoint(x: 12.25, y: 7))
            body.line(to: NSPoint(x: 13, y: 13.5))
            body.line(to: NSPoint(x: 5, y: 13.5))
            body.close()
            body.fill()
            NSBezierPath(roundedRect: NSRect(x: 3.5, y: 13.5, width: 11, height: 2.5), xRadius: 0.75, yRadius: 0.75).fill()
            return true
        }
        image.isTemplate = true
        image.accessibilityDescription = "Rook"
        return image
    }

    @objc func toggle() { panel == nil ? show() : hide() }

    private func show() {
        guard let button = item.button, let window = button.window else { return }
        let p = KeyPanel(contentRect: NSRect(x: 0, y: 0, width: 310, height: 460),
                         styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        p.level = .popUpMenu
        p.isOpaque = false
        p.backgroundColor = .clear
        p.hasShadow = false // Added once the panel has finished growing.
        p.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
        let root = DeckView(monitor: monitor) { [weak self] in self?.use($0) }
            .frame(width: 310, height: 460)
        let host = NSHostingView(rootView: root)
        host.frame = NSRect(x: 0, y: 0, width: 310, height: 460)
        host.sizingOptions = []
        host.wantsLayer = true
        let container = NSView(frame: host.frame)
        container.wantsLayer = true
        container.addSubview(host)
        p.contentView = container

        let anchor = window.convertToScreen(button.convert(button.bounds, to: nil))
        let area = window.screen?.visibleFrame ?? anchor
        let x = min(max(anchor.midX - 155, area.minX + 8), area.maxX - 318)
        p.setFrameTopLeftPoint(NSPoint(x: x, y: anchor.minY - 4))
        iconX = anchor.midX - p.frame.minX
        p.makeKeyAndOrderFront(nil)
        panel = p
        animate(p, opening: true) { [weak self] in
            guard self?.panel === p else { return }
            p.hasShadow = true
            p.invalidateShadow()
        }

        eventMonitors = [
            NSEvent.addGlobalMonitorForEvents(matching: [.leftMouseDown, .rightMouseDown]) { [weak self] _ in self?.hide() },
            NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] e in
                if Shortcuts.shared.recording != nil {
                    Shortcuts.shared.record(e)
                    return nil
                }
                let arrow = [UInt16(kVK_UpArrow): -1, UInt16(kVK_DownArrow): 1][e.keyCode]
                if let arrow, e.modifierFlags.intersection([.command, .option, .control, .shift]).isEmpty {
                    NotificationCenter.default.post(name: .rookMove, object: arrow)
                    return nil
                }
                if DeckView.keyboard, e.modifierFlags.intersection([.command, .option, .control]).isEmpty {
                    let key = e.keyCode == UInt16(kVK_Delete) ? "delete" : e.charactersIgnoringModifiers?.lowercased()
                    if key == "p" || key == "delete" {
                        // No repeats: only the last delete can be undone.
                        if !e.isARepeat { NotificationCenter.default.post(name: .rookKey, object: key) }
                        return nil
                    }
                }
                guard e.keyCode == UInt16(kVK_Escape) else { return e }
                self?.hide()
                return nil
            }
        ].compactMap { $0 }
    }

    private func hide() {
        Shortcuts.shared.recording = nil
        eventMonitors.forEach { NSEvent.removeMonitor($0) }
        eventMonitors = []
        if let closing = panel {
            closing.ignoresMouseEvents = true
            closing.hasShadow = false
            // Short enough to be gone before an automatic paste is sent.
            animate(closing, opening: false) { closing.orderOut(nil) }
        }
        panel = nil
    }

    /// Grows the panel out of the menu bar icon, or shrinks it back into it.
    private func animate(_ p: NSPanel, opening: Bool, done: @escaping () -> Void) {
        guard let view = p.contentView?.subviews.first, let layer = view.layer else { return done() }
        var small = CATransform3DIdentity // Reduce Motion leaves just the fade.
        if !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion {
            let s: CGFloat = 0.08
            let x = iconX - layer.anchorPoint.x * view.bounds.width
            let y = (1 - layer.anchorPoint.y) * view.bounds.height
            small = CATransform3DScale(CATransform3DMakeTranslation((1 - s) * x, (1 - s) * y, 0), s, s, 1)
        }
        // Closing starts from the current size, in case it is still opening.
        let from = opening ? small : layer.presentation()?.transform ?? CATransform3DIdentity
        let grow = CABasicAnimation(keyPath: "transform")
        grow.fromValue = NSValue(caTransform3D: from)
        grow.toValue = NSValue(caTransform3D: opening ? CATransform3DIdentity : small)
        let fade = CABasicAnimation(keyPath: "opacity")
        fade.fromValue = opening ? 0 : 1
        fade.toValue = opening ? 1 : 0
        let group = CAAnimationGroup()
        group.animations = [grow, fade]
        group.duration = opening ? 0.25 : 0.16
        group.timingFunction = opening
            ? CAMediaTimingFunction(controlPoints: 0.2, 0.9, 0.3, 1)
            : CAMediaTimingFunction(name: .easeIn)
        // Hold the last frame so a closing panel doesn't flash back.
        group.fillMode = .forwards
        group.isRemovedOnCompletion = opening
        CATransaction.begin()
        CATransaction.setCompletionBlock(done)
        layer.add(group, forKey: "grow")
        CATransaction.commit()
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
        Shortcuts.shared.register()
    }
}
