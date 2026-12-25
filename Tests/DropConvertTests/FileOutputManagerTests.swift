import Darwin
import XCTest
@testable import DropConvert

final class FileOutputManagerTests: XCTestCase {
    @MainActor
    func testConcurrentPublicationKeepsExistingFileAndBothResults() async throws {
        let directory = try temporaryDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        let request = request(in: directory)
        let existing = directory.appendingPathComponent("회의 자료.jpg")
        let original = Data("existing".utf8)
        try original.write(to: existing)

        let first = directory.appendingPathComponent("first.jpg")
        let second = directory.appendingPathComponent("second.jpg")
        let firstData = Data("first".utf8)
        let secondData = Data("second".utf8)
        try firstData.write(to: first)
        try secondData.write(to: second)

        let firstSave = Task.detached { try FileOutputManager().publish(first, for: request) }
        let secondSave = Task.detached { try FileOutputManager().publish(second, for: request) }
        let firstOutput = try await firstSave.value
        let secondOutput = try await secondSave.value
        XCTAssertEqual(Set([firstOutput.lastPathComponent, secondOutput.lastPathComponent]),
                       Set(["회의 자료 (2).jpg", "회의 자료 (3).jpg"]))
        XCTAssertEqual(try Data(contentsOf: firstOutput), firstData)
        XCTAssertEqual(try Data(contentsOf: secondOutput), secondData)
        XCTAssertEqual(try Data(contentsOf: existing), original)
    }

    func testConversionDistinguishesReadAndWritePermissionsFromCorruptInput() throws {
        guard geteuid() != 0 else { throw XCTSkip("권한 검사는 일반 사용자로 실행해야 합니다.") }
        let directory = try temporaryDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        let request = request(in: directory)
        let input = request.input.url
        let manager = ConversionManager()
        try Data("not a PNG".utf8).write(to: input)

        try FileManager.default.setAttributes([.posixPermissions: 0o000], ofItemAtPath: input.path)
        XCTAssertThrowsError(try manager.convert(request)) { error in
            guard case ConversionError.inputPermissionDenied = error else { return XCTFail("\(error)") }
        }
        try FileManager.default.setAttributes([.posixPermissions: 0o600], ofItemAtPath: input.path)

        do {
            try FileManager.default.setAttributes([.posixPermissions: 0o500], ofItemAtPath: directory.path)
            defer { try? FileManager.default.setAttributes([.posixPermissions: 0o700], ofItemAtPath: directory.path) }
            XCTAssertThrowsError(try manager.convert(request)) { error in
                guard case ConversionError.outputPermissionDenied = error else { return XCTFail("\(error)") }
            }
        }

        XCTAssertThrowsError(try manager.convert(request)) { error in
            guard case ConversionError.conversionFailed(let reason) = error else { return XCTFail("\(error)") }
            XCTAssertTrue(reason.contains("손상"))
        }
        XCTAssertEqual(try FileManager.default.contentsOfDirectory(atPath: directory.path), [input.lastPathComponent])
    }

    private func request(in directory: URL) -> ConversionRequest {
        ConversionRequest(
            input: InputFile(url: directory.appendingPathComponent("회의 자료.png"), detectedType: .png),
            outputFormat: .jpeg, outputDirectory: directory
        )
    }

    private func temporaryDirectory() throws -> URL {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: false)
        return directory
    }
}
