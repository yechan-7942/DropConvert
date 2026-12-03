import CoreImage
import Foundation
import Vision

struct BackgroundRemover {
    func convert(input: URL, output: URL) throws {
        guard #available(macOS 14.0, *) else {
            throw ConversionError.conversionFailed("배경 제거에는 macOS 14 이상이 필요합니다.")
        }
        // Vision reads EXIF orientation and keeps the full canvas for the masked image.
        let handler = VNImageRequestHandler(url: input, options: [:])
        let request = VNGenerateForegroundInstanceMaskRequest()
        try handler.perform([request])
        guard let observation = request.results?.first, !observation.allInstances.isEmpty else {
            throw ConversionError.conversionFailed("사진에서 분리할 피사체를 찾지 못했습니다. 배경과 구분되는 사진으로 다시 시도해 주세요.")
        }
        let buffer = try observation.generateMaskedImage(
            ofInstances: observation.allInstances, from: handler, croppedToInstancesExtent: false
        )
        let image = CIImage(cvPixelBuffer: buffer)
        guard let data = CIContext().pngRepresentation(
            of: image, format: .RGBA8, colorSpace: CGColorSpaceCreateDeviceRGB()
        ) else {
            throw ConversionError.conversionFailed("배경 제거 결과를 PNG로 만들지 못했습니다.")
        }
        try data.write(to: output, options: .withoutOverwriting)
    }
}
