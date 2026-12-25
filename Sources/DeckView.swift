import AppKit
import SwiftUI
import QuartzCore
import UniformTypeIdentifiers
import ServiceManagement

struct DeckView: View {
    @ObservedObject var monitor: ClipboardMonitor
    let use: (Card) -> Void
    @ObservedObject private var shortcuts = Shortcuts.shared
    @State private var editing = false
    @Environment(\.accessibilityReduceMotion) private var still
    @State private var atLogin = SMAppService.mainApp.status == .enabled
    @AppStorage("sound") private var sound = true
    @AppStorage("paste") private var paste = false
    @State private var hover: UUID?
    @State private var restingMouse: NSPoint?
    @State private var shreds = 0
    @State private var armed = false
    @State private var dragging: UUID?
    @State private var query = ""
    @FocusState private var searching: Bool

    /// True while the selected card was picked with the arrow keys.
    static var keyboard = false
    @State private var lastTick = Date.distantPast

    // Explicit: private state would otherwise make the memberwise init private.
    init(monitor: ClipboardMonitor, use: @escaping (Card) -> Void) {
        self.monitor = monitor
        self.use = use
    }

    var body: some View {
        VStack(spacing: 10) {
            HStack {
                Text("Rook").font(.system(size: 18, weight: .semibold))
                if let version = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String {
                    Text("v\(version)").font(.caption.monospacedDigit()).foregroundColor(.secondary)
                }
                Spacer()
                Text("\(monitor.cards.count) of \(ClipboardMonitor.cap)")
                    .font(.caption.monospacedDigit()).foregroundColor(.secondary)
                Button { monitor.queueing.toggle() } label: { Image(systemName: "list.number") }
                    .buttonStyle(.plain)
                    .foregroundColor(monitor.queueing ? Theme.accent : .secondary)
                    .help("Paste queue")
                Menu {
                    Toggle("Open at login", isOn: Binding(get: { atLogin }, set: { on in
                        do {
                            if on { try SMAppService.mainApp.register() }
                            else { try SMAppService.mainApp.unregister() }
                        } catch { NSLog("Open at login: %@", error.localizedDescription) }
                        atLogin = SMAppService.mainApp.status == .enabled
                    }))
                    Toggle("Sounds", isOn: $sound)
                    Toggle("Paste after click", isOn: $paste)
                    Button(editing ? "Hide shortcuts" : "Change shortcuts…") {
                        editing.toggle()
                        shortcuts.recording = nil
                    }
                    Button("Clear unpinned") { monitor.clearUnpinned() }
                    Divider()
                    Button("Quit") { NSApp.terminate(nil) }
                } label: { Image(systemName: "gearshape") }
                    .menuStyle(.borderlessButton).menuIndicator(.hidden).fixedSize()
            }
            if editing {
                VStack(spacing: 8) {
                    ForEach(0..<2, id: \.self) { i in
                        HStack {
                            Text(i == 0 ? "Open Rook" : "Paste next")
                            Spacer()
                            Button(shortcuts.recording == i ? "Press keys…" : shortcuts.keys[i].label) {
                                shortcuts.recording = i
                            }
                            .buttonStyle(.plain)
                            .padding(.horizontal, 10).padding(.vertical, 5)
                            .background(Color.primary.opacity(0.07),
                                        in: RoundedRectangle(cornerRadius: 4, style: .continuous))
                        }
                    }
                    if let message = shortcuts.message {
                        Text(message).font(.caption).foregroundColor(Theme.accent)
                    }
                }
                .padding(6).padding(.leading, 6)
                .background(Theme.card, in: RoundedRectangle(cornerRadius: Theme.radius, style: .continuous))
            }
            searchBar
            ScrollViewReader { scroll in
            ScrollView {
                if monitor.cards.isEmpty {
                    Text("Copy something to see it here.").foregroundColor(.secondary).padding(.top, 60)
                }
                // Cards overlap like files in a drawer; hovering one opens a gap below it.
                let shown = visible
                // Worked out once, not once per card.
                let slots: [UUID: Int] = Dictionary(uniqueKeysWithValues:
                    shown.enumerated().map { ($0.element.id, (shown.count - 1 - $0.offset) % 3) })
                let recent = shown.contains(where: \.pinned) ? shown.first(where: { !$0.pinned })?.id : nil
                let lastPinned = shown.last(where: \.pinned)?.id
                LazyVStack(spacing: -64) {
                    ForEach(shown) { card in
                        VStack(spacing: 10) {
                        if card.id == recent {
                            HStack(spacing: 8) {
                                Text("Recent").font(.caption).foregroundColor(.secondary)
                                Rectangle().fill(Color.primary.opacity(0.15)).frame(height: 1)
                            }
                        }
                        CardView(card: card, hovering: hover == card.id,
                                 togglePin: { pin(card) },
                                 delete: { monitor.remove([card.id]); feedback() },
                                 slot: slots[card.id] ?? 0)
                            .equatable() // Only the cards that changed are redrawn.
                            .offset(y: hover == card.id && !still ? -4 : 0)
                            // The last pinned card stays fully out, leaving room for the divider.
                            .padding(.bottom, hover == card.id || card.id == lastPinned ? 70 : 0)
                            .onHover { inside in
                                // Cards sliding under a still pointer mustn't steal the keyboard's choice.
                                if NSEvent.mouseLocation == restingMouse { return }
                                Self.keyboard = false
                                if inside { hover = card.id } else if hover == card.id { hover = nil }
                            }
                            .onTapGesture { pick(card) }
                            .onDrag {
                                dragging = card.id
                                return provider(card)
                            }
                            .contextMenu {
                                Button(card.pinned ? "Unpin" : "Pin") { pin(card) }
                                Button("Delete") { monitor.remove([card.id]); feedback() }
                            }
                        }
                        .transition(.scale(scale: 0.92).combined(with: .opacity))
                    }
                }
                .padding(.horizontal, 1)
                .animation(still ? nil : .spring(response: 0.35, dampingFraction: 0.8), value: shown.map(\.id))
                .padding(.top, 6)
                .animation(still || Self.keyboard ? nil : .easeOut(duration: 0.14), value: hover)
            }
            .onReceive(NotificationCenter.default.publisher(for: .rookMove)) { note in
                if let step = note.object as? Int { move(step, scroll) }
            }
            .onReceive(NotificationCenter.default.publisher(for: .rookKey)) { note in
                if let key = note.object as? String { act(key, scroll) }
            }
            }
            deleteZone
            Text("\(shortcuts.keys[0].label) to open").font(.caption2).foregroundColor(.secondary)
        }
        .padding(Theme.gap)
        .overlay(alignment: .bottom) {
            if !monitor.doomed.isEmpty {
                HStack(spacing: 14) {
                    Text(monitor.doomed.count == 1 ? "Card deleted" : "\(monitor.doomed.count) cards deleted")
                    Button("Undo") { monitor.undo() }.buttonStyle(.plain).fontWeight(.bold)
                        .keyboardShortcut("z")
                }
                .font(.system(size: 12))
                .foregroundColor(Theme.desk)
                .padding(.horizontal, 16).padding(.vertical, 9)
                .background(Color.primary, in: RoundedRectangle(cornerRadius: Theme.radius, style: .continuous))
                .padding(.bottom, 74)
                .transition(.move(edge: .bottom).combined(with: .opacity))
            }
        }
        .animation(still ? nil : .spring(response: 0.3, dampingFraction: 0.8), value: monitor.doomed)
        .animation(still ? nil : .easeInOut(duration: 0.2), value: editing)
        .animation(still ? nil : .easeInOut(duration: 0.2), value: monitor.queueing)
        .onChange(of: hover) { id in
            guard id != nil, Date().timeIntervalSince(lastTick) > 0.09 else { return }
            lastTick = Date() // A held arrow key shouldn’t queue up sounds.
            play("Tink", volume: 0.15)
            NSHapticFeedbackManager.defaultPerformer.perform(.alignment, performanceTime: .now)
        }
        .background(Theme.desk)
        .clipShape(RoundedRectangle(cornerRadius: Theme.panelRadius, style: .continuous))
        .onAppear {
            Self.keyboard = false
            DispatchQueue.main.async { searching = true }
        }
    }

