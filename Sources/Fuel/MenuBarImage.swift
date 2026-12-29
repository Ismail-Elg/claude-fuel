import AppKit

/// An icon with the session percentage stacked on top of the weekly one.
func menuBarImage(session: Int?, weekly: Int?) -> NSImage {
    let session = session.map { "\($0)%" } ?? "–"
    let weekly = weekly.map { "\($0)%" } ?? "–"
    let icon = NSImage(systemSymbolName: "bolt.circle.fill", accessibilityDescription: nil)!

    let style = NSMutableParagraphStyle()
    style.alignment = .right
    style.maximumLineHeight = 10
    let text = NSAttributedString(string: "\(session)\n\(weekly)", attributes: [
        .font: NSFont.monospacedDigitSystemFont(ofSize: 9, weight: .semibold),
        .paragraphStyle: style,
    ])

    let textSize = text.size()
    let textX = icon.size.width + 3
    let image = NSImage(size: NSSize(width: ceil(textX + textSize.width), height: 22), flipped: false) { bounds in
        icon.draw(at: NSPoint(x: 0, y: (bounds.height - icon.size.height) / 2), from: .zero, operation: .sourceOver, fraction: 1)
        text.draw(in: NSRect(x: textX, y: (bounds.height - textSize.height) / 2, width: bounds.width - textX, height: textSize.height))
        return true
    }
    image.isTemplate = true
    image.accessibilityDescription = "Session \(session), weekly \(weekly)"
    return image
}
