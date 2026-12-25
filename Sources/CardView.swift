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
        case .file: return "doc"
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
        case .file: return "File"
        }
    }

    private var tint: Color {
        switch card.kind {
        case .text: return Color(hex: "#5B6472")
        case .code: return Color(hex: "#7C4DDB")
        case .color: return Color(hex: "#C2367A")
        case .url: return Color(hex: "#2F63E0")
        case .image: return Color(hex: "#0F7F73")
        case .secret: return Color(hex: "#B45309")
        case .file: return Color(hex: "#3F7D2C")
        }
    }

    /// Which of the three drawer positions this card's tab sits in.
    var slot = 0

    var body: some View {
        VStack(spacing: -Theme.radius) {
            HStack(spacing: 6) {
                Image(systemName: symbol).font(.system(size: 11, weight: .semibold))
                Text(title).font(.system(size: 12, weight: .semibold))
            }
            .padding(.horizontal, 10)
            .frame(width: 92, height: 26 + Theme.radius, alignment: .leading)
            .padding(.bottom, Theme.radius / 2)
            .frame(height: 26 + Theme.radius)
            .foregroundColor(.white)
            .background(tint, in: RoundedRectangle(cornerRadius: Theme.radius, style: .continuous))
            .padding(.leading, CGFloat(slot) * 96)
            .frame(maxWidth: .infinity, alignment: .leading)

            VStack(alignment: .leading, spacing: 6) {
                if let thumb = card.thumb {
                    // The clear layer sets the size, so a wide or tall picture can't stretch the card.
                    Color.clear
                        .overlay(Image(nsImage: thumb).resizable().scaledToFill())
                        .clipShape(RoundedRectangle(cornerRadius: 4, style: .continuous))
                        .contentShape(Rectangle())
                } else {
                    Text(card.preview)
                        .font(.system(size: 13, design: card.kind == .code || card.kind == .color ? .monospaced : .default))
                        .lineLimit(3)
                        .frame(maxWidth: .infinity, alignment: .leading)
                    Spacer(minLength: 0)
                }
                HStack(spacing: 10) {
                    if card.kind == .color {
                        RoundedRectangle(cornerRadius: 4).fill(Color(hex: card.preview)).frame(width: 40, height: 14)
                    }
                    if let expires = card.expires, !card.pinned {
                        Text("Deletes in \(expires, style: .timer)").font(.caption).foregroundColor(Theme.accent)
                    }
                    if let source = card.source {
                        HStack(spacing: 4) {
                            if let icon = source.icon {
                                Image(nsImage: icon).resizable().frame(width: 14, height: 14)
                            }
                            Text(source.name).font(.caption).foregroundColor(.secondary).lineLimit(1)
                        }
                    }
                    Spacer()
                    if hovering {
                        Button(action: delete) { Image(systemName: "trash") }
                    }
                    if hovering || card.pinned {
                        Button(action: togglePin) { Image(systemName: card.pinned ? "pin.fill" : "pin") }
                            .foregroundColor(card.pinned ? Theme.accent : .secondary)
                    }
                }
                .frame(height: 14)
            }
            .padding(12)
            .frame(height: 100)
            .background(surface)
        }
        .buttonStyle(.plain)
        .compositingGroup() // One shadow per card, not one per label and icon.
        .shadow(color: .black.opacity(0.12), radius: 4, y: -2)
        .overlay(alignment: .topLeading) {
            if card.pinned {
                thumbtack.padding(.leading, CGFloat(slot) * 96 + 76).offset(y: -5)
            }
        }
        .contentShape(Rectangle())
    }

    /// A red push pin seen from above, with a highlight and a shadow.
    private var thumbtack: some View {
        Circle()
            .fill(RadialGradient(colors: [Color(hex: "#FF8A80"), Color(hex: "#D32F2F"), Color(hex: "#8E1B1B")],
                                 center: UnitPoint(x: 0.35, y: 0.3), startRadius: 0, endRadius: 11))
            .frame(width: 15, height: 15)
            .shadow(color: .black.opacity(0.4), radius: 2, x: 2, y: 3)
            .allowsHitTesting(false)
    }

    private var surface: some View {
        let shape = RoundedRectangle(cornerRadius: Theme.radius, style: .continuous)
        return shape.fill(Theme.card)
            .overlay(shape.stroke(hovering ? Theme.accent : Color.primary.opacity(0.14)))
    }
}

extension CardView: Equatable {
    static func == (a: CardView, b: CardView) -> Bool {
        a.card.id == b.card.id && a.card.pinned == b.card.pinned && a.card.expires == b.card.expires
            && a.hovering == b.hovering && a.slot == b.slot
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
