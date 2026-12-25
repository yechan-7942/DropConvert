import Foundation
import UniformTypeIdentifiers

enum SupportedFormat: String, CaseIterable, Identifiable, Sendable {
    case pdf, png, jpeg, docx, hwp, transparentPNG

    var id: String { rawValue }
    var displayName: String {
        switch self {
        case .pdf: "PDF"
        case .png: "PNG"
        case .jpeg: "JPG"
        case .docx: "Word (.docx)"
        case .hwp: "한글 (.hwp)"
        case .transparentPNG: "배경 제거 (PNG)"
        }
    }
    var fileExtension: String {
        switch self {
        case .jpeg: "jpg"
        case .transparentPNG: "png"
        default: rawValue
        }
    }
    var contentType: UTType {
        switch self {
        case .pdf: .pdf
        case .png, .transparentPNG: .png
        case .jpeg: .jpeg
        case .docx: UTType(filenameExtension: "docx") ?? .data
        case .hwp: UTType(filenameExtension: "hwp") ?? .data
        }
    }
}

struct InputFile: Identifiable, Hashable, Sendable {
    let id = UUID()
    let url: URL
    let detectedType: UTType?

    var fileName: String { url.lastPathComponent }
    var isHWP: Bool { url.pathExtension.lowercased() == "hwp" }
    var isWord: Bool {
        url.pathExtension.lowercased() == "docx" ||
        detectedType?.identifier == "org.openxmlformats.wordprocessingml.document"
    }
    var sourceFormat: String {
        isHWP ? "한글 문서 (HWP)" : (detectedType?.localizedDescription ?? url.pathExtension.uppercased())
    }
}

struct ConversionRequest: Sendable {
    let input: InputFile
    let outputFormat: SupportedFormat
    let outputDirectory: URL
}

struct ConversionResult: Identifiable, Sendable {
    let id = UUID()
    let input: URL
    let output: URL
    var notice: String? = nil
}

enum ConversionError: LocalizedError {
    case unsupportedInput
    case unsupportedConversion
    case inputPermissionDenied
    case outputPermissionDenied
    case conversionFailed(String)

    var errorDescription: String? {
        switch self {
        case .unsupportedInput: "지원하지 않는 입력 파일 형식입니다."
        case .unsupportedConversion: "현재 설치된 변환 엔진으로 지원하지 않는 변환입니다."
        case .inputPermissionDenied: "원본 파일을 읽을 권한이 없습니다. 파일과 폴더의 접근 권한을 확인해 주세요."
        case .outputPermissionDenied: "원본 폴더에 결과를 저장할 권한이 없습니다. 쓰기 가능한 폴더에 원본을 복사한 뒤 다시 시도해 주세요."
        case .conversionFailed(let reason): reason
        }
    }

    static func isPermissionError(_ error: any Error) -> Bool {
        let error = error as NSError
        switch error.domain {
        case NSCocoaErrorDomain:
            return [CocoaError.fileReadNoPermission, .fileWriteNoPermission, .fileWriteVolumeReadOnly]
                .contains(CocoaError.Code(rawValue: error.code))
        case NSPOSIXErrorDomain:
            return [Int(EACCES), Int(EPERM), Int(EROFS)].contains(error.code)
        default:
            return false
        }
    }
}
