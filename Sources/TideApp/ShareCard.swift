import SwiftUI
import TideCore
import TideSystem
import UniformTypeIdentifiers

extension DockView {
    /// A picture of the Dock at rest, on a backdrop, for sharing. Leaves out unread counts, meetings and places.
    func shareCard() -> CGImage? {
        let (width, height) = (1600.0, 900.0)
        guard
            let context = CGContext(
                data: nil, width: Int(width), height: Int(height), bitsPerComponent: 8, bytesPerRow: 0,
                space: CGColorSpace(name: CGColorSpace.sRGB)!,
                bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)
        else { return nil }
        let theme = state.theme
        let isLight = theme.isLight
        let top = isLight ? RGBA(hex: 0x2F5D86) : theme.fill.dimmed(0.45)
        let bottom = isLight ? RGBA(hex: 0xE0936B) : theme.background.dimmed(0.8)
        let gradient = CGGradient(
            colorsSpace: nil, colors: [bottom.cgColor, top.cgColor] as CFArray, locations: nil)
        context.drawLinearGradient(
            gradient!, start: .zero, end: CGPoint(x: width * 0.45, y: height),
            options: [.drawsAfterEndLocation])

        let dock = restSize
        let scale = min((width - 140) / dock.width, 3.2)
        context.saveGState()
        context.translateBy(x: width / 2, y: 300)
        context.scaleBy(x: scale, y: scale)
        let shape = CGMutablePath()
        for box in restBoxes {
            shape.addRoundedRect(
                in: box, cornerWidth: dock.height / 1.36 * theme.corner,
                cornerHeight: dock.height / 1.36 * theme.corner)
        }
        context.setShadow(
            offset: CGSize(width: 0, height: -14), blur: 50, color: CGColor(gray: 0, alpha: 0.4))
        // Clear glass cannot be drawn into a picture, so a light frost stands in for it.
        let base = theme.id == .clear ? RGBA(1, 1, 1, 0.3) : theme.background
        context.addPath(shape)
        context.setFillColor(base.cgColor)
        context.fillPath()
        context.setShadow(offset: .zero, blur: 0, color: nil)
        let area = CGRect(x: -bounds.width / 2, y: 0, width: bounds.width, height: dock.height)
        let scenes = [
            ThemeScene.image(theme.id, size: area.size, scale: scale),
            state.vibe.flatMap { VibeScene.image($0, size: area.size, scale: scale) },
        ]
        for scene in scenes.compactMap({ $0 }) {
            context.saveGState()
            context.addPath(shape)
            context.clip()
            context.draw(scene, in: area)
            context.restoreGState()
        }
        if state.settings.showsBorder {
            context.addPath(shape)
            context.setStrokeColor(theme.edge.cgColor)
            context.setLineWidth(1)
            context.strokePath()
        }
        drawTilesAtRest(in: context, scale: scale)
        context.restoreGState()

        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = NSGraphicsContext(cgContext: context, flipped: false)
        let apps = state.tiles.filter { $0.bundleID != nil }.count
        let lines: [(String, CGFloat, NSFont.Weight, CGFloat, CGFloat)] = [
            ("My Dock", 92, .bold, 1, 660), ("\(apps) apps · \(theme.name) theme", 34, .medium, 0.8, 602),
            ("Made with Tide", 24, .semibold, 0.65, 70),
        ]
        for (text, size, weight, alpha, y) in lines {
            let font = theme.lettering.font(size, weight)
            let line = NSAttributedString(
                string: text,
                attributes: [.font: font, .foregroundColor: NSColor(white: 1, alpha: alpha)])
            line.draw(at: CGPoint(x: (width - line.size().width) / 2, y: y))
        }
        NSGraphicsContext.restoreGraphicsState()
        return context.makeImage()
    }
}

extension RGBA {
    /// Darker and solid.
    fileprivate func dimmed(_ amount: Double) -> RGBA { RGBA(red * amount, green * amount, blue * amount) }
}

struct ShareCardView: View {
    let image: CGImage
    @State private var note = ""

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            Image(decorative: image, scale: 2).resizable().scaledToFit()
                .clipShape(.rect(cornerRadius: 12))
                .accessibilityLabel("A picture of your Dock")
            HStack {
                Text(note.isEmpty ? "Unread counts, meetings and your city are left out." : note)
                    .foregroundStyle(.secondary)
                Spacer()
                Button("Copy", action: copy)
                Button("Save…", action: save)
                ShareLink(
                    item: Image(decorative: image, scale: 1),
                    preview: SharePreview("My Dock", image: Image(decorative: image, scale: 1)))
            }
        }
        .padding(20)
        .frame(width: 760)
    }

    private var png: Data? {
        NSBitmapImageRep(cgImage: image).representation(using: .png, properties: [:])
    }

    private func copy() {
        guard let png else { return }
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setData(png, forType: .png)
        note = "Copied. Paste it anywhere."
    }

    private func save() {
        let panel = NSSavePanel()
        panel.nameFieldStringValue = "My Dock.png"
        panel.allowedContentTypes = [.png]
        guard panel.runModal() == .OK, let url = panel.url, let png else { return }
        do {
            try png.write(to: url)
            note = "Saved."
        } catch {
            note = error.localizedDescription
        }
    }
}
