import SwiftUI

enum Theme {
    // Nested corners share a centre: inner radius = outer radius - gap.
    static let panelRadius: CGFloat = 20
    static let gap: CGFloat = 10
    static let radius = panelRadius - gap
    static let desk = adaptive(light: 0xF4F5F7, dark: 0x141518)
    static let card = adaptive(light: 0xFFFFFF, dark: 0x1F2125)
    static let accent = Color(hex: "#4C6FFF")

    private static func adaptive(light: Int, dark: Int) -> Color {
        Color(nsColor: NSColor(name: nil) { look in
            let v = look.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua ? dark : light
            return NSColor(srgbRed: CGFloat(v >> 16 & 255) / 255, green: CGFloat(v >> 8 & 255) / 255,
                           blue: CGFloat(v & 255) / 255, alpha: 1)
        })
    }
}

struct CardView: View {
    let card: Card
    let hovering: Bool
    let togglePin: () -> Void
    let delete: () -> Void

    private var symbol: String {
        switch card.kind {
        case .text: return "text.alignleft"
        case .code: return "chevron.left.forwardslash.chevron.right"
        case .color: return "paintpalette"
        case .url: return "link"
        case .image: return "photo"
        case .secret: return "key"
        }
    }

    private var title: String {
        switch card.kind {
        case .text: return "Text"
        case .code: return "Code"
        case .color: return "Colour"
        case .url: return "Link"
        case .image: return "Image"
        case .secret: return "Key"
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 8) {
                icon.frame(width: 22, height: 22)
                Text(title).font(.system(size: 13, weight: .bold))
                Spacer()
                if hovering {
                    Button(action: delete) { Image(systemName: "trash") }
                }
                if hovering || card.pinned {
                    Button(action: togglePin) { Image(systemName: card.pinned ? "pin.fill" : "pin") }
                        .foregroundColor(card.pinned ? Theme.accent : .secondary)
                }
            }
            Text(card.preview)
                .font(.system(size: 13, design: card.kind == .code || card.kind == .color ? .monospaced : .default))
                .lineLimit(3)
                .frame(maxWidth: .infinity, alignment: .leading)
            if let expires = card.expires, !card.pinned {
                Text("Deletes in \(expires, style: .timer)").font(.caption).foregroundColor(Theme.accent)
            }
        }
        .buttonStyle(.plain)
        .padding(12)
        .background(Theme.card, in: RoundedRectangle(cornerRadius: Theme.radius, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: Theme.radius, style: .continuous)
            .stroke(Color.primary.opacity(hovering ? 0.45 : 0.12)))
        .contentShape(Rectangle())
    }

    @ViewBuilder private var icon: some View {
        let tile = RoundedRectangle(cornerRadius: 5, style: .continuous)
        if card.kind == .color {
            tile.fill(Color(hex: card.preview))
        } else if let thumb = card.thumb {
            tile.fill(Color.clear)
                .overlay(Image(nsImage: thumb).resizable().scaledToFill())
                .clipShape(tile)
        } else {
            tile.fill(Color.primary.opacity(0.08)).overlay(
                Image(systemName: symbol).font(.system(size: 11, weight: .semibold)).foregroundColor(.primary))
        }
    }
}

extension Color {
    init(hex: String) {
        var h = String(hex.dropFirst())
        if h.count == 3 { h = h.map { "\($0)\($0)" }.joined() }
        if h.count == 6 { h += "FF" }
        let v = UInt64(h, radix: 16) ?? 0
        self.init(.sRGB, red: Double(v >> 24 & 255) / 255, green: Double(v >> 16 & 255) / 255,
                  blue: Double(v >> 8 & 255) / 255, opacity: Double(v & 255) / 255)
    }
}
