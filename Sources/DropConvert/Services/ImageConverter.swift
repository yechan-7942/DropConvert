import Foundation
import ImageIO
import UniformTypeIdentifiers
import CoreGraphics

struct ImageConverter {
    func convert(input: URL, output: URL, format: SupportedFormat) throws {
        guard let source = CGImageSourceCreateWithURL(input as CFURL, nil),
              let image = CGImageSourceCreateImageAtIndex(source, 0, nil) else {
            throw ConversionError.conversionFailed("이미지를 읽을 수 없습니다. 파일이 손상되었거나 실제 형식이 확장자와 다른지 확인해 주세요.")
        }
        guard let destination = CGImageDestinationCreateWithURL(
                output as CFURL, format.contentType.identifier as CFString, 1, nil
              ) else {
            throw ConversionError.conversionFailed("이미지 출력 파일을 만들 수 없습니다.")
        }
        CGImageDestinationAddImage(destination, image, nil)
        guard CGImageDestinationFinalize(destination) else {
            throw ConversionError.conversionFailed("이미지 변환에 실패했습니다.")
        }
    }
}
