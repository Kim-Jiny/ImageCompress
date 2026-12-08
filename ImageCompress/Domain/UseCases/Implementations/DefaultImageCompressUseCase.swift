//
//  DefaultImageCompressUseCase.swift
//  ImageCompress
//
//  Created by Clean Architecture Refactoring
//

import Foundation

/// 이미지 압축 UseCase 기본 구현
/// Domain Layer - UIKit 무의존, Repository를 통해 처리
final class DefaultImageCompressUseCase: ImageCompressUseCase {

    // MARK: - Dependencies
    private let imageProcessingRepository: ImageProcessingRepository
    private let settingsRepository: SettingsRepository

    /// 이미지 처리 전용 직렬 큐. 여러 장을 동시에 디코딩하면 메모리 피크가 겹쳐 강제 종료로 이어진다.
    private let processingQueue = DispatchQueue(label: "com.imagecompress.processing", qos: .userInitiated)

    // MARK: - Init
    init(
        imageProcessingRepository: ImageProcessingRepository,
        settingsRepository: SettingsRepository
    ) {
        self.imageProcessingRepository = imageProcessingRepository
        self.settingsRepository = settingsRepository
    }

    // MARK: - ImageCompressUseCase

    func process(
        _ image: CompressedImage,
        qualityLevel: Int,
        sizeLevel: Int,
        targetBytes: Int?
    ) -> Result<CompressedImage, ImageProcessingError> {

        let quality = ImageQuality.from(level: qualityLevel)
        let format = settingsRepository.imageFormat

        guard let originalSize = imageProcessingRepository.getImageSize(from: image.originalData) else {
            return .failure(.invalidImageData)
        }

        let targetSize = originalSize.scaled(by: ImageSize.scaleFactor(for: sizeLevel))

        let result: Result<Data, ImageProcessingError>
        if let targetBytes {
            result = imageProcessingRepository.compress(
                image.originalData,
                targetBytes: targetBytes,
                size: targetSize,
                format: format
            )
        } else {
            result = imageProcessingRepository.compress(
                image.originalData,
                quality: quality,
                size: targetSize,
                format: format
            )
        }

        switch result {
        case .success(let data):
            var updated = image
            updated.compressedData = data
            updated.quality = quality
            // 목표 용량 모드는 해상도를 줄였을 수 있어 결과물에서 실제 크기를 다시 읽는다.
            updated.size = targetBytes != nil
                ? (imageProcessingRepository.getImageSize(from: data) ?? targetSize)
                : targetSize
            updated.format = format
            return .success(updated)

        case .failure(let error):
            return .failure(error)
        }
    }

    func process(
        _ images: [CompressedImage],
        qualityLevel: Int,
        sizeLevel: Int,
        targetBytes: Int?,
        completion: @escaping ([CompressedImage]) -> Void
    ) {
        guard !images.isEmpty else {
            DispatchQueue.main.async { completion([]) }
            return
        }

        processingQueue.async { [weak self] in
            guard let self else { return }

            var output: [CompressedImage] = []
            output.reserveCapacity(images.count)

            for image in images {
                // 장마다 풀에서 비우지 않으면 디코딩 버퍼가 루프가 끝날 때까지 쌓인다.
                autoreleasepool {
                    switch self.process(image, qualityLevel: qualityLevel, sizeLevel: sizeLevel, targetBytes: targetBytes) {
                    case .success(let updated):
                        output.append(updated)
                    case .failure:
                        // 실패한 장은 직전 상태를 유지해 개수/순서를 보존한다.
                        output.append(image)
                    }
                }
            }

            DispatchQueue.main.async { completion(output) }
        }
    }
}
