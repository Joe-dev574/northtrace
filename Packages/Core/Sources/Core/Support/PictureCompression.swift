//
//  PictureCompression.swift
//  Core
//
//  Phase 5, file 60 (new; Helix stored every picture at full size). A picture is made smaller
//  before it's stored on a note, so notes stay quick to sync (CloudKit sends each picture as an
//  asset) and to open on the phone:
//  - Larger than `maxPixelSize` on its long side: scaled down to it.
//  - A photo (JPEG, HEIC, …) larger than `compressAbove` bytes, or scaled: stored as JPEG at
//    `quality`. A PNG keeps PNG (screenshots and pictures with transparency stay sharp).
//  - A GIF is kept as it is (it may be animated), and so is anything ImageIO can't read.
//  Uses ImageIO, which both platforms have; no AppKit or UIKit.
//

import Foundation
import ImageIO
import UniformTypeIdentifiers

public nonisolated enum PictureCompression {

    /// The longest side a stored picture keeps, in pixels.
    public static let maxPixelSize = 2048
    /// Photos smaller than this (and within `maxPixelSize`) are stored as they are.
    public static let compressAbove = 1_000_000
    /// JPEG quality for re-encoded photos.
    public static let quality = 0.8

    /// The image type ImageIO reads from the bytes (JPEG, HEIC, PNG, …), or `nil` if they
    /// aren't an image it knows. For pictures that arrive without a type, like the photo
    /// library's.
    public static func type(of data: Data) -> UTType? {
        guard let source = CGImageSourceCreateWithData(data as CFData, nil),
              let identifier = CGImageSourceGetType(source) as String? else { return nil }
        return UTType(identifier)
    }

    /// The bytes and type to store for a picture.
    public static func prepared(_ data: Data, type: UTType) -> (data: Data, type: UTType) {
        guard !type.conforms(to: .gif),
              let source = CGImageSourceCreateWithData(data as CFData, nil),
              let properties = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any],
              let width = properties[kCGImagePropertyPixelWidth] as? Int,
              let height = properties[kCGImagePropertyPixelHeight] as? Int
        else { return (data, type) }

        let tooLarge = max(width, height) > maxPixelSize
        let keepsPNG = type.conforms(to: .png)
        guard tooLarge || (!keepsPNG && data.count > compressAbove) else { return (data, type) }

        let options: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true,   // keeps the photo's orientation
            kCGImageSourceThumbnailMaxPixelSize: min(max(width, height), maxPixelSize),
        ]
        guard let image = CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary) else { return (data, type) }

        let outputType: UTType = keepsPNG ? .png : .jpeg
        let output = NSMutableData()
        guard let destination = CGImageDestinationCreateWithData(output, outputType.identifier as CFString, 1, nil) else {
            return (data, type)
        }
        let encoding: [CFString: Any] = keepsPNG ? [:] : [kCGImageDestinationLossyCompressionQuality: quality]
        CGImageDestinationAddImage(destination, image, encoding as CFDictionary)
        guard CGImageDestinationFinalize(destination), output.length < data.count || tooLarge else { return (data, type) }
        return (output as Data, outputType)
    }

    /// A small copy of a picture for lists (the attachment list, file 70), no longer than
    /// `maxPixelSize` on its long side and turned the way the photo was taken, made without
    /// decoding the full picture. `nil` for anything ImageIO can't read.
    public static func thumbnail(of data: Data, maxPixelSize: Int) -> CGImage? {
        guard let source = CGImageSourceCreateWithData(data as CFData, nil) else { return nil }
        let options: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceShouldCacheImmediately: true,
            kCGImageSourceThumbnailMaxPixelSize: maxPixelSize,
        ]
        return CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary)
    }
}
