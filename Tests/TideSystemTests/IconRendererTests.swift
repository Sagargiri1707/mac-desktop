import CoreGraphics
import Foundation
import ImageIO
import Testing
import TideCore
import UniformTypeIdentifiers

@testable import TideSystem

private let renderer = IconRenderer(storage: IconStorage(folder: FileManager.default.temporaryDirectory))
private let notes = "/System/Applications/Notes.app"

private func bytes(_ image: CGImage?) throws -> [UInt8] {
    let image = try #require(image)
    var data = [UInt8](repeating: 0, count: image.width * image.height * 4)
    let context = try #require(
        CGContext(
            data: &data, width: image.width, height: image.height, bitsPerComponent: 8,
            bytesPerRow: image.width * 4, space: CGColorSpace(name: CGColorSpace.sRGB)!,
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue))
    context.draw(image, in: CGRect(x: 0, y: 0, width: image.width, height: image.height))
    return data
}

@Test func neutralStyleIsTheOriginalIcon() throws {
    let original = try bytes(IconRenderer.systemIcon(notes))
    #expect(try bytes(renderer.render(path: notes, style: IconStyle())) == original)
}

@Test func everyMaterialChangesTheIconButKeepsItsOutline() throws {
    let original = try bytes(IconRenderer.systemIcon(notes))
    var results: [[UInt8]] = []
    for material in Material.allCases {
        var style = IconStyle()
        style.material = material
        let result = try bytes(renderer.render(path: notes, style: style))
        #expect(result != original)
        for pixel in stride(from: 3, to: result.count, by: 4) where original[pixel] == 0 {
            #expect(result[pixel] == 0)
        }
        results.append(result)
    }
    #expect(Set(results).count == Material.allCases.count)
}

@Test func coloursCombineWithMaterials() throws {
    var style = IconStyle()
    style.material = .glass
    let plain = try bytes(renderer.render(path: notes, style: style))
    style.tint = RGBA(1, 0, 0)
    style.brightness = 0.1
    #expect(try bytes(renderer.render(path: notes, style: style)) != plain)
}

@Test func everyArtStyleIsDifferentAndLeavesTheCornersClear() throws {
    var results = [try bytes(IconRenderer.systemIcon(notes))]
    for art in ArtStyle.allCases {
        var style = IconStyle()
        style.art = art
        let result = try bytes(renderer.render(path: notes, style: style))
        #expect(result == (try bytes(renderer.render(path: notes, style: style))))
        #expect(result[3] == 0 && result[result.count - 1] == 0)
        #expect(result[result.count / 2 + IconRenderer.pixels * 2 + 3] == 255)
        results.append(result)
    }
    #expect(Set(results).count == ArtStyle.allCases.count + 1)
}

/// Writes every material and theme look to a picture for review. Run with TIDE_SHEET=/path/to/sheet.png.
@Test(.enabled(if: ProcessInfo.processInfo.environment["TIDE_SHEET"] != nil)) func contactSheet() throws {
    let folder = "/System/Applications/"
    let apps = ["Notes", "Mail", "Calendar", "Music", "Maps", "Photos", "Messages", "App Store"].map {
        folder + $0 + ".app"
    }
    let size = 160
    let rows: [Material?] = [nil] + Material.allCases
    let context = try #require(
        CGContext(
            data: nil, width: size * apps.count, height: size * rows.count, bitsPerComponent: 8,
            bytesPerRow: 0, space: CGColorSpaceCreateDeviceRGB(),
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue))
    context.setFillColor(CGColor(gray: 0.45, alpha: 1))
    context.fill(CGRect(x: 0, y: 0, width: context.width, height: context.height))
    for (row, material) in rows.enumerated() {
        for (column, app) in apps.enumerated() {
            var style = IconStyle()
            style.material = material
            let image = try #require(renderer.render(path: app, style: style))
            let y = size * (rows.count - 1 - row)
            context.draw(
                image, in: CGRect(x: column * size + 8, y: y + 8, width: size - 16, height: size - 16))
        }
    }
    let url = URL(fileURLWithPath: ProcessInfo.processInfo.environment["TIDE_SHEET"]!)
    let output = try #require(
        CGImageDestinationCreateWithURL(url as CFURL, UTType.png.identifier as CFString, 1, nil))
    CGImageDestinationAddImage(output, try #require(context.makeImage()), nil)
    #expect(CGImageDestinationFinalize(output))
}
