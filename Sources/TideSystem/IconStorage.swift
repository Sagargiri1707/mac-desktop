import CoreGraphics
import Foundation
import ImageIO
import UniformTypeIdentifiers

public enum IconError: LocalizedError {
    case unsupported
    case unreadable

    public var errorDescription: String? {
        switch self {
        case .unsupported: "Tide can use PNG, JPEG, HEIC and ICNS images."
        case .unreadable: "That image couldn't be opened. The file may be damaged."
        }
    }
}

/// Keeps Tide's own copies of custom icons, so moving the original file changes nothing.
public struct IconStorage: Sendable {
    private static let accepted: [UTType] = [.png, .jpeg, .heic, .icns]
    private static let size = 512
    public let folder: URL

    public init(folder: URL) {
        self.folder = folder
    }

    /// Copies an image in and returns its new file name.
    public func add(_ url: URL) throws -> String {
        guard let source = CGImageSourceCreateWithURL(url as CFURL, nil),
            let type = CGImageSourceGetType(source).flatMap({ UTType($0 as String) })
        else { throw IconError.unsupported }
        guard Self.accepted.contains(where: type.conforms) else { throw IconError.unsupported }
        // ICNS files hold several sizes; take the largest.
        let best =
            (0..<CGImageSourceGetCount(source)).max { width(source, $0) < width(source, $1) } ?? 0
        let options: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceThumbnailMaxPixelSize: Self.size,
        ]
        guard let image = CGImageSourceCreateThumbnailAtIndex(source, best, options as CFDictionary) else {
            throw IconError.unreadable
        }
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let name = UUID().uuidString + ".png"
        let file = folder.appendingPathComponent(name) as CFURL
        guard let output = CGImageDestinationCreateWithURL(file, UTType.png.identifier as CFString, 1, nil)
        else { throw CocoaError(.fileWriteUnknown) }
        CGImageDestinationAddImage(output, image, nil)
        guard CGImageDestinationFinalize(output) else { throw CocoaError(.fileWriteUnknown) }
        return name
    }

    public func image(named name: String) -> CGImage? {
        let url = folder.appendingPathComponent(name) as CFURL
        return CGImageSourceCreateWithURL(url, nil).flatMap { CGImageSourceCreateImageAtIndex($0, 0, nil) }
    }

    /// Deletes copies no style uses any more.
    public func removeAll(except used: Set<String>) {
        let names = (try? FileManager.default.contentsOfDirectory(atPath: folder.path)) ?? []
        for name in names where name.hasSuffix(".png") && !used.contains(name) {
            try? FileManager.default.removeItem(at: folder.appendingPathComponent(name))
        }
    }

    private func width(_ source: CGImageSource, _ index: Int) -> Int {
        let properties = CGImageSourceCopyPropertiesAtIndex(source, index, nil) as? [CFString: Any]
        return properties?[kCGImagePropertyPixelWidth] as? Int ?? 0
    }
}
