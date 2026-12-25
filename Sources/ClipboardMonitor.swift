import AppKit
import Combine
import CryptoKit
import ImageIO

enum Kind { case text, code, color, url, image, secret, file }

/// Bytes we own, so they can really be overwritten.
final class Secret {
    private let buffer: UnsafeMutableRawBufferPointer
    init(_ d: Data) {
        buffer = .allocate(byteCount: d.count, alignment: 1)
        buffer.copyBytes(from: d)
    }
    var data: Data { Data(buffer) }
    func wipe() { if let p = buffer.baseAddress { _ = memset_s(p, buffer.count, 0, buffer.count) } }
    deinit { wipe(); buffer.deallocate() }
}

/// The app that was in front when something was copied.
struct Source {
    let name: String
    let icon: NSImage?
}

struct Card: Identifiable {
    let id = UUID()
    let digest: Data
    let kind: Kind
    let preview: String
    var thumb: NSImage?
    var secret: Secret?
    var file: URL?
    var imageType: NSPasteboard.PasteboardType?
    /// Rich text and HTML versions, so formatting survives.
    var formats: [NSPasteboard.PasteboardType: Data] = [:]
    var source: Source?
    var pinned = false
    var expires: Date?
    var data: Data { secret?.data ?? file.flatMap(Vault.openTemp) ?? Data() }
}

final class ClipboardMonitor: ObservableObject {
    static let cap = 128
    @Published private(set) var cards: [Card] = []
    @Published var queueing = false { didSet { queue = [] } }
    @Published private(set) var queue: [UUID] = []
    @Published private(set) var doomed: Set<UUID> = []
    private var doom: DispatchWorkItem?
    private var locked = false
    private var source: Source? // Set just before each new copy is added.
    private let board = NSPasteboard.general
    private var lastCount = NSPasteboard.general.changeCount
    private var timer: Timer?
    private let dir = FileManager.default.temporaryDirectory.appendingPathComponent("Rook")

