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
                    Toggle("Delete sound", isOn: $sound)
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
                LazyVStack(spacing: -64) {
                    ForEach(shown) { card in
                        CardView(card: card, hovering: hover == card.id,
                                 togglePin: { monitor.togglePin(card.id) },
                                 delete: { monitor.remove([card.id]); feedback() },
                                 slot: (shown.count - 1 - (shown.firstIndex { $0.id == card.id } ?? 0)) % 3)
                            .offset(y: hover == card.id && !still ? -4 : 0)
                            .padding(.bottom, hover == card.id ? 70 : 0)
                            .onHover { inside in
                                // Cards sliding under a still pointer mustn't steal the keyboard's choice.
                                if NSEvent.mouseLocation == restingMouse { return }
                                if inside { hover = card.id } else if hover == card.id { hover = nil }
                            }
                            .onTapGesture { use(card) }
                            .onDrag {
                                dragging = card.id
                                return provider(card)
                            }
                            .contextMenu {
                                Button(card.pinned ? "Unpin" : "Pin") { monitor.togglePin(card.id) }
                                Button("Delete") { monitor.remove([card.id]); feedback() }
                            }
                    }
                }
                .padding(.horizontal, 1)
                .padding(.top, 6)
                .animation(still ? nil : .spring(response: 0.28, dampingFraction: 0.72), value: hover)
            }
            .onReceive(NotificationCenter.default.publisher(for: .rookMove)) { note in
                if let step = note.object as? Int { move(step, scroll) }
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
            }
        }
        .background(Theme.desk)
        .clipShape(RoundedRectangle(cornerRadius: Theme.panelRadius, style: .continuous))
        .onAppear { DispatchQueue.main.async { searching = true } }
    }

    @ViewBuilder private var searchBar: some View {
        TextField("Search", text: $query)
            .textFieldStyle(.plain)
            .padding(.horizontal, 12).padding(.vertical, 8)
            .background(Color.primary.opacity(0.07), in: RoundedRectangle(cornerRadius: Theme.radius, style: .continuous))
            .focused($searching)
            .onSubmit { if let card = visible.first(where: { $0.id == hover }) ?? visible.first { use(card) } }
            .onChange(of: query) { _ in hover = nil }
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
        hover = ids[next]
        withAnimation(still ? nil : .easeOut(duration: 0.15)) { scroll.scrollTo(ids[next]) }
    }

    private var results: [Card] {
        if query.isEmpty { return monitor.cards }
        return monitor.cards.filter { card in
            let text = card.kind == .secret || card.kind == .image || card.kind == .file
                ? card.preview : String(decoding: card.data, as: UTF8.self)
            return text.localizedCaseInsensitiveContains(query)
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
            return card.file.flatMap { NSItemProvider(contentsOf: $0) } ?? NSItemProvider()
        }
        if card.kind == .file {
            // SwiftUI drags one item, so this is the first file.
            let first = String(decoding: card.data, as: UTF8.self).split(separator: "\n").first
            return first.flatMap { URL(string: String($0)) }.flatMap { NSItemProvider(contentsOf: $0) } ?? NSItemProvider()
        }
        return NSItemProvider(object: String(decoding: card.data, as: UTF8.self) as NSString)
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
