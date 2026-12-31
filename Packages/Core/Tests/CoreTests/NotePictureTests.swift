import CoreGraphics
import Foundation
import ImageIO
import SwiftData
import Testing
import UniformTypeIdentifiers
@testable import Core

struct NotePictureTests {

    // MARK: - Test pictures

    /// A photo-like picture of `width` × `height` pixels: smooth colour gradients.
    private func picture(width: Int, height: Int, type: UTType) throws -> Data {
        let context = try #require(CGContext(data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: 0,
                                             space: CGColorSpaceCreateDeviceRGB(),
                                             bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue))
        let colors = [CGColor(red: 0.9, green: 0.4, blue: 0.1, alpha: 1), CGColor(red: 0.1, green: 0.5, blue: 0.9, alpha: 1)]
        let gradient = try #require(CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(), colors: colors as CFArray, locations: [0, 1]))
        context.drawLinearGradient(gradient, start: .zero, end: CGPoint(x: width, y: height), options: [])
        context.drawRadialGradient(gradient, startCenter: CGPoint(x: width / 3, y: height / 2), startRadius: 0,
                                   endCenter: CGPoint(x: width / 3, y: height / 2), endRadius: CGFloat(height) / 2, options: [])
        let image = try #require(context.makeImage())
        let output = NSMutableData()
        let destination = try #require(CGImageDestinationCreateWithData(output, type.identifier as CFString, 1, nil))
        CGImageDestinationAddImage(destination, image, [kCGImageDestinationLossyCompressionQuality: 1.0] as CFDictionary)
        #expect(CGImageDestinationFinalize(destination))
        return output as Data
    }

    private func size(of data: Data) throws -> (width: Int, height: Int) {
        let source = try #require(CGImageSourceCreateWithData(data as CFData, nil))
        let properties = try #require(CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any])
        return (try #require(properties[kCGImagePropertyPixelWidth] as? Int), try #require(properties[kCGImagePropertyPixelHeight] as? Int))
    }

    // MARK: - Thumbnails

    /// The attachment list draws these instead of decoding each full picture on every redraw.
    @Test func thumbnailsAreSmallAndKeepTheShape() throws {
        let photo = try picture(width: 1200, height: 600, type: .jpeg)
        let thumbnail = try #require(PictureCompression.thumbnail(of: photo, maxPixelSize: 120))
        #expect(thumbnail.width == 120)
        #expect(thumbnail.height == 60)
        #expect(PictureCompression.thumbnail(of: Data("not a picture".utf8), maxPixelSize: 120) == nil)
    }

    // MARK: - Compression

    @Test func aPicturesTypeIsReadFromItsBytes() throws {
        #expect(PictureCompression.type(of: try picture(width: 10, height: 10, type: .png)) == .png)
        #expect(PictureCompression.type(of: try picture(width: 10, height: 10, type: .jpeg)) == .jpeg)
        #expect(PictureCompression.type(of: Data("not a picture".utf8)) == nil)
    }

    @Test func aLargePhotoIsScaledDownAndStoredAsJPEG() throws {
        let photo = try picture(width: 4000, height: 3000, type: .jpeg)
        let prepared = PictureCompression.prepared(photo, type: .jpeg)
        #expect(prepared.type == .jpeg)
        #expect(prepared.data.count < photo.count)
        let scaled = try size(of: prepared.data)
        #expect(max(scaled.width, scaled.height) == PictureCompression.maxPixelSize)
        #expect(scaled.width > scaled.height)   // the shape is kept
    }

    @Test func aLargeScreenshotStaysPNG() throws {
        let screenshot = try picture(width: 3000, height: 1000, type: .png)
        let prepared = PictureCompression.prepared(screenshot, type: .png)
        #expect(prepared.type == .png)
        #expect(try size(of: prepared.data).width == PictureCompression.maxPixelSize)
    }

    @Test func smallPicturesGIFsAndUnreadableDataAreKept() throws {
        let small = try picture(width: 200, height: 100, type: .png)
        #expect(PictureCompression.prepared(small, type: .png).data == small)
        let gif = try picture(width: 3000, height: 3000, type: .gif)
        #expect(PictureCompression.prepared(gif, type: .gif).data == gif)
        let junk = Data([1, 2, 3])
        #expect(PictureCompression.prepared(junk, type: .jpeg).data == junk)
    }

    // MARK: - Pictures and files on a note

    @Test func addingAPictureStoresItOnTheNote() throws {
        let container = try CoreSchema.makeInMemoryContainer()
        let note = Note(title: "Trip")
        container.mainContext.insert(note)
        let photo = try picture(width: 4000, height: 3000, type: .jpeg)
        let stored = note.addPicture(photo, type: .jpeg, filename: "Beach.heic")
        #expect(stored.note === note)
        #expect(stored.mimeType == "image/jpeg")
        #expect(stored.filename == "Beach.jpeg")
        #expect(stored.data.count < photo.count)
        #expect(note.liveAttachments.map(\.id) == [stored.id])
    }

    @Test func filesKeepTheirBytesAndGetTheirType() throws {
        let container = try CoreSchema.makeInMemoryContainer()
        let note = Note(title: "Docs")
        container.mainContext.insert(note)
        let pdf = note.addFile(Data([0x25, 0x50, 0x44, 0x46]), filename: "Contract.pdf")
        #expect(pdf.mimeType == "application/pdf")
        #expect(pdf.isPDF)
        #expect(NoteAttachment.mimeType(forFilename: "notes.unknownext") == "application/octet-stream")
    }

    /// Helix deleted the row for good; here it goes to the Trash and can come back.
    @Test func removingAFileIsASoftDelete() throws {
        let container = try CoreSchema.makeInMemoryContainer()
        let note = Note(title: "Docs")
        container.mainContext.insert(note)
        let file = note.addFile(Data([1]), filename: "a.txt")
        note.removeAttachment(file)
        #expect(file.isInTrash)
        #expect(note.liveAttachments.isEmpty)
        #expect(try container.mainContext.fetchCount(FetchDescriptor<NoteAttachment>()) == 1)
    }

    /// A picture pasted from another note is copied, so this note doesn't depend on that one.
    @Test func picturesFromAnotherNoteAreCopied() throws {
        let container = try CoreSchema.makeInMemoryContainer()
        let context = container.mainContext
        let source = Note(title: "Source"), target = Note(title: "Target")
        context.insert(source)
        context.insert(target)
        let original = source.addFile(Data([9, 9]), filename: "p.png")
        let own = target.addFile(Data([1]), filename: "own.png")
        let missing = UUID()

        let copies = target.adoptPictures([original.id, own.id, missing], in: context)
        #expect(copies.count == 1)
        let copyID = try #require(copies[original.id])
        let copy = try #require(target.liveAttachments.first { $0.id == copyID })
        #expect(copy.data == Data([9, 9]))
        #expect(original.note === source)
    }
}
