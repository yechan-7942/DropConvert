import Foundation
import UniformTypeIdentifiers

struct ConversionManager {
    private let outputManager = FileOutputManager()
    private let imageConverter = ImageConverter()
    private let pdfConverter = PDFConverter()

    func convert(_ request: ConversionRequest) throws -> ConversionResult {
        guard ConversionRegistry().outputFormats(for: request.input).contains(request.outputFormat) else {
            throw ConversionError.unsupportedConversion
        }
        try checkInput(request.input.url)
        let staging = try outputManager.stagingDirectory(in: request.outputDirectory)
        defer { try? FileManager.default.removeItem(at: staging) }
        let staged = staging.appendingPathComponent("result.\(request.outputFormat.fileExtension)")
        let inputType = request.input.detectedType
        var notice: String?
        if request.input.isHWP || request.input.isWord {
            let temporaryDirectory = FileManager.default.temporaryDirectory
                .appendingPathComponent(UUID().uuidString, isDirectory: true)
            try FileManager.default.createDirectory(
                at: temporaryDirectory, withIntermediateDirectories: true
            )
            defer { try? FileManager.default.removeItem(at: temporaryDirectory) }
            let generated: URL
            if request.input.isHWP {
                generated = try HWPConverter().convert(
                    input: request.input.url, format: request.outputFormat,
                    outputDirectory: temporaryDirectory
                )
            } else if request.outputFormat == .hwp {
                generated = try HWPExportConverter().convert(
                    input: request.input.url, outputDirectory: temporaryDirectory
                )
            } else if !LibreOfficeConverter.isAvailable {
                let converted = try FileeDocumentConverter().convert(
                    input: request.input.url, format: .pdf, directory: temporaryDirectory
                )
                generated = converted.output
                notice = converted.notice
            } else {
                generated = try LibreOfficeConverter().convertToPDF(
                    input: request.input.url, outputDirectory: temporaryDirectory
                )
            }
            do {
                try FileManager.default.moveItem(at: generated, to: staged)
            } catch where ConversionError.isPermissionError(error) {
                throw ConversionError.outputPermissionDenied
            }
        } else if request.outputFormat == .transparentPNG {
            try BackgroundRemover().convert(input: request.input.url, output: staged)
            notice = "배경이 투명한 PNG로 저장했습니다. 머리카락·반투명 물체의 가장자리는 결과를 확인해 주세요."
        } else if request.outputFormat == .pdf,
                  let inputType,
                  !inputType.conforms(to: .pdf) {
            try pdfConverter.convertImagesToPDF(inputs: [request.input.url], output: staged)
        } else if let inputType, inputType.conforms(to: .pdf) {
            try pdfConverter.convertPDF(input: request.input.url, output: staged, format: request.outputFormat)
        } else if inputType?.conforms(to: .image) == true {
            try imageConverter.convert(input: request.input.url, output: staged, format: request.outputFormat)
        } else {
            throw ConversionError.unsupportedConversion
        }
        let output = try outputManager.publish(staged, for: request)
        return ConversionResult(input: request.input.url, output: output, notice: notice)
    }

    private func checkInput(_ input: URL) throws {
        do {
            guard try input.resolvingSymlinksInPath().resourceValues(forKeys: [.isRegularFileKey])
                .isRegularFile == true else {
                throw ConversionError.unsupportedInput
            }
            try FileHandle(forReadingFrom: input).close()
        } catch where ConversionError.isPermissionError(error) {
            throw ConversionError.inputPermissionDenied
        }
    }
}
