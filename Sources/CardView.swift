import SwiftUI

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

    var body: some View {
        HStack(spacing: 10) {
            icon.frame(width: 26, height: 26)
            VStack(alignment: .leading, spacing: 2) {
                Text(card.preview)
                    .font(.system(size: 12, design: card.kind == .code || card.kind == .color ? .monospaced : .default))
                    .lineLimit(card.expires == nil ? 2 : 1)
                if let expires = card.expires, !card.pinned {
                    Text("Deletes in \(expires, style: .timer)").font(.caption2).foregroundColor(.orange)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            if hovering {
                Button(action: delete) { Image(systemName: "trash") }
            }
            if hovering || card.pinned {
                Button(action: togglePin) { Image(systemName: card.pinned ? "pin.fill" : "pin") }
                    .foregroundColor(card.pinned ? .orange : .secondary)
            }
        }
        .buttonStyle(.plain)
        .padding(.horizontal, 10)
        .frame(height: 50)
        .background(RoundedRectangle(cornerRadius: 10, style: .continuous)
            .fill(Color.primary.opacity(hovering ? 0.1 : 0)))
        .contentShape(Rectangle())
    }

    private var tint: Color {
        switch card.kind {
        case .text: return .gray
        case .code: return .indigo
        case .color: return .clear
        case .url: return .blue
        case .image: return .teal
        case .secret: return .orange
        }
    }

    @ViewBuilder private var icon: some View {
        let tile = RoundedRectangle(cornerRadius: 7, style: .continuous)
        if card.kind == .color {
            tile.fill(Color(hex: card.preview))
        } else if let thumb = card.thumb {
            tile.fill(Color.clear)
                .overlay(Image(nsImage: thumb).resizable().scaledToFill())
                .clipShape(tile)
        } else {
            tile.fill(tint.gradient).overlay(
                Image(systemName: symbol).font(.system(size: 11, weight: .semibold)).foregroundColor(.white))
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
