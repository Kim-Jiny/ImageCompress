//
//  DefaultHEICConversionUseCase.swift
//  ImageCompress
//
//  Created by Clean Architecture
//

import Foundation

/// HEIC 변환 UseCase 구현체
/// Domain Layer - HEIC → JPEG/PNG 변환 로직
final class DefaultHEICConversionUseCase: HEICConversionUseCase {

    // MARK: - Dependencies
    private let conversionRepository: ImageConversionRepository

    /// 변환 전용 직렬 큐. 동시에 여러 장을 디코딩하면 메모리 피크가 겹쳐 강제 종료로 이어진다.
    private let conversionQueue = DispatchQueue(label: "com.imagecompress.conversion", qos: .userInitiated)

    // MARK: - Init
    init(conversionRepository: ImageConversionRepository) {
        self.conversionRepository = conversionRepository
    }

    // MARK: - HEICConversionUseCase

    func convertBatch(
        images: [(data: Data, name: String)],
        to format: ImageFormat,
        quality: ImageQuality,
        progress: @escaping (ConversionProgress) -> Void,
        completion: @escaping (BatchConversionResult) -> Void
    ) {
        guard !images.isEmpty else {
            DispatchQueue.main.async {
                completion(BatchConversionResult(results: [], failedNames: []))
            }
            return
        }

        conversionQueue.async { [weak self] in
            guard let self else { return }

            var results: [ConversionResult] = []
            var failedNames: [String] = []
            let total = images.count

            for (index, image) in images.enumerated() {
                // 장마다 풀을 비우지 않으면 디코딩 버퍼가 배치가 끝날 때까지 쌓인다.
                autoreleasepool {
                    let outcome = self.conversionRepository.convert(
                        imageData: image.data,
                        to: format,
                        quality: quality
                    )

                    switch outcome {
                    case .success(let converted):
                        results.append(
                            ConversionResult(
                                originalName: image.name,
                                convertedData: converted,
                                originalSize: image.data.count,
                                convertedSize: converted.count,
                                format: format
                            )
                        )
                    case .failure:
                        // 한 장이 실패해도 배치 전체를 버리지 않는다.
                        failedNames.append(image.name)
                    }
                }

                // 진행 상태는 실제로 처리를 끝낸 뒤에 보고한다.
                let snapshot = ConversionProgress(
                    current: index + 1,
                    total: total,
                    currentFileName: image.name
                )
                DispatchQueue.main.async { progress(snapshot) }
            }

            let finalResults = results
            let finalFailures = failedNames
            DispatchQueue.main.async {
                completion(BatchConversionResult(results: finalResults, failedNames: finalFailures))
            }
        }
    }

    func saveConvertedImages(
        results: [ConversionResult],
        completion: @escaping (BatchSaveResult) -> Void
    ) {
        guard !results.isEmpty else {
            DispatchQueue.main.async {
                completion(BatchSaveResult(savedCount: 0, failedCount: 0))
            }
            return
        }

        var saved = 0
        var failed = 0

        // 앨범 쓰기를 한꺼번에 밀어넣으면 실패율만 올라간다. 한 장씩 순차 저장한다.
        func saveNext(_ index: Int) {
            guard index < results.count else {
                completion(BatchSaveResult(savedCount: saved, failedCount: failed))
                return
            }

            let result = results[index]
            conversionRepository.saveToPhotoLibrary(
                imageData: result.convertedData,
                filename: result.outputFilename
            ) { outcome in
                switch outcome {
                case .success: saved += 1
                case .failure: failed += 1
                }
                saveNext(index + 1)
            }
        }

        if Thread.isMainThread {
            saveNext(0)
        } else {
            DispatchQueue.main.async { saveNext(0) }
        }
    }
}
