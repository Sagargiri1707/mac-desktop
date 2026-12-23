import AppKit
import Testing
import TideCore

@testable import TideSystem

private func icon(_ body: (CGRect) -> Void) -> CGImage {
    IconRenderer.draw { rect in
        let tile = rect.insetBy(dx: 31, dy: 31)
        NSColor.white.setFill()
        NSBezierPath(roundedRect: tile, xRadius: 60, yRadius: 60).fill()
        body(rect)
    }!
}

private func color(_ image: CGImage, _ x: Int, _ y: Int) -> NSColor {
    NSBitmapImageRep(cgImage: image).colorAt(x: x, y: y)!
}

@Test func symbolComesOffTheTile() throws {
    let source = icon { rect in
        NSColor.red.setFill()
        NSBezierPath(ovalIn: rect.insetBy(dx: 80, dy: 80)).fill()
    }
    let parts = try #require(IconRenderer.split(source, style: IconStyle(), motion: .spin))
    #expect(parts.pieces.count == 1)
    #expect(color(parts.plate, 160, 160).greenComponent > 0.95)
    #expect(color(parts.pieces[0], 160, 160).redComponent > 0.95)
    #expect(color(parts.pieces[0], 60, 60).alphaComponent < 0.05)
    #expect(abs(parts.center.x - 0.5) < 0.01 && abs(parts.center.y - 0.5) < 0.01)
}

@Test func busyBackgroundsStayWhole() {
    let source = icon { rect in
        NSColor.blue.setFill()
        CGRect(x: 0, y: 40, width: 160, height: 240).fill()
    }
    #expect(IconRenderer.split(source, style: IconStyle(), motion: .spin) == nil)
}

/// Taken apart and put back together, a real icon must look the same.
@Test func partsAddUpToTheRealIcon() throws {
    let path = "/System/Applications/Music.app"
    let whole = try #require(IconRenderer.systemIcon(path))
    let parts = try #require(IconRenderer.split(whole, style: IconStyle(), motion: .dance))
    let again = try #require(
        IconRenderer.draw { rect in
            for image in [parts.plate] + parts.pieces {
                NSGraphicsContext.current?.cgContext.draw(image, in: rect)
            }
        })
    for (x, y) in [(160, 160), (120, 220), (200, 100), (160, 60), (60, 160)] {
        let (a, b) = (color(whole, x, y), color(again, x, y))
        #expect(abs(a.redComponent - b.redComponent) < 0.06)
        #expect(abs(a.greenComponent - b.greenComponent) < 0.06)
    }
}

/// Draws a sheet for looking at, only when asked to.
@Test(.enabled(if: ProcessInfo.processInfo.environment["TIDE_PARTS"] != nil))
func sheet() throws {
    let folder = ProcessInfo.processInfo.environment["TIDE_PARTS"]!
    var pixel = IconStyle()
    pixel.art = .pixel
    var gold = IconStyle()
    gold.material = .gold
    for (name, style) in [("plain", IconStyle()), ("pixel", pixel), ("gold", gold)] {
        let found = LivingIcon.apps.filter { $0.motion != .drawn }.compactMap { app in
            NSWorkspace.shared.urlForApplication(withBundleIdentifier: app.bundleID).map { (app, $0.path) }
        }
        let side = 130.0
        let image = NSImage(size: CGSize(width: side * Double(found.count), height: side * 4))
        image.lockFocus()
        NSColor.gray.setFill()
        CGRect(origin: .zero, size: image.size).fill()
        for (column, (app, path)) in found.enumerated() {
            guard let whole = IconRenderer.systemIcon(path) else { continue }
            let parts = IconRenderer.split(whole, style: style, motion: app.motion)
            print(name, app.name, parts == nil ? "NOT SPLIT" : "ok \(parts!.center)")
            guard let parts, let context = NSGraphicsContext.current?.cgContext else { continue }
            func box(_ row: Double) -> CGRect {
                CGRect(x: Double(column) * side, y: row * side, width: side, height: side)
            }
            context.draw(parts.whole, in: box(3))
            context.draw(parts.plate, in: box(2))
            for piece in [parts.plate] + parts.pieces { context.draw(piece, in: box(1)) }
            context.draw(parts.plate, in: box(0))
            for piece in parts.pieces {
                context.saveGState()
                context.translateBy(
                    x: box(0).minX + parts.center.x * side, y: box(0).minY + parts.center.y * side)
                context.rotate(by: 0.4)
                context.draw(
                    piece,
                    in: CGRect(
                        x: -parts.center.x * side, y: -parts.center.y * side, width: side, height: side)
                )
                context.restoreGState()
            }
        }
        image.unlockFocus()
        try NSBitmapImageRep(data: image.tiffRepresentation!)!.representation(using: .png, properties: [:])!
            .write(to: URL(fileURLWithPath: "\(folder)/\(name).png"))
    }
}
