//
//  DefaultImageProcessingRepository.swift
//  ImageCompress
//
//  Created by Clean Architecture Refactoring
//

import Foundation
import ImageIO
import CoreGraphics
import UniformTypeIdentifiers

/// 이미지 처리 Repository 구현체
/// Data Layer - ImageIO 기반. UIKit/UIGraphics 컨텍스트를 쓰지 않아 메모리 사용량이 낮고
/// 백그라운드 스레드에서 안전하게 호출할 수 있다.
final class DefaultImageProcessingRepository: ImageProcessingRepository {

    // MARK: - ImageProcessingRepository

    func compress(
        _ imageData: Data,
        quality: ImageQuality,
        size: ImageSize,
        format: ImageFormat
    ) -> Result<Data, ImageProcessingError> {

        guard let source = Self.makeSource(from: imageData),
              let originalSize = Self.pixelSize(of: source) else {
            return .failure(.invalidImageData)
        }

        let targetWidth = max(1, size.width.rounded())
        let targetHeight = max(1, size.height.rounded())

        // 원본 크기 + 원본 품질 + 포맷까지 동일하면 재인코딩 없이 원본을 그대로 돌려준다.
        if quality == .original,
           targetWidth >= originalSize.width,
           targetHeight >= originalSize.height,
           Self.sourceMatches(source, format: format) {
            return .success(imageData)
        }

        // ImageIO가 목표 크기로 곧바로 디코딩한다. 원본 해상도 비트맵을 만들지 않는다.
        let maxPixelSize = Int(max(targetWidth, targetHeight))
        let thumbnailOptions: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true,   // EXIF 회전 반영
            kCGImageSourceShouldCacheImmediately: true,
            kCGImageSourceThumbnailMaxPixelSize: maxPixelSize
        ]

        guard let cgImage = CGImageSourceCreateThumbnailAtIndex(source, 0, thumbnailOptions as CFDictionary) else {
            return .failure(.resizeFailed)
        }

        return Self.encode(cgImage, quality: quality, format: format)
    }

    func getImageSize(from data: Data) -> ImageSize? {
        guard let source = Self.makeSource(from: data) else { return nil }
        return Self.pixelSize(of: source)
    }

    func removeMetadata(from data: Data) -> Data? {
        guard let source = Self.makeSource(from: data),
              let type = CGImageSourceGetType(source) else { return nil }

        let outputData = NSMutableData()
        guard let destination = CGImageDestinationCreateWithData(outputData as CFMutableData, type, 1, nil) else {
            return nil
        }

        // properties에 nil을 넘기면 원본 메타데이터가 그대로 복사된다.
        // 지우려는 딕셔너리를 kCFNull로 명시해야 실제로 제거된다.
        // kCFNull은 Swift에서 암시적 옵셔널(CFNull!)이라 명시적으로 언래핑해야 한다.
        let null: CFNull = kCFNull
        let stripped: [CFString: Any] = [
            kCGImagePropertyExifDictionary: null,
            kCGImagePropertyExifAuxDictionary: null,
            kCGImagePropertyGPSDictionary: null,
            kCGImagePropertyIPTCDictionary: null,
            kCGImagePropertyTIFFDictionary: null,
            kCGImagePropertyMakerAppleDictionary: null
        ]

        CGImageDestinationAddImageFromSource(destination, source, 0, stripped as CFDictionary)
        guard CGImageDestinationFinalize(destination), outputData.length > 0 else { return nil }

        return outputData as Data
    }

    // MARK: - Private Helpers

    private static func makeSource(from data: Data) -> CGImageSource? {
        CGImageSourceCreateWithData(data as CFData, [kCGImageSourceShouldCache: false] as CFDictionary)
    }

    /// 헤더만 읽어 픽셀 크기를 구한다. 전체 디코딩이 일어나지 않는다.
    private static func pixelSize(of source: CGImageSource) -> ImageSize? {
        guard let properties = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any],
              let width = properties[kCGImagePropertyPixelWidth] as? Double,
              let height = properties[kCGImagePropertyPixelHeight] as? Double,
              width > 0, height > 0 else {
            return nil
        }

        // EXIF orientation 5~8은 가로/세로가 뒤바뀐 상태로 저장되어 있다.
        let orientation = (properties[kCGImagePropertyOrientation] as? UInt32) ?? 1
        let isRotated = (5...8).contains(Int(orientation))

        return isRotated
            ? ImageSize(width: height, height: width)
            : ImageSize(width: width, height: height)
    }

    private static func sourceMatches(_ source: CGImageSource, format: ImageFormat) -> Bool {
        guard let type = CGImageSourceGetType(source) as String? else { return false }
        switch format {
        case .jpeg: return type == UTType.jpeg.identifier
        case .png:  return type == UTType.png.identifier
        }
    }

    /// CGImage를 지정 포맷으로 인코딩한다.
    /// 원본 CGImage에서 새로 쓰기 때문에 EXIF/GPS 등 메타데이터는 결과물에 포함되지 않는다.
    private static func encode(
        _ cgImage: CGImage,
        quality: ImageQuality,
        format: ImageFormat
    ) -> Result<Data, ImageProcessingError> {

        let outputData = NSMutableData()
        let type: CFString = (format == .png)
            ? UTType.png.identifier as CFString
            : UTType.jpeg.identifier as CFString

        guard let destination = CGImageDestinationCreateWithData(outputData as CFMutableData, type, 1, nil) else {
            return .failure(.compressionFailed)
        }

        var properties: [CFString: Any] = [:]
        if format == .jpeg {
            // PNG는 무손실이라 품질 값을 적용할 수 없다.
            properties[kCGImageDestinationLossyCompressionQuality] = quality.compressionQuality
        }

        CGImageDestinationAddImage(destination, cgImage, properties as CFDictionary)

        guard CGImageDestinationFinalize(destination), outputData.length > 0 else {
            return .failure(.compressionFailed)
        }

        return .success(outputData as Data)
    }
}