    @ViewBuilder private var searchBar: some View {
        TextField("Search", text: $query)
            .textFieldStyle(.plain)
            .padding(.horizontal, 12).padding(.vertical, 8)
            .background(Color.primary.opacity(0.07), in: RoundedRectangle(cornerRadius: Theme.radius, style: .continuous))
            .focused($searching)
            .onSubmit { if let card = visible.first(where: { $0.id == hover }) ?? visible.first { pick(card) } }
            .onChange(of: query) { _ in
                Self.keyboard = false
                hover = nil
            }
        if monitor.queueing {
            Text("Copy items, then \(shortcuts.keys[1].label) pastes them in order. \(monitor.queue.count) waiting.")
                .font(.caption).foregroundColor(Theme.accent)
        }
    }

    private var visible: [Card] { results.filter { !monitor.doomed.contains($0.id) } }

    /// Arrow keys pull out the next card and scroll it into view.
    private func move(_ step: Int, _ scroll: ScrollViewProxy) {
        let ids = visible.map(\.id)
        guard !ids.isEmpty else { return }
        let next = hover.flatMap { ids.firstIndex(of: $0) }.map { min(max($0 + step, 0), ids.count - 1) } ?? 0
        restingMouse = NSEvent.mouseLocation
        Self.keyboard = true
        hover = ids[next]
        scroll.scrollTo(ids[next]) // No animation, so it keeps up with key repeat.
    }

    /// P pins, and Delete removes, the card picked with the arrows.
    private func act(_ key: String, _ scroll: ScrollViewProxy) {
        let shown = visible
        guard let i = shown.firstIndex(where: { $0.id == hover }) else { return }
        let id = shown[i].id
        if key == "p" {
            pin(shown[i])
            DispatchQueue.main.async { scroll.scrollTo(id) }
        } else {
            // Select the neighbour, so Delete can be pressed again.
            hover = i + 1 < shown.count ? shown[i + 1].id : i > 0 ? shown[i - 1].id : nil
            monitor.remove([id])
            feedback()
        }
    }

