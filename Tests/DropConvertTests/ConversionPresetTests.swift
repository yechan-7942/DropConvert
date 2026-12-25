import AppKit
import PDFKit
import XCTest
@testable import DropConvert

final class ConversionPresetTests: XCTestCase {
    @MainActor
    func testRemembersLastSuccessfulFormatWithKoreanNamesAndOutputCollisions() async throws {
        let suite = "DropConvertTests.\(UUID().uuidString)"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(suite, isDirectory: true)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: directory) }

        let input = directory.appendingPathComponent("회의 자료.png")
        let bitmap = try XCTUnwrap(NSBitmapImageRep(
            bitmapDataPlanes: nil, pixelsWide: 16, pixelsHigh: 16, bitsPerSample: 8,
            samplesPerPixel: 4, hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB,
            bytesPerRow: 0, bitsPerPixel: 0
        ))
        bitmap.setColor(NSColor(deviceRed: 0, green: 0, blue: 1, alpha: 1), atX: 0, y: 0)
        let original = try XCTUnwrap(bitmap.representation(using: .png, properties: [:]))
        try original.write(to: input)
        let existing = directory.appendingPathComponent("회의 자료.pdf")
        let existingData = Data("existing output".utf8)
        try existingData.write(to: existing)

        let model = ConversionViewModel(defaults: defaults)
        model.add(urls: [input])
        XCTAssertEqual(model.selectedFormat, .jpeg)
        model.selectedFormat = .pdf
        await model.convert()

        let output = try XCTUnwrap(model.lastResult?.output)
        XCTAssertEqual(output.lastPathComponent, "회의 자료 (2).pdf")
        XCTAssertEqual(PDFDocument(url: output)?.pageCount, 1)
        XCTAssertEqual(try Data(contentsOf: existing), existingData)
        XCTAssertEqual(try Data(contentsOf: input), original)

        let reopened = ConversionViewModel(defaults: try XCTUnwrap(UserDefaults(suiteName: suite)))
        reopened.add(urls: [output])
        XCTAssertEqual(reopened.selectedFormat, .jpeg)
        reopened.add(urls: [input])
        XCTAssertEqual(reopened.selectedFormat, .pdf)

        let broken = directory.appendingPathComponent("손상 파일.png")
        try Data("not an image".utf8).write(to: broken)
        reopened.add(urls: [broken])
        reopened.selectedFormat = .jpeg
        await reopened.convert()
        XCTAssertNotNil(reopened.errorMessage)
        XCTAssertNil(reopened.lastResult)
        reopened.add(urls: [input])
        XCTAssertEqual(reopened.selectedFormat, .pdf)
    }
}
