//
//  DefaultImageConversionRepository.swift
//  ImageCompress
//
//  Created by Clean Architecture
//

import Foundation
import Photos

/// 이미지 변환 Repository 구현체
/// Data Layer - 실제 변환은 ImageProcessingRepository(ImageIO)에 위임한다.
final class DefaultImageConversionRepository: ImageConversionRepository {

    private let processingRepository: ImageProcessingRepository

    init(processingRepository: ImageProcessingRepository = DefaultImageProcessingRepository()) {
        self.processingRepository = processingRepository
    }

    // MARK: - ImageConversionRepository

    func convert(
        imageData: Data,
        to format: ImageFormat,
        quality: ImageQuality
    ) -> Result<Data, Error> {

        guard let size = processingRepository.getImageSize(from: imageData) else {
            return .failure(ImageConversionError.invalidImageData)
        }

        // 크기는 그대로 두고 포맷/품질만 바꾼다.
        switch processingRepository.compress(imageData, quality: quality, size: size, format: format) {
        case .success(let data):
            return .success(data)
        case .failure(let error):
            return .failure(error == .invalidImageData
                            ? ImageConversionError.invalidImageData
                            : ImageConversionError.conversionFailed)
        }
    }

    func saveToPhotoLibrary(
        imageData: Data,
        filename: String,
        completion: @escaping (Result<Void, Error>) -> Void
    ) {
        guard !imageData.isEmpty else {
            finishOnMain(completion, .failure(ImageConversionError.invalidImageData))
            return
        }

        guard PHPhotoLibrary.authorizationStatus(for: .addOnly) != .denied else {
            finishOnMain(completion, .failure(ImageConversionError.permissionDenied))
            return
        }

        PHPhotoLibrary.shared().performChanges {
            let request = PHAssetCreationRequest.forAsset()
            let options = PHAssetResourceCreationOptions()
            options.originalFilename = filename
            // 변환된 바이트를 그대로 기록해야 변환 결과(포맷/용량)가 보존된다.
            request.addResource(with: .photo, data: imageData, options: options)
        } completionHandler: { [weak self] success, error in
            self?.finishOnMain(completion, success ? .success(()) : .failure(error ?? ImageConversionError.saveFailed))
        }
    }

    // MARK: - Private

    private func finishOnMain(
        _ completion: @escaping (Result<Void, Error>) -> Void,
        _ result: Result<Void, Error>
    ) {
        if Thread.isMainThread {
            completion(result)
        } else {
            DispatchQueue.main.async { completion(result) }
        }
    }
}
