import AppKit
import SwiftUI
import QuartzCore
import UniformTypeIdentifiers

struct DeckView: View {
    @ObservedObject var monitor: ClipboardMonitor
    let use: (Card) -> Void
    @AppStorage("sound") private var sound = true
    @AppStorage("paste") private var paste = false
    @State private var hover: UUID?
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
                Text("Clipboard").font(.headline)
                Spacer()
                Text("\(monitor.cards.count) of \(ClipboardMonitor.cap)")
                    .font(.caption.monospacedDigit()).foregroundColor(.secondary)
                Button { monitor.queueing.toggle() } label: { Image(systemName: "list.number") }
                    .buttonStyle(.plain)
                    .foregroundColor(monitor.queueing ? .accentColor : .secondary)
                    .help("Paste queue")
                Menu {
                    Toggle("Delete sound", isOn: $sound)
                    Toggle("Paste after click", isOn: $paste)
                    Button("Clear unpinned") { monitor.clearUnpinned() }
                    Divider()
                    Button("Quit") { NSApp.terminate(nil) }
                } label: { Image(systemName: "gearshape") }
                    .menuStyle(.borderlessButton).menuIndicator(.hidden).fixedSize()
            }
            searchBar
            ScrollView {
                if monitor.cards.isEmpty {
                    Text("Copy something to see it here.").foregroundColor(.secondary).padding(.top, 60)
                }
                LazyVStack(spacing: 2) {
                    ForEach(results) { card in
                        CardView(card: card, hovering: hover == card.id,
                                 togglePin: { monitor.togglePin(card.id) },
                                 delete: { shred(card.id) })
                            .onHover { inside in
                                if inside { hover = card.id } else if hover == card.id { hover = nil }
                            }
                            .onTapGesture { use(card) }
                            .onDrag {
                                dragging = card.id
                                return provider(card)
                            }
                            .contextMenu {
                                Button(card.pinned ? "Unpin" : "Pin") { monitor.togglePin(card.id) }
                                Button("Delete") { shred(card.id) }
                            }
                    }
                }
            }
            deleteZone
            Text("⌘⇧V to open").font(.caption2).foregroundColor(.secondary)
        }
        .padding(12)
        .onAppear { DispatchQueue.main.async { searching = true } }
    }

    @ViewBuilder private var searchBar: some View {
        TextField("Search", text: $query)
            .textFieldStyle(.plain)
            .padding(.horizontal, 12).padding(.vertical, 7)
            .background(Color.primary.opacity(0.08), in: Capsule())
            .focused($searching)
            .onSubmit { if let first = results.first { use(first) } }
        if monitor.queueing {
            Text("Copy items, then ⌃⌥V pastes them in order. \(monitor.queue.count) waiting.")
                .font(.caption).foregroundColor(.accentColor)
        }
    }

    private var results: [Card] {
        if query.isEmpty { return monitor.cards }
        return monitor.cards.filter { card in
            let text = card.kind == .secret || card.kind == .image
                ? card.preview : String(decoding: card.data, as: UTF8.self)
            return text.localizedCaseInsensitiveContains(query)
        }
    }

    private var deleteZone: some View {
        ZStack {
            Capsule()
                .fill(armed ? Color.red.opacity(0.35) : Color.primary.opacity(0.07))
            Label(armed ? "Release to delete" : "Drag here to delete", systemImage: "trash")
                .font(.caption).foregroundColor(armed ? .primary : .secondary)
            ShredEffect(trigger: shreds).allowsHitTesting(false)
        }
        .frame(height: 40)
        .contentShape(Capsule())
        .onDrop(of: [.utf8PlainText, .plainText, .image, .fileURL], isTargeted: $armed) { _ in
            guard let id = dragging else { return false }
            dragging = nil
            DispatchQueue.main.async { shred(id) }
            return true
        }
    }

    private func provider(_ card: Card) -> NSItemProvider {
        if card.kind == .image {
            return card.file.flatMap { NSItemProvider(contentsOf: $0) } ?? NSItemProvider()
        }
        return NSItemProvider(object: String(decoding: card.data, as: UTF8.self) as NSString)
    }

    private func shred(_ id: UUID) {
        monitor.shred(id)
        shreds += 1
        if sound { NSSound(named: "Pop")?.play() }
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
