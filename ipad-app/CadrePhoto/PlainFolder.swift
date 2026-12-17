import CoreGraphics
import Foundation
import ImageIO
import UniformTypeIdentifiers
import Vision

/// A folder of plain photos, with no set written by the Mac: each day the app picks
/// up to 50 of them at random, scales them to screen size and finds the faces itself.
enum PlainFolder {
    static let perDay = 50
    private static let maxPixels = 2160
    private static let extensions: Set<String> = ["jpg", "jpeg", "heic", "heif", "png"]

    /// Image files directly inside `folder`.
    static func images(in folder: URL) -> [String] {
        SharedFolder.names(in: folder)
            .filter { extensions.contains(($0 as NSString).pathExtension.lowercased()) }
            .sorted()
    }

    /// One id per day and per folder content, shaped like the Mac's set ids
    /// ("2026-12-17T000000-…") so the settings can show its date.
    static func setID(for names: [String], on day: Date = .now) -> String {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.dateFormat = "yyyy-MM-dd'T'000000"
        // FNV-1a: stable across launches, unlike hashValue.
        var hash: UInt64 = 0xcbf29ce484222325
        for byte in names.joined(separator: "/").utf8 {
            hash = (hash ^ UInt64(byte)) &* 0x100000001b3
        }
        return formatter.string(from: day) + "-" + String(hash % 0xFFFFFF, radix: 16)
    }

    /// The photo scaled down to screen size as JPEG, with its size, date and face centre.
    static func prepare(_ data: Data, file: String) -> (Data, CachedPhoto)? {
        guard let source = CGImageSourceCreateWithData(data as CFData, nil),
              let image = CGImageSourceCreateThumbnailAtIndex(source, 0, [
                  kCGImageSourceCreateThumbnailFromImageAlways: true,
                  kCGImageSourceCreateThumbnailWithTransform: true,
                  kCGImageSourceThumbnailMaxPixelSize: maxPixels,
              ] as CFDictionary)
        else { return nil }

        let output = NSMutableData()
        guard let destination = CGImageDestinationCreateWithData(output, UTType.jpeg.identifier as CFString, 1, nil)
        else { return nil }
        CGImageDestinationAddImage(destination, image, [kCGImageDestinationLossyCompressionQuality: 0.85] as CFDictionary)
        guard CGImageDestinationFinalize(destination) else { return nil }

        let photo = CachedPhoto(file: file, date: takenDate(source), place: nil,
                                focus: faceCentre(image), width: image.width, height: image.height)
        return (output as Data, photo)
    }

    private static func takenDate(_ source: CGImageSource) -> Date? {
        let properties = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any]
        let exif = properties?[kCGImagePropertyExifDictionary] as? [CFString: Any]
        guard let text = exif?[kCGImagePropertyExifDateTimeOriginal] as? String else { return nil }
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.dateFormat = "yyyy:MM:dd HH:mm:ss"
        return formatter.date(from: text)
    }

    /// Centre of all the faces, origin top left, or nil when there is none.
    private static func faceCentre(_ image: CGImage) -> Focus? {
        let request = VNDetectFaceRectanglesRequest()
        try? VNImageRequestHandler(cgImage: image).perform([request])
        guard let faces = request.results, let first = faces.first else { return nil }
        let box = faces.dropFirst().reduce(first.boundingBox) { $0.union($1.boundingBox) }
        // Vision measures from the bottom left.
        return Focus(x: box.midX, y: 1 - box.midY)
    }
}
