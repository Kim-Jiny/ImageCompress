//
//  ImageConversionRepository.swift
//  ImageCompress
//
//  Created by Clean Architecture
//

import Foundation

/// 이미지 변환 Repository 인터페이스
/// Domain Layer - 이미지 포맷 변환 추상화
protocol ImageConversionRepository {
    /// 이미지 데이터를 지정된 포맷으로 변환한다. (동기, 호출 스레드에서 실행)
    func convert(
        imageData: Data,
        to format: ImageFormat,
        quality: ImageQuality
    ) -> Result<Data, Error>

    /// 이미지를 사진 라이브러리에 저장한다. completion은 메인 스레드에서 호출된다.
    func saveToPhotoLibrary(
        imageData: Data,
        filename: String,
        completion: @escaping (Result<Void, Error>) -> Void
    )
}

/// 이미지 변환 에러
enum ImageConversionError: LocalizedError {
    case invalidImageData
    case conversionFailed
    case unsupportedFormat
    case saveFailed
    case permissionDenied

    var errorDescription: String? {
        switch self {
        case .invalidImageData:
            return NSLocalizedString("error_invalid_image", comment: "")
        case .conversionFailed:
            return NSLocalizedString("error_conversion_failed", comment: "")
        case .unsupportedFormat:
            return NSLocalizedString("error_unsupported_format", comment: "")
        case .saveFailed:
            return NSLocalizedString("error_save_failed", comment: "")
        case .permissionDenied:
            return NSLocalizedString("photo_permission_body", comment: "")
        }
    }
}
