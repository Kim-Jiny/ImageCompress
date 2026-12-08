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
        guard let cgImage = Self.makeThumbnail(from: source, maxPixelSize: Int(max(targetWidth, targetHeight))) else {
            return .failure(.resizeFailed)
        }

        return Self.encode(cgImage, compressionQuality: quality.compressionQuality, format: format)
    }

    func compress(
        _ imageData: Data,
        targetBytes: Int,
        size: ImageSize,
        format: ImageFormat
    ) -> Result<Data, ImageProcessingError> {

        guard targetBytes > 0,
              let source = Self.makeSource(from: imageData),
              let originalSize = Self.pixelSize(of: source) else {
            return .failure(.invalidImageData)
        }

        let targetWidth = max(1, size.width.rounded())
        let targetHeight = max(1, size.height.rounded())

        // 이미 목표 이하이고 손댈 것이 없으면 원본을 그대로 쓴다. (재인코딩하면 오히려 커질 수 있다)
        if targetWidth >= originalSize.width,
           targetHeight >= originalSize.height,
           imageData.count <= targetBytes,
           Self.sourceMatches(source, format: format) {
            return .success(imageData)
        }

        var maxPixel = Int(max(targetWidth, targetHeight))
        var smallestAttempt: Data?

        // 품질만으로 안 맞으면 해상도를 20%씩 줄여 다시 시도한다.
        for _ in 0..<12 {
            guard let cgImage = Self.makeThumbnail(from: source, maxPixelSize: maxPixel) else {
                return .failure(.resizeFailed)
            }

            let attempt = autoreleasepool { Self.fit(cgImage, to: targetBytes, format: format) }
            if let data = attempt.data {
                return .success(data)
            }
            smallestAttempt = attempt.smallest ?? smallestAttempt

            let next = Int(Double(maxPixel) * 0.8)
            guard next >= 64, next < maxPixel else { break }
            maxPixel = next
        }

        // 끝내 못 맞추면 가장 작게 만든 결과를 돌려준다.
        if let smallestAttempt {
            return .success(smallestAttempt)
        }
        return .failure(.compressionFailed)
    }

    func applyMetadata(from original: Data, to processed: Data) -> Data? {
        guard let originalSource = Self.makeSource(from: original),
              let originalProperties = CGImageSourceCopyPropertiesAtIndex(originalSource, 0, nil) as? [CFString: Any],
              let processedSource = Self.makeSource(from: processed),
              let type = CGImageSourceGetType(processedSource) else {
            return nil
        }

        var carried: [CFString: Any] = [:]
        let keys: [CFString] = [
            kCGImagePropertyExifDictionary, kCGImagePropertyExifAuxDictionary,
            kCGImagePropertyGPSDictionary, kCGImagePropertyIPTCDictionary,
            kCGImagePropertyTIFFDictionary, kCGImagePropertyMakerAppleDictionary
        ]
        for key in keys {
            if let value = originalProperties[key] { carried[key] = value }
        }

        // 회전은 이미 픽셀에 반영돼 있다. 방향/크기를 그대로 가져오면 이중으로 돌아가거나 값이 어긋난다.
        if var tiff = carried[kCGImagePropertyTIFFDictionary] as? [CFString: Any] {
            tiff[kCGImagePropertyTIFFOrientation] = nil
            carried[kCGImagePropertyTIFFDictionary] = tiff
        }
        if var exif = carried[kCGImagePropertyExifDictionary] as? [CFString: Any] {
            exif[kCGImagePropertyExifPixelXDimension] = nil
            exif[kCGImagePropertyExifPixelYDimension] = nil
            carried[kCGImagePropertyExifDictionary] = exif
        }

        guard !carried.isEmpty else { return processed }

        let output = NSMutableData()
        guard let destination = CGImageDestinationCreateWithData(output as CFMutableData, type, 1, nil) else {
            return nil
        }
        CGImageDestinationAddImageFromSource(destination, processedSource, 0, carried as CFDictionary)
        guard CGImageDestinationFinalize(destination), output.length > 0 else { return nil }
        return output as Data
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

    private static func makeThumbnail(from source: CGImageSource, maxPixelSize: Int) -> CGImage? {
        let options: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true,   // EXIF 회전 반영
            kCGImageSourceShouldCacheImmediately: true,
            kCGImageSourceThumbnailMaxPixelSize: max(1, maxPixelSize)
        ]
        return CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary)
    }

    private static func sourceMatches(_ source: CGImageSource, format: ImageFormat) -> Bool {
        guard let type = CGImageSourceGetType(source) as String? else { return false }
        switch format {
        case .jpeg: return type == UTType.jpeg.identifier
        case .png:  return type == UTType.png.identifier
        case .heic: return type == UTType.heic.identifier
        }
    }

    /// 한 해상도에서 목표 용량 이하가 되는 가장 높은 품질을 찾는다.
    /// - Returns: data는 목표를 맞춘 결과(못 맞추면 nil), smallest는 이 해상도에서 만든 가장 작은 결과
    private static func fit(
        _ cgImage: CGImage,
        to targetBytes: Int,
        format: ImageFormat
    ) -> (data: Data?, smallest: Data?) {

        // PNG는 무손실이라 품질을 조절할 수 없다. 해상도만 줄일 수 있다.
        if format == .png {
            guard case .success(let png) = encode(cgImage, compressionQuality: 1, format: .png) else {
                return (nil, nil)
            }
            return (png.count <= targetBytes ? png : nil, png)
        }

        var high = 0.95
        var low = 0.05

        guard case .success(let best) = encode(cgImage, compressionQuality: high, format: format) else {
            return (nil, nil)
        }
        if best.count <= targetBytes { return (best, best) }

        guard case .success(let floor) = encode(cgImage, compressionQuality: low, format: format) else {
            return (nil, nil)
        }
        // 최저 품질로도 크면 이 해상도로는 못 맞춘다.
        if floor.count > targetBytes { return (nil, floor) }

        var result = floor
        for _ in 0..<7 {
            let mid = (low + high) / 2
            guard case .success(let candidate) = encode(cgImage, compressionQuality: mid, format: format) else { break }
            if candidate.count <= targetBytes {
                result = candidate
                low = mid
            } else {
                high = mid
            }
        }
        return (result, result)
    }

    /// CGImage를 지정 포맷으로 인코딩한다.
    /// 원본 CGImage에서 새로 쓰기 때문에 EXIF/GPS 등 메타데이터는 결과물에 포함되지 않는다.
    private static func encode(
        _ cgImage: CGImage,
        compressionQuality: Double,
        format: ImageFormat
    ) -> Result<Data, ImageProcessingError> {

        let outputData = NSMutableData()
        let type: CFString
        switch format {
        case .jpeg: type = UTType.jpeg.identifier as CFString
        case .png:  type = UTType.png.identifier as CFString
        case .heic: type = UTType.heic.identifier as CFString
        }

        guard let destination = CGImageDestinationCreateWithData(outputData as CFMutableData, type, 1, nil) else {
            return .failure(.compressionFailed)
        }

        var properties: [CFString: Any] = [:]
        if format != .png {
            // PNG는 무손실이라 품질 값을 적용할 수 없다.
            properties[kCGImageDestinationLossyCompressionQuality] = compressionQuality
        }

        CGImageDestinationAddImage(destination, cgImage, properties as CFDictionary)

        guard CGImageDestinationFinalize(destination), outputData.length > 0 else {
            return .failure(.compressionFailed)
        }

        return .success(outputData as Data)
    }
}
