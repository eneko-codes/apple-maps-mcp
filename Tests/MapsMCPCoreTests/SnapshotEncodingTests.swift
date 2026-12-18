import AppKit
import Testing

@testable import MapsMCPCore

@Suite("Snapshot encoding")
struct SnapshotEncodingTests {

    private func image(drawing: Bool, width: Int = 200, height: Int = 100) -> NSImage {
        NSImage(size: NSSize(width: width, height: height), flipped: false) { rect in
            guard drawing else { return true }
            for column in 0..<width {
                NSColor(calibratedHue: CGFloat(column) / CGFloat(width), saturation: 1, brightness: 1, alpha: 1).setFill()
                NSRect(x: column, y: 0, width: 1, height: height).fill()
            }
            return true
        }
    }

    @Test("A drawn image becomes a JPEG of the size asked for")
    func encodes() throws {
        let result = try SnapshotEncoding.encode(image(drawing: true), size: ImageSize(width: 200, height: 100))
        #expect(result.mimeType == "image/jpeg")
        #expect(result.data.prefix(2) == Data([0xFF, 0xD8]))
        #expect(result.size == ImageSize(width: 200, height: 100))
        let decoded = try #require(NSBitmapImageRep(data: result.data))
        #expect(decoded.pixelsWide == 200 && decoded.pixelsHigh == 100)
    }

    @Test("A blank image is refused, not returned")
    func blank() {
        #expect(throws: ToolError.imageNotRendered) {
            try SnapshotEncoding.encode(image(drawing: false), size: ImageSize(width: 200, height: 100))
        }
    }

    @Test("An image over the byte limit is shrunk until it fits")
    func shrinks() throws {
        let result = try SnapshotEncoding.encode(
            image(drawing: true, width: 600, height: 300), size: ImageSize(width: 600, height: 300), longestBytes: 3_000)
        #expect(result.data.count <= 3_000)
        #expect(result.size.width < 600)
    }
}