    init() {
        try? FileManager.default.removeItem(at: dir)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true,
                                                 attributes: [.posixPermissions: 0o700])
        let t = Timer(timeInterval: 0.25, repeats: true) { [weak self] _ in self?.poll() }
        t.tolerance = 0.05 // lets macOS coalesce wakeups
        RunLoop.main.add(t, forMode: .common)
        timer = t
        loadPins()
    }

    private func loadPins() {
        guard let pins = Vault.load() else { locked = true; return }
        for (list, files) in [(pins.files, true), (pins.text, false)] {
            for s in list.reversed() {
                add(Data(s.utf8), imageType: nil, files: files)
                if let i = cards.firstIndex(where: { !$0.pinned }) {
                    var card = cards.remove(at: i)
                    card.pinned = true
                    insert(card)
                }
            }
        }
        savePins() // Encrypts pins saved by older versions.
    }

    private func poll() {
        let now = Date()
        cards.filter { !$0.pinned && ($0.expires ?? .distantFuture) < now }.forEach { shred($0.id) }
        guard board.changeCount != lastCount else { return }
        lastCount = board.changeCount
        // Respect password managers.
        let skip = ["org.nspasteboard.ConcealedType", "org.nspasteboard.TransientType"]
        if board.types?.contains(where: { skip.contains($0.rawValue) }) == true { return }
        // The panel never activates Rook, so this is the app being copied from.
        source = NSWorkspace.shared.frontmostApplication.flatMap { app in
            app.localizedName.map { Source(name: $0, icon: app.icon) }
        }
        // Files first: Finder also puts their names on the clipboard as text.
        if let d = copiedFiles() {
            add(d, imageType: nil, files: true)
        } else if let s = board.string(forType: .string), !s.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            var formats: [NSPasteboard.PasteboardType: Data] = [:]
            for type in [NSPasteboard.PasteboardType.rtf, .html] {
                if let d = board.data(forType: type), d.count <= 1_000_000 { formats[type] = d }
            }
            add(Data(s.utf8), imageType: nil, formats: formats)
        } else {
            for type in [NSPasteboard.PasteboardType.png, .tiff] {
                if let d = board.data(forType: type) { add(d, imageType: type); break }
            }
        }
    }

    /// The copied files as one file URL per line, or nil if there are none.
    private func copiedFiles() -> Data? {
        let urls = board.readObjects(forClasses: [NSURL.self],
                                     options: [.urlReadingFileURLsOnly: true]) as? [URL] ?? []
        if urls.isEmpty { return nil }
        // filePathURL turns Finder's ID-style references into ordinary paths.
        return Data(urls.map { (($0 as NSURL).filePathURL ?? $0).absoluteString }.joined(separator: "\n").utf8)
    }

    private func urls(in d: Data) -> [URL] {
        String(decoding: d, as: UTF8.self).split(separator: "\n").compactMap { URL(string: String($0)) }
    }

    private func add(_ d: Data, imageType: NSPasteboard.PasteboardType?,
                     formats: [NSPasteboard.PasteboardType: Data] = [:], files: Bool = false) {
        let digest = Data(SHA256.hash(data: d))
        if let i = cards.firstIndex(where: { $0.digest == digest }) { var old = cards.remove(at: i)
            if old.kind != .secret { old.formats = formats }
            old.source = source
            doomed.remove(old.id)
            if queueing { queue.append(old.id) }
            insert(old)
            return }
        let (kind, preview): (Kind, String) = files ? (.file, urls(in: d).map(\.lastPathComponent).joined(separator: "\n"))
            : imageType == nil ? classify(String(decoding: d, as: UTF8.self)) : (.image, "Image")
        var card = Card(digest: digest, kind: kind, preview: preview, imageType: imageType)
        if imageType != nil || d.count > 32_768 {
            var url = dir.appendingPathComponent(UUID().uuidString)
            if let t = imageType { url.appendPathExtension(t == .png ? "png" : "tiff") }
            guard Vault.writeTemp(d, to: url) else { return }
            card.file = url
            if imageType != nil { card.thumb = thumbnail(d) }
        } else {
            card.secret = Secret(d)
        }
        if kind != .secret { card.formats = formats }
        card.source = source
        if queueing { queue.append(card.id) }
        insert(card)
    }

    private func classify(_ s: String) -> (Kind, String) {
        let t = s.trimmingCharacters(in: .whitespacesAndNewlines)
        func matches(_ pattern: String) -> Bool { t.range(of: pattern, options: .regularExpression) != nil }
        if matches("^#([0-9A-Fa-f]{3}|[0-9A-Fa-f]{6}|[0-9A-Fa-f]{8})$") { return (.color, t) }
        if matches("^(sk-|sk_|ghp_|github_pat_|xox[bap]-|AKIA|AIza|eyJ)[A-Za-z0-9_.\\-]{10,}$") {
            return (.secret, String(t.prefix(4)) + "••••••••••••")
        }
        if !t.contains(where: \.isWhitespace), let u = URL(string: t),
           u.scheme == "http" || u.scheme == "https", let host = u.host {
            return (.url, String((host + u.path).prefix(160)))
        }
        let code = matches("(?m)([{}]|;$|=>|</|^\\s*(func|def|class|import|const|let|var|#include)\\b)")
        return (code ? .code : .text, String(t.prefix(160)))
    }

    private func thumbnail(_ d: Data) -> NSImage? {
        let options = [kCGImageSourceCreateThumbnailFromImageAlways: true,
                       kCGImageSourceThumbnailMaxPixelSize: 600] as CFDictionary
        guard let source = CGImageSourceCreateWithData(d as CFData, nil),
              let image = CGImageSourceCreateThumbnailAtIndex(source, 0, options) else { return nil }
        return NSImage(cgImage: image, size: .zero)
    }

    private func insert(_ card: Card) {
        var card = card
        if card.kind == .secret { card.expires = Date().addingTimeInterval(600) }
        cards.insert(card, at: card.pinned ? 0 : cards.firstIndex { !$0.pinned } ?? cards.count)
        while cards.count > Self.cap, let i = cards.lastIndex(where: { !$0.pinned }) {
            destroy(cards.remove(at: i))
        }
    }

    func copy(_ card: Card) {
        let d = card.data
        board.clearContents()
        if let t = card.imageType { board.setData(d, forType: t) }
        else if card.kind == .file { board.writeObjects(urls(in: d).map { $0 as NSURL }) }
        else {
            board.setString(String(decoding: d, as: UTF8.self), forType: .string)
            card.formats.forEach { board.setData($0.value, forType: $0.key) }
        }
        lastCount = board.changeCount
    }

    func togglePin(_ id: UUID) {
        guard let i = cards.firstIndex(where: { $0.id == id }) else { return }
        var card = cards.remove(at: i)
        card.pinned.toggle()
        insert(card)
        savePins()
    }

    /// Hides cards at once, but only destroys them after the undo window.
    func remove(_ ids: [UUID]) {
        guard !ids.isEmpty else { return }
        commit()
        doomed = Set(ids)
        let work = DispatchWorkItem { [weak self] in self?.commit() }
        doom = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 4, execute: work)
    }

    func undo() {
        doom?.cancel()
        doomed = []
    }

    func commit() {
        doom?.cancel()
        doomed.forEach(shred)
        doomed = []
    }

    func shred(_ id: UUID) {
        guard let i = cards.firstIndex(where: { $0.id == id }) else { return }
        let card = cards.remove(at: i)
        let current = card.kind == .file ? copiedFiles() : card.imageType.flatMap { board.data(forType: $0) }
            ?? board.string(forType: .string).map { Data($0.utf8) }
        if let current, Data(SHA256.hash(data: current)) == card.digest {
            board.clearContents()
            lastCount = board.changeCount
        }
        destroy(card)
        if card.pinned { savePins() }
    }

    func nextQueued() -> Card? {
        while !queue.isEmpty {
            let id = queue.removeFirst()
            if !doomed.contains(id), let card = cards.first(where: { $0.id == id }) { return card }
        }
        return nil
    }

    private func savePins() {
        guard !locked else { return }
        let pinned = cards.filter(\.pinned)
        let text = pinned.filter { $0.kind != .secret && $0.kind != .file && $0.imageType == nil }
        let files = pinned.filter { $0.kind == .file }
        Vault.save(Pins(text: text.map { String(decoding: $0.data, as: UTF8.self) },
                        files: files.map { String(decoding: $0.data, as: UTF8.self) }))
    }

    func clearUnpinned() { remove(cards.filter { !$0.pinned && !doomed.contains($0.id) }.map(\.id)) }
    func wipeAll() { cards.forEach(destroy); cards = [] }

    private func destroy(_ card: Card) {
        card.secret?.wipe()
        guard let file = card.file else { return }
        if let h = try? FileHandle(forWritingTo: file), let size = try? h.seekToEnd() {
            try? h.seek(toOffset: 0)
            try? h.write(contentsOf: Data(count: Int(size)))
            try? h.synchronize()
            try? h.close()
        }
        try? FileManager.default.removeItem(at: file)
    }
}
