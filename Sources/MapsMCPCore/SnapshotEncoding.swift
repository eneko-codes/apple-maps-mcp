import AppKit

enum SnapshotEncoding {
    static let mimeType = "image/jpeg"
    private static let compressionFactor = 0.85
    private static let shrinkFactor = 0.8

    static func encode(
        _ image: NSImage, size: ImageSize, longestBytes: Int = Configuration.longestImageBytes
    ) throws -> SnapshotImage {
        var size = size
        while true {
            let data = try jpeg(image, size: size)
            if data.count <= longestBytes {
                return SnapshotImage(data: data, mimeType: mimeType, size: size)
            }
            let smaller = ImageSize(
                width: Int(Double(size.width) * shrinkFactor), height: Int(Double(size.height) * shrinkFactor))
            guard smaller.width > 0, smaller.height > 0 else { throw ToolError.imageNotRendered }
            size = smaller
        }
    }

    private static func jpeg(_ image: NSImage, size: ImageSize) throws -> Data {
        guard
            let bitmap = NSBitmapImageRep(
                bitmapDataPlanes: nil, pixelsWide: size.width, pixelsHigh: size.height, bitsPerSample: 8,
                samplesPerPixel: 4, hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0,
                bitsPerPixel: 0),
            let context = NSGraphicsContext(bitmapImageRep: bitmap)
        else { throw ToolError.imageNotRendered }
        NSGraphicsContext.saveGraphicsState()
        defer { NSGraphicsContext.restoreGraphicsState() }
        NSGraphicsContext.current = context
        image.draw(
            in: NSRect(x: 0, y: 0, width: size.width, height: size.height), from: .zero, operation: .copy, fraction: 1)
        guard !isBlank(bitmap),
            let data = bitmap.representation(using: .jpeg, properties: [.compressionFactor: compressionFactor])
        else { throw ToolError.imageNotRendered }
        return data
    }

    private static func isBlank(_ bitmap: NSBitmapImageRep) -> Bool {
        guard let pixels = bitmap.bitmapData else { return true }
        return (0..<bitmap.pixelsHigh).allSatisfy { row in
            (0..<bitmap.pixelsWide).allSatisfy { column in
                pixels[row * bitmap.bytesPerRow + column * bitmap.samplesPerPixel + 3] == 0
            }
        }
    }
}
