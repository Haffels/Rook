import AppKit
import Carbon.HIToolbox

/// The two global shortcuts: 0 opens the panel, 1 pastes the next queued item.
final class Shortcuts: ObservableObject {
    static let shared = Shortcuts()

    struct Key: Codable { let code: UInt32; let mods: UInt32; let label: String }

    @Published private(set) var keys = [
        Key(code: UInt32(kVK_ANSI_V), mods: UInt32(controlKey | shiftKey), label: "⌃⇧V"),
        Key(code: UInt32(kVK_ANSI_V), mods: UInt32(controlKey | optionKey), label: "⌃⌥V"),
    ]
    /// Which shortcut is waiting for new keys. The hot keys are off meanwhile.
    @Published var recording: Int? {
        didSet { if recording == nil { register() } else { message = nil; unregister() } }
    }
    @Published private(set) var message: String?
    private var refs: [EventHotKeyRef] = []

    private init() {
        if let data = UserDefaults.standard.data(forKey: "shortcuts"),
           let saved = try? JSONDecoder().decode([Key].self, from: data), saved.count == 2 { keys = saved }
    }

    func register() {
        unregister()
        for (i, key) in keys.enumerated() {
            var ref: EventHotKeyRef?
            let status = RegisterEventHotKey(key.code, key.mods,
                EventHotKeyID(signature: 0x424E5459, id: UInt32(i + 1)), GetApplicationEventTarget(), 0, &ref)
            if status == noErr, let ref { refs.append(ref) }
            else { message = "\(key.label) is unavailable. Pick another." }
        }
    }

    private func unregister() {
        refs.forEach { UnregisterEventHotKey($0) }
        refs = []
    }

    func record(_ e: NSEvent) {
        guard let i = recording else { return }
        if e.keyCode == UInt16(kVK_Escape) { recording = nil; return }
        let flags = e.modifierFlags
        var mods = 0
        var label = ""
        if flags.contains(.control) { mods |= controlKey; label += "⌃" }
        if flags.contains(.option) { mods |= optionKey; label += "⌥" }
        if flags.contains(.shift) { mods |= shiftKey; label += "⇧" }
        if flags.contains(.command) { mods |= cmdKey; label += "⌘" }
        guard mods & (cmdKey | controlKey | optionKey) != 0 else {
            message = "Include ⌘, ⌃ or ⌥."
            return
        }
        let names: [UInt16: String] = [36: "Return", 48: "Tab", 49: "Space", 51: "Delete",
            123: "←", 124: "→", 125: "↓", 126: "↑", 122: "F1", 120: "F2", 99: "F3", 118: "F4",
            96: "F5", 97: "F6", 98: "F7", 100: "F8", 101: "F9", 109: "F10", 103: "F11", 111: "F12"]
        label += names[e.keyCode] ?? e.characters(byApplyingModifiers: [])?.uppercased() ?? "?"
        // Plain ⌘V is what the app presses to paste, so it can't be taken.
        if Int(e.keyCode) == kVK_ANSI_V && mods == cmdKey {
            message = "⌘V is needed for pasting."
            return
        }
        if keys[1 - i].code == UInt32(e.keyCode) && keys[1 - i].mods == UInt32(mods) {
            message = "Already used by the other shortcut."
            return
        }
        keys[i] = Key(code: UInt32(e.keyCode), mods: UInt32(mods), label: label)
        UserDefaults.standard.set(try? JSONEncoder().encode(keys), forKey: "shortcuts")
        recording = nil
    }
}
