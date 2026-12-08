//
//  DefaultImageSaveUseCase.swift
//  ImageCompress
//
//  Created by Clean Architecture Refactoring
//

import Foundation

/// 이미지 저장 UseCase 기본 구현
/// Domain Layer - UIKit 무의존, Repository를 통해 처리
final class DefaultImageSaveUseCase: ImageSaveUseCase {

    // MARK: - Dependencies
    private let imageRepository: ImageRepository
    private let imageProcessingRepository: ImageProcessingRepository
    private let settingsRepository: SettingsRepository

    // MARK: - Init
    init(
        imageRepository: ImageRepository,
        imageProcessingRepository: ImageProcessingRepository,
        settingsRepository: SettingsRepository
    ) {
        self.imageRepository = imageRepository
        self.imageProcessingRepository = imageProcessingRepository
        self.settingsRepository = settingsRepository
    }

    // MARK: - ImageSaveUseCase

    func save(_ image: CompressedImage, completion: @escaping (Result<Void, ImageRepositoryError>) -> Void) {
        var exported = image
        exported.compressedData = exportData(for: image)
        imageRepository.saveToPhotoLibrary(exported, completion: completion)
    }

    func exportData(for image: CompressedImage) -> Data {
        if settingsRepository.removesMetadata {
            return stripped(image).compressedData
        }

        // 원본 그대로인 경우는 메타데이터도 이미 그대로다.
        guard image.compressedData != image.originalData else { return image.compressedData }
        return imageProcessingRepository.applyMetadata(from: image.originalData, to: image.compressedData)
            ?? image.compressedData
    }

    /// 앨범 쓰기는 동시에 여러 건을 밀어넣어도 이득이 없고 실패율만 올라간다.
    /// 한 장씩 순차 저장하고 마지막에 집계 결과를 한 번만 통지한다.
    func saveAll(_ images: [CompressedImage], completion: @escaping (BatchSaveResult) -> Void) {
        guard !images.isEmpty else {
            finishOnMain(completion, BatchSaveResult(savedCount: 0, failedCount: 0))
            return
        }

        var saved = 0
        var failed = 0

        func saveNext(_ index: Int) {
            guard index < images.count else {
                finishOnMain(completion, BatchSaveResult(savedCount: saved, failedCount: failed))
                return
            }

            save(images[index]) { result in
                switch result {
                case .success: saved += 1
                case .failure: failed += 1
                }
                saveNext(index + 1)
            }
        }

        saveNext(0)
    }

    // MARK: - Private

    /// 메타데이터 제거는 최선 노력(best effort)으로 처리한다.
    /// 제거에 실패했다고 저장 자체를 실패시키면 사용자가 이유를 알 수 없다.
    private func stripped(_ image: CompressedImage) -> CompressedImage {
        guard let cleanedData = imageProcessingRepository.removeMetadata(from: image.compressedData),
              !cleanedData.isEmpty else {
            return image
        }

        var result = image
        result.compressedData = cleanedData
        return result
    }

    private func finishOnMain(_ completion: @escaping (BatchSaveResult) -> Void, _ result: BatchSaveResult) {
        if Thread.isMainThread {
            completion(result)
        } else {
            DispatchQueue.main.async { completion(result) }
        }
    }
}