    private var results: [Card] {
        if query.isEmpty { return monitor.cards }
        return monitor.cards.filter { card in
            let text = card.kind == .secret || card.kind == .image || card.kind == .file
                ? card.preview : String(decoding: card.data, as: UTF8.self)
            return text.localizedCaseInsensitiveContains(query)
                || card.source?.name.localizedCaseInsensitiveContains(query) == true
        }
    }

    private var deleteZone: some View {
        ZStack {
            RoundedRectangle(cornerRadius: Theme.radius, style: .continuous)
                .fill(armed ? Color.red.opacity(0.35) : Color.primary.opacity(0.07))
            Label(armed ? "Release to delete" : "Drag here to delete", systemImage: "trash")
                .font(.caption).foregroundColor(armed ? .primary : .secondary)
            ShredEffect(trigger: shreds).allowsHitTesting(false)
        }
        .frame(height: 40)
        .contentShape(Rectangle())
        .onDrop(of: [.utf8PlainText, .plainText, .image, .fileURL], isTargeted: $armed) { _ in
            guard let id = dragging else { return false }
            dragging = nil
            DispatchQueue.main.async { monitor.remove([id]); feedback() }
            return true
        }
    }

    private func provider(_ card: Card) -> NSItemProvider {
        if card.kind == .image {
            let data = card.data // The file on disk is encrypted.
            let item = NSItemProvider()
            item.registerDataRepresentation(forTypeIdentifier: (card.imageType ?? .png).rawValue, visibility: .all) { done in
                done(data, nil)
                return nil
            }
            item.suggestedName = "Rook image"
            return item
        }
        if card.kind == .file {
            // SwiftUI drags one item, so this is the first file.
            let first = String(decoding: card.data, as: UTF8.self).split(separator: "\n").first
            return first.flatMap { URL(string: String($0)) }.flatMap { NSItemProvider(contentsOf: $0) } ?? NSItemProvider()
        }
        return NSItemProvider(object: String(decoding: card.data, as: UTF8.self) as NSString)
    }

    private func play(_ name: String, volume: Float) {
        if sound { Sounds.play(name, volume: volume) }
    }

    private func pin(_ card: Card) {
        play("Bottle", volume: card.pinned ? 0.25 : 0.6)
        monitor.togglePin(card.id)
    }

    private func pick(_ card: Card) {
        play("Morse", volume: 0.3)
        use(card)
    }

    private func feedback() {
        shreds += 1
        // afplay can go past full volume, which NSSound can't.
        if sound {
            _ = try? Process.run(URL(fileURLWithPath: "/usr/bin/afplay"),
                                 arguments: ["-v", "1.6", "/System/Library/Sounds/Pop.aiff"])
        }
    }
}

/// A few loaded copies of each sound take turns, so none has to be stopped to play again.
enum Sounds {
    private static var pools: [String: [NSSound]] = [:]
    private static var turn = 0
    /// Starting a sound can stall, so it never happens on the main thread.
    private static let queue = DispatchQueue(label: "rook.sounds")

    static func play(_ name: String, volume: Float) {
        queue.async { start(name, volume: volume) }
    }

    private static func start(_ name: String, volume: Float) {
        if pools[name] == nil, let original = NSSound(named: name) {
            pools[name] = (0..<6).compactMap { _ in original.copy() as? NSSound }
        }
        guard let pool = pools[name], !pool.isEmpty else { return }
        turn += 1
        let effect = pool[turn % pool.count]
        effect.volume = volume
        effect.play() // Does nothing if every copy is busy, which beats stalling.
    }
}

/// Core Animation paper strips falling out of the slot.
struct ShredEffect: NSViewRepresentable {
    let trigger: Int
    final class Coordinator { var last = 0 }
    func makeCoordinator() -> Coordinator { Coordinator() }
    func makeNSView(context: Context) -> NSView {
        let view = NSView()
        view.wantsLayer = true
        context.coordinator.last = trigger
        return view
    }
    func updateNSView(_ view: NSView, context: Context) {
        guard trigger != context.coordinator.last, let root = view.layer else { return }
        context.coordinator.last = trigger
        for i in 0..<14 {
            let strip = CALayer()
            strip.backgroundColor = NSColor.systemGray.cgColor
            strip.frame = CGRect(x: 30 + CGFloat(i) * (view.bounds.width - 60) / 14,
                                 y: view.bounds.height - 34, width: 8, height: 26)
            strip.opacity = 0
            let fall = CABasicAnimation(keyPath: "position.y")
            fall.toValue = CGFloat.random(in: -4...10)
            let spin = CABasicAnimation(keyPath: "transform.rotation.z")
            spin.toValue = Double.random(in: -1.5...1.5)
            let fade = CABasicAnimation(keyPath: "opacity")
            fade.fromValue = 1
            fade.toValue = 0
            let group = CAAnimationGroup()
            group.animations = [fall, spin, fade]
            group.duration = 0.55
            root.addSublayer(strip)
            strip.add(group, forKey: nil)
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.6) { strip.removeFromSuperlayer() }
        }
    }
}
