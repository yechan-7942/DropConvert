import AppKit
import ImageIO
import XCTest
@testable import DropConvert

final class BackgroundRemovalTests: XCTestCase {
    func testRegistryOffersBackgroundRemovalOnlyForImages() {
        let image = InputFile(url: URL(fileURLWithPath: "/sample.png"), detectedType: .png)
        let pdf = InputFile(url: URL(fileURLWithPath: "/sample.pdf"), detectedType: .pdf)
        if #available(macOS 14.0, *) {
            XCTAssertTrue(ConversionRegistry().outputFormats(for: image).contains(.transparentPNG))
        } else {
            XCTAssertFalse(ConversionRegistry().outputFormats(for: image).contains(.transparentPNG))
        }
        XCTAssertFalse(ConversionRegistry().outputFormats(for: pdf).contains(.transparentPNG))
        XCTAssertEqual(SupportedFormat.transparentPNG.contentType, .png)
        XCTAssertEqual(SupportedFormat.transparentPNG.fileExtension, "png")
    }

    func testOutputPreservesOriginalAndAvoidsExistingCutout() throws {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: directory) }
        let input = directory.appendingPathComponent("사진.png")
        let existing = directory.appendingPathComponent("사진-누끼.png")
        try Data("original".utf8).write(to: input)
        try Data("existing".utf8).write(to: existing)
        let staged = directory.appendingPathComponent("staged.png")
        let result = Data("cutout".utf8)
        try result.write(to: staged)
        let output = try FileOutputManager().publish(staged, for: ConversionRequest(
            input: InputFile(url: input, detectedType: .png), outputFormat: .transparentPNG,
            outputDirectory: directory
        ))
        XCTAssertEqual(output.lastPathComponent, "사진-누끼 (2).png")
        XCTAssertEqual(try Data(contentsOf: output), result)
        XCTAssertEqual(try Data(contentsOf: input), Data("original".utf8))
        XCTAssertEqual(try Data(contentsOf: existing), Data("existing".utf8))
    }

    func testUnreadableInputDoesNotLeaveOutput() throws {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: directory) }
        let input = directory.appendingPathComponent("broken.jpg")
        let output = directory.appendingPathComponent("result.png")
        try Data("not an image".utf8).write(to: input)
        XCTAssertThrowsError(try BackgroundRemover().convert(input: input, output: output))
        XCTAssertFalse(FileManager.default.fileExists(atPath: output.path))
    }

    // Supply a real photo to exercise Vision rather than mocking segmentation.
    func testRealPhotoHasTransparentBackgroundAndVisibleSubject() throws {
        guard #available(macOS 14.0, *) else { throw XCTSkip("macOS 14 required") }
        guard let path = ProcessInfo.processInfo.environment["DROPCONVERT_BACKGROUND_TEST_IMAGE"] else {
            throw XCTSkip("Set DROPCONVERT_BACKGROUND_TEST_IMAGE to a real photo")
        }
        let input = URL(fileURLWithPath: path)
        let original = try Data(contentsOf: input)
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: directory) }
        let result = try ConversionManager().convert(ConversionRequest(
            input: InputFile(url: input, detectedType: .jpeg), outputFormat: .transparentPNG,
            outputDirectory: directory
        ))
        let bitmap = try XCTUnwrap(NSBitmapImageRep(data: Data(contentsOf: result.output)))
        let source = try XCTUnwrap(NSBitmapImageRep(data: original))
        XCTAssertEqual(bitmap.pixelsWide, source.pixelsWide)
        XCTAssertEqual(bitmap.pixelsHigh, source.pixelsHigh)
        XCTAssertTrue(bitmap.hasAlpha)
        var transparent = 0
        var opaque = 0
        for y in stride(from: 0, to: bitmap.pixelsHigh, by: 4) {
            for x in stride(from: 0, to: bitmap.pixelsWide, by: 4) {
                let alpha = try XCTUnwrap(bitmap.colorAt(x: x, y: y)).alphaComponent
                if alpha < 0.05 { transparent += 1 }
                if alpha > 0.95 { opaque += 1 }
            }
        }
        XCTAssertGreaterThan(transparent, 100)
        XCTAssertGreaterThan(opaque, 100)
        XCTAssertEqual(try Data(contentsOf: input), original)
        // Keep a reviewable result when explicitly requested by the local test runner.
        if let outputPath = ProcessInfo.processInfo.environment["DROPCONVERT_BACKGROUND_TEST_OUTPUT"] {
            try Data(contentsOf: result.output).write(to: URL(fileURLWithPath: outputPath))
        }

        let rotated = directory.appendingPathComponent("rotated.jpg")
        let imageSource = try XCTUnwrap(CGImageSourceCreateWithURL(input as CFURL, nil))
        let image = try XCTUnwrap(CGImageSourceCreateImageAtIndex(imageSource, 0, nil))
        let destination = try XCTUnwrap(CGImageDestinationCreateWithURL(rotated as CFURL, "public.jpeg" as CFString, 1, nil))
        CGImageDestinationAddImage(destination, image, [kCGImagePropertyOrientation: 6] as CFDictionary)
        XCTAssertTrue(CGImageDestinationFinalize(destination))
        let rotatedOutput = directory.appendingPathComponent("rotated.png")
        try BackgroundRemover().convert(input: rotated, output: rotatedOutput)
        let rotatedBitmap = try XCTUnwrap(NSBitmapImageRep(data: Data(contentsOf: rotatedOutput)))
        XCTAssertEqual(rotatedBitmap.pixelsWide, source.pixelsHigh)
        XCTAssertEqual(rotatedBitmap.pixelsHigh, source.pixelsWide)
    }
}
