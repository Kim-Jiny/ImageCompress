//
//  ImageCompressUseCase.swift
//  ImageCompress
//
//  Created by Clean Architecture Refactoring
//

import Foundation

/// 이미지 압축 UseCase 인터페이스
/// Domain Layer - 비즈니스 로직 정의
///
/// 결과물은 항상 `originalData`에서 (품질, 크기) 조합으로 새로 만든다.
/// 직전 결과에 덧씌우지 않기 때문에 세그먼트를 어떤 순서로 바꿔도 같은 입력이면 같은 출력이 나온다.
protocol ImageCompressUseCase {
    /// 이미지 한 장을 지정한 품질/크기 레벨로 재압축한다. (동기, 호출 스레드에서 실행)
    /// - Parameters:
    ///   - qualityLevel: 0 원본 / 1 보통 / 2 낮음 / 3 최소
    ///   - sizeLevel: 0 원본 / 1 75% / 2 50% / 3 25%
    ///   - targetBytes: 지정하면 결과가 이 용량 이하가 되도록 맞춘다. (이때 qualityLevel은 무시)
    func process(
        _ image: CompressedImage,
        qualityLevel: Int,
        sizeLevel: Int,
        targetBytes: Int?
    ) -> Result<CompressedImage, ImageProcessingError>

    /// 여러 장을 백그라운드에서 순차 재압축한다.
    /// completion은 메인 스레드에서 정확히 한 번 호출된다.
    /// 실패한 항목은 직전 상태를 그대로 유지하므로 결과 배열의 개수와 순서는 입력과 항상 같다.
    func process(
        _ images: [CompressedImage],
        qualityLevel: Int,
        sizeLevel: Int,
        targetBytes: Int?,
        completion: @escaping ([CompressedImage]) -> Void
    )
}

extension ImageCompressUseCase {

    /// 목표 용량 없이 처리한다.
    func process(
        _ image: CompressedImage,
        qualityLevel: Int,
        sizeLevel: Int
    ) -> Result<CompressedImage, ImageProcessingError> {
        process(image, qualityLevel: qualityLevel, sizeLevel: sizeLevel, targetBytes: nil)
    }

    func process(
        _ images: [CompressedImage],
        qualityLevel: Int,
        sizeLevel: Int,
        completion: @escaping ([CompressedImage]) -> Void
    ) {
        process(images, qualityLevel: qualityLevel, sizeLevel: sizeLevel, targetBytes: nil, completion: completion)
    }
}
