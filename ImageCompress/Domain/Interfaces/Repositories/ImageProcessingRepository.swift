//
//  ImageProcessingRepository.swift
//  ImageCompress
//
//  Created by Clean Architecture Refactoring
//

import Foundation

/// 이미지 처리 에러
enum ImageProcessingError: Error {
    case invalidImageData
    case compressionFailed
    case resizeFailed
    case metadataRemovalFailed

    var localizedDescription: String {
        switch self {
        case .invalidImageData:
            return "Invalid image data"
        case .compressionFailed:
            return "Image compression failed"
        case .resizeFailed:
            return "Image resize failed"
        case .metadataRemovalFailed:
            return "Metadata removal failed"
        }
    }
}

/// 이미지 처리 인터페이스
/// Domain Layer - UIKit 처리는 Data Layer 구현체에서
protocol ImageProcessingRepository {
    /// 이미지 압축 (품질 조절)
    func compress(
        _ imageData: Data,
        quality: ImageQuality,
        size: ImageSize,
        format: ImageFormat
    ) -> Result<Data, ImageProcessingError>

    /// 결과가 targetBytes 이하가 되도록 품질을 맞춰 압축한다.
    /// 품질을 최소까지 낮춰도 크면 해상도를 단계적으로 줄인다. 그래도 못 맞추면 가능한 가장 작은 결과를 돌려준다.
    func compress(
        _ imageData: Data,
        targetBytes: Int,
        size: ImageSize,
        format: ImageFormat
    ) -> Result<Data, ImageProcessingError>

    /// 원본의 EXIF/GPS 등 메타데이터를 처리된 이미지에 입혀 돌려준다.
    /// 처리된 이미지는 이미 회전이 픽셀에 반영돼 있으므로 방향/크기 정보는 가져오지 않는다.
    func applyMetadata(from original: Data, to processed: Data) -> Data?

    /// 이미지 데이터에서 크기 추출
    func getImageSize(from data: Data) -> ImageSize?

    /// 메타데이터 제거
    func removeMetadata(from data: Data) -> Data?
}
